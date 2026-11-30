<#
.SYNOPSIS
Evaluate release properties and SDK-generated dependency declarations without reading package archives.
.DESCRIPTION
Run Mode Capture after release restore and before compilation, writing OutputEvaluation as a
pre-build snapshot. Run Mode Complete after the same trusted build, supplying that snapshot as
PreBuildEvaluationPath. PropertiesPath is a JSON object containing the exact global properties
used for restore, build and pack; CI=true and Configuration=Release are supplied here. The
workflow must pass those properties to all operations and protect snapshot, checkout and build
outputs in one trust boundary. This script checks consistency, not build provenance or ordering.

BuildRoot is the root passed to New-Net11ApprovedReleasePolicy.ps1 and must contain this same
checkout's src directory and build outputs. Evaluation runs in the build job, before packing.
UpstreamApprovalPath, when needed, is JSON { "packages": [{"id", "version", "sha256"}] }.
Its digests must have been independently approved. SDK GenerateNuspec is invoked with NoBuild
and ContinuePackingAfterGeneratingNuspec=false with IncludeBuildOutput=false in a fresh scratch
directory; only dependency metadata is used and no archive is created or inspected. OutputEvaluation is never overwritten. Package assets and project
references come from restored/evaluated project state, not the approved policy or archives.
The script does not check tag authorization, remote upstream provenance or publication rights.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Capture','Complete')][string]$Mode,
    [Parameter(Mandatory)][ValidateSet('Utilities','Blazor')][string]$Producer,
    [Parameter(Mandatory)][string]$RepositoryRoot,
    [Parameter(Mandatory)][string]$BuildRoot,
    [Parameter(Mandatory)][string]$PropertiesPath,
    [string]$UpstreamApprovalPath,
    [string]$PreBuildEvaluationPath,
    [Parameter(Mandatory)][string]$OutputEvaluation
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($RepositoryRoot)
$sourceProjectRoot = Join-Path $root 'src'
$BuildProjectRoot = [IO.Path]::GetFullPath($sourceProjectRoot)
$BuildRoot = [IO.Path]::GetFullPath($BuildRoot)
function RelativeInside([string]$Base, [string]$Path) {
    $baseFull = [IO.Path]::GetFullPath($Base).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    $full = [IO.Path]::GetFullPath($Path)
    $cmp = if ([OperatingSystem]::IsWindows()) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
    if (-not $full.StartsWith($baseFull, $cmp)) { throw "Path outside expected root: $Path" }
    return [IO.Path]::GetRelativePath($baseFull, $full)
}
function CheckSource {
    $head = & git -C $root rev-parse HEAD
    if ($LASTEXITCODE -ne 0 -or $head -notmatch '^[0-9a-f]{40}$') { throw 'Cannot determine source commit.' }
    $shallow = & git -C $root rev-parse --is-shallow-repository
    if ($LASTEXITCODE -ne 0 -or $shallow -ne 'false') { throw 'Complete source history required.' }
    $status = @(& git -C $root status --porcelain=v1 --untracked-files=normal)
    if ($LASTEXITCODE -ne 0 -or $status.Count -ne 0) { throw 'Source checkout must be clean.' }
    return $head
}
function Invoke-MsBuild([string[]]$Arguments) {
    $output = @(& dotnet msbuild @Arguments 2>&1 | ForEach-Object { $_.ToString() })
    if ($LASTEXITCODE -ne 0) { throw "MSBuild evaluation failed: $($output -join [Environment]::NewLine)" }
    return ($output -join [Environment]::NewLine)
}
if (Test-Path -LiteralPath $OutputEvaluation) { throw 'Evaluation output already exists.' }
if (-not (Test-Path -LiteralPath (Split-Path -Parent ([IO.Path]::GetFullPath($OutputEvaluation))) -PathType Container)) { throw 'Evaluation output parent missing.' }
foreach ($path in @($sourceProjectRoot,$BuildRoot,$BuildProjectRoot)) { if (-not (Test-Path -LiteralPath $path -PathType Container)) { throw "Missing required directory: $path" } }
[void](RelativeInside $BuildRoot (Join-Path $BuildProjectRoot '.build-root-check'))
$head = CheckSource
$props = Get-Content -Raw -LiteralPath $PropertiesPath | ConvertFrom-Json -AsHashtable
if ($props -isnot [System.Collections.IDictionary]) { throw 'PropertiesPath must contain a JSON object.' }
$allowed = @('Version','PackageVersion','MinVerSkip','EagleViewEntCandidateAssemblyVersion','EagleViewEntCandidateFileVersion','EagleViewEntCandidateInformationalVersion','EagleViewEntCandidateVersion','IncludeSourceRevisionInInformationalVersion','ContinuousIntegrationBuild')
$propArgs = @('-p:Configuration=Release','-p:CI=true')
foreach ($key in @($props.Keys | Sort-Object)) {
    if ($key -cnotin $allowed -or $props[$key] -isnot [string] -or $props[$key] -notmatch '^[A-Za-z0-9.+_-]+$') { throw "Unsupported or unsafe release property: $key" }
    $propArgs += "-p:${key}=$($props[$key])"
}
$catalog = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\configuration\package-catalog-net11.json') | ConvertFrom-Json -AsHashtable
$ids = @($catalog.packageVersions.Keys | Where-Object { $_ -like "EagleViewEnt.$Producer.*" } | Sort-Object)
if ($ids.Count -eq 0) { throw 'Producer catalog is empty.' }
$projects = @{}
foreach ($file in Get-ChildItem -LiteralPath $sourceProjectRoot -Recurse -File -Filter '*.csproj') {
    $tracked = @(& git -C $root ls-files --error-unmatch -- ([IO.Path]::GetRelativePath($root, $file.FullName)) 2>$null)
    if ($LASTEXITCODE -ne 0) { throw "Untracked project in source tree: $($file.FullName)" }
    $name = [IO.Path]::GetFileNameWithoutExtension($file.Name)
    if ($name -in $ids) {
        if ($projects.ContainsKey($name)) { throw "Duplicate project $name" }
        $projects[$name] = $file.FullName
    } elseif ($name -like "EagleViewEnt.$Producer.*") { throw "Unapproved producer project: $name" }
}
if ($projects.Count -ne $ids.Count) { throw 'Producer project inventory differs from catalog.' }
$approvedUpstreams = @{}
if ($UpstreamApprovalPath) {
    $approvals = Get-Content -Raw -LiteralPath $UpstreamApprovalPath | ConvertFrom-Json -AsHashtable
    foreach ($entry in @($approvals.packages)) {
        if (-not $entry.id -or -not $entry.version -or $entry.sha256 -notmatch '^[0-9a-fA-F]{64}$' -or $approvedUpstreams.ContainsKey($entry.id)) { throw 'Invalid or duplicate upstream approval.' }
        $approvedUpstreams[$entry.id] = $entry
    }
}
$work = Join-Path (Split-Path -Parent $PSScriptRoot) ('.release-evaluation-' + [guid]::NewGuid().ToString('N'))
$records = @()
$snapshots = @()
$upstreams = @{}
$identity = $null
$prior = $null
if ($Mode -eq 'Complete') {
    if (-not $PreBuildEvaluationPath) { throw 'Complete mode requires a protected pre-build evaluation snapshot.' }
    $prior = Get-Content -Raw -LiteralPath $PreBuildEvaluationPath | ConvertFrom-Json -AsHashtable
    if ($prior.schemaVersion -ne 1 -or $prior.stage -cne 'prebuild' -or $prior.producer -cne $Producer -or $prior.sourceCommit -cne $head -or $prior.propertiesSha256 -cne (Get-FileHash -LiteralPath $PropertiesPath -Algorithm SHA256).Hash) { throw 'Pre-build snapshot scope or properties mismatch.' }
    if (@($prior.projects).Count -ne $ids.Count) { throw 'Pre-build snapshot project inventory mismatch.' }
} elseif ($PreBuildEvaluationPath) { throw 'PreBuildEvaluationPath is only valid in Complete mode.' }
try {
    New-Item -ItemType Directory -Path $work -ErrorAction Stop | Out-Null
    Push-Location $root
    try {
        foreach ($id in $ids) {
            $project = $projects[$id]
            $args = @($project,'-nologo','-verbosity:quiet','-t:GetAssemblyAttributes','-getProperty:PackageId,Version,PackageVersion,AssemblyVersion,FileVersion,InformationalVersion,TargetFramework,TargetFrameworks,TargetPath,ProjectAssetsFile,IsPackable,RepositoryUrl') + $propArgs
            $result = Invoke-MsBuild $args
            try { $evaluation = $result | ConvertFrom-Json -AsHashtable } catch { throw "Cannot parse MSBuild property evaluation for ${id}: $result" }
            $p = $evaluation.Properties
            foreach ($key in @('PackageId','Version','PackageVersion','AssemblyVersion','FileVersion','InformationalVersion','TargetFramework','TargetPath','ProjectAssetsFile')) { if ([string]::IsNullOrWhiteSpace($p[$key])) { throw "Missing evaluated $key for $id" } }
            if ($p.PackageId -cne $id -or $p.IsPackable -ne 'true' -or $p.RepositoryUrl -cne "https://github.com/EagleViewEnt/$Producer" -or $p.TargetFrameworks -or $p.Version -cne $p.PackageVersion) { throw "Invalid evaluated package identity or version for $id" }
            $current = @($p.PackageVersion,$p.AssemblyVersion,$p.FileVersion,$p.InformationalVersion) -join '|'
            if ($null -eq $identity) { $identity = $current; $version=$p.PackageVersion; $assembly=$p.AssemblyVersion; $file=$p.FileVersion; $info=$p.InformationalVersion }
            elseif ($identity -cne $current) { throw "Release properties differ between packages: $id" }
            $projectDirectory = Split-Path -Parent $project
            $projectRel = RelativeInside $sourceProjectRoot $project
            $buildDirectory = Join-Path $BuildProjectRoot (Split-Path -Parent $projectRel)
            $targetRel = RelativeInside $projectDirectory $p.TargetPath
            $assetsRel = RelativeInside $projectDirectory $p.ProjectAssetsFile
            $buildPath = RelativeInside $BuildRoot (Join-Path $buildDirectory $targetRel)
            $assetsPath = RelativeInside $BuildRoot (Join-Path $buildDirectory $assetsRel)
            $tfm = switch -Exact ($p.TargetFramework) { 'net11.0' { 'net11.0' }; 'net11.0-windows' { 'net11.0-windows7.0' }; default { throw "Unsupported target framework for ${id}: $($p.TargetFramework)" } }
            if (-not (Test-Path -LiteralPath $p.ProjectAssetsFile -PathType Leaf)) { throw "Missing pre-build restore evidence: $($p.ProjectAssetsFile)" }
            $restore = Get-Content -Raw -LiteralPath $p.ProjectAssetsFile | ConvertFrom-Json -AsHashtable
            if ($restore.project.restore.projectName -cne $id -or $restore.project.version -cne $p.Version -or -not $restore.targets.ContainsKey($p.TargetFramework)) { throw "Pre-build restore identity, version or framework mismatch for $id" }
            $snapshot = [ordered]@{ id=$id; project=$projectRel; tfm=$tfm; buildPath=$buildPath; assetsPath=$assetsPath; version=$p.Version; packageVersion=$p.PackageVersion; assemblyVersion=$p.AssemblyVersion; fileVersion=$p.FileVersion; informationalVersion=$p.InformationalVersion; restoreSha256=(Get-FileHash -LiteralPath $p.ProjectAssetsFile -Algorithm SHA256).Hash }
            $snapshots += $snapshot
            if ($Mode -eq 'Capture') { continue }
            $matches = @($prior.projects | Where-Object { $_.id -ceq $id })
            if ($matches.Count -ne 1 -or (($matches[0] | ConvertTo-Json -Compress) -cne ($snapshot | ConvertTo-Json -Compress))) { throw "Pre-build evaluated properties or restore evidence changed for $id" }
            foreach ($path in @($buildPath,$assetsPath)) { if (-not (Test-Path -LiteralPath (Join-Path $BuildRoot $path) -PathType Leaf)) { throw "Missing same-build evidence: $path" } }
            $nuspecDir = Join-Path $work $id
            New-Item -ItemType Directory -Path $nuspecDir | Out-Null
            $packArgs = @($project,'-nologo','-verbosity:quiet','-t:_GetRestoreProjectStyle;GenerateNuspec','-p:NoBuild=true','-p:IncludeBuildOutput=false','-p:IncludeSymbols=false','-p:ContinuePackingAfterGeneratingNuspec=false',"-p:NuspecOutputPath=$nuspecDir","-p:PackageOutputPath=$nuspecDir") + $propArgs
            [void](Invoke-MsBuild $packArgs)
            if (@(Get-ChildItem -LiteralPath $nuspecDir -File -Filter '*.nupkg').Count) { throw 'Unexpected archive created by nuspec evaluation.' }
            $nuspec = Join-Path $nuspecDir "$id.$version.nuspec"
            if (-not (Test-Path -LiteralPath $nuspec -PathType Leaf)) { throw "SDK did not produce expected evaluated nuspec for $id" }
            $settings = [Xml.XmlReaderSettings]::new(); $settings.DtdProcessing = [Xml.DtdProcessing]::Prohibit; $settings.XmlResolver = $null
            $reader = [Xml.XmlReader]::Create($nuspec,$settings)
            try { $xml=[Xml.XmlDocument]::new(); $xml.XmlResolver=$null; $xml.Load($reader) } finally { $reader.Dispose() }
            $meta = $xml.SelectSingleNode("/*[local-name()='package']/*[local-name()='metadata']")
            if ($null -eq $meta -or $meta.SelectSingleNode("*[local-name()='id']").InnerText -cne $id -or $meta.SelectSingleNode("*[local-name()='version']").InnerText -cne $version) { throw "Evaluated nuspec identity mismatch for $id" }
            $dependencies = @()
            foreach ($node in $meta.SelectNodes("*[local-name()='dependencies']/*[local-name()='dependency'] | *[local-name()='dependencies']/*[local-name()='group']/*[local-name()='dependency']")) {
                $depId = $node.GetAttribute('id')
                if ($depId -notlike 'EagleViewEnt.*') { continue }
                $depVersion = $node.GetAttribute('version')
                $depTfm = if ($node.ParentNode.LocalName -eq 'group') { $node.ParentNode.GetAttribute('targetFramework') } else { 'any' }
                if (-not $depId -or -not $depVersion -or -not $depTfm) { throw "Invalid evaluated dependency for $id" }
                $dependencies += [ordered]@{tfm=$depTfm; id=$depId; version=$depVersion}
                if ($depId -notlike "EagleViewEnt.$Producer.*") {
                    if (-not $approvedUpstreams.ContainsKey($depId) -or $approvedUpstreams[$depId].version -cne $depVersion) { throw "Missing matching independent upstream approval for $depId/$depVersion" }
                    $upstreams[$depId] = [ordered]@{ id=$depId; sha256=$approvedUpstreams[$depId].sha256 }
                }
            }
            $records += [ordered]@{id=$id; tfm=$tfm; buildPath=$buildPath; assetsPath=$assetsPath; dependencies=$dependencies}
        }
    } finally { Pop-Location }
    if ($Mode -eq 'Complete' -and $upstreams.Count -ne $approvedUpstreams.Count) { throw 'Upstream approval contains unused identities.' }
    if ((CheckSource) -cne $head) { throw 'Source commit changed during evaluation.' }
    if ($Mode -eq 'Capture') {
        $output = [ordered]@{schemaVersion=1; stage='prebuild'; producer=$Producer; sourceCommit=$head; propertiesSha256=(Get-FileHash -LiteralPath $PropertiesPath -Algorithm SHA256).Hash; projects=$snapshots}
    } else {
        $output = [ordered]@{schemaVersion=1; producer=$Producer; sourceCommit=$head; version=$version; assemblyVersion=$assembly; fileVersion=$file; informationalVersion=$info; packages=$records; upstream=@($upstreams.Values | Sort-Object id)}
    }
    [IO.File]::WriteAllText([IO.Path]::GetFullPath($OutputEvaluation), ($output | ConvertTo-Json -Depth 20), [Text.UTF8Encoding]::new($false))
    Write-Output "$Mode evaluated $($snapshots.Count) $Producer projects without creating or reading archives: $OutputEvaluation"
} finally { if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force } }
