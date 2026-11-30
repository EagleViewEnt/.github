[CmdletBinding()]
param(
	[Parameter(Mandatory)][ValidateSet('Capture', 'Verify')][string]$Mode,
	[Parameter(Mandatory)][string]$RepositoryRoot,
	[Parameter(Mandatory)][string]$ApprovedBaselinePath,
	[Parameter(Mandatory)][string]$ApprovedBaselineSha256,
	[Parameter(Mandatory)][string]$SnapshotPath
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($ApprovedBaselineSha256 -notmatch '^[0-9a-fA-F]{64}$' -or (Get-FileHash -LiteralPath $ApprovedBaselinePath -Algorithm SHA256).Hash -ne $ApprovedBaselineSha256) { throw 'Approved baseline hash mismatch.' }
$baseline = Get-Content -Raw -LiteralPath $ApprovedBaselinePath | ConvertFrom-Json -AsHashtable
if ($baseline.schemaVersion -ne 1 -or $baseline.packages -isnot [array] -or $baseline.packages.Count -ne 39) { throw 'Invalid approved project inventory.' }
$catalog = (Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\configuration\package-catalog-net11.json') | ConvertFrom-Json -AsHashtable).packageVersions
$root = [IO.Path]::GetFullPath($RepositoryRoot).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
$comparison = if ([OperatingSystem]::IsWindows()) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
$head = & git -C $RepositoryRoot rev-parse --verify 'HEAD^{commit}'
if ($LASTEXITCODE -ne 0 -or $head -cnotmatch '^[0-9a-f]{40}$') { throw 'Cannot determine source commit.' }
$records = @()
$seen = @{}
foreach ($item in $baseline.packages) {
	if ($item.id -isnot [string] -or $seen.ContainsKey($item.id) -or $item.project -isnot [string] -or [IO.Path]::IsPathRooted($item.project)) { throw 'Invalid or duplicate approved project.' }
	$project = [IO.Path]::GetFullPath((Join-Path $root $item.project))
	if (-not $project.StartsWith($root, $comparison) -or -not (Test-Path -LiteralPath $project -PathType Leaf)) { throw "Approved project missing or outside source: $($item.id)" }
	$assets = Join-Path (Split-Path -Parent $project) 'obj\project.assets.json'
	if (-not (Test-Path -LiteralPath $assets -PathType Leaf)) { throw "Restore evidence missing: $($item.id)" }
	$bytes = [IO.File]::ReadAllBytes($assets)
	$graph = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json -AsHashtable
	if ($graph.project.restore.projectName -cne $item.id -or -not [string]::Equals([IO.Path]::GetFullPath($graph.project.restore.projectPath), $project, $comparison) -or -not $graph.targets.ContainsKey('net11.0-windows')) { throw "Restored project identity or target mismatch: $($item.id)" }
	foreach ($key in $graph.libraries.Keys) {
		if ($graph.libraries[$key].type -ne 'package' -or $key -notlike 'EagleViewEnt.*') { continue }
		$parts = $key.Split('/')
		if ($parts.Count -ne 2 -or -not $catalog.ContainsKey($parts[0]) -or $catalog[$parts[0]] -cne $parts[1]) { throw "Unapproved restored package in $($item.id): $key" }
	}
	$seen[$item.id] = $true
	$records += [ordered]@{ id = $item.id; project = $item.project; assetsSha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) }
}
$snapshot = [ordered]@{ schemaVersion = 1; sourceCommit = $head; baselineSha256 = $ApprovedBaselineSha256.ToUpperInvariant(); projects = @($records | Sort-Object id) }
$json = $snapshot | ConvertTo-Json -Depth 10 -Compress
if ($Mode -eq 'Capture') {
	if (Test-Path -LiteralPath $SnapshotPath) { throw 'Restore snapshot already exists.' }
	[IO.File]::WriteAllText([IO.Path]::GetFullPath($SnapshotPath), $json, [Text.UTF8Encoding]::new($false))
} else {
	$previous = Get-Content -Raw -LiteralPath $SnapshotPath | ConvertFrom-Json -AsHashtable
	if (($previous | ConvertTo-Json -Depth 10 -Compress) -cne $json) { throw 'Restore evidence or source changed after capture.' }
}
Write-Output "$Mode checked 39 TaxStationPro restore graphs and approved cohort pins."
