[CmdletBinding()]
param(
	[Parameter(Mandatory)][string]$RepositoryRoot,
	[Parameter(Mandatory)][string]$ReleaseDirectory,
	[Parameter(Mandatory)][string]$Version,
	[Parameter(Mandatory)][string]$SourceCommit,
	[Parameter(Mandatory)][string]$Ref,
	[Parameter(Mandatory)][string]$EventName,
	[Parameter(Mandatory)][string]$Repository,
	[Parameter(Mandatory)][string]$DefaultBranch,
	[Parameter(Mandatory)][string]$ApprovedBaselinePath,
	[Parameter(Mandatory)][string]$ApprovedBaselineSha256
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($RepositoryRoot)
$release = [IO.Path]::GetFullPath($ReleaseDirectory)
$prefix = $root.TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
if ($release.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) -or $release -eq $root) { throw 'Release output must be outside the source checkout.' }
if (Test-Path -LiteralPath $release) { throw 'Release output must not already exist.' }
& (Join-Path $PSScriptRoot 'Assert-Net11ReleaseSource.ps1') -RepositoryRoot $root -Producer TaxStationPro -Version $Version -SourceCommit $SourceCommit -Ref $Ref -EventName $EventName -Repository $Repository -DefaultBranch $DefaultBranch
if ($ApprovedBaselineSha256 -notmatch '^[0-9a-fA-F]{64}$' -or (Get-FileHash -LiteralPath $ApprovedBaselinePath -Algorithm SHA256).Hash -ne $ApprovedBaselineSha256) { throw 'Pinned TaxStationPro baseline mismatch.' }
$baseline = Get-Content -Raw -LiteralPath $ApprovedBaselinePath | ConvertFrom-Json -AsHashtable
if ($baseline.schemaVersion -ne 1 -or $baseline.packages -isnot [array] -or $baseline.packages.Count -ne 39) { throw 'Invalid TaxStationPro baseline.' }
$solution = Join-Path $root 'TaxStationPro.sln'
if (-not (Test-Path -LiteralPath $solution -PathType Leaf)) { throw 'Expected TaxStationPro solution is missing.' }
$listed = @(& dotnet sln $solution list)
if ($LASTEXITCODE -ne 0) { throw 'Solution project listing failed.' }
$solutionProjects = @{}
foreach ($line in $listed) {
	$path = $line.Trim()
	if ($path.EndsWith('.csproj', [StringComparison]::OrdinalIgnoreCase)) { $solutionProjects[[IO.Path]::GetFullPath((Join-Path $root $path))] = $true }
}
$projectPaths = @()
foreach ($item in $baseline.packages) {
	if ($item.project -isnot [string] -or [IO.Path]::IsPathRooted($item.project)) { throw 'Invalid baseline project path.' }
	$path = [IO.Path]::GetFullPath((Join-Path $root $item.project))
	if (-not $path.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) -or -not $solutionProjects.ContainsKey($path)) { throw "Approved package project is absent from the solution: $($item.id)" }
	$projectPaths += $path
}
if (@($projectPaths | Select-Object -Unique).Count -ne 39) { throw 'Duplicate package project in baseline.' }
New-Item -ItemType Directory -Path $release | Out-Null
$packages = Join-Path $release 'packages'
New-Item -ItemType Directory -Path $packages | Out-Null
$properties = @('-p:Configuration=Release', '-p:CI=true', "-p:MinVerVersionOverride=$Version", '-p:RepositoryUrl=https://github.com/EagleViewEnt/TaxStationPro', '-p:RepositoryType=git', '-p:PublishRepositoryUrl=true', '-p:ContinuousIntegrationBuild=true', "-p:SourceRevisionId=$SourceCommit")
function Invoke-Dotnet([string[]]$Arguments, [string]$Operation) {
	& dotnet @Arguments
	if ($LASTEXITCODE -ne 0) { throw "$Operation failed: $LASTEXITCODE" }
}
$evaluation = Join-Path $release 'prebuild-evaluation.json'
$restoreSnapshot = Join-Path $release 'prebuild-restore.json'
$policy = Join-Path $release 'policy.json'
$manifest = Join-Path $release 'manifest.json'
$restoreArgs = @{ RepositoryRoot=$root; ApprovedBaselinePath=$ApprovedBaselinePath; ApprovedBaselineSha256=$ApprovedBaselineSha256; SnapshotPath=$restoreSnapshot }
Push-Location $root
try {
	Invoke-Dotnet (@('restore', $solution, '--nologo') + $properties) 'Restore'
	& (Join-Path $PSScriptRoot 'Test-TaxStationProRestoreEvidence.ps1') -Mode Capture @restoreArgs
	& (Join-Path $PSScriptRoot 'Get-TaxStationProReleaseEvaluation.ps1') -RepositoryRoot $root -Version $Version -OutputEvaluation $evaluation
	Invoke-Dotnet (@('build', $solution, '--configuration', 'Release', '--no-restore', '--nologo') + $properties) 'Build'
	Invoke-Dotnet (@('test', '--solution', $solution, '--configuration', 'Release', '--no-build') + $properties) 'Tests'
	& (Join-Path $PSScriptRoot 'Test-TaxStationProRestoreEvidence.ps1') -Mode Verify @restoreArgs
	& (Join-Path $PSScriptRoot 'New-TaxStationProReleasePolicy.ps1') -RepositoryRoot $root -BuildRoot $root -EvaluationPath $evaluation -ApprovedBaselinePath $ApprovedBaselinePath -ApprovedBaselineSha256 $ApprovedBaselineSha256 -OutputPolicy $policy
	Invoke-Dotnet (@('pack', $solution, '--configuration', 'Release', '--no-build', '--no-restore', '--nologo', '-o', $packages) + $properties) 'Pack'
	& (Join-Path $PSScriptRoot 'Test-TaxStationProRestoreEvidence.ps1') -Mode Verify @restoreArgs
	& (Join-Path $PSScriptRoot 'Test-TaxStationProArchiveInventory.ps1') -PackageDirectory $packages -PolicyPath $policy -RepositoryRoot $root -BuildRoot $root -OutputManifest $manifest -ApprovedBaselinePath $ApprovedBaselinePath -ApprovedBaselineSha256 $ApprovedBaselineSha256
	if (@(Get-ChildItem -LiteralPath $packages -File -Filter '*.snupkg').Count -ne 0) { throw 'Unexpected symbol archives; configure and validate a symbol policy.' }
	$metadata = [ordered]@{ producer='TaxStationPro'; sourceCommit=$SourceCommit; version=$Version; manifestSha256=(Get-FileHash -LiteralPath $manifest -Algorithm SHA256).Hash; baselineSha256=$ApprovedBaselineSha256.ToUpperInvariant(); noSymbols=$true }
	[IO.File]::WriteAllText((Join-Path $release 'release.json'), ($metadata | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
	Write-Output 'Validated TaxStationPro release artifacts without publishing.'
} finally { Pop-Location }
