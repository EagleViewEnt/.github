[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$work = Join-Path ([IO.Path]::GetTempPath()) ('tax-restore-fixture-' + [Guid]::NewGuid().ToString('N'))
$script = Join-Path $PSScriptRoot 'Test-TaxStationProRestoreEvidence.ps1'
function Expect-Failure([string]$Name, [scriptblock]$Action, [string]$Expected) {
	try { & $Action; throw "Expected failure did not occur: $Name" }
	catch { if ($_.Exception.Message -notlike $Expected) { throw "Unexpected failure in ${Name}: $($_.Exception.Message)" } }
	Write-Output "PASS denial: $Name"
}
try {
	$repo = Join-Path $work 'source'
	New-Item -ItemType Directory -Path $repo -Force | Out-Null
	& git -C $repo init -q
	if ($LASTEXITCODE -ne 0) { throw 'Fixture git initialization failed.' }
	& git -C $repo -c user.name=Fixture -c user.email=fixture@example.invalid commit --allow-empty -q -m fixture
	if ($LASTEXITCODE -ne 0) { throw 'Fixture commit failed.' }
	$packages = @()
	foreach ($index in 1..39) {
		$id = 'Fixture.Project{0:D2}' -f $index
		$directory = Join-Path $repo $id
		New-Item -ItemType Directory -Path (Join-Path $directory 'obj') -Force | Out-Null
		$project = Join-Path $directory "$id.csproj"
		[IO.File]::WriteAllText($project, '<Project />')
		$assets = [ordered]@{ project = @{ restore = @{ projectName=$id; projectPath=$project } }; targets = @{ 'net11.0-windows'=@{} }; libraries = @{ 'EagleViewEnt.Utilities.Core/3.0.1.4'=@{ type='package' } } }
		[IO.File]::WriteAllText((Join-Path $directory 'obj\project.assets.json'), ($assets | ConvertTo-Json -Depth 10))
		$packages += @{ id=$id; project="$id\$id.csproj" }
	}
	$baseline = Join-Path $work 'baseline.json'
	[IO.File]::WriteAllText($baseline, (@{schemaVersion=1;packages=$packages} | ConvertTo-Json -Depth 10))
	$snapshot = Join-Path $work 'snapshot.json'
	$parameters = @{ RepositoryRoot=$repo; ApprovedBaselinePath=$baseline; ApprovedBaselineSha256=(Get-FileHash $baseline -Algorithm SHA256).Hash; SnapshotPath=$snapshot }
	& $script -Mode Capture @parameters
	& $script -Mode Verify @parameters
	$assetsPath = Join-Path $repo 'Fixture.Project01\obj\project.assets.json'
	$original = [IO.File]::ReadAllText($assetsPath)
	[IO.File]::WriteAllText($assetsPath, $original.Replace('3.0.1.4', '3.0.1.3'))
	Expect-Failure 'unapproved restored pin' { & $script -Mode Verify @parameters } 'Unapproved restored package in Fixture.Project01:*'
	[IO.File]::WriteAllText($assetsPath, $original + ' ')
	Expect-Failure 'changed restore evidence' { & $script -Mode Verify @parameters } 'Restore evidence or source changed after capture.'
	[IO.File]::WriteAllText($assetsPath, $original)
	$parameters.ApprovedBaselineSha256 = '0' * 64
	Expect-Failure 'wrong baseline digest' { & $script -Mode Verify @parameters } 'Approved baseline hash mismatch.'
} finally {
	if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
