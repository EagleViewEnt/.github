[CmdletBinding()]
param(
	[Parameter(Mandatory)][string]$PackageDirectory,
	[Parameter(Mandatory)][string]$ManifestPath,
	[Parameter(Mandatory)][string]$ManifestSha256,
	[Parameter(Mandatory)][string]$PolicyPath,
	[Parameter(Mandatory)][string]$BuildRoot,
	[Parameter(Mandatory)][string]$OutputPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

if ($ManifestSha256 -notmatch '^[0-9a-fA-F]{64}$') { throw 'Invalid expected manifest hash.' }
if ((Get-FileHash -LiteralPath $ManifestPath -Algorithm SHA256).Hash -ne $ManifestSha256) { throw 'Manifest hash mismatch.' }
if (Test-Path -LiteralPath $OutputPath) { throw 'Symbol manifest output already exists.' }
$manifest = Get-Content -Raw -LiteralPath $ManifestPath | ConvertFrom-Json -AsHashtable
$policy = Get-Content -Raw -LiteralPath $PolicyPath | ConvertFrom-Json -AsHashtable
if ($manifest.schemaVersion -ne 1 -or $policy.schemaVersion -ne 1 -or $manifest.producer -cne $policy.producer -or
	$manifest.sourceCommit -cne $policy.sourceCommit -or $manifest.policySha256 -ne (Get-FileHash -LiteralPath $PolicyPath -Algorithm SHA256).Hash) {
	throw 'Manifest and policy do not match.'
}
$specs = @{}
foreach ($spec in $policy.packages) {
	if ($spec.id -isnot [string] -or $specs.ContainsKey($spec.id)) { throw 'Invalid or duplicate policy package.' }
	$specs[$spec.id] = $spec
}
if (@($manifest.packages).Count -ne $specs.Count -or $specs.Count -eq 0) { throw 'Package inventory mismatch.' }
$archives = @(Get-ChildItem -LiteralPath $PackageDirectory -File -Filter '*.snupkg')
if ($archives.Count -ne $specs.Count) { throw 'Symbol package inventory mismatch.' }
$seen = @{}
$records = @()
$root = [IO.Path]::GetFullPath($BuildRoot).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
foreach ($package in $manifest.packages) {
	$id = $package.id
	if ($id -isnot [string] -or -not $specs.ContainsKey($id) -or $seen.ContainsKey($id)) { throw 'Invalid or duplicate manifest package.' }
	$seen[$id] = $true
	$spec = $specs[$id]
	$assemblyName = if ($spec.ContainsKey('assemblyName')) { $spec.assemblyName } else { $id }
	if ($assemblyName -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') { throw "Invalid assembly name for $id" }
	$name = "$id.$($package.version).snupkg"
	$file = Get-Item -LiteralPath (Join-Path $PackageDirectory $name) -ErrorAction Stop
	if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Invalid symbol archive: $name" }
	$buildPath = [string]$spec.buildPath
	if ([IO.Path]::IsPathRooted($buildPath)) { throw "Invalid build path for $id" }
	$pdbPath = [IO.Path]::GetFullPath((Join-Path $root ([IO.Path]::ChangeExtension($buildPath, '.pdb'))))
	if (-not $pdbPath.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) -or -not (Test-Path -LiteralPath $pdbPath -PathType Leaf)) { throw "Built symbol file missing for $id" }
	$zip = [IO.Compression.ZipFile]::OpenRead($file.FullName)
	try {
		$entries = @{}
		foreach ($entry in $zip.Entries) {
			if ($entries.ContainsKey($entry.FullName)) { throw "Duplicate symbol archive entry: $($entry.FullName)" }
			$entries[$entry.FullName] = $entry
		}
		$pdbEntry = "lib/$($spec.tfm)/$assemblyName.pdb"
		foreach ($entryName in $entries.Keys) {
			if ($entryName -cne $pdbEntry -and $entryName -cne "$id.nuspec" -and $entryName -cne '_rels/.rels' -and
				$entryName -cne '[Content_Types].xml' -and $entryName -notmatch '^package/services/metadata/core-properties/[A-Za-z0-9]+\.psmdcp$') {
				throw "Unexpected symbol archive asset: $entryName"
			}
		}
		if (-not $entries.ContainsKey($pdbEntry) -or -not $entries.ContainsKey("$id.nuspec") -or
			-not $entries.ContainsKey('_rels/.rels') -or -not $entries.ContainsKey('[Content_Types].xml')) { throw "Incomplete symbol archive: $name" }
		$stream = $entries[$pdbEntry].Open()
		try { $pdbHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)) } finally { $stream.Dispose() }
		if ($pdbHash -ne (Get-FileHash -LiteralPath $pdbPath -Algorithm SHA256).Hash) { throw "Built symbol hash mismatch for $id" }
		$settings = [Xml.XmlReaderSettings]::new()
		$settings.DtdProcessing = [Xml.DtdProcessing]::Prohibit
		$settings.XmlResolver = $null
		$stream = $entries["$id.nuspec"].Open()
		try {
			$reader = [Xml.XmlReader]::Create($stream, $settings)
			try { $xml = [Xml.XmlDocument]::new(); $xml.XmlResolver = $null; $xml.Load($reader) } finally { $reader.Dispose() }
		} finally { $stream.Dispose() }
		$metadata = $xml.SelectSingleNode("/*[local-name()='package']/*[local-name()='metadata']")
		if ($null -eq $metadata) { throw "Missing symbol metadata: $id" }
		$idNode = $metadata.SelectSingleNode("*[local-name()='id']")
		$versionNode = $metadata.SelectSingleNode("*[local-name()='version']")
		$repoNode = $metadata.SelectSingleNode("*[local-name()='repository']")
		if ($null -eq $idNode -or $null -eq $versionNode -or $null -eq $repoNode -or $idNode.InnerText -cne $id -or
			$versionNode.InnerText -cne $package.version -or $repoNode.GetAttribute('commit') -cne $manifest.sourceCommit -or
			$repoNode.GetAttribute('url') -cne $policy.repositoryUrl -or $repoNode.GetAttribute('type') -cne 'git') { throw "Symbol identity or provenance mismatch: $id" }
	} finally { $zip.Dispose() }
	$records += [ordered]@{ id = $id; version = $package.version; archive = $name; size = $file.Length; sha256 = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash; pdbSha256 = $pdbHash }
}
foreach ($file in $archives) { if ($file.Name -notin @($records.archive)) { throw "Unexpected symbol archive: $($file.Name)" } }
$symbolManifest = [ordered]@{ schemaVersion = 1; producer = $manifest.producer; sourceCommit = $manifest.sourceCommit; packageManifestSha256 = $ManifestSha256.ToUpperInvariant(); symbols = $records }
[IO.File]::WriteAllText([IO.Path]::GetFullPath($OutputPath), ($symbolManifest | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
Write-Output "Validated $($records.Count) symbol packages against built PDBs."
