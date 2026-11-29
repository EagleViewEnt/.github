Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$gate = Join-Path $PSScriptRoot 'Assert-Net11PublicationEnabled.ps1'
$repositories = @('Utilities', 'Blazor', 'Hardware', 'TaxStationPro', 'MedShelf', 'GoFishAnglers')
foreach ($name in $repositories) {
	$output = @(& pwsh -NoProfile -File $gate -Repository "EagleViewEnt/$name" 2>&1 | ForEach-Object { $_.ToString() })
	$exitCode = $LASTEXITCODE
	if ($exitCode -eq 0 -or -not (($output -join [Environment]::NewLine).Contains("Publication disabled for EagleViewEnt/$name"))) {
		throw "Publication block fixture failed for ${name}: exit=$exitCode; output=$($output -join [Environment]::NewLine)"
	}
	Write-Output "PASS publication blocked for $name exit=$exitCode"
}
$output = @(& pwsh -NoProfile -File $gate -Repository 'EagleViewEnt/Shared' 2>&1 | ForEach-Object { $_.ToString() })
$exitCode = $LASTEXITCODE
if ($exitCode -ne 0 -or -not (($output -join [Environment]::NewLine).Contains('outside the .NET 11 recovery cohort'))) {
	throw "Non-cohort fixture failed: exit=$exitCode; output=$($output -join [Environment]::NewLine)"
}
Write-Output "PASS non-cohort unchanged exit=$exitCode"
