Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root = Join-Path ([IO.Path]::GetTempPath()) ('net11-archive-fixtures-' + [guid]::NewGuid().ToString('N'))
$validator = Join-Path $PSScriptRoot 'Test-Net11ArchiveInventory.ps1'
$manifestValidator = Join-Path $PSScriptRoot 'Test-Net11ManifestArtifacts.ps1'
$catalog = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\configuration\package-catalog-net11.json') | ConvertFrom-Json -AsHashtable

function Invoke-Case {
	param([string]$Name, [bool]$ExpectSuccess, [string]$Diagnostic, [string]$SourceRoot = $repository, [string]$PackageRoot = $packages, [string]$UpstreamRoot = $packages, [string[]]$ExpectedManagedPaths = @())
	$manifest = Join-Path $root ("manifest-" + [guid]::NewGuid().ToString('N') + '.json')
	$output = @(& pwsh -NoProfile -File $validator -PackageDirectory $PackageRoot -PolicyPath $policyFile -RepositoryRoot $SourceRoot -BuildRoot $buildRoot -OutputManifest $manifest -UpstreamDirectory $UpstreamRoot 2>&1 | ForEach-Object { $_.ToString() })
	$exitCode = $LASTEXITCODE
	$text = $output -join [Environment]::NewLine
	if (($exitCode -eq 0) -ne $ExpectSuccess -or -not $text.Contains($Diagnostic)) {
		throw "Fixture '$Name' failed: exit=$exitCode; expected diagnostic='$Diagnostic'; output=$text"
	}
	if ($ExpectSuccess -ne (Test-Path -LiteralPath $manifest -PathType Leaf)) { throw "Fixture '$Name' produced an unexpected manifest state." }
	if ($ExpectSuccess) {
		$result = Get-Content -Raw -LiteralPath $manifest | ConvertFrom-Json
		if (@($result.packages).Count -ne $ids.Count) { throw "Fixture '$Name' returned an incomplete inventory." }
		foreach ($expectedPath in $ExpectedManagedPaths) {
			$matches = @($result.packages | ForEach-Object { $_.managedAssemblies } | Where-Object { $_.path -eq $expectedPath })
			if ($matches.Count -ne 1 -or $matches[0].sha256 -notmatch '^[0-9A-F]{64}$') { throw "Fixture '$Name' omitted managed assembly evidence: $expectedPath" }
		}
	}
	Write-Output "PASS $Name exit=$exitCode diagnostic=$Diagnostic"
	if ($Name -eq 'valid complete inventory') { Test-ManifestFixtures $manifest }
}

function Test-ManifestFixtures {
	param([string]$Manifest)
	$hash = (Get-FileHash -LiteralPath $Manifest -Algorithm SHA256).Hash
	function Invoke-ManifestCase {
		param([string]$Name, [bool]$ExpectSuccess, [string]$Diagnostic, [string]$ExpectedHash = $hash, [string]$ExpectedCommit = $commit, [string]$ManifestFile = $Manifest)
		$output = @(& pwsh -NoProfile -File $manifestValidator -ManifestPath $ManifestFile -ManifestSha256 $ExpectedHash -PackageDirectory $packages -Producer Utilities -SourceCommit $ExpectedCommit -Version '3.0.1.4' 2>&1 | ForEach-Object { $_.ToString() })
		$exitCode = $LASTEXITCODE
		if (($exitCode -eq 0) -ne $ExpectSuccess -or -not (($output -join [Environment]::NewLine).Contains($Diagnostic))) {
			throw "Manifest fixture '$Name' failed: exit=$exitCode; output=$($output -join [Environment]::NewLine)"
		}
		Write-Output "PASS manifest $Name exit=$exitCode diagnostic=$Diagnostic"
	}
	Invoke-ManifestCase 'matching exact bytes' $true 'Manifest and exact archive bytes match'
	Invoke-ManifestCase 'wrong manifest digest' $false 'Manifest hash mismatch' ('0' * 64)
	Invoke-ManifestCase 'wrong commit' $false 'Manifest scope or source commit mismatch' $hash ('0' * 40)
	$first = Join-Path $packages "$($ids[0]).3.0.1.4.nupkg"
	$original = [IO.File]::ReadAllBytes($first)
	$tampered = [byte[]]$original.Clone()
	$tampered[0] = $tampered[0] -bxor 1
	try {
		[IO.File]::WriteAllBytes($first, $tampered)
		Invoke-ManifestCase 'same-size changed archive' $false 'Archive hash mismatch'
	} finally { [IO.File]::WriteAllBytes($first, $original) }
	$extra = Join-Path $packages 'unexpected.nupkg'
	try {
		Copy-Item -LiteralPath $first -Destination $extra
		Invoke-ManifestCase 'extra archive' $false 'Archive file inventory mismatch'
	} finally { if (Test-Path -LiteralPath $extra) { Remove-Item -LiteralPath $extra } }
	$badManifest = Join-Path $root 'duplicate-manifest.json'
	$document = Get-Content -Raw -LiteralPath $Manifest | ConvertFrom-Json -AsHashtable
	$document.packages[1] = $document.packages[0]
	[IO.File]::WriteAllText($badManifest, ($document | ConvertTo-Json -Depth 20))
	$badHash = (Get-FileHash -LiteralPath $badManifest -Algorithm SHA256).Hash
	Invoke-ManifestCase 'duplicate identity' $false 'Unexpected or duplicate manifest package identity' $badHash $commit $badManifest
}

function Save-Policy {
	[IO.File]::WriteAllText($policyFile, ($policy | ConvertTo-Json -Depth 20))
}

function Add-ArchiveText {
	param([System.IO.Compression.ZipArchive]$Archive, [string]$Path, [string]$Value)
	$entry = $Archive.CreateEntry($Path)
	$writer = [IO.StreamWriter]::new($entry.Open(), [Text.UTF8Encoding]::new($false))
	try { $writer.Write($Value) } finally { $writer.Dispose() }
}

try {
	New-Item -ItemType Directory -Path $root | Out-Null
	$repository = Join-Path $root 'repository'
	$projectRoot = Join-Path $root 'project'
	$packages = Join-Path $root 'packages'
	$buildRoot = Join-Path $root 'build'
	$emptyFeed = Join-Path $root 'empty-feed'
	foreach ($directory in @($repository, $projectRoot, $packages, $buildRoot, $emptyFeed)) { New-Item -ItemType Directory -Path $directory | Out-Null }
	& git init --quiet $repository
	if ($LASTEXITCODE -ne 0) { throw 'Fixture git init failed.' }
	[IO.File]::WriteAllText((Join-Path $repository 'source.txt'), 'synthetic fixture')
	& git -C $repository add source.txt
	if ($LASTEXITCODE -ne 0) { throw 'Fixture git add failed.' }
	& git -C $repository -c user.name=Fixture -c user.email=fixture@example.invalid commit --quiet -m 'Create synthetic fixture' -m 'Co-authored-by: Copilot <223556219+Copilot@users.noreply.github.com>'
	if ($LASTEXITCODE -ne 0) { throw 'Fixture git commit failed.' }
	$commit = & git -C $repository rev-parse HEAD
	if ($LASTEXITCODE -ne 0) { throw 'Fixture git revision failed.' }
	$project = Join-Path $projectRoot 'Fixture.csproj'
	[IO.File]::WriteAllText($project, '<Project Sdk="Microsoft.NET.Sdk"><PropertyGroup><TargetFramework>net11.0</TargetFramework><Version>3.0.1.4</Version><AssemblyVersion>3.0.0.0</AssemblyVersion><FileVersion>3.0.1.4</FileVersion><InformationalVersion>3.0.1.4</InformationalVersion><IncludeSourceRevisionInInformationalVersion>false</IncludeSourceRevisionInInformationalVersion></PropertyGroup></Project>')
	[IO.File]::WriteAllText((Join-Path $projectRoot 'Fixture.cs'), 'public static class Fixture { public static int Value => 1; }')
	& dotnet restore $project --source $emptyFeed --nologo | Out-Null
	if ($LASTEXITCODE -ne 0) { throw "Fixture restore failed: $LASTEXITCODE" }
	$ids = @($catalog.packageVersions.Keys | Where-Object { $_ -like 'EagleViewEnt.Utilities.*' } | Sort-Object)
	if ($ids.Count -ne 17) { throw 'Fixture requires the 17-package Utilities inventory.' }
	$specs = @()
	foreach ($id in $ids) {
		$output = Join-Path $buildRoot $id
		& dotnet build $project --configuration Release --no-restore --no-incremental --nologo --output $output "-p:AssemblyName=$id" | Out-Null
		if ($LASTEXITCODE -ne 0) { throw "Fixture assembly build failed for $id" }
		$dll = Join-Path $output "$id.dll"
		$tfm = if ($id -eq 'EagleViewEnt.Utilities.Windows') { 'net11.0-windows7.0' } else { 'net11.0' }
		$archivePath = Join-Path $packages "$id.3.0.1.4.nupkg"
		$zip = [IO.Compression.ZipFile]::Open($archivePath, [IO.Compression.ZipArchiveMode]::Create)
		try {
			$nuspec = "<package><metadata><id>$id</id><version>3.0.1.4</version><repository type=`"git`" url=`"https://github.com/EagleViewEnt/Utilities`" commit=`"$commit`"/><dependencies><group targetFramework=`"$tfm`"/></dependencies></metadata></package>"
			Add-ArchiveText $zip "$id.nuspec" $nuspec
			[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $dll, "lib/$tfm/$id.dll") | Out-Null
		} finally { $zip.Dispose() }
		$specs += [ordered]@{ id = $id; tfm = $tfm; buildPath = "$id\$id.dll"; buildSha256 = (Get-FileHash -LiteralPath $dll -Algorithm SHA256).Hash; requiredAssets = @(); dependencies = @() }
	}
	$policy = [ordered]@{ schemaVersion = 1; producer = 'Utilities'; version = '3.0.1.4'; sourceCommit = $commit; repositoryUrl = 'https://github.com/EagleViewEnt/Utilities'; assemblyVersion = '3.0.0.0'; fileVersion = '3.0.1.4'; informationalVersion = '3.0.1.4'; packages = $specs }
	$policyFile = Join-Path $root 'policy.json'
	Save-Policy
	Invoke-Case 'valid complete inventory' $true 'Archive inventory validated'
	$policy.version = '3.0.1.5'; Save-Policy
	Invoke-Case 'wrong package version' $false 'Wrong package version'
	$policy.version = '3.0.1.4'; $policy.assemblyVersion = '1.0.0.0'; Save-Policy
	Invoke-Case 'wrong assembly version' $false 'Assembly metadata mismatch'
	$policy.assemblyVersion = '3.0.0.0'; $policy.fileVersion = '1.0.0.0'; Save-Policy
	Invoke-Case 'wrong file version' $false 'Assembly metadata mismatch'
	$policy.fileVersion = '3.0.1.4'; $policy.informationalVersion = 'wrong'; Save-Policy
	Invoke-Case 'wrong informational version' $false 'Assembly metadata mismatch'
	$policy.informationalVersion = '3.0.1.4'; $policy.sourceCommit = '0000000000000000000000000000000000000000'; Save-Policy
	Invoke-Case 'wrong source commit' $false 'Source commit mismatch'
	$policy.sourceCommit = $commit; $specs[0].requiredAssets = @('ref/net11.0/missing.dll'); Save-Policy
	Invoke-Case 'missing required asset' $false 'Required asset missing'
	$primaryAsset = "lib/$($specs[0].tfm)/$($ids[0]).dll"
	$specs[0].requiredAssets = @($primaryAsset, $primaryAsset); Save-Policy
	Invoke-Case 'duplicate required asset' $false 'Duplicate required asset'
	$specs[0].requiredAssets = @(); $specs[0].dependencies = @(@{ tfm = 'net11.0'; id = 'EagleViewEnt.Utilities.Core'; version = '3.0.1.4' }); Save-Policy
	Invoke-Case 'internal dependency mismatch' $false 'Internal dependency mismatch'
	$specs[0].dependencies = @()
	$upstreamName = "$($ids[0]).3.0.1.4.nupkg"
	$policy['upstream'] = @(@{ file = $upstreamName; sha256 = (Get-FileHash -LiteralPath (Join-Path $packages $upstreamName) -Algorithm SHA256).Hash })
	Save-Policy
	Invoke-Case 'matching upstream hash' $true 'Archive inventory validated'
	$policy.upstream[0].sha256 = '0000000000000000000000000000000000000000000000000000000000000000'; Save-Policy
	Invoke-Case 'upstream hash mismatch' $false 'Upstream hash mismatch'
	$policy.Remove('upstream'); Save-Policy
	$binary = Join-Path $buildRoot $specs[0].buildPath
	$originalBinary = [IO.File]::ReadAllBytes($binary)
	[IO.File]::AppendAllText($binary, 'stale')
	Invoke-Case 'stale build output' $false 'Stale or mismatched build output'
	[IO.File]::WriteAllBytes($binary, $originalBinary)
	$first = Join-Path $packages "$($ids[0]).3.0.1.4.nupkg"
	$firstBytes = [IO.File]::ReadAllBytes($first)
	$referencePath = "ref/$($specs[0].tfm)/$($ids[0]).dll"
	$runtimePath = "runtimes/win/lib/$($specs[0].tfm)/$($ids[0]).dll"
	$referenceOutput = Join-Path $root 'reference-build'
	& dotnet build $project --configuration Release --no-restore --no-incremental --nologo --output $referenceOutput "-p:AssemblyName=$($ids[0])" | Out-Null
	if ($LASTEXITCODE -ne 0) { throw 'Fixture reference assembly build failed.' }
	$referenceBinary = Join-Path $projectRoot "obj\Release\net11.0\ref\$($ids[0]).dll"
	if (-not (Test-Path -LiteralPath $referenceBinary -PathType Leaf)) { throw 'Fixture reference assembly is missing.' }
	$zip = [IO.Compression.ZipFile]::Open($first, [IO.Compression.ZipArchiveMode]::Update)
	try {
		[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $referenceBinary, $referencePath) | Out-Null
		[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $binary, $runtimePath) | Out-Null
	} finally { $zip.Dispose() }
	$specs[0].requiredAssets = @($referencePath, $runtimePath); Save-Policy
	Invoke-Case 'valid reference and runtime assemblies' $true 'Archive inventory validated' $repository $packages $packages @($referencePath, $runtimePath)
	[IO.File]::WriteAllBytes($first, $firstBytes)
	Invoke-Case 'missing required reference assembly' $false 'Required asset missing'
	$specs[0].requiredAssets = @(); Save-Policy
	$wrongOutput = Join-Path $root 'wrong-version'
	& dotnet build $project --configuration Release --no-restore --no-incremental --nologo --output $wrongOutput "-p:AssemblyName=$($ids[0])" '-p:AssemblyVersion=1.0.0.0' | Out-Null
	if ($LASTEXITCODE -ne 0) { throw 'Fixture wrong-version assembly build failed.' }
	$wrongBinary = Join-Path $wrongOutput "$($ids[0]).dll"
	foreach ($assetPath in @($referencePath, $runtimePath)) {
		$zip = [IO.Compression.ZipFile]::Open($first, [IO.Compression.ZipArchiveMode]::Update)
		try { [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $wrongBinary, $assetPath) | Out-Null } finally { $zip.Dispose() }
		Invoke-Case "wrong assembly version at $assetPath" $false 'Assembly metadata mismatch'
		[IO.File]::WriteAllBytes($first, $firstBytes)
	}
	$zip = [IO.Compression.ZipFile]::Open($first, [IO.Compression.ZipArchiveMode]::Update)
	try { [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, (Join-Path $buildRoot $specs[1].buildPath), $referencePath) | Out-Null } finally { $zip.Dispose() }
	Invoke-Case 'wrong reference assembly identity' $false 'Assembly metadata mismatch'
	[IO.File]::WriteAllBytes($first, $firstBytes)
	$zip = [IO.Compression.ZipFile]::Open($first, [IO.Compression.ZipArchiveMode]::Update)
	try {
		$entry = $zip.GetEntry("$($ids[0]).nuspec")
		$reader = [IO.StreamReader]::new($entry.Open())
		try { $nuspec = $reader.ReadToEnd() } finally { $reader.Dispose() }
		$entry.Delete()
		Add-ArchiveText $zip "$($ids[0]).nuspec" $nuspec.Replace($commit, '0000000000000000000000000000000000000000')
	} finally { $zip.Dispose() }
	Invoke-Case 'invalid nuspec provenance' $false 'Invalid source provenance'
	[IO.File]::WriteAllBytes($first, $firstBytes)
	$zip = [IO.Compression.ZipFile]::Open($first, [IO.Compression.ZipArchiveMode]::Update)
	try {
		$entry = $zip.GetEntry("$($ids[0]).nuspec")
		$entry.Delete()
		Add-ArchiveText $zip "$($ids[0]).nuspec" $nuspec.Replace('<dependencies>', '<dependencies><dependency id="EagleViewEnt.Utilities.Core" version="3.0.1.4"/>')
	} finally { $zip.Dispose() }
	Invoke-Case 'unlisted ungrouped dependency' $false 'Internal dependency mismatch'
	[IO.File]::WriteAllBytes($first, $firstBytes)
	$zip = [IO.Compression.ZipFile]::Open($first, [IO.Compression.ZipArchiveMode]::Update)
	try { Add-ArchiveText $zip 'lib/net10.0/legacy.dll' 'synthetic' } finally { $zip.Dispose() }
	Invoke-Case 'unexpected framework asset' $false 'Unexpected asset TFM'
	[IO.File]::WriteAllBytes($first, $firstBytes)
	foreach ($assetPath in @('staticwebassets/unexpected.js', 'runtimes/win/native/unexpected.dll')) {
		$zip = [IO.Compression.ZipFile]::Open($first, [IO.Compression.ZipArchiveMode]::Update)
		try { Add-ArchiveText $zip $assetPath 'unexpected asset' } finally { $zip.Dispose() }
		Invoke-Case "unexpected asset $assetPath" $false 'Unexpected archive asset'
		[IO.File]::WriteAllBytes($first, $firstBytes)
	}
	$zip = [IO.Compression.ZipFile]::Open($first, [IO.Compression.ZipArchiveMode]::Update)
	try { [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, (Join-Path $buildRoot $specs[1].buildPath), "ref/$($specs[0].tfm)/Other.dll") | Out-Null } finally { $zip.Dispose() }
	Invoke-Case 'unexpected managed assembly' $false 'Unexpected archive asset'
	[IO.File]::WriteAllBytes($first, $firstBytes)
	$zip = [IO.Compression.ZipFile]::Open($first, [IO.Compression.ZipArchiveMode]::Update)
	try { $zip.GetEntry("lib/$($specs[0].tfm)/$($ids[0]).dll").Delete() } finally { $zip.Dispose() }
	Invoke-Case 'missing runtime assembly' $false 'Required runtime assembly missing'
	[IO.File]::WriteAllBytes($first, $firstBytes)
	Invoke-Case 'missing package root' $false 'Required package directory is missing' $repository (Join-Path $root 'absent')
	$second = Join-Path $packages "$($ids[1]).3.0.1.4.nupkg"
	$secondBytes = [IO.File]::ReadAllBytes($second)
	Copy-Item -LiteralPath $first -Destination $second -Force
	Invoke-Case 'duplicate identity' $false 'Unexpected or duplicate package identity'
	[IO.File]::WriteAllBytes($second, $secondBytes)
	$hidden = Join-Path $root 'hidden.nupkg'
	Move-Item -LiteralPath $first -Destination $hidden
	Invoke-Case 'missing package' $false 'Package archive inventory mismatch'
	Move-Item -LiteralPath $hidden -Destination $first
	$shallow = Join-Path $root 'shallow'
	$uri = ([Uri]([IO.Path]::GetFullPath($repository))).AbsoluteUri
	& git clone --quiet --depth 1 $uri $shallow
	if ($LASTEXITCODE -ne 0) { throw 'Fixture shallow clone failed.' }
	Invoke-Case 'shallow history' $false 'A complete repository history is required' $shallow

	$utilitiesPackages = $packages
	$packages = Join-Path $root 'blazor-packages'
	New-Item -ItemType Directory -Path $packages | Out-Null
	$ids = @($catalog.packageVersions.Keys | Where-Object { $_ -like 'EagleViewEnt.Blazor.*' } | Sort-Object)
	if ($ids.Count -ne 4) { throw 'Fixture requires the four-package Blazor inventory.' }
	$specs = @()
	foreach ($id in $ids) {
		$output = Join-Path $buildRoot $id
		& dotnet build $project --configuration Release --no-restore --no-incremental --nologo --output $output "-p:AssemblyName=$id" '-p:AssemblyVersion=6.0.6.1' '-p:FileVersion=6.0.6.1' '-p:InformationalVersion=6.0.6.4' | Out-Null
		if ($LASTEXITCODE -ne 0) { throw "Fixture assembly build failed for $id" }
		$dll = Join-Path $output "$id.dll"
		$dependencies = @()
		if ($id -eq 'EagleViewEnt.Blazor.RazorComponents') { $dependencies += @{ tfm = 'net11.0'; id = 'EagleViewEnt.Utilities.Core'; version = '3.0.1.4' } }
		if ($id -eq 'EagleViewEnt.Blazor.Authentication') {
			$dependencies += @{ tfm = 'net11.0'; id = 'EagleViewEnt.Blazor.UI'; version = '6.0.6.4' }
			$dependencies += @{ tfm = 'net11.0'; id = 'EagleViewEnt.Blazor.RazorComponents'; version = '6.0.6.4' }
		}
		$dependencyXml = ($dependencies | ForEach-Object { "<dependency id=`"$($_.id)`" version=`"$($_.version)`"/>" }) -join ''
		$archivePath = Join-Path $packages "$id.6.0.6.4.nupkg"
		$zip = [IO.Compression.ZipFile]::Open($archivePath, [IO.Compression.ZipArchiveMode]::Create)
		try {
			$nuspec = "<package><metadata><id>$id</id><version>6.0.6.4</version><repository type=`"git`" url=`"https://github.com/EagleViewEnt/Blazor`" commit=`"$commit`"/><dependencies><group targetFramework=`"net11.0`">$dependencyXml</group></dependencies></metadata></package>"
			Add-ArchiveText $zip "$id.nuspec" $nuspec
			[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $dll, "lib/net11.0/$id.dll") | Out-Null
			if ($id -eq 'EagleViewEnt.Blazor.Authentication') {
				foreach ($asset in @('staticwebassets/js/auth-login.js', 'staticwebassets/scss/authentication.css', 'staticwebassets/scss/authentication.min.css')) { Add-ArchiveText $zip $asset 'synthetic asset' }
			}
		} finally { $zip.Dispose() }
		$specs += [ordered]@{ id = $id; tfm = 'net11.0'; buildPath = "$id\$id.dll"; buildSha256 = (Get-FileHash -LiteralPath $dll -Algorithm SHA256).Hash; requiredAssets = @(); dependencies = $dependencies }
	}
	$upstreamName = 'EagleViewEnt.Utilities.Core.3.0.1.4.nupkg'
	$policy = [ordered]@{ schemaVersion = 1; producer = 'Blazor'; version = '6.0.6.4'; sourceCommit = $commit; repositoryUrl = 'https://github.com/EagleViewEnt/Blazor'; assemblyVersion = '6.0.6.1'; fileVersion = '6.0.6.1'; informationalVersion = '6.0.6.4'; upstream = @(@{ file = $upstreamName; sha256 = (Get-FileHash -LiteralPath (Join-Path $utilitiesPackages $upstreamName) -Algorithm SHA256).Hash }); packages = $specs }
	Save-Policy
	Invoke-Case 'valid Blazor declared graph' $true 'Archive inventory validated' $repository $packages $utilitiesPackages
	$authentication = Join-Path $packages 'EagleViewEnt.Blazor.Authentication.6.0.6.4.nupkg'
	$authenticationBytes = [IO.File]::ReadAllBytes($authentication)
	$zip = [IO.Compression.ZipFile]::Open($authentication, [IO.Compression.ZipArchiveMode]::Update)
	try { $zip.GetEntry('staticwebassets/js/auth-login.js').Delete() } finally { $zip.Dispose() }
	Invoke-Case 'missing Authentication static asset' $false 'Required Authentication static asset missing' $repository $packages $utilitiesPackages
	[IO.File]::WriteAllBytes($authentication, $authenticationBytes)
	Write-Output 'Archive inventory fixtures passed. This is not a resolved-graph or publication-barrier test.'
} finally {
	if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
