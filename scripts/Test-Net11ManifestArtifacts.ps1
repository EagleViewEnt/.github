[CmdletBinding()]
param(
	[Parameter(Mandatory)][string]$ManifestPath,
	[Parameter(Mandatory)][string]$ManifestSha256,
	[Parameter(Mandatory)][string]$PackageDirectory,
	[Parameter(Mandatory)][ValidateSet('Utilities', 'Blazor', 'TaxStationPro')][string]$Producer,
	[Parameter(Mandatory)][string]$SourceCommit,
	[Parameter(Mandatory)][string]$Version,
	[string]$ApprovedBaselinePath,
	[string]$ApprovedBaselineSha256
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($ManifestSha256 -notmatch '^[0-9a-fA-F]{64}$') { throw 'Invalid expected manifest hash.' }
if ($SourceCommit -cnotmatch '^[0-9a-f]{40}$') { throw 'Invalid expected source commit.' }
if ([string]::IsNullOrWhiteSpace($Version)) { throw 'Expected package version is required.' }
if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) { throw 'Required manifest is missing.' }
if (-not (Test-Path -LiteralPath $PackageDirectory -PathType Container)) { throw 'Required package directory is missing.' }
$manifestBytes = [IO.File]::ReadAllBytes([IO.Path]::GetFullPath($ManifestPath))
$actualManifestHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($manifestBytes))
if ($actualManifestHash -ne $ManifestSha256) { throw 'Manifest hash mismatch.' }
$manifest = [Text.Encoding]::UTF8.GetString($manifestBytes) | ConvertFrom-Json -AsHashtable
if ($manifest.schemaVersion -ne 1 -or $manifest.producer -ne $Producer -or $manifest.sourceCommit -ne $SourceCommit) {
	throw 'Manifest scope or source commit mismatch.'
}
if ($Producer -eq 'TaxStationPro') {
	if ([string]::IsNullOrWhiteSpace($ApprovedBaselinePath) -or $ApprovedBaselineSha256 -notmatch '^[0-9a-fA-F]{64}$') { throw 'A pinned approved TaxStationPro baseline is required.' }
	$baselineBytes = [IO.File]::ReadAllBytes([IO.Path]::GetFullPath($ApprovedBaselinePath))
	if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($baselineBytes)) -ne $ApprovedBaselineSha256) { throw 'Approved baseline hash mismatch.' }
	$baseline = [Text.Encoding]::UTF8.GetString($baselineBytes) | ConvertFrom-Json -AsHashtable
	if ($baseline.schemaVersion -ne 1 -or $baseline.packages -isnot [array] -or $baseline.packages.Count -ne 39) { throw 'Approved baseline inventory mismatch.' }
	$expectedIds = @($baseline.packages | ForEach-Object {
		if ($_.id -isnot [string] -or $_.id -cnotmatch '^EagleViewEnt\.[A-Za-z0-9][A-Za-z0-9.-]*$' -or $_.requiredAssets -isnot [array] -or $_.dependencies -isnot [array]) { throw 'Invalid approved baseline entry.' }
		$_.id
	})
	if (@($expectedIds | Select-Object -Unique).Count -ne $expectedIds.Count) { throw 'Duplicate approved baseline identity.' }
} else {
	$catalog = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\configuration\package-catalog-net11.json') | ConvertFrom-Json -AsHashtable
	$expectedIds = @($catalog.packageVersions.Keys | Where-Object { $_ -like "EagleViewEnt.$Producer.*" })
}
if ($expectedIds.Count -eq 0 -or @($manifest.packages).Count -ne $expectedIds.Count) { throw 'Manifest package inventory mismatch.' }
$files = @(Get-ChildItem -LiteralPath $PackageDirectory -File -Filter '*.nupkg')
if ($files.Count -ne $expectedIds.Count) { throw 'Archive file inventory mismatch.' }
$seenIds = @{}
$seenFiles = @{}
foreach ($package in $manifest.packages) {
	$id = $package.id
	$name = $package.archive
	if ($id -isnot [string] -or $id -notin $expectedIds -or $seenIds.ContainsKey($id)) { throw "Unexpected or duplicate manifest package identity: $id" }
	if ($package.version -ne $Version -or $package.sourceCommit -ne $SourceCommit) { throw "Manifest package version or commit mismatch: $id" }
	if ($name -isnot [string] -or [IO.Path]::GetFileName($name) -ne $name -or $name -ne "$id.$Version.nupkg" -or $seenFiles.ContainsKey($name)) { throw "Invalid or duplicate manifest archive name: $name" }
	if ($package.sha256 -isnot [string] -or $package.sha256 -notmatch '^[0-9a-fA-F]{64}$') { throw "Invalid archive hash for $id" }
	$file = Get-Item -LiteralPath (Join-Path $PackageDirectory $name) -ErrorAction Stop
	if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $file.Length -ne $package.size) { throw "Archive size or file type mismatch: $name" }
	if ((Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -ne $package.sha256) { throw "Archive hash mismatch: $name" }
	$seenIds[$id] = $true
	$seenFiles[$name] = $true
}
foreach ($file in $files) { if (-not $seenFiles.ContainsKey($file.Name)) { throw "Unexpected archive: $($file.Name)" } }
Write-Output "Manifest and exact archive bytes match for $Producer at $SourceCommit."
Write-Output 'This comparison does not authenticate provenance or authorize publication.'
