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

$root = Join-Path ([IO.Path]::GetTempPath()) ('net11-publication-block-' + [guid]::NewGuid().ToString('N'))
try {
	New-Item -ItemType Directory -Path $root | Out-Null
	$mock = Join-Path $root 'mock-publisher.ps1'
	$marker = Join-Path $root 'publisher-invoked.txt'
	[IO.File]::WriteAllText($mock, 'param([string]$Gate,[string]$Repository,[string]$Marker); $ErrorActionPreference = ''Stop''; & $Gate -Repository $Repository; if (-not $?) { exit 1 }; [IO.File]::WriteAllText($Marker,''invoked'')')
	$output = @(& pwsh -NoProfile -File $mock $gate 'EagleViewEnt/Utilities' $marker 2>&1 | ForEach-Object { $_.ToString() })
	$exitCode = $LASTEXITCODE
	if ($exitCode -eq 0 -or (Test-Path -LiteralPath $marker) -or -not (($output -join [Environment]::NewLine).Contains('Publication disabled for EagleViewEnt/Utilities'))) {
		throw "Blocked mock publisher fixture failed: exit=$exitCode; output=$($output -join [Environment]::NewLine)"
	}
	Write-Output "PASS denied cohort never invokes mock publisher exit=$exitCode"
	& pwsh -NoProfile -File $mock $gate 'EagleViewEnt/Shared' $marker | Out-Null
	if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $marker -PathType Leaf)) { throw 'Non-cohort mock publisher was not invoked.' }
	Write-Output 'PASS non-cohort mock publisher invoked exit=0'
} finally {
	if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
