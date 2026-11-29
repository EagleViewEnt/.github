param(
	[string]$Feed = 'D:\Development\LocalPackages\candidates-net11',
	[string]$Output = 'D:\Development\_scratch\.github-net11\configuration\candidate-manifest-net11.json'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

$commits = @{
	Utilities = '6a206fa524e37eaaa40de3c28f5efabcadf5d27'
	Blazor = '387b1bc03c133d4f7253e8fc051df9f125c53211'
}

$packages = foreach ($file in Get-ChildItem -LiteralPath $Feed -Filter '*.nupkg' -File | Sort-Object Name) {
	if ($file.Name -like '*.snupkg') { continue }
	$zip = [IO.Compression.ZipFile]::OpenRead($file.FullName)
	$nuspecEntry = $zip.Entries | Where-Object { $_.Name -like '*.nuspec' } | Select-Object -First 1
	$stream = $nuspecEntry.Open()
	$reader = [IO.StreamReader]::new($stream)
	[xml]$nuspec = $reader.ReadToEnd()
	$reader.Dispose()
	$stream.Dispose()

	$id = $nuspec.package.metadata.id
	$version = $nuspec.package.metadata.version
	$repo = if ($id.StartsWith('EagleViewEnt.Utilities.')) { 'Utilities' } elseif ($id.StartsWith('EagleViewEnt.Blazor.')) { 'Blazor' } else { 'Unknown' }
	$tfms = @($zip.Entries.FullName | Where-Object { $_ -like 'lib/*/*' } | ForEach-Object { ($_ -split '/')[1] } | Sort-Object -Unique)
	$deps = @()
	foreach ($group in @($nuspec.package.metadata.dependencies.group)) {
		if ($null -eq $group) { continue }
		$groupDeps = @($group.ChildNodes | Where-Object { $_.Name -eq 'dependency' } | ForEach-Object { @{ id = [string]$_.Attributes['id'].Value; version = [string]$_.Attributes['version'].Value } })
		$targetFramework = if ($group.Attributes['targetFramework']) { [string]$group.Attributes['targetFramework'].Value } else { 'all' }
		$deps += @{ tfm = $targetFramework; dependencies = $groupDeps }
	}

	$contents = @($zip.Entries.FullName | Sort-Object)
	$assemblyIds = @()
	$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ("eve-candidate-" + [guid]::NewGuid().ToString("N"))
	New-Item -ItemType Directory -Force $tempRoot | Out-Null
	foreach ($dllEntry in @($zip.Entries | Where-Object { $_.FullName -like 'lib/*.dll' })) {
		$dllPath = Join-Path $tempRoot ($dllEntry.FullName -replace '[^A-Za-z0-9_.\\/-]','_')
		$dllDir = Split-Path -Parent $dllPath
		New-Item -ItemType Directory -Force $dllDir | Out-Null
		$src = $dllEntry.Open()
		$dst = [IO.File]::Create($dllPath)
		$src.CopyTo($dst)
		$dst.Dispose()
		$src.Dispose()
		try {
			$assemblyName = [Reflection.AssemblyName]::GetAssemblyName($dllPath)
			$assemblyIds += @{ path = $dllEntry.FullName; name = $assemblyName.Name; version = $assemblyName.Version.ToString() }
		} catch {}
	}
	Remove-Item -LiteralPath $tempRoot -Recurse -Force
	$zip.Dispose()

	$consumers = switch -Regex ($id) {
		'^EagleViewEnt\.Utilities\.' { @('Blazor','Hardware','TaxStationPro','MedShelf','GoFishAnglers') ; break }
		'^EagleViewEnt\.Blazor\.' { @('Hardware','TaxStationPro','MedShelf','GoFishAnglers') ; break }
		default { @() }
	}

	[ordered]@{
		id = $id
		version = $version
		path = $file.FullName
		bytes = $file.Length
		sha256 = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
		producer = $repo
		commit = $commits[$repo]
		tfmAssets = $tfms
		assemblyIdentities = $assemblyIds
		dependencyGroups = $deps
		consumers = $consumers
		artifactType = 'release-candidate'
		symbolsPath = ($file.FullName -replace '\.nupkg$','.snupkg')
		contents = $contents
	}
}

$document = [ordered]@{
	revision = 'net11-candidate-final-2026-11-29-1'
	feed = $Feed
	productionPublication = $false
	packages = @($packages)
}

$directory = Split-Path -Parent $Output
New-Item -ItemType Directory -Force $directory | Out-Null
[IO.File]::WriteAllText($Output, ($document | ConvertTo-Json -Depth 12))
Write-Output $Output
