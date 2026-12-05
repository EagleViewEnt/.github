[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Import-Module powershell-yaml

$workflows = Join-Path $PSScriptRoot '../.github/workflows'
$detectWorkflow = ConvertFrom-Yaml (Get-Content (Join-Path $workflows '_detect-changes.yml') -Raw)
$detectStep = $detectWorkflow.jobs.detect.steps | Where-Object id -eq 'detect'
$setupWorkflow = ConvertFrom-Yaml (Get-Content (Join-Path $workflows '_setup-and-discovery.yml') -Raw)
$setupStep = $setupWorkflow.jobs.setup.steps | Where-Object id -eq 'config'
$buildWorkflow = ConvertFrom-Yaml (Get-Content (Join-Path $workflows '_build.yml') -Raw)
$buildSteps = $buildWorkflow.jobs.build.steps

$tempPath = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$fixturePath = Join-Path $tempPath "eagleview-ci-$([guid]::NewGuid().ToString('N'))"
$null = New-Item $fixturePath -ItemType Directory
Push-Location $fixturePath
try {
    function Invoke-Git {
        git @args
        if ($LASTEXITCODE -ne 0) { throw "Fixture Git command failed: git $args" }
    }

    $detectScript = Join-Path $fixturePath 'detect.ps1'
    Set-Content -LiteralPath $detectScript -Value $detectStep.run
    Invoke-Git init -q
    $null = New-Item 'src/First', 'src/Second', 'src/Unrelated', 'tests/First.Tests', 'docs' -ItemType Directory
    foreach ($project in @('src/First/First', 'src/Second/Second', 'src/Unrelated/Unrelated', 'tests/First.Tests/First.Tests')) {
        Set-Content "$project.csproj" '<Project />'
        Set-Content "$project.cs" '// Initial source'
    }
    Set-Content Directory.Packages.props '<Project />'
    Set-Content docs/README.md 'Initial docs'
    Invoke-Git add src tests docs Directory.Packages.props

    function Save-FixtureCommit([string]$Message) {
        Invoke-Git -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm $Message
        Invoke-Git rev-parse HEAD
    }

    function Assert-Selection([string]$Name, [string]$Base, [string]$HasChanges, [string]$Projects) {
        $env:GITHUB_EVENT_NAME = 'push'
        $env:PUSH_BEFORE = $Base
        $env:GITHUB_OUTPUT = Join-Path $fixturePath 'output.txt'
        Clear-Content -LiteralPath $env:GITHUB_OUTPUT -ErrorAction SilentlyContinue
        pwsh -NoProfile -File $detectScript
        if ($LASTEXITCODE -ne 0) { throw "Change detection failed for $Name." }
        $outputLines = Get-Content -LiteralPath $env:GITHUB_OUTPUT
        if ("has-changes=$HasChanges" -cnotin $outputLines -or "changed-projects=$Projects" -cnotin $outputLines) {
            throw "Unexpected selection for ${Name}: $($outputLines -join ', ')"
        }
        Write-Output "PASS selection: $Name"
    }

    $base = Save-FixtureCommit 'initial'
    Add-Content src/First/First.cs '// First commit in push'
    Invoke-Git add src/First/First.cs
    $null = Save-FixtureCommit 'first project'
    Add-Content src/Second/Second.cs '// Last commit in push'
    Invoke-Git add src/Second/Second.cs
    $projectsCommit = Save-FixtureCommit 'second project'
    Assert-Selection 'multi-commit push' $base 'true' '["src/First/First.csproj","src/Second/Second.csproj","tests/First.Tests/First.Tests.csproj"]'

    Add-Content Directory.Packages.props '<!-- Changed baseline -->'
    Add-Content src/First/First.cs '// Change alongside baseline'
    Invoke-Git add Directory.Packages.props src/First/First.cs
    $mixedCommit = Save-FixtureCommit 'baseline and project'
    Assert-Selection 'shared file and project in same push' $projectsCommit 'true' '[]'

    Add-Content docs/README.md 'Docs only'
    Invoke-Git add docs/README.md
    $null = Save-FixtureCommit 'docs only'
    Assert-Selection 'docs-only push' $mixedCommit 'false' '[]'
    Assert-Selection 'new branch' ('0' * 40) 'true' '[]'
    Assert-Selection 'missing comparison object' ('9' * 40) 'true' '[]'

    $setupBody = $setupStep.run.Replace('${{ steps.detect-mode.outputs.mode }}', 'legacy')
    $env:CI_DOTNET_VERSION = '11.0.x'
    $env:CI_BUILD_CONFIGURATION = 'Release'
    $env:CI_RUN_TESTS = 'true'
    $env:CI_ENABLE_CODE_COVERAGE = 'false'
    $env:CI_PUBLISH_PACKAGES = 'true'
    $env:CI_ORG_NAME = 'EagleViewEnt'
    $env:CI_PACKAGE_PROJECTS = '["src/First/First.csproj"]'
    Clear-Content -LiteralPath $env:GITHUB_OUTPUT
    & ([scriptblock]::Create($setupBody))
    if ('packable-projects=["src/First/First.csproj"]' -cnotin (Get-Content -LiteralPath $env:GITHUB_OUTPUT)) {
        throw 'Setup lost the single-project JSON array.'
    }
    $env:CI_PACKAGE_PROJECTS = '{"project":"src/First/First.csproj"}'
    try {
        & ([scriptblock]::Create($setupBody))
        throw 'Setup accepted a non-array package input.'
    } catch {
        if ($_.Exception.Message -ne 'package-projects must be a JSON array of MSBuild project paths.') { throw }
    }
    Write-Output 'PASS package-projects validation'

    function dotnet {
        $script:dotnetCalls.Add([string]::Join('|', $args))
        $global:LASTEXITCODE = 0
        if ($args[0] -eq 'msbuild') { 'true' }
    }

    $script:dotnetCalls = [Collections.Generic.List[string]]::new()
    $configPath = Join-Path $fixturePath 'workflow-config.json'
    @{
        workflow = @{
            'dotnet-version' = '11.0.x'; 'build-configuration' = 'Release'
            'run-tests' = $true; 'enable-code-coverage' = $false
        }
        packages = @{
            publish = $true; 'auto-discover' = $true
            discovery = @{ 'search-pattern' = 'src/First/*.csproj'; 'property-filter' = 'IsPackable' }
        }
        authentication = @{ 'org-name' = 'EagleViewEnt' }
    } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $configPath
    $env:CI_CONFIG_FILE = $configPath
    $modeBody = ($setupWorkflow.jobs.setup.steps | Where-Object id -eq 'detect-mode').run
    Clear-Content -LiteralPath $env:GITHUB_OUTPUT
    & ([scriptblock]::Create($modeBody))
    $modeOutputs = Get-Content -LiteralPath $env:GITHUB_OUTPUT
    if ('mode=config' -cnotin $modeOutputs -or 'discovery-sdk=11.0.x' -cnotin $modeOutputs) {
        throw 'Configuration mode did not select the package discovery SDK.'
    }
    $configBody = $setupStep.run.Replace('${{ steps.detect-mode.outputs.mode }}', 'config')
    & ([scriptblock]::Create($configBody))
    if ('packable-projects=["src/First/First.csproj"]' -cnotin (Get-Content -LiteralPath $env:GITHUB_OUTPUT)) {
        throw 'Configuration mode lost the single discovered project array.'
    }
    Write-Output 'PASS configuration-file package discovery'

    $script:dotnetCalls.Clear()
    $restoreBody = ($buildSteps | Where-Object id -eq 'restore').run
    $testBody = ($buildSteps | Where-Object name -eq 'Run tests').run
    $env:BUILD_CONFIGURATION = 'Release'
    $env:SOLUTION_PATH = 'Example.slnx'
    $env:BUILD_PROJECTS = '["src/First/First.csproj","tests/First.Tests/First.Tests.csproj"]'
    $env:TEST_PROJECTS = '["tests/First.Tests/First.Tests.csproj"]'
    & ([scriptblock]::Create($restoreBody))
    $expectedRestores = 'restore|src/First/First.csproj|-p:Configuration=Release',
                        'restore|tests/First.Tests/First.Tests.csproj|-p:Configuration=Release'
    if (($script:dotnetCalls -join ',') -cne ($expectedRestores -join ',')) { throw 'Incremental restore selected the wrong targets.' }
    $script:dotnetCalls.Clear()
    $env:BUILD_PROJECTS = '[]'
    & ([scriptblock]::Create($restoreBody))
    if (($script:dotnetCalls -join ',') -cne 'restore|Example.slnx|-p:Configuration=Release') {
        throw 'Full restore selected the wrong target.'
    }
    Write-Output 'PASS full and incremental restore targets'

    $cases = @(
        @{ Runner = 'VSTest'; Coverage = 'false'; Projects = '[]'; Target = 'Example.slnx|--verbosity|normal'; Flags = '' }
        @{ Runner = 'VSTest'; Coverage = 'true'; Projects = '[]'; Target = 'Example.slnx|--verbosity|normal'; Flags = '|--collect:XPlat Code Coverage' }
        @{ Runner = 'Microsoft.Testing.Platform'; Coverage = 'false'; Projects = '[]'; Target = '--solution|Example.slnx'; Flags = '' }
        @{ Runner = 'Microsoft.Testing.Platform'; Coverage = 'true'; Projects = '["src/First/First.csproj"]'; Target = '--project|tests/First.Tests/First.Tests.csproj'; Flags = '|--coverage|--coverage-output-format|cobertura' }
    )
    foreach ($case in $cases) {
        $script:dotnetCalls.Clear()
        $env:DOTNET_TEST_RUNNER = $case.Runner
        $env:ENABLE_COVERAGE = $case.Coverage
        $env:BUILD_PROJECTS = $case.Projects
        & ([scriptblock]::Create($testBody))
        $expected = "test|$($case.Target)|--configuration|Release|--no-build$($case.Flags)"
        if (($script:dotnetCalls -join ',') -cne $expected) { throw "Expected $expected, got $script:dotnetCalls" }
        Write-Output "PASS test runner: $($case.Runner), coverage $($case.Coverage)"
    }
} finally {
    Pop-Location
    $resolved = (Resolve-Path -LiteralPath $fixturePath).ProviderPath
    if ([IO.Path]::GetRelativePath($tempPath, $resolved) -cmatch '^eagleview-ci-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    } else {
        throw "Refusing to delete an unexpected fixture location: $resolved"
    }
}
