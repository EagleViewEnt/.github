<#
.SYNOPSIS
Create the archive-validation policy from a reviewed baseline and release evaluation.
.DESCRIPTION
Evaluation JSON must be captured by trusted orchestration after restore and before the
single release build, with the same MSBuild global properties used for build/pack. Schema:
{schemaVersion:1,producer:"TaxStationPro",sourceCommit,version,packages:[{id,assemblyName,
assemblyVersion,fileVersion,informationalVersion,buildPath}]}. buildPath is relative to
BuildRoot. MinVer must run before capturing properties; include the source-revision target
when it is enabled. This command hashes the built DLLs, never inspects archives, and invokes
Assert-TaxStationProApprovedInventory.ps1 before returning a policy. It does not authenticate
or generate evaluation evidence or approve releases. Pin the independently reviewed baseline
hash in trusted orchestration. Output is deleted if the inventory guard rejects it.
#>
[CmdletBinding()]
param(
 [Parameter(Mandatory)][string]$RepositoryRoot,
 [Parameter(Mandatory)][string]$BuildRoot,
 [Parameter(Mandatory)][string]$EvaluationPath,
 [Parameter(Mandatory)][string]$ApprovedBaselinePath,
 [Parameter(Mandatory)][string]$ApprovedBaselineSha256,
 [Parameter(Mandatory)][string]$OutputPolicy
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if (Test-Path -LiteralPath $OutputPolicy) { throw 'Output policy already exists.' }
if (-not (Test-Path -LiteralPath (Split-Path -Parent ([IO.Path]::GetFullPath($OutputPolicy))) -PathType Container)) { throw 'Output directory missing.' }
if ($ApprovedBaselineSha256 -notmatch '^[0-9a-fA-F]{64}$') { throw 'Invalid baseline hash.' }
$bytes=[IO.File]::ReadAllBytes([IO.Path]::GetFullPath($ApprovedBaselinePath))
if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -ne $ApprovedBaselineSha256) { throw 'Approved baseline hash mismatch.' }
$b=[Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json -AsHashtable
$evaluationBytes=[IO.File]::ReadAllBytes([IO.Path]::GetFullPath($EvaluationPath))
$evaluationHash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($evaluationBytes))
$e=[Text.Encoding]::UTF8.GetString($evaluationBytes) | ConvertFrom-Json -AsHashtable
if ($b.schemaVersion -ne 1 -or $b.packages -isnot [array] -or $b.packages.Count -ne 39 -or $e.schemaVersion -ne 1 -or $e.producer -cne 'TaxStationPro' -or $e.packages -isnot [array] -or $e.packages.Count -ne 39 -or $e.sourceCommit -cnotmatch '^[0-9a-f]{40}$' -or $e.version -notmatch '^\d+\.\d+\.\d+(?:\.\d+)?(?:-[0-9A-Za-z.-]+)?$') { throw 'Invalid evaluation or baseline scope.' }
$head=& git -C $RepositoryRoot rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $head -cne $e.sourceCommit) { throw 'Evaluation source commit mismatch.' }
$shallow=& git -C $RepositoryRoot rev-parse --is-shallow-repository
if ($LASTEXITCODE -ne 0 -or $shallow -ne 'false') { throw 'Full source history is required.' }
$status=@(& git -C $RepositoryRoot status --porcelain=v1 --untracked-files=normal)
if ($LASTEXITCODE -ne 0 -or $status.Count -ne 0) { throw 'Source checkout must be clean.' }
$inputs=@{}
foreach($item in $e.packages) {
 if ($item.id -isnot [string] -or [string]::IsNullOrWhiteSpace($item.id) -or $inputs.ContainsKey($item.id)) { throw 'Invalid or duplicate evaluated package.' }
 $inputs[$item.id]=$item
}
$prefix=[IO.Path]::GetFullPath($BuildRoot).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)+[IO.Path]::DirectorySeparatorChar
$comparison=if([OperatingSystem]::IsWindows()){[StringComparison]::OrdinalIgnoreCase}else{[StringComparison]::Ordinal}
$seen=@{}
$records=@(foreach($item in $b.packages) {
 if ($item.id -isnot [string] -or $seen.ContainsKey($item.id) -or -not $inputs.ContainsKey($item.id)) { throw 'Evaluation inventory mismatch.' }
 $input=$inputs[$item.id]
 foreach($field in @('assemblyName','assemblyVersion','fileVersion','informationalVersion','buildPath')) {
  if ($input[$field] -isnot [string] -or [string]::IsNullOrWhiteSpace($input[$field])) { throw "Missing evaluated $field for $($item.id)" }
 }
 if ($input.id -cne $item.id -or $input.assemblyName -cne $item.assemblyName -or [IO.Path]::IsPathRooted($input.buildPath)) { throw "Evaluated identity or path mismatch for $($item.id)" }
 $full=[IO.Path]::GetFullPath((Join-Path $prefix $input.buildPath))
 if (-not $full.StartsWith($prefix,$comparison) -or -not (Test-Path -LiteralPath $full -PathType Leaf) -or [IO.Path]::GetFileName($full) -cne "$($input.assemblyName).dll") { throw "Missing or invalid build output for $($item.id)" }
 if ($item.requiredAssets -isnot [array] -or $item.dependencies -isnot [array]) { throw "Baseline incomplete for $($item.id)" }
 $deps=@(foreach($d in $item.dependencies) { [ordered]@{tfm=$d.tfm;id=$d.id;version=if($d.version -ceq '$release'){$e.version}else{$d.version}} })
 $seen[$item.id]=$true
 [ordered]@{id=$item.id;assemblyName=$item.assemblyName;tfm=$item.tfm;assemblyVersion=$input.assemblyVersion;fileVersion=$input.fileVersion;informationalVersion=$input.informationalVersion;buildPath=$input.buildPath;buildSha256=(Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash;requiredAssets=@($item.requiredAssets);dependencies=$deps}
})
if($seen.Count -ne 39){throw 'Incomplete evaluated inventory.'}
$policy=[ordered]@{schemaVersion=1;producer='TaxStationPro';sourceCommit=$e.sourceCommit;repositoryUrl='https://github.com/EagleViewEnt/TaxStationPro';version=$e.version;approvedBaselineSha256=$ApprovedBaselineSha256.ToUpperInvariant();evaluationSha256=$evaluationHash;packages=$records}
try {
 [IO.File]::WriteAllText([IO.Path]::GetFullPath($OutputPolicy),($policy | ConvertTo-Json -Depth 20),[Text.UTF8Encoding]::new($false))
 & (Join-Path $PSScriptRoot 'Assert-TaxStationProApprovedInventory.ps1') -RepositoryRoot $RepositoryRoot -PolicyPath $OutputPolicy -ApprovedBaselinePath $ApprovedBaselinePath -ApprovedBaselineSha256 $ApprovedBaselineSha256
} catch { if(Test-Path -LiteralPath $OutputPolicy){Remove-Item -LiteralPath $OutputPolicy -Force}; throw }
Write-Output "Policy generated from approved baseline and release evaluation: $OutputPolicy"
