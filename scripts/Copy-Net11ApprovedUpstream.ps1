[CmdletBinding()]
param(
	[Parameter(Mandatory)][string]$ApprovalPath,
	[Parameter(Mandatory)][string]$PackageCache,
	[Parameter(Mandatory)][string]$OutputDirectory
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (Test-Path -LiteralPath $OutputDirectory) { throw 'Upstream output must not already exist.' }
$approval = Get-Content -Raw -LiteralPath $ApprovalPath | ConvertFrom-Json -AsHashtable
if ($approval.packages -isnot [array] -or $approval.packages.Count -eq 0) { throw 'Approved upstream inventory is empty.' }
$seen = @{}
$files = @()
foreach ($entry in $approval.packages) {
	$id = $entry.id
	$version = $entry.version
	if ($id -isnot [string] -or $id -cnotmatch '^EagleViewEnt\.[A-Za-z0-9][A-Za-z0-9.-]*$' -or $seen.ContainsKey($id) -or
		$version -isnot [string] -or $version -cnotmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:\.(0|[1-9][0-9]*))?$' -or
		$entry.sha256 -isnot [string] -or $entry.sha256 -notmatch '^[0-9a-fA-F]{64}$') { throw 'Invalid or duplicate upstream approval.' }
	$seen[$id] = $true
	$source = Join-Path (Join-Path (Join-Path $PackageCache $id.ToLowerInvariant()) $version.ToLowerInvariant()) "$($id.ToLowerInvariant()).$($version.ToLowerInvariant()).nupkg"
	$file = Get-Item -LiteralPath $source -ErrorAction Stop
	if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash -ne $entry.sha256) { throw "Approved upstream archive differs: $id $version" }
	$files += [ordered]@{ source=$source; name="$id.$version.nupkg"; sha256=$entry.sha256 }
}
New-Item -ItemType Directory -Path $OutputDirectory | Out-Null
foreach ($file in $files) {
	$destination = Join-Path $OutputDirectory $file.name
	Copy-Item -LiteralPath $file.source -Destination $destination
	if ((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -ne $file.sha256) { throw "Copied upstream archive differs: $($file.name)" }
}
Write-Output "Verified and copied $($files.Count) approved upstream package archives."
