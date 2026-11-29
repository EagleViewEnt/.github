Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$gate = Join-Path $PSScriptRoot 'Test-Net11Cohort.ps1'
$root = Join-Path ([IO.Path]::GetTempPath()) ('net11-cohort-fixtures-' + [guid]::NewGuid().ToString('N'))
$repositories = @('Utilities','Blazor','Hardware','TaxStationPro','MedShelf','GoFishAnglers')

function Invoke-Fixture {
	param([string]$Name, [string[]]$Arguments, [bool]$ExpectSuccess, [string]$ExpectedText)
	$output = @(& pwsh -NoProfile -File $gate @Arguments 2>&1 | ForEach-Object { $_.ToString() })
	$exitCode = $LASTEXITCODE
	$text = $output -join [Environment]::NewLine
	if (($exitCode -eq 0) -ne $ExpectSuccess -or -not $text.Contains($ExpectedText)) {
		throw "Fixture '$Name' failed: exit=$exitCode; expected diagnostic='$ExpectedText'; output=$text"
	}
	Write-Output "PASS $Name exit=$exitCode diagnostic=$ExpectedText"
}

try {
	New-Item -ItemType Directory -Path $root | Out-Null
	foreach ($name in $repositories) {
		$directory = Join-Path $root "$name-net11"
		New-Item -ItemType Directory -Path $directory | Out-Null
		Set-Content -LiteralPath (Join-Path $directory 'Fixture.csproj') -Value '<Project><PropertyGroup><TargetFramework>net11.0</TargetFramework></PropertyGroup></Project>'
	}
	$utilities = Join-Path $root 'Utilities-net11'
	$project = Join-Path $utilities 'Fixture.csproj'
	$local = @('-Repository', 'EagleViewEnt/Utilities', '-RepositoryRoot', $utilities)
	Invoke-Fixture 'valid full cohort' @('-Workspace', $root) $true 'scope FullCohort'
	Invoke-Fixture 'valid repository' $local $true 'scope Repository'
	Invoke-Fixture 'missing repository' @('-Repository', 'EagleViewEnt/Utilities', '-RepositoryRoot', (Join-Path $root 'missing')) $false 'Required repository root is missing'
	Invoke-Fixture 'excluded repository' @('-Repository', 'EagleViewEnt/WiseCrow', '-RepositoryRoot', $utilities) $false 'Repository is not in the migration allowlist'
	Set-Content -LiteralPath $project -Value '<Project><PropertyGroup><TargetFramework>net10.0</TargetFramework></PropertyGroup></Project>'
	Invoke-Fixture 'old target framework' $local $false "Unauthorized target framework 'net10.0'"
	Set-Content -LiteralPath $project -Value '<Project><ItemGroup><PackageReference Include="Example" VersionOverride="1.0" /></ItemGroup></Project>'
	Invoke-Fixture 'package version override' $local $false 'Unauthorized VersionOverride'
	Set-Content -LiteralPath $project -Value '<Project><PropertyGroup><TargetFramework>netstandard2.0</TargetFramework></PropertyGroup></Project>'
	Invoke-Fixture 'misplaced compiler exception' $local $false "Unauthorized target framework 'netstandard2.0'"
	Set-Content -LiteralPath $project -Value '<Project><PropertyGroup><TargetFramework>net11.0</TargetFramework></PropertyGroup></Project>'
	$exception = Join-Path $utilities 'src\Analyzers'
	New-Item -ItemType Directory -Path $exception -Force | Out-Null
	Set-Content -LiteralPath (Join-Path $exception 'EagleViewEnt.Utilities.Analyzers.csproj') -Value '<Project><PropertyGroup><TargetFramework>netstandard2.0</TargetFramework></PropertyGroup></Project>'
	Invoke-Fixture 'approved compiler exception' $local $true 'scope Repository'
	$missing = Join-Path $root 'missing-projects'
	New-Item -ItemType Directory -Path $missing | Out-Null
	Invoke-Fixture 'missing projects' @('-Repository', 'EagleViewEnt/Utilities', '-RepositoryRoot', $missing) $false 'Required project files are missing'
	Set-Content -LiteralPath (Join-Path $missing 'Fixture.csproj') -Value '<Project />'
	Invoke-Fixture 'missing framework declaration' @('-Repository', 'EagleViewEnt/Utilities', '-RepositoryRoot', $missing) $false 'Target framework declarations are missing'

	$gate = Join-Path $PSScriptRoot 'Test-Net11Catalog.ps1'
	$catalog = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..\configuration\package-catalog-net11.json') -Raw | ConvertFrom-Json
	$version = $catalog.packageVersions.'EagleViewEnt.Utilities.Core'
	foreach ($name in $repositories) {
		$props = Join-Path (Join-Path $root "$name-net11") 'Directory.Packages.props'
		Set-Content -LiteralPath $props -Value "<Project><ItemGroup><PackageVersion Include=`"EagleViewEnt.Utilities.Core`" Version=`"$version`" /></ItemGroup></Project>"
	}
	Invoke-Fixture 'valid full catalog declarations' @('-Workspace', $root) $true 'scope FullCohort'
	Invoke-Fixture 'valid local catalog declarations' $local $true 'scope Repository'
	$props = Join-Path $utilities 'Directory.Packages.props'
	Set-Content -LiteralPath $props -Value '<Project><ItemGroup><PackageVersion Include="EagleViewEnt.Utilities.Core" Version="0.0.0" /></ItemGroup></Project>'
	Invoke-Fixture 'catalog drift' $local $false 'Catalog drift:'
	Set-Content -LiteralPath $props -Value '<Project><ItemGroup><PackageVersion Include="EagleViewEnt.Utilities.Core" Version="$(SomeProperty)" /></ItemGroup></Project>'
	Invoke-Fixture 'unresolved catalog property' $local $false 'Catalog drift:'
	Set-Content -LiteralPath $props -Value "<Project><ItemGroup><PackageVersion Include=`"EagleViewEnt.Utilities.Core`" Version=`"$version`" /><PackageVersion Include=`"EagleViewEnt.Utilities.Core`" Version=`"$version`" /></ItemGroup></Project>"
	Invoke-Fixture 'duplicate catalog declaration' $local $false 'Duplicate catalog entry:'
	Remove-Item -LiteralPath $props
	Invoke-Fixture 'missing catalog file' $local $false 'Required central package file is missing'
	Invoke-Fixture 'catalog excluded repository' @('-Repository', 'EagleViewEnt/WiseCrow', '-RepositoryRoot', $utilities) $false 'Repository is not in the package catalog allowlist'
	Set-Content -LiteralPath $props -Value '<Project><ItemGroup><PackageVersion Include="EagleViewEnt.Utilities.Core" Version="0.0.0" /></ItemGroup></Project>'
	$gate = Join-Path $PSScriptRoot 'Sync-Net11PackageCatalog.ps1'
	Invoke-Fixture 'legacy catalog check detects drift' @('-Mode', 'check', '-Workspace', $root) $false 'Catalog drift:'
	Invoke-Fixture 'catalog apply updates earlier entry' @('-Mode', 'apply', '-Workspace', $root) $true '1 package entries changed'
	$gate = Join-Path $PSScriptRoot 'Test-Net11Catalog.ps1'
	Invoke-Fixture 'catalog apply verified' $local $true 'scope Repository'
	Remove-Item -LiteralPath (Join-Path $root 'Blazor-net11') -Recurse -Force
	Invoke-Fixture 'missing catalog cohort root' @('-Workspace', $root) $false 'Required repository root is missing'
	$gate = Join-Path $PSScriptRoot 'Test-Net11Cohort.ps1'
	Invoke-Fixture 'missing full-cohort root' @('-Workspace', $root) $false 'Required repository root is missing'
	Write-Output 'Cohort and catalog declaration fixtures passed. Package archives, resolved graphs and publisher gates are not covered by this script.'
} finally {
	if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
