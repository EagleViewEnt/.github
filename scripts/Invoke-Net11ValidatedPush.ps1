[CmdletBinding()]
param(
	[Parameter(Mandatory)][ValidateSet('Utilities', 'Blazor', 'TaxStationPro')][string]$Producer,
	[Parameter(Mandatory)][string]$ManifestPath,
	[Parameter(Mandatory)][string]$ManifestSha256,
	[string]$SymbolManifestPath,
	[string]$SymbolManifestSha256,
	[string]$ApprovedBaselinePath,
	[string]$ApprovedBaselineSha256,
	[switch]$NoSymbols,
	[Parameter(Mandatory)][string]$PackageDirectory,
	[Parameter(Mandatory)][string]$SourceCommit,
	[Parameter(Mandatory)][string]$Version,
	[Parameter(Mandatory)][string]$Ref,
	[Parameter(Mandatory)][ValidateSet('DryRun', 'Publish')][string]$Mode,
	[string]$MockRegistryPath,
	[string]$Source = 'EagleViewEnt'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($Version -notmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:\.(0|[1-9][0-9]*))?$') {
	throw 'A canonical stable release version is required.'
}
if ($Ref -cne "refs/tags/v$Version") { throw 'The release ref does not match the package version.' }
if ($Source -cne 'EagleViewEnt') { throw 'The configured EagleViewEnt source is required.' }
if ($NoSymbols -and ($Producer -ne 'TaxStationPro' -or $SymbolManifestPath -or $SymbolManifestSha256)) { throw 'Invalid no-symbols policy.' }
if (-not $NoSymbols -and ([string]::IsNullOrWhiteSpace($SymbolManifestPath) -or [string]::IsNullOrWhiteSpace($SymbolManifestSha256))) { throw 'A validated symbol manifest is required.' }
if ($Mode -eq 'DryRun' -and [string]::IsNullOrWhiteSpace($MockRegistryPath)) { throw 'Dry runs require a mock registry.' }
if ($Mode -eq 'Publish' -and -not [string]::IsNullOrWhiteSpace($MockRegistryPath)) { throw 'A mock registry cannot authorize publication.' }
if ($Mode -eq 'Publish') { throw 'Publication is disabled until release authorization, version availability and symbol validation are integrated.' }
if ($Mode -eq 'Publish') {
	if ($env:GITHUB_REPOSITORY -cne "EagleViewEnt/$Producer" -or $env:GITHUB_SHA -cne $SourceCommit -or
		$env:GITHUB_REF -cne $Ref -or $env:GITHUB_EVENT_NAME -notin @('push', 'workflow_dispatch')) {
		throw 'The GitHub release context does not match the authorized source.'
	}
	if ([string]::IsNullOrWhiteSpace($env:GITHUB_TOKEN)) { throw 'The publication token is required.' }
	if ($env:GITHUB_ACTOR -notmatch '^[A-Za-z0-9-]+(?:\[bot\])?$') { throw 'The GitHub actor is invalid.' }
}

$comparator = Join-Path $PSScriptRoot 'Test-Net11ManifestArtifacts.ps1'
$symbolComparator = Join-Path $PSScriptRoot 'Test-Net11SymbolManifest.ps1'
$comparatorArgs = @{ ManifestPath=$ManifestPath; ManifestSha256=$ManifestSha256; PackageDirectory=$PackageDirectory; Producer=$Producer; SourceCommit=$SourceCommit; Version=$Version }
if ($Producer -eq 'TaxStationPro') { $comparatorArgs.ApprovedBaselinePath=$ApprovedBaselinePath; $comparatorArgs.ApprovedBaselineSha256=$ApprovedBaselineSha256 }
& $comparator @comparatorArgs
$symbolsById = @{}
if ($NoSymbols) {
	if (@(Get-ChildItem -LiteralPath $PackageDirectory -File -Filter '*.snupkg').Count -ne 0) { throw 'Unexpected symbol archives.' }
} else {
	& $symbolComparator -ManifestPath $ManifestPath -ManifestSha256 $ManifestSha256 -SymbolManifestPath $SymbolManifestPath `
		-SymbolManifestSha256 $SymbolManifestSha256 -PackageDirectory $PackageDirectory
	$symbols = Get-Content -Raw -LiteralPath $SymbolManifestPath | ConvertFrom-Json
	foreach ($symbol in $symbols.symbols) { $symbolsById[$symbol.id] = $symbol }
}
$manifest = Get-Content -Raw -LiteralPath $ManifestPath | ConvertFrom-Json
$packages = @($manifest.packages)
$byId = @{}
foreach ($package in $packages) { $byId[$package.id] = $package }
$ordered = [System.Collections.Generic.List[object]]::new()
$remaining = @($packages)
while ($remaining.Count -gt 0) {
	$ready = @($remaining | Where-Object {
		$package = $_
		$pending = @($package.dependencies | Where-Object { $byId.ContainsKey($_.id) -and $_.id -in $remaining.id })
		$pending.Count -eq 0
	} | Sort-Object id)
	if ($ready.Count -eq 0) { throw 'The internal package dependency graph contains a cycle.' }
	foreach ($package in $ready) { $ordered.Add($package) }
	$remaining = @($remaining | Where-Object { $_.id -notin $ready.id })
}

$credentialVariable = 'NuGetPackageSourceCredentials_EagleViewEnt'
$previousCredential = [Environment]::GetEnvironmentVariable($credentialVariable, 'Process')
try {
if ($Mode -eq 'DryRun') {
	& (Join-Path $PSScriptRoot 'Assert-Net11PackageAvailability.ps1') -PackageIds @($ordered.id) -Version $Version -MockRegistryPath $MockRegistryPath
}
if ($Mode -eq 'Publish') {
	$sourceLines = @(& dotnet nuget list source --format detailed)
	if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect package sources.' }
	$sourceIndexes = @(for ($i = 0; $i -lt $sourceLines.Count; $i++) {
		if ($sourceLines[$i] -match '^\s*\d+\.\s+EagleViewEnt\s+\[Enabled\]\s*$') { $i }
	})
	if ($sourceIndexes.Count -ne 1 -or $sourceIndexes[0] + 1 -ge $sourceLines.Count -or
		$sourceLines[$sourceIndexes[0] + 1].Trim() -cne 'https://nuget.pkg.github.com/EagleViewEnt/index.json') {
		throw 'The EagleViewEnt source must be the enabled production GitHub Packages endpoint.'
	}
	& (Join-Path $PSScriptRoot 'Assert-Net11PackageAvailability.ps1') -PackageIds @($ordered.id) -Version $Version
	[Environment]::SetEnvironmentVariable($credentialVariable, "Username=$env:GITHUB_ACTOR;Password=$env:GITHUB_TOKEN", 'Process')
}

& $comparator @comparatorArgs
if ($NoSymbols) {
	if (@(Get-ChildItem -LiteralPath $PackageDirectory -File -Filter '*.snupkg').Count -ne 0) { throw 'Unexpected symbol archives.' }
} else {
	& $symbolComparator -ManifestPath $ManifestPath -ManifestSha256 $ManifestSha256 -SymbolManifestPath $SymbolManifestPath `
		-SymbolManifestSha256 $SymbolManifestSha256 -PackageDirectory $PackageDirectory
}
	foreach ($package in $ordered) {
		$artifacts = @($package)
		if (-not $NoSymbols) { $artifacts += $symbolsById[$package.id] }
		foreach ($artifact in $artifacts) {
			$path = Join-Path $PackageDirectory $artifact.archive
			if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $artifact.sha256) {
				throw "Archive changed before publication: $($artifact.archive)"
			}
			if ($Mode -eq 'DryRun') {
				Write-Output "MOCK PUSH $($artifact.archive) $($artifact.sha256)"
			} else {
				& dotnet nuget push $path --source $Source --no-symbols
				if ($LASTEXITCODE -ne 0) { throw "Package publication failed: $($artifact.archive); exit $LASTEXITCODE" }
			}
		}
	}
} finally {
	[Environment]::SetEnvironmentVariable($credentialVariable, $previousCredential, 'Process')
}
