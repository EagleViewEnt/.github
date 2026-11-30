[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$work = Join-Path ([IO.Path]::GetTempPath()) ('net11-publication-fixture-' + [Guid]::NewGuid().ToString('N'))
$names = @('GITHUB_REPOSITORY', 'GITHUB_SHA', 'GITHUB_REF', 'GITHUB_EVENT_NAME', 'GITHUB_TOKEN', 'GITHUB_ACTOR', 'NuGetPackageSourceCredentials_EagleViewEnt')
$previous = @{}
foreach ($name in $names) { $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }
$global:net11PublicationCalls = [Collections.Generic.List[string]]::new()
function dotnet {
	param([Parameter(ValueFromRemainingArguments)][string[]]$Arguments)
	$global:LASTEXITCODE = 0
	if ($Arguments[0] -eq 'nuget' -and $Arguments[1] -eq 'list') {
		$global:net11PublicationCalls.Add('sources')
		return @('  1. EagleViewEnt [Enabled]', '      https://nuget.pkg.github.com/EagleViewEnt/index.json')
	}
	if ($Arguments[0] -eq 'nuget' -and $Arguments[1] -eq 'push') {
		if ($Arguments -contains '--skip-duplicate' -or $Arguments -notcontains '--no-symbols') { throw 'Incorrect push arguments.' }
		if ([Environment]::GetEnvironmentVariable('NuGetPackageSourceCredentials_EagleViewEnt', 'Process') -cne 'Username=fixture;Password=fixture-token') { throw 'Publication credential is not process-scoped.' }
		$global:net11PublicationCalls.Add('push')
		return
	}
	throw 'Unexpected dotnet operation.'
}
function Expect-Failure([string]$Name, [scriptblock]$Action, [string]$Expected) {
	try { & $Action; throw "Expected failure did not occur: $Name" }
	catch { if ($_.Exception.Message -notlike $Expected) { throw "Unexpected failure in ${Name}: $($_.Exception.Message)" } }
	Write-Output "PASS denial: $Name"
}
try {
	New-Item -ItemType Directory -Path $work -Force | Out-Null
	Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Invoke-Net11ValidatedPush.ps1') -Destination (Join-Path $work 'Invoke-Net11ValidatedPush.ps1')
	[IO.File]::WriteAllText((Join-Path $work 'Test-Net11ManifestArtifacts.ps1'), 'param($ManifestPath,$ManifestSha256,$PackageDirectory,$Producer,$SourceCommit,$Version,$ApprovedBaselinePath,$ApprovedBaselineSha256) $global:net11PublicationCalls.Add("manifest")')
	[IO.File]::WriteAllText((Join-Path $work 'Assert-Net11PackageAvailability.ps1'), 'param([string[]]$PackageIds,$Version) $global:net11PublicationCalls.Add("availability")')
	$packages = Join-Path $work 'packages'
	New-Item -ItemType Directory -Path $packages | Out-Null
	$archiveName = 'EagleViewEnt.TaxStationPro.Fixture.1.2.3.nupkg'
	$archive = Join-Path $packages $archiveName
	[IO.File]::WriteAllText($archive, 'synthetic artifact')
	$manifest = Join-Path $work 'manifest.json'
	[IO.File]::WriteAllText($manifest, (@{ packages=@(@{ id='EagleViewEnt.TaxStationPro.Fixture'; archive=$archiveName; sha256=(Get-FileHash $archive -Algorithm SHA256).Hash; dependencies=@() }) } | ConvertTo-Json -Depth 10))
	$commit = 'a' * 40
	$values = @{ GITHUB_REPOSITORY='EagleViewEnt/TaxStationPro'; GITHUB_SHA=$commit; GITHUB_REF='refs/tags/v1.2.3'; GITHUB_EVENT_NAME='push'; GITHUB_TOKEN='fixture-token'; GITHUB_ACTOR='fixture'; NuGetPackageSourceCredentials_EagleViewEnt='original-credential' }
	foreach ($name in $values.Keys) { [Environment]::SetEnvironmentVariable($name, $values[$name], 'Process') }
	$runner = Join-Path $work 'Invoke-Net11ValidatedPush.ps1'
	$arguments = @{ Producer='TaxStationPro'; ManifestPath=$manifest; ManifestSha256=('b'*64); ApprovedBaselinePath='fixture'; ApprovedBaselineSha256=('c'*64); NoSymbols=$true; PackageDirectory=$packages; SourceCommit=$commit; Version='1.2.3'; Ref='refs/tags/v1.2.3'; Mode='Publish' }
	[Environment]::SetEnvironmentVariable('GITHUB_EVENT_NAME', 'workflow_dispatch', 'Process')
	Expect-Failure 'manual dispatch' { & $runner @arguments } 'The GitHub release context does not match the authorized source.'
	[Environment]::SetEnvironmentVariable('GITHUB_EVENT_NAME', 'push', 'Process')
	[Environment]::SetEnvironmentVariable('GITHUB_SHA', ('d'*40), 'Process')
	Expect-Failure 'mismatched source commit' { & $runner @arguments } 'The GitHub release context does not match the authorized source.'
	[Environment]::SetEnvironmentVariable('GITHUB_SHA', $commit, 'Process')
	if ($global:net11PublicationCalls.Count -ne 0) { throw 'An unauthorized request reached publication logic.' }
	& $runner @arguments
	$expected = @('manifest', 'sources', 'availability', 'manifest', 'push')
	if ((Compare-Object $expected @($global:net11PublicationCalls) -SyncWindow 0) -or $global:net11PublicationCalls.Count -ne $expected.Count) { throw 'Unexpected publication operation order.' }
	if ([Environment]::GetEnvironmentVariable('NuGetPackageSourceCredentials_EagleViewEnt', 'Process') -cne 'original-credential') { throw 'Publication credential was not restored.' }
	Write-Output 'PASS authorized context checks, version preflight, exact artifact sequencing and credential cleanup.'
} finally {
	foreach ($name in $names) { [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process') }
	Remove-Item Function:\dotnet -ErrorAction SilentlyContinue
	Remove-Variable net11PublicationCalls -Scope Global -ErrorAction SilentlyContinue
	if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
