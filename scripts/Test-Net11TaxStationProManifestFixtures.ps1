[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Join-Path ([IO.Path]::GetTempPath()) ("net11-tax-manifest-" + [Guid]::NewGuid().ToString('N'))
$validator = Join-Path $PSScriptRoot 'Test-Net11ManifestArtifacts.ps1'
function Expect-Failure([string]$Name, [scriptblock]$Action, [string]$Expected) {
	try { & $Action; throw "Expected failure did not occur: $Name" }
	catch { if ($_.Exception.Message -notlike $Expected) { throw "Unexpected failure in ${Name}: $($_.Exception.Message)" } }
	Write-Output "PASS denial: $Name"
}
try {
	New-Item -ItemType Directory -Path $root | Out-Null
	$version = '1.2.3'
	$commit = '0123456789abcdef0123456789abcdef01234567'
	$specs = @()
	$packages = @()
	foreach ($index in 1..39) {
		$id = 'EagleViewEnt.TaxStationPro.Fixture{0:D2}' -f $index
		$name = "$id.$version.nupkg"
		$path = Join-Path $root $name
		[IO.File]::WriteAllText($path, "synthetic package $index")
		$specs += [ordered]@{ id=$id; requiredAssets=@(); dependencies=@() }
		$packages += [ordered]@{ id=$id; archive=$name; version=$version; sourceCommit=$commit; size=(Get-Item -LiteralPath $path).Length; sha256=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash; dependencies=@() }
	}
	$baseline = Join-Path $root 'baseline.json'
	$manifest = Join-Path $root 'manifest.json'
	[IO.File]::WriteAllText($baseline, (([ordered]@{schemaVersion=1; packages=$specs}) | ConvertTo-Json -Depth 10))
	[IO.File]::WriteAllText($manifest, (([ordered]@{schemaVersion=1; producer='TaxStationPro'; sourceCommit=$commit; packages=$packages}) | ConvertTo-Json -Depth 10))
	$params = @{ ManifestPath=$manifest; ManifestSha256=(Get-FileHash -LiteralPath $manifest -Algorithm SHA256).Hash; PackageDirectory=$root; Producer='TaxStationPro'; SourceCommit=$commit; Version=$version; ApprovedBaselinePath=$baseline; ApprovedBaselineSha256=(Get-FileHash -LiteralPath $baseline -Algorithm SHA256).Hash }
	& $validator @params
	Write-Output 'PASS TaxStationPro exact synthetic archive inventory'
	$registry = @{}
	foreach ($package in $packages) { $registry[$package.id] = @() }
	$registryPath = Join-Path $root 'registry.json'
	[IO.File]::WriteAllText($registryPath, ($registry | ConvertTo-Json -Depth 10))
	$push = @{} + $params
	$push.Ref = "refs/tags/v$version"
	$push.Mode = 'DryRun'
	$push.MockRegistryPath = $registryPath
	$push.NoSymbols = $true
	$output = @(& (Join-Path $PSScriptRoot 'Invoke-Net11ValidatedPush.ps1') @push)
	if (@($output | Where-Object { $_ -like 'MOCK PUSH *' }).Count -ne 39) { throw 'Synthetic mock push inventory mismatch.' }
	Write-Output 'PASS TaxStationPro synthetic mock publication'
	$unexpectedSymbol = Join-Path $root 'unexpected.snupkg'
	[IO.File]::WriteAllText($unexpectedSymbol, 'fixture')
	Expect-Failure 'unexpected symbols' { & (Join-Path $PSScriptRoot 'Invoke-Net11ValidatedPush.ps1') @push } 'Unexpected symbol archives.'
	Remove-Item -LiteralPath $unexpectedSymbol
	$params.ApprovedBaselineSha256 = '0' * 64
	Expect-Failure 'baseline hash' { & $validator @params } 'Approved baseline hash mismatch.'
	$params.ApprovedBaselineSha256 = (Get-FileHash -LiteralPath $baseline -Algorithm SHA256).Hash
	$path = Join-Path $root $packages[0].archive
	[IO.File]::WriteAllText($path, 'altered package')
	Expect-Failure 'altered archive' { & $validator @params } 'Archive size or file type mismatch:*'
	Remove-Item -LiteralPath $path
	Expect-Failure 'missing archive' { & $validator @params } 'Archive file inventory mismatch.'
} finally {
	if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
