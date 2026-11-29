param(
	[string]$Workspace = 'D:\Development\_scratch',
	[switch]$NegativeTest
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$manifestPath = Join-Path $PSScriptRoot '..\configuration\dotnet-11-cohort.json'
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json

$inScope = @('Blazor-net11','Hardware-net11','TaxStationPro-net11','MedShelf-net11','Utilities-net11','GoFishAnglers-net11')
$excluded = @('WiseCrow','MyGovBill','CSharp')

foreach ($repo in $inScope) {
	$root = Join-Path $Workspace $repo
	if (-not (Test-Path $root)) { throw "Missing in-scope repository: $repo" }
}

foreach ($repo in $excluded) {
	$clone = Join-Path $Workspace "org-$repo"
	if (Test-Path (Join-Path $clone 'global.json')) { throw "Excluded repository has migration global.json: $repo" }
}

$violations = @()
foreach ($repo in $inScope) {
	$root = Join-Path $Workspace $repo
	Get-ChildItem -Path $root -Recurse -File -Include '*.csproj','*.props','*.targets' -ErrorAction SilentlyContinue |
		Where-Object { $_.FullName -notmatch '\\(bin|obj|node_modules|\.git)\\' } |
		ForEach-Object {
			$text = [System.IO.File]::ReadAllText($_.FullName)
			if ($text.Contains('net10.0') -and $_.FullName -notmatch 'MEI') {
				$violations += "$repo`: $($_.FullName) contains net10.0"
			}
		}
}

if ($NegativeTest) {
	if (-not ($violations.Count -eq 0)) { throw 'Negative test setup unexpectedly found no violations' }
}

if ($violations.Count -gt 0) { throw ($violations -join [Environment]::NewLine) }

Write-Output "Net11 cohort check passed for revision $($manifest.revision)."
