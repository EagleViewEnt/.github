[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Join-Path ([IO.Path]::GetTempPath()) ("net11-build-fixture-" + [Guid]::NewGuid().ToString('N'))
$script = Join-Path $PSScriptRoot 'Invoke-Net11ProducerReleaseBuild.ps1'
function Expect-Failure([string]$Name, [scriptblock]$Action, [string]$Expected) {
	try { & $Action; throw "Expected failure did not occur: $Name" }
	catch { if ($_.Exception.Message -notlike $Expected) { throw "Unexpected failure in ${Name}: $($_.Exception.Message)" } }
	Write-Output "PASS denial: $Name"
}
try {
	New-Item -ItemType Directory -Path $root | Out-Null
	$repo = Join-Path $root 'repo'
	New-Item -ItemType Directory -Path $repo | Out-Null
	& git -C $repo init -q
	if ($LASTEXITCODE -ne 0) { throw 'Fixture initialization failed.' }
	& git -C $repo -c user.name=Fixture -c user.email=fixture@example.invalid commit --allow-empty -q -m fixture
	if ($LASTEXITCODE -ne 0) { throw 'Fixture commit failed.' }
	$commit = & git -C $repo rev-parse HEAD
	& git -C $repo update-ref refs/remotes/origin/main $commit
	& git -C $repo tag v1.2.3 $commit
	if ($LASTEXITCODE -ne 0) { throw 'Fixture release setup failed.' }
	$params = @{ Producer='Utilities'; RepositoryRoot=$repo; ReleaseDirectory=(Join-Path $root 'output'); Version='1.2.3'; SourceCommit=$commit; Ref='refs/tags/v1.2.3'; EventName='push'; Repository='EagleViewEnt/Utilities'; DefaultBranch='main' }
	Expect-Failure 'unapproved assembly version' { & $script @params } 'Approved four-part assembly and file versions are required.'
	if (Test-Path -LiteralPath $params.ReleaseDirectory) { throw 'Invalid release created output.' }
	$params.AssemblyVersion = '1.0.0.0'
	$params.FileVersion = '1.2.3.0'
	$params.ReleaseDirectory = Join-Path $repo 'output'
	Expect-Failure 'output inside source' { & $script @params } 'Release output must be outside the source checkout.'
	$params.ReleaseDirectory = Join-Path $root 'output'
	$params.Ref = 'refs/tags/v1.2.4'
	Expect-Failure 'incorrect tag' { & $script @params } 'The event or release identity is not authorized.'
	if (Test-Path -LiteralPath $params.ReleaseDirectory) { throw 'Unauthorized release created output.' }
	$params.Ref = 'refs/tags/v1.2.3'
	$params.Producer = 'Blazor'
	$params.Repository = 'EagleViewEnt/Blazor'
	$params.AssemblyVersion = ''
	$params.UpstreamApprovalPath = 'fixture-approval'
	$params.PackageCache = Join-Path $root 'approved-cache'
	Expect-Failure 'unapproved Blazor assembly version' { & $script @params } 'Approved four-part assembly and file versions are required.'
	if (Test-Path -LiteralPath $params.ReleaseDirectory) { throw 'Unapproved Blazor release created output.' }
	$params.AssemblyVersion = '1.0.0.0'
	$previousCache = [Environment]::GetEnvironmentVariable('NUGET_PACKAGES', 'Process')
	try {
		[Environment]::SetEnvironmentVariable('NUGET_PACKAGES', (Join-Path $root 'different-cache'), 'Process')
		Expect-Failure 'upstream and restore cache mismatch' { & $script @params } 'The upstream evidence cache must be the configured restore cache.'
		if (Test-Path -LiteralPath $params.ReleaseDirectory) { throw 'Mismatched cache release created output.' }
		[Environment]::SetEnvironmentVariable('NUGET_PACKAGES', $null, 'Process')
		Expect-Failure 'unset restore cache' { & $script @params } 'The upstream evidence cache must be the configured restore cache.'
	} finally { [Environment]::SetEnvironmentVariable('NUGET_PACKAGES', $previousCache, 'Process') }
} finally {
	if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
