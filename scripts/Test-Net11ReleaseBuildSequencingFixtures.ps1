[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$work = Join-Path ([IO.Path]::GetTempPath()) ("net11-sequence-" + [Guid]::NewGuid().ToString('N'))
$scriptPath = Join-Path $PSScriptRoot 'Invoke-Net11ProducerReleaseBuild.ps1'
$global:net11SequenceCalls = [Collections.Generic.List[string]]::new()
$global:net11SequenceStub = Join-Path $work 'stubs'
function dotnet {
	param([Parameter(ValueFromRemainingArguments)][string[]]$Arguments)
	$global:LASTEXITCODE = 0
	if ($Arguments[0] -eq 'sln') { return ("src\{0}\{1}.csproj" -f 'Core', 'EagleViewEnt.Utilities.Core') }
	$global:net11SequenceCalls.Add("dotnet:$($Arguments[0])")
	if ($Arguments[0] -eq 'pack') { throw 'Fixture deliberately stops at pack.' }
}
try {
	New-Item -ItemType Directory -Path $global:net11SequenceStub -Force | Out-Null
	$scriptCopy = Join-Path $global:net11SequenceStub 'Invoke-Net11ProducerReleaseBuild.ps1'
	Copy-Item -LiteralPath $scriptPath -Destination $scriptCopy
	$config = Join-Path $work 'configuration'
	New-Item -ItemType Directory -Path $config | Out-Null
	[IO.File]::WriteAllText((Join-Path $config 'package-catalog-net11.json'), '{"packageVersions":{"EagleViewEnt.Utilities.Core":"1.0.0"}}')
	[IO.File]::WriteAllText((Join-Path $global:net11SequenceStub 'Assert-Net11ReleaseSource.ps1'), 'param($RepositoryRoot,$Producer,$Version,$SourceCommit,$Ref,$EventName,$Repository,$DefaultBranch) $global:net11SequenceCalls.Add("source")')
	[IO.File]::WriteAllText((Join-Path $global:net11SequenceStub 'New-Net11ReleaseEvaluation.ps1'), 'param($Mode,$Producer,$RepositoryRoot,$BuildRoot,$PropertiesPath,$OutputEvaluation,$PreBuildEvaluationPath,$UpstreamApprovalPath) $global:net11SequenceCalls.Add("evaluation:$Mode")')
	[IO.File]::WriteAllText((Join-Path $global:net11SequenceStub 'New-Net11ApprovedReleasePolicy.ps1'), 'param($Producer,$RepositoryRoot,$BuildRoot,$EvaluationPath,$OutputPolicy,$UpstreamDirectory) $global:net11SequenceCalls.Add("policy")')
	$repo = Join-Path $work 'repo'
	New-Item -ItemType Directory -Path (Join-Path $repo 'src\Core') -Force | Out-Null
	[IO.File]::WriteAllText((Join-Path $repo 'EagleViewEnt.Utilities.sln'), 'fixture')
	[IO.File]::WriteAllText((Join-Path $repo 'src\Core\EagleViewEnt.Utilities.Core.csproj'), 'fixture')
	$argsForRelease = @{ Producer='Utilities'; RepositoryRoot=$repo; ReleaseDirectory=(Join-Path $work 'release'); Version='1.2.3'; SourceCommit=('a' * 40); Ref='refs/tags/v1.2.3'; EventName='push'; Repository='EagleViewEnt/Utilities'; DefaultBranch='main'; AssemblyVersion='1.0.0.0'; FileVersion='1.2.3.0' }
	try { & $scriptCopy @argsForRelease; throw 'Expected pack stop did not occur.' }
	catch { if ($_.Exception.Message -ne 'Fixture deliberately stops at pack.') { throw } }
	$expected = @('source','dotnet:restore','evaluation:Capture','dotnet:build','dotnet:test','evaluation:Complete','policy','dotnet:pack')
	if ((Compare-Object $expected @($global:net11SequenceCalls) -SyncWindow 0) -or $global:net11SequenceCalls.Count -ne $expected.Count) { throw "Unexpected release operation order: $($global:net11SequenceCalls -join ', ')" }
	Write-Output 'PASS source, restore, pre-build evaluation, build, test, evaluation, policy and pack sequencing.'
} finally {
	Remove-Item Function:\dotnet -ErrorAction SilentlyContinue
	Remove-Variable net11SequenceCalls,net11SequenceStub -Scope Global -ErrorAction SilentlyContinue
	if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
