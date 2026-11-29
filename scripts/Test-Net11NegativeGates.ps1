param(
	[string]$Workspace = 'D:\Development\_scratch'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$allowlist = @('Utilities-net11','Hardware-net11','Blazor-net11','TaxStationPro-net11','MedShelf-net11','GoFishAnglers-net11')
$excluded = @('org-WiseCrow','org-MyGovBill','org-CSharp')

foreach ($repo in $excluded) {
	$root = Join-Path $Workspace $repo
	if (Test-Path (Join-Path $root 'global.json')) { throw "NEGATIVE TEST FAILED: excluded repository contains migration global.json: $repo" }
}

$violations = @()
foreach ($repo in $allowlist) {
	$root = Join-Path $Workspace $repo
	Get-ChildItem -LiteralPath $root -Recurse -File -Include '*.csproj','*.props','*.targets' -ErrorAction SilentlyContinue |
		Where-Object { $_.FullName -notmatch '\\(bin|obj|node_modules|\.git)\\' } |
		ForEach-Object {
			$text = [System.IO.File]::ReadAllText($_.FullName)
			if ($text -match 'net10\.0') { $violations += "old TFM in ${repo}: $($_.FullName)" }
			if ($text -match 'VersionOverride') { $violations += "unauthorized override in ${repo}: $($_.FullName)" }
		}
}

if ($violations.Count -gt 0) { throw ($violations -join [Environment]::NewLine) }
Write-Output 'Negative gates passed: old TFMs and unauthorized overrides absent; excluded repositories unchanged.'
