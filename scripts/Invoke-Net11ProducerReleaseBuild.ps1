[CmdletBinding()]
param(
	[Parameter(Mandatory)][ValidateSet('Utilities', 'Blazor')][string]$Producer,
	[Parameter(Mandatory)][string]$RepositoryRoot,
	[Parameter(Mandatory)][string]$ReleaseDirectory,
	[Parameter(Mandatory)][string]$Version,
	[Parameter(Mandatory)][string]$SourceCommit,
	[Parameter(Mandatory)][string]$Ref,
	[Parameter(Mandatory)][string]$EventName,
	[Parameter(Mandatory)][string]$Repository,
	[Parameter(Mandatory)][string]$DefaultBranch,
	[string]$AssemblyVersion,
	[string]$FileVersion,
	[string]$UpstreamApprovalPath,
	[string]$PackageCache
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($RepositoryRoot)
$release = [IO.Path]::GetFullPath($ReleaseDirectory)
$rootPrefix = $root.TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
if ($release.StartsWith($rootPrefix, [StringComparison]::OrdinalIgnoreCase) -or $release -eq $root) { throw 'Release output must be outside the source checkout.' }
if (Test-Path -LiteralPath $release) { throw 'Release output must not already exist.' }
& (Join-Path $PSScriptRoot 'Assert-Net11ReleaseSource.ps1') -RepositoryRoot $root -Producer $Producer -Version $Version -SourceCommit $SourceCommit -Ref $Ref -EventName $EventName -Repository $Repository -DefaultBranch $DefaultBranch
if ($Producer -eq 'Blazor' -and ([string]::IsNullOrWhiteSpace($UpstreamApprovalPath) -or [string]::IsNullOrWhiteSpace($PackageCache))) { throw 'Blazor requires independently approved upstream archive evidence and an explicit package cache.' }
$versionPattern = '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
if ($AssemblyVersion -cnotmatch $versionPattern -or $FileVersion -cnotmatch $versionPattern) { throw 'Approved four-part assembly and file versions are required.' }
if ($Producer -eq 'Blazor') {
	$restoreCache = [Environment]::GetEnvironmentVariable('NUGET_PACKAGES', 'Process')
	$pathComparison = if ([OperatingSystem]::IsWindows()) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
	if ([string]::IsNullOrWhiteSpace($restoreCache) -or -not [string]::Equals([IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($restoreCache)), [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($PackageCache)), $pathComparison)) { throw 'The upstream evidence cache must be the configured restore cache.' }
}
New-Item -ItemType Directory -Path $release | Out-Null
$packages = Join-Path $release 'packages'
New-Item -ItemType Directory -Path $packages | Out-Null
$properties = [ordered]@{
	Version = $Version
	PackageVersion = $Version
	MinVerSkip = 'true'
	IncludeSourceRevisionInInformationalVersion = 'false'
	ContinuousIntegrationBuild = 'true'
}
$properties.EagleViewEntCandidateAssemblyVersion = $AssemblyVersion
$properties.EagleViewEntCandidateFileVersion = $FileVersion
if ($Producer -eq 'Utilities') {
	$solution = 'EagleViewEnt.Utilities.sln'
	$properties.EagleViewEntCandidateInformationalVersion = $Version
} else {
	$solution = 'EagleViewEnt.Blazor.Dev.slnx'
	$properties.EagleViewEntCandidateVersion = $Version
}
$propertiesPath = Join-Path $release 'properties.json'
[IO.File]::WriteAllText($propertiesPath, ($properties | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
$propertyArgs = @('-p:Configuration=Release', '-p:CI=true')
foreach ($key in $properties.Keys) { $propertyArgs += "-p:${key}=$($properties[$key])" }
function Invoke-Dotnet([string[]]$Arguments, [string]$Operation) {
	& dotnet @Arguments
	if ($LASTEXITCODE -ne 0) { throw "$Operation failed: $LASTEXITCODE" }
}
$solutionPath = Join-Path $root $solution
if (-not (Test-Path -LiteralPath $solutionPath -PathType Leaf)) { throw "Release solution missing: $solution" }
$listed = @(& dotnet sln $solutionPath list)
if ($LASTEXITCODE -ne 0) { throw 'Solution project listing failed.' }
$solutionProjects = @{}
foreach ($line in $listed) {
	$path = $line.Trim()
	if ($path.EndsWith('.csproj', [StringComparison]::OrdinalIgnoreCase)) { $solutionProjects[[IO.Path]::GetFullPath((Join-Path $root $path))] = $true }
}
$catalog = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\configuration\package-catalog-net11.json') | ConvertFrom-Json -AsHashtable
$expectedIds = @($catalog.packageVersions.Keys | Where-Object { $_ -like "EagleViewEnt.$Producer.*" })
if ($expectedIds.Count -eq 0) { throw 'Approved package catalog is empty.' }
foreach ($id in $expectedIds) {
	$matches = @(Get-ChildItem -LiteralPath (Join-Path $root 'src') -Recurse -File -Filter "$id.csproj")
	if ($matches.Count -ne 1 -or -not $solutionProjects.ContainsKey($matches[0].FullName)) { throw "Release solution does not contain exactly one approved package project: $id" }
}
$evaluation = Join-Path $PSScriptRoot 'New-Net11ReleaseEvaluation.ps1'
$snapshot = Join-Path $release 'prebuild-evaluation.json'
$complete = Join-Path $release 'evaluation.json'
$policy = Join-Path $release 'policy.json'
$manifest = Join-Path $release 'manifest.json'
$symbols = Join-Path $release 'symbols.json'
Push-Location $root
try {
	Invoke-Dotnet (@('restore', $solutionPath, '--nologo') + $propertyArgs) 'Restore'
	$upstreamDirectory = $null
	if ($Producer -eq 'Blazor') {
		$upstreamDirectory = Join-Path $release 'upstream'
		& (Join-Path $PSScriptRoot 'Copy-Net11ApprovedUpstream.ps1') -ApprovalPath $UpstreamApprovalPath -PackageCache $PackageCache -OutputDirectory $upstreamDirectory
	}
	& $evaluation -Mode Capture -Producer $Producer -RepositoryRoot $root -BuildRoot $root -PropertiesPath $propertiesPath -OutputEvaluation $snapshot
	Invoke-Dotnet (@('build', $solutionPath, '--configuration', 'Release', '--no-restore', '--nologo') + $propertyArgs) 'Build'
	Invoke-Dotnet (@('test', '--solution', $solutionPath, '--configuration', 'Release', '--no-build') + $propertyArgs) 'Tests'
	$evaluationArgs = @{ Mode='Complete'; Producer=$Producer; RepositoryRoot=$root; BuildRoot=$root; PropertiesPath=$propertiesPath; PreBuildEvaluationPath=$snapshot; OutputEvaluation=$complete }
	if ($UpstreamApprovalPath) { $evaluationArgs.UpstreamApprovalPath = $UpstreamApprovalPath }
	& $evaluation @evaluationArgs
	$policyArgs = @{ Producer=$Producer; RepositoryRoot=$root; BuildRoot=$root; EvaluationPath=$complete; OutputPolicy=$policy }
	if ($UpstreamDirectory) { $policyArgs.UpstreamDirectory = $UpstreamDirectory }
	& (Join-Path $PSScriptRoot 'New-Net11ApprovedReleasePolicy.ps1') @policyArgs
	Invoke-Dotnet (@('pack', $solutionPath, '--configuration', 'Release', '--no-build', '--no-restore', '--nologo', '-o', $packages) + $propertyArgs) 'Pack'
	$inventoryArgs = @{ PackageDirectory=$packages; PolicyPath=$policy; RepositoryRoot=$root; BuildRoot=$root; OutputManifest=$manifest }
	if ($UpstreamDirectory) { $inventoryArgs.UpstreamDirectory = $UpstreamDirectory }
	& (Join-Path $PSScriptRoot 'Test-Net11ArchiveInventory.ps1') @inventoryArgs
	$manifestHash = (Get-FileHash -LiteralPath $manifest -Algorithm SHA256).Hash
	& (Join-Path $PSScriptRoot 'Test-Net11SymbolArtifacts.ps1') -PackageDirectory $packages -ManifestPath $manifest -ManifestSha256 $manifestHash -PolicyPath $policy -BuildRoot $root -OutputPath $symbols
	$metadata = [ordered]@{ producer=$Producer; sourceCommit=$SourceCommit; version=$Version; manifestSha256=$manifestHash; symbolManifestSha256=(Get-FileHash -LiteralPath $symbols -Algorithm SHA256).Hash }
	[IO.File]::WriteAllText((Join-Path $release 'release.json'), ($metadata | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
	Write-Output "Validated $Producer release artifacts without publishing."
} finally { Pop-Location }
