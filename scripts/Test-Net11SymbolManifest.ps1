[CmdletBinding()]
param(
	[Parameter(Mandatory)][string]$ManifestPath,
	[Parameter(Mandatory)][string]$ManifestSha256,
	[Parameter(Mandatory)][string]$SymbolManifestPath,
	[Parameter(Mandatory)][string]$SymbolManifestSha256,
	[Parameter(Mandatory)][string]$PackageDirectory
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($ManifestSha256 -notmatch '^[0-9a-fA-F]{64}$' -or $SymbolManifestSha256 -notmatch '^[0-9a-fA-F]{64}$') { throw 'Invalid manifest digest.' }
if ((Get-FileHash -LiteralPath $ManifestPath -Algorithm SHA256).Hash -ne $ManifestSha256 -or
	(Get-FileHash -LiteralPath $SymbolManifestPath -Algorithm SHA256).Hash -ne $SymbolManifestSha256) { throw 'Manifest hash mismatch.' }
$manifest = Get-Content -Raw -LiteralPath $ManifestPath | ConvertFrom-Json -AsHashtable
$symbols = Get-Content -Raw -LiteralPath $SymbolManifestPath | ConvertFrom-Json -AsHashtable
if ($manifest.schemaVersion -ne 1 -or $symbols.schemaVersion -ne 1 -or $symbols.producer -cne $manifest.producer -or
	$symbols.sourceCommit -cne $manifest.sourceCommit -or $symbols.packageManifestSha256 -ne $ManifestSha256) { throw 'Symbol manifest scope mismatch.' }
$packages = @{}
foreach ($package in $manifest.packages) {
	if ($package.id -isnot [string] -or $packages.ContainsKey($package.id)) { throw 'Invalid package manifest inventory.' }
	$packages[$package.id] = $package
}
$files = @(Get-ChildItem -LiteralPath $PackageDirectory -File -Filter '*.snupkg')
if ($packages.Count -eq 0 -or @($symbols.symbols).Count -ne $packages.Count -or $files.Count -ne $packages.Count) { throw 'Symbol inventory mismatch.' }
$seen = @{}
foreach ($symbol in $symbols.symbols) {
	$id = $symbol.id
	if ($id -isnot [string] -or -not $packages.ContainsKey($id) -or $seen.ContainsKey($id)) { throw 'Invalid or duplicate symbol identity.' }
	$package = $packages[$id]
	$name = "$id.$($package.version).snupkg"
	if ($symbol.version -cne $package.version -or $symbol.archive -cne $name -or [IO.Path]::GetFileName($name) -cne $name -or
		$symbol.sha256 -isnot [string] -or $symbol.sha256 -notmatch '^[0-9a-fA-F]{64}$') { throw "Invalid symbol manifest entry: $id" }
	$file = Get-Item -LiteralPath (Join-Path $PackageDirectory $name) -ErrorAction Stop
	if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $file.Length -ne $symbol.size -or
		(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -ne $symbol.sha256) { throw "Symbol archive bytes differ: $name" }
	$seen[$id] = $true
}
foreach ($file in $files) { if ($file.Name -notin @($symbols.symbols.archive)) { throw "Unexpected symbol archive: $($file.Name)" } }
Write-Output "Exact symbol archive bytes match for $($manifest.producer) at $($manifest.sourceCommit)."
