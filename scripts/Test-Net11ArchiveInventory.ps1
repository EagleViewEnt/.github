[CmdletBinding()]
param(
	[Parameter(Mandatory)][string]$PackageDirectory,
	[Parameter(Mandatory)][string]$PolicyPath,
	[Parameter(Mandatory)][string]$RepositoryRoot,
	[Parameter(Mandatory)][string]$BuildRoot,
	[Parameter(Mandatory)][string]$OutputManifest,
	[string]$UpstreamDirectory
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.Reflection.Metadata

function Require-Text {
	param([object]$Value, [string]$Name)
	if ($Value -isnot [string] -or [string]::IsNullOrWhiteSpace($Value)) { throw "Required policy value is missing: $Name" }
	return $Value
}

function Get-EntryHash {
	param([System.IO.Compression.ZipArchiveEntry]$Entry)
	$stream = $Entry.Open()
	try { return [Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($stream)) }
	finally { $stream.Dispose() }
}

function Get-AssemblyMetadata {
	param([System.IO.Compression.ZipArchiveEntry]$Entry)
	$memory = [System.IO.MemoryStream]::new()
	try {
		$stream = $Entry.Open()
		try { $stream.CopyTo($memory) } finally { $stream.Dispose() }
		$memory.Position = 0
		$pe = [System.Reflection.PortableExecutable.PEReader]::new($memory, [System.Reflection.PortableExecutable.PEStreamOptions]::LeaveOpen)
		try {
			if (-not $pe.HasMetadata) { throw "Managed assembly metadata missing: $($Entry.FullName)" }
			$reader = [System.Reflection.Metadata.PEReaderExtensions]::GetMetadataReader($pe)
			if (-not $reader.IsAssembly) { throw "Assembly definition missing: $($Entry.FullName)" }
			$definition = $reader.GetAssemblyDefinition()
			$attributes = @{}
			foreach ($handle in $definition.GetCustomAttributes()) {
				$attribute = $reader.GetCustomAttribute($handle)
				if ($attribute.Constructor.Kind -ne 'MemberReference') { continue }
				$constructor = $reader.GetMemberReference([System.Reflection.Metadata.MemberReferenceHandle]$attribute.Constructor)
				if ($constructor.Parent.Kind -ne 'TypeReference') { continue }
				$type = $reader.GetTypeReference([System.Reflection.Metadata.TypeReferenceHandle]$constructor.Parent)
				if ($reader.GetString($type.Namespace) -ne 'System.Reflection') { continue }
				$name = $reader.GetString($type.Name)
				if ($name -notin @('AssemblyFileVersionAttribute', 'AssemblyInformationalVersionAttribute')) { continue }
				if ($attributes.ContainsKey($name)) { throw "Duplicate assembly attribute $name in $($Entry.FullName)" }
				$blob = $reader.GetBlobReader($attribute.Value)
				if ($blob.ReadUInt16() -ne 1) { throw "Invalid assembly attribute $name in $($Entry.FullName)" }
				$attributes[$name] = $blob.ReadSerializedString()
			}
			$references = @($reader.AssemblyReferences | ForEach-Object {
				$reference = $reader.GetAssemblyReference($_)
				[ordered]@{ name = $reader.GetString($reference.Name); version = $reference.Version.ToString() }
			})
			return [ordered]@{
				name = $reader.GetString($definition.Name)
				version = $definition.Version.ToString()
				fileVersion = $attributes['AssemblyFileVersionAttribute']
				informationalVersion = $attributes['AssemblyInformationalVersionAttribute']
				references = $references
			}
		} finally { $pe.Dispose() }
	} finally { $memory.Dispose() }
}

if (-not (Test-Path -LiteralPath $PackageDirectory -PathType Container)) { throw "Required package directory is missing: $PackageDirectory" }
if (-not (Test-Path -LiteralPath $RepositoryRoot -PathType Container)) { throw "Required repository root is missing: $RepositoryRoot" }
if (-not (Test-Path -LiteralPath $BuildRoot -PathType Container)) { throw "Required build root is missing: $BuildRoot" }
if (-not (Test-Path -LiteralPath $PolicyPath -PathType Leaf)) { throw "Required archive policy is missing: $PolicyPath" }
if (Test-Path -LiteralPath $OutputManifest) { throw "Manifest output already exists: $OutputManifest" }
$outputParent = Split-Path -Parent ([IO.Path]::GetFullPath($OutputManifest))
if (-not (Test-Path -LiteralPath $outputParent -PathType Container)) { throw "Manifest output directory is missing: $outputParent" }

$policy = Get-Content -LiteralPath $PolicyPath -Raw | ConvertFrom-Json -AsHashtable
if ($policy.schemaVersion -ne 1) { throw 'Unsupported archive policy schema.' }
$producer = Require-Text $policy.producer 'producer'
if ($producer -notin @('Utilities', 'Blazor')) { throw "Unsupported producer scope: $producer" }
$version = Require-Text $policy.version 'version'
$commit = Require-Text $policy.sourceCommit 'sourceCommit'
$repositoryUrl = Require-Text $policy.repositoryUrl 'repositoryUrl'
$assemblyVersion = Require-Text $policy.assemblyVersion 'assemblyVersion'
$fileVersion = Require-Text $policy.fileVersion 'fileVersion'
$informationalVersion = Require-Text $policy.informationalVersion 'informationalVersion'
if ($commit -notmatch '^[0-9a-f]{40}$') { throw 'Invalid source commit in archive policy.' }
if ($repositoryUrl -ne "https://github.com/EagleViewEnt/$producer") { throw 'Unexpected producer repository URL.' }
$head = & git -C $RepositoryRoot rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $head -ne $commit) { throw "Source commit mismatch: expected $commit, got $head" }
$shallow = & git -C $RepositoryRoot rev-parse --is-shallow-repository
if ($LASTEXITCODE -ne 0 -or $shallow -ne 'false') { throw 'A complete repository history is required.' }
$status = @(& git -C $RepositoryRoot status --porcelain=v1 --untracked-files=normal)
if ($LASTEXITCODE -ne 0 -or $status.Count -ne 0) { throw 'Source checkout must be clean.' }

$upstreamRecords = @()
$upstreamNames = @{}
if ($policy.ContainsKey('upstream')) {
	foreach ($item in @($policy.upstream)) {
		$name = Require-Text $item.file 'upstream.file'
		$hash = Require-Text $item.sha256 'upstream.sha256'
		if ([IO.Path]::GetFileName($name) -ne $name -or $upstreamNames.ContainsKey($name)) { throw "Invalid or duplicate upstream file: $name" }
		if ($hash -notmatch '^[0-9a-fA-F]{64}$') { throw "Invalid upstream digest for $name" }
		if ([string]::IsNullOrWhiteSpace($UpstreamDirectory) -or -not (Test-Path -LiteralPath $UpstreamDirectory -PathType Container)) { throw 'Required upstream directory is missing.' }
		$path = Join-Path $UpstreamDirectory $name
		if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Required upstream artifact missing: $name" }
		$actual = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
		if ($actual -ne $hash) { throw "Upstream hash mismatch: $name" }
		$upstreamNames[$name] = $true
		$upstreamRecords += [ordered]@{ file = $name; sha256 = $actual }
	}
}

$catalog = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..\configuration\package-catalog-net11.json') -Raw | ConvertFrom-Json -AsHashtable
$expectedIds = @($catalog.packageVersions.Keys | Where-Object { $_ -like "EagleViewEnt.$producer.*" } | Sort-Object)
if ($expectedIds.Count -eq 0) { throw "No inventory exists for producer: $producer" }
$specs = @($policy.packages)
if ($specs.Count -ne $expectedIds.Count) { throw "Package policy inventory mismatch for $producer." }
$byId = @{}
foreach ($spec in $specs) {
	$id = Require-Text $spec.id 'packages.id'
	if ($id -notin $expectedIds -or $byId.ContainsKey($id)) { throw "Unexpected or duplicate policy identity: $id" }
	$byId[$id] = $spec
}
$archives = @(Get-ChildItem -LiteralPath $PackageDirectory -File -Filter '*.nupkg' | Where-Object { $_.Name -notlike '*.snupkg' })
if ($archives.Count -ne $expectedIds.Count) { throw "Package archive inventory mismatch: expected $($expectedIds.Count), found $($archives.Count)." }

$seen = @{}
$records = @()
foreach ($archive in $archives) {
	$zip = [IO.Compression.ZipFile]::OpenRead($archive.FullName)
	try {
		$entries = @{}
		foreach ($entry in $zip.Entries) {
			if ($entries.ContainsKey($entry.FullName)) { throw "Duplicate archive entry: $($entry.FullName)" }
			$entries[$entry.FullName] = $entry
		}
		$nuspecs = @($zip.Entries | Where-Object { $_.FullName -match '^[^/]+\.nuspec$' })
		if ($nuspecs.Count -ne 1) { throw "Expected one root nuspec in $($archive.Name)." }
		$settings = [System.Xml.XmlReaderSettings]::new()
		$settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
		$settings.XmlResolver = $null
		$stream = $nuspecs[0].Open()
		try {
			$xmlReader = [System.Xml.XmlReader]::Create($stream, $settings)
			try { $xml = [System.Xml.XmlDocument]::new(); $xml.XmlResolver = $null; $xml.Load($xmlReader) }
			finally { $xmlReader.Dispose() }
		} finally { $stream.Dispose() }
		$metadata = $xml.SelectSingleNode("/*[local-name()='package']/*[local-name()='metadata']")
		if ($null -eq $metadata) { throw "Missing nuspec metadata: $($archive.Name)" }
		$idNode = $metadata.SelectSingleNode("*[local-name()='id']")
		$versionNode = $metadata.SelectSingleNode("*[local-name()='version']")
		$repoNode = $metadata.SelectSingleNode("*[local-name()='repository']")
		if ($null -eq $idNode -or $null -eq $versionNode -or $null -eq $repoNode) { throw "Incomplete nuspec identity or provenance: $($archive.Name)" }
		$id = $idNode.InnerText
		if (-not $byId.ContainsKey($id) -or $seen.ContainsKey($id)) { throw "Unexpected or duplicate package identity: $id" }
		$seen[$id] = $true
		if ($versionNode.InnerText -ne $version) { throw "Wrong package version for ${id}: $($versionNode.InnerText)" }
		if ($repoNode.GetAttribute('commit') -ne $commit -or $repoNode.GetAttribute('url') -ne $repositoryUrl -or $repoNode.GetAttribute('type') -ne 'git') { throw "Invalid source provenance for $id" }
		$spec = $byId[$id]
		$tfm = Require-Text $spec.tfm "$id.tfm"
		if ($tfm -notmatch '^net11\.0(?:-windows[0-9.]*)?$') { throw "Unauthorized package TFM for ${id}: $tfm" }
		foreach ($path in $entries.Keys) {
			if ($path -match '^(?:lib|ref)/([^/]+)/' -or $path -match '^runtimes/[^/]+/lib/([^/]+)/') {
				if ($Matches[1] -ne $tfm) { throw "Unexpected asset TFM in ${id}: $path" }
			}
		}
		$binaryEntry = "lib/$tfm/$id.dll"
		if (-not $entries.ContainsKey($binaryEntry)) { throw "Required runtime assembly missing: $binaryEntry" }
		$required = @($spec.requiredAssets)
		foreach ($path in $required) {
			if ($path -isnot [string] -or [string]::IsNullOrWhiteSpace($path) -or -not $entries.ContainsKey($path)) { throw "Required asset missing in ${id}: $path" }
		}
		if ($id -eq 'EagleViewEnt.Blazor.Authentication') {
			foreach ($path in @('staticwebassets/js/auth-login.js', 'staticwebassets/scss/authentication.css', 'staticwebassets/scss/authentication.min.css')) {
				if (-not $entries.ContainsKey($path)) { throw "Required Authentication static asset missing: $path" }
			}
		}
		$managedAssemblies = @()
		$assembly = $null
		foreach ($path in @($entries.Keys | Where-Object { $_ -match '^(?:lib|ref)/[^/]+/.*\.dll$' -or $_ -match '^runtimes/[^/]+/lib/[^/]+/.*\.dll$' } | Sort-Object)) {
			$managedMetadata = Get-AssemblyMetadata $entries[$path]
			if ([IO.Path]::GetFileNameWithoutExtension($path) -eq $id -and $managedMetadata.name -ne $id) { throw "Assembly metadata mismatch for ${id}: path=$path, name=$($managedMetadata.name)" }
			if ($managedMetadata.name -eq $id -and ($managedMetadata.version -ne $assemblyVersion -or $managedMetadata.fileVersion -ne $fileVersion -or $managedMetadata.informationalVersion -ne $informationalVersion)) {
				throw "Assembly metadata mismatch for ${id}: path=$path, assembly=$($managedMetadata.version), file=$($managedMetadata.fileVersion), informational=$($managedMetadata.informationalVersion)"
			}
			if ($path -eq $binaryEntry) { $assembly = $managedMetadata }
			$managedAssemblies += [ordered]@{ path = $path; sha256 = (Get-EntryHash $entries[$path]); metadata = $managedMetadata }
		}
		$buildPath = Require-Text $spec.buildPath "$id.buildPath"
		if ([IO.Path]::IsPathRooted($buildPath)) { throw "Build path must be relative for $id" }
		$root = [IO.Path]::GetFullPath($BuildRoot).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
		$fullBuildPath = [IO.Path]::GetFullPath((Join-Path $root $buildPath))
		if (-not $fullBuildPath.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) -or -not (Test-Path -LiteralPath $fullBuildPath -PathType Leaf)) { throw "Required build output missing or outside build root: $buildPath" }
		$binaryHash = Get-EntryHash $entries[$binaryEntry]
		$buildHash = (Get-FileHash -LiteralPath $fullBuildPath -Algorithm SHA256).Hash
		$expectedHash = Require-Text $spec.buildSha256 "$id.buildSha256"
		if ($expectedHash -notmatch '^[0-9a-fA-F]{64}$' -or $binaryHash -ne $buildHash -or $binaryHash -ne $expectedHash) { throw "Stale or mismatched build output for $id" }
		$dependencyRecords = @($metadata.SelectNodes("*[local-name()='dependencies']/*[local-name()='dependency'] | *[local-name()='dependencies']/*[local-name()='group']/*[local-name()='dependency']") | ForEach-Object {
			$group = if ($_.ParentNode.LocalName -eq 'group') { $_.ParentNode.GetAttribute('targetFramework') } else { 'any' }
			if ([string]::IsNullOrWhiteSpace($group)) { $group = 'any' }
			$dependencyId = Require-Text $_.GetAttribute('id') "$id.dependency.id"
			$dependencyVersion = Require-Text $_.GetAttribute('version') "$id.dependency.version"
			[ordered]@{ tfm = $group; id = $dependencyId; version = $dependencyVersion; include = $_.GetAttribute('include'); exclude = $_.GetAttribute('exclude') }
		})
		$actualDependencies = @($dependencyRecords | Where-Object { $_.id -like 'EagleViewEnt.*' } | ForEach-Object { "$($_.tfm)|$($_.id)|$($_.version)" } | Sort-Object)
		if ($null -eq $spec.dependencies) { throw "Missing dependency policy for $id" }
		$expectedDependencies = @($spec.dependencies | ForEach-Object { "$(Require-Text $_.tfm "$id.dependencies.tfm")|$(Require-Text $_.id "$id.dependencies.id")|$(Require-Text $_.version "$id.dependencies.version")" } | Sort-Object)
		if (Compare-Object $actualDependencies $expectedDependencies) { throw "Internal dependency mismatch for $id" }
		$allowedAssets = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
		foreach ($path in @("$id.nuspec", '_rels/.rels', '[Content_Types].xml', 'package/services/metadata/core-properties/nuget.psmdcp', $binaryEntry)) {
			[void]$allowedAssets.Add($path)
		}
		$specifiedAssets = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
		foreach ($path in $required) {
			if ($path -match '(^/|\\|(^|/)\.\.?(/|$))' -or $path.EndsWith('/')) { throw "Invalid required asset path in ${id}: $path" }
			if (-not $specifiedAssets.Add($path)) { throw "Duplicate required asset in ${id}: $path" }
			if (-not $allowedAssets.Add($path) -and $path -ne $binaryEntry) { throw "Reserved required asset in ${id}: $path" }
		}
		if ($id -eq 'EagleViewEnt.Blazor.Authentication') {
			foreach ($path in @('staticwebassets/js/auth-login.js', 'staticwebassets/scss/authentication.css', 'staticwebassets/scss/authentication.min.css')) { [void]$allowedAssets.Add($path) }
		}
		foreach ($path in $entries.Keys) {
			if (-not $allowedAssets.Contains($path)) { throw "Unexpected archive asset in ${id}: $path" }
		}
		$records += [ordered]@{
			id = $id; version = $version; archive = $archive.Name; size = $archive.Length
			sha256 = (Get-FileHash -LiteralPath $archive.FullName -Algorithm SHA256).Hash
			sourceCommit = $commit; tfm = $tfm; assemblyPath = $binaryEntry; assemblySha256 = $binaryHash
			assembly = $assembly; managedAssemblies = $managedAssemblies; dependencies = $dependencyRecords; assets = @($entries.Keys | Sort-Object)
		}
	} finally { $zip.Dispose() }
}
foreach ($id in $expectedIds) { if (-not $seen.ContainsKey($id)) { throw "Required package missing: $id" } }
$manifest = [ordered]@{ schemaVersion = 1; producer = $producer; sourceCommit = $commit; policySha256 = (Get-FileHash -LiteralPath $PolicyPath -Algorithm SHA256).Hash; upstream = $upstreamRecords; packages = $records }
[IO.File]::WriteAllText([IO.Path]::GetFullPath($OutputManifest), ($manifest | ConvertTo-Json -Depth 20))
Write-Output "Archive inventory validated for $producer; manifest: $OutputManifest"
Write-Output 'This inventory check does not validate restored dependency graphs, remote upstream hashes, or publication authorization.'
