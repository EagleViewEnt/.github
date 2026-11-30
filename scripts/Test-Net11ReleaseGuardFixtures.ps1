[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Join-Path ([IO.Path]::GetTempPath()) ("net11-release-fixtures-" + [Guid]::NewGuid().ToString('N'))
$sourceGuard = Join-Path $PSScriptRoot 'Assert-Net11ReleaseSource.ps1'
$availabilityGuard = Join-Path $PSScriptRoot 'Assert-Net11PackageAvailability.ps1'
function Expect-Failure([string]$Name, [scriptblock]$Action, [string]$Message) {
	try { & $Action; throw "Expected failure did not occur: $Name" }
	catch { if ($_.Exception.Message -notlike $Message) { throw "Unexpected failure in ${Name}: $($_.Exception.Message)" } }
	Write-Output "PASS denial: $Name"
}
try {
	New-Item -ItemType Directory -Path $root | Out-Null
	& git -C $root init -q
	if ($LASTEXITCODE -ne 0) { throw 'Fixture initialization failed.' }
	& git -C $root -c user.name=Fixture -c user.email=fixture@example.invalid commit --allow-empty -q -m fixture
	if ($LASTEXITCODE -ne 0) { throw 'Fixture commit failed.' }
	$commit = & git -C $root rev-parse HEAD
	if ($LASTEXITCODE -ne 0) { throw 'Fixture commit lookup failed.' }
	& git -C $root update-ref refs/remotes/origin/main $commit
	if ($LASTEXITCODE -ne 0) { throw 'Fixture branch setup failed.' }
	& git -C $root tag v1.2.3 $commit
	if ($LASTEXITCODE -ne 0) { throw 'Fixture tag setup failed.' }
	$source = @{ RepositoryRoot=$root; Producer='Utilities'; Version='1.2.3'; SourceCommit=$commit; Ref='refs/tags/v1.2.3'; EventName='push'; Repository='EagleViewEnt/Utilities'; DefaultBranch='main' }
	& $sourceGuard @source
	Write-Output 'PASS authorized source'
	$source.Ref = 'refs/tags/v1.2.4'
	Expect-Failure 'incorrect tag' { & $sourceGuard @source } 'The event or release identity is not authorized.'
	$source.Ref = 'refs/tags/v1.2.3'
	$source.EventName = 'workflow_dispatch'
	Expect-Failure 'non-push event' { & $sourceGuard @source } 'The event or release identity is not authorized.'
	$source.EventName = 'push'
	[IO.File]::WriteAllText((Join-Path $root 'untracked.txt'), 'fixture')
	Expect-Failure 'dirty source' { & $sourceGuard @source } 'A clean source checkout is required.'
	Remove-Item -LiteralPath (Join-Path $root 'untracked.txt')
	& git -C $root -c user.name=Fixture -c user.email=fixture@example.invalid commit --allow-empty -q -m child
	if ($LASTEXITCODE -ne 0) { throw 'Fixture child commit failed.' }
	$child = & git -C $root rev-parse HEAD
	& git -C $root update-ref refs/tags/v1.2.3 $child
	if ($LASTEXITCODE -ne 0) { throw 'Fixture tag update failed.' }
	$source.SourceCommit = $child
	Expect-Failure 'unmerged commit' { & $sourceGuard @source } 'The release commit is not on the fetched default branch.'

	$registry = Join-Path $root 'registry.json'
	$versions = @{ 'EagleViewEnt.Utilities.Core' = @(@{name='1.0.0'}, @{name='3.1.0-beta'}) }
	[IO.File]::WriteAllText($registry, ($versions | ConvertTo-Json -Depth 10))
	& $availabilityGuard -PackageIds @('EagleViewEnt.Utilities.Core') -Version '3.1.0' -MockRegistryPath $registry
	Write-Output 'PASS available mock version'
	$versions['EagleViewEnt.Utilities.Core'] = @(@{name='3.1.0.0+build'})
	[IO.File]::WriteAllText($registry, ($versions | ConvertTo-Json -Depth 10))
	Expect-Failure 'normalized collision' { & $availabilityGuard -PackageIds @('EagleViewEnt.Utilities.Core') -Version '3.1.0' -MockRegistryPath $registry } 'Package version already exists*'
	$versions['EagleViewEnt.Utilities.Core'] = @(@{name='invalid'})
	[IO.File]::WriteAllText($registry, ($versions | ConvertTo-Json -Depth 10))
	Expect-Failure 'malformed registry version' { & $availabilityGuard -PackageIds @('EagleViewEnt.Utilities.Core') -Version '3.1.0' -MockRegistryPath $registry } 'Unrecognized package version*'
	$versions['EagleViewEnt.Utilities.Core'] = @(@(1..100 | ForEach-Object { @{name="1.0.$_"} }) + @(@{name='3.1.0'}))
	[IO.File]::WriteAllText($registry, ($versions | ConvertTo-Json -Depth 10))
	Expect-Failure 'later-page collision' { & $availabilityGuard -PackageIds @('EagleViewEnt.Utilities.Core') -Version '3.1.0' -MockRegistryPath $registry } 'Package version already exists*'
	Expect-Failure 'missing mock identity' { & $availabilityGuard -PackageIds @('EagleViewEnt.Utilities.Other') -Version '3.1.0' -MockRegistryPath $registry } 'Missing mock package inventory*'
} finally {
	if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
