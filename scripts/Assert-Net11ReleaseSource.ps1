[CmdletBinding()]
param(
	[Parameter(Mandatory)][string]$RepositoryRoot,
	[Parameter(Mandatory)][ValidateSet('Utilities', 'Blazor', 'TaxStationPro')][string]$Producer,
	[Parameter(Mandatory)][string]$Version,
	[Parameter(Mandatory)][string]$SourceCommit,
	[Parameter(Mandatory)][string]$Ref,
	[Parameter(Mandatory)][string]$EventName,
	[Parameter(Mandatory)][string]$Repository,
	[Parameter(Mandatory)][string]$DefaultBranch
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($Version -cnotmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:\.(0|[1-9][0-9]*))?$') { throw 'A canonical stable release version is required.' }
if ($SourceCommit -cnotmatch '^[0-9a-f]{40}$' -or $Ref -cne "refs/tags/v$Version" -or $EventName -cne 'push' -or
	$Repository -cne "EagleViewEnt/$Producer") { throw 'The event or release identity is not authorized.' }
if ($DefaultBranch -notmatch '^[A-Za-z0-9][A-Za-z0-9._/-]*$' -or $DefaultBranch.Contains('..') -or
	$DefaultBranch.Contains('//') -or $DefaultBranch.EndsWith('/') -or $DefaultBranch.EndsWith('.')) { throw 'Invalid default branch name.' }
$shallow = & git -C $RepositoryRoot rev-parse --is-shallow-repository
if ($LASTEXITCODE -ne 0 -or $shallow -cne 'false') { throw 'Complete repository history is required.' }
$head = & git -C $RepositoryRoot rev-parse --verify 'HEAD^{commit}'
if ($LASTEXITCODE -ne 0 -or $head -cne $SourceCommit) { throw 'Checked out source commit differs from the event.' }
$tag = & git -C $RepositoryRoot rev-parse --verify "$Ref^{commit}"
if ($LASTEXITCODE -ne 0 -or $tag -cne $SourceCommit) { throw 'Release tag does not resolve to the checked-out commit.' }
$status = @(& git -C $RepositoryRoot status --porcelain=v1 --untracked-files=normal)
if ($LASTEXITCODE -ne 0 -or $status.Count -ne 0) { throw 'A clean source checkout is required.' }
$branchRef = "refs/remotes/origin/$DefaultBranch"
& git -C $RepositoryRoot show-ref --verify --quiet $branchRef
if ($LASTEXITCODE -ne 0) { throw 'The fetched default branch is missing.' }
& git -C $RepositoryRoot merge-base --is-ancestor $SourceCommit $branchRef
if ($LASTEXITCODE -ne 0) { throw 'The release commit is not on the fetched default branch.' }
Write-Output "Authorized $Repository release source $SourceCommit at $Ref."
