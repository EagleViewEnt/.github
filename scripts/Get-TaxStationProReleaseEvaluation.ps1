<#
.SYNOPSIS
Capture TaxStationPro release identity properties before compilation.
.DESCRIPTION
Restore all 39 projects first. Before compiling any of them, run this script and use
EXACTLY these MSBuild properties during the subsequent Release build/test/pack:
MinVerVersionOverride=<Version>, RepositoryUrl=https://github.com/EagleViewEnt/TaxStationPro,
RepositoryType=git, PublishRepositoryUrl=true, ContinuousIntegrationBuild=true and
SourceRevisionId=<HEAD>. It runs MinVer and source-revision targets without compiling,
and refuses existing target DLLs. Authorized refs/version and restore integrity must be
checked independently. The caller must protect the evaluation file from alteration.
Pass that file to New-TaxStationProReleasePolicy.ps1 after the one build/pack operation.
#>
[CmdletBinding()]
param(
 [Parameter(Mandatory)][string]$RepositoryRoot,
 [Parameter(Mandatory)][string]$Version,
 [Parameter(Mandatory)][string]$OutputEvaluation
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if ($Version -notmatch '^\d+\.\d+\.\d+(?:\.\d+)?(?:-[0-9A-Za-z.-]+)?$') { throw 'Invalid version.' }
if (Test-Path -LiteralPath $OutputEvaluation) { throw 'Evaluation output already exists.' }
if (-not (Test-Path -LiteralPath (Split-Path -Parent ([IO.Path]::GetFullPath($OutputEvaluation))) -PathType Container)) { throw 'Evaluation output parent missing.' }
$head=& git -C $RepositoryRoot rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $head -cnotmatch '^[0-9a-f]{40}$') { throw 'Cannot determine source commit.' }
$shallow=& git -C $RepositoryRoot rev-parse --is-shallow-repository
if ($LASTEXITCODE -ne 0 -or $shallow -ne 'false') { throw 'Full source history is required.' }
$status=@(& git -C $RepositoryRoot status --porcelain=v1 --untracked-files=normal)
if ($LASTEXITCODE -ne 0 -or $status.Count -ne 0) { throw 'Source checkout must be clean.' }
$guard=Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'Assert-TaxStationProApprovedInventory.ps1')
$match=[regex]::Match($guard, '(?s)\$fixed = @\x27\r?\n(.*?)\r?\n\x27@')
if (-not $match.Success) { throw 'Fixed inventory missing.' }
$rows=@($match.Groups[1].Value -split '\r?\n')
if ($rows.Count -ne 39) { throw 'Invalid inventory count.' }
$root=[IO.Path]::GetFullPath($RepositoryRoot).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)+[IO.Path]::DirectorySeparatorChar
$comparison=if([OperatingSystem]::IsWindows()){[StringComparison]::OrdinalIgnoreCase}else{[StringComparison]::Ordinal}
$seen=@{}
$records=@(foreach($row in $rows) {
 $parts=$row.Split('|')
 if ($parts.Count -ne 4 -or $seen.ContainsKey($parts[1])) { throw 'Invalid fixed inventory.' }
 $project=Join-Path $root $parts[0]
 if (-not (Test-Path -LiteralPath $project -PathType Leaf)) { throw "Project missing: $($parts[0])" }
 $output=@(& dotnet msbuild $project '-t:MinVer,AddSourceRevisionToInformationalVersion' '-p:Configuration=Release' "-p:MinVerVersionOverride=$Version" '-p:RepositoryUrl=https://github.com/EagleViewEnt/TaxStationPro' '-p:RepositoryType=git' '-p:PublishRepositoryUrl=true' '-p:ContinuousIntegrationBuild=true' "-p:SourceRevisionId=$head" '-getProperty:PackageVersion,AssemblyVersion,FileVersion,InformationalVersion,TargetPath,PackageId,AssemblyName,TargetFramework,IsPackable' '-nologo' '-v:quiet' 2>&1 | ForEach-Object {"$_"})
 if ($LASTEXITCODE -ne 0) { throw "Property evaluation failed for $($parts[1]): $($output -join "`n")" }
 $text=$output -join "`n"; $offset=$text.IndexOf("{`n",[StringComparison]::Ordinal)
 if ($offset -lt 0) { throw "Missing property evaluation JSON: $($parts[1])" }
 try { $p=($text.Substring($offset) | ConvertFrom-Json -AsHashtable).Properties } catch { throw "Invalid property evaluation JSON: $($parts[1])" }
 if ($p.IsPackable -ne 'true' -or $p.PackageId -cne $parts[1] -or $p.AssemblyName -cne $parts[2] -or $p.TargetFramework -cne $parts[3] -or $p.PackageVersion -cne $Version) { throw "Evaluated project identity or version drift: $($parts[1])" }
 foreach($name in @('AssemblyVersion','FileVersion','InformationalVersion','TargetPath')) { if ($p[$name] -isnot [string] -or [string]::IsNullOrWhiteSpace($p[$name])) { throw "Missing evaluated $name for $($parts[1])" } }
 $target=[IO.Path]::GetFullPath($p.TargetPath)
 if (-not $target.StartsWith($root,$comparison) -or [IO.Path]::GetFileName($target) -cne "$($parts[2]).dll" -or (Test-Path -LiteralPath $target)) { throw "Target output outside source or already exists: $target" }
 $seen[$parts[1]]=$true
 [ordered]@{id=$p.PackageId;assemblyName=$p.AssemblyName;assemblyVersion=$p.AssemblyVersion;fileVersion=$p.FileVersion;informationalVersion=$p.InformationalVersion;buildPath=[IO.Path]::GetRelativePath($root,$target)}
})
if($records.Count -ne 39) { throw 'Incomplete project evaluation.' }
$e=[ordered]@{schemaVersion=1;producer='TaxStationPro';sourceCommit=$head;version=$Version;packages=$records}
[IO.File]::WriteAllText([IO.Path]::GetFullPath($OutputEvaluation),($e | ConvertTo-Json -Depth 20),[Text.UTF8Encoding]::new($false))
Write-Output "Captured pre-build evaluation for 39 projects: $OutputEvaluation"
