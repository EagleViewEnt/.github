[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module powershell-yaml
$workflow = ConvertFrom-Yaml (Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\.github\workflows\dotnet-ci.yml'))

function Test-Condition([string]$Condition, [hashtable]$Context) {
	$expression = $Condition -replace '\s+', ' '
	$expression = [regex]::Replace($expression, "contains\(fromJSON\('(?<list>\[[^']+\])'\), github\.repository\)", {
		param($match)
		$repositories = ConvertFrom-Json -InputObject $match.Groups['list'].Value
		if ($Context.Repository -in $repositories) { '$true' } else { '$false' }
	})
	$expression = [regex]::Replace($expression, "startsWith\(github\.ref, '(?<prefix>[^']+)'\)", {
		param($match)
		if ($Context.Ref.StartsWith($match.Groups['prefix'].Value, [StringComparison]::OrdinalIgnoreCase)) { '$true' } else { '$false' }
	})
	$values = @{
		'needs.setup.outputs.publish-packages' = $Context.Publish
		'needs.setup.result' = $Context.Setup
		'needs.net11-standards.result' = $Context.Standards
		'needs.build.result' = $Context.Build
		'github.event_name' = $Context.Event
	}
	foreach ($name in $values.Keys) {
		$value = $values[$name]
		if ($value -notmatch '^[A-Za-z_-]+$') { throw 'Invalid fixture context.' }
		$expression = $expression.Replace($name, "'$value'")
	}
	$expression = $expression.Replace('always()', '$true').Replace('!=', ' -ne ').Replace('==', ' -eq ').Replace('&&', ' -and ').Replace('||', ' -or ').Replace('!', ' -not ')
	if ($expression -notmatch '^(?:\s|\(|\)|\$true|\$false|-(?:and|or|not|eq|ne)|''[^'']*'')+$') { throw "Unsupported workflow expression: $expression" }
	return [bool](Invoke-Expression $expression)
}

$cases = @(
	@{ Name='cohort tag push'; Repository='EagleViewEnt/Blazor'; Event='push'; Ref='refs/tags/v1.2.3'; Publish='true'; Setup='success'; Standards='success'; Build='skipped'; Release=$true; StandardBuild=$false; Legacy=$false; CohortPackage=$false },
	@{ Name='malformed cohort tag'; Repository='EagleViewEnt/Utilities'; Event='push'; Ref='refs/tags/vbad'; Publish='true'; Setup='success'; Standards='success'; Build='skipped'; Release=$true; StandardBuild=$false; Legacy=$false; CohortPackage=$false },
	@{ Name='manual cohort tag'; Repository='EagleViewEnt/TaxStationPro'; Event='workflow_dispatch'; Ref='refs/tags/v1.2.3'; Publish='true'; Setup='success'; Standards='success'; Build='success'; Release=$false; StandardBuild=$true; Legacy=$false; CohortPackage=$true },
	@{ Name='project tag'; Repository='EagleViewEnt/Utilities'; Event='push'; Ref='refs/tags/project-v1.2.3'; Publish='true'; Setup='success'; Standards='success'; Build='success'; Release=$false; StandardBuild=$true; Legacy=$false; CohortPackage=$true },
	@{ Name='cohort branch'; Repository='EagleViewEnt/Blazor'; Event='push'; Ref='refs/heads/main'; Publish='true'; Setup='success'; Standards='success'; Build='success'; Release=$false; StandardBuild=$true; Legacy=$false; CohortPackage=$true },
	@{ Name='non-cohort tag'; Repository='EagleViewEnt/Other'; Event='push'; Ref='refs/tags/v1.2.3'; Publish='true'; Setup='success'; Standards='skipped'; Build='success'; Release=$false; StandardBuild=$true; Legacy=$true; CohortPackage=$false },
	@{ Name='publication disabled'; Repository='EagleViewEnt/Utilities'; Event='push'; Ref='refs/tags/v1.2.3'; Publish='false'; Setup='success'; Standards='success'; Build='success'; Release=$false; StandardBuild=$true; Legacy=$false; CohortPackage=$false },
	@{ Name='failed standards'; Repository='EagleViewEnt/Utilities'; Event='push'; Ref='refs/tags/v1.2.3'; Publish='true'; Setup='success'; Standards='failure'; Build='skipped'; Release=$false; StandardBuild=$false; Legacy=$false; CohortPackage=$false },
	@{ Name='failed setup'; Repository='EagleViewEnt/Utilities'; Event='push'; Ref='refs/tags/v1.2.3'; Publish='true'; Setup='failure'; Standards='success'; Build='skipped'; Release=$false; StandardBuild=$false; Legacy=$false; CohortPackage=$false }
)
foreach ($case in $cases) {
	foreach ($test in @(@('cohort-release', 'Release'), @('build', 'StandardBuild'), @('package', 'Legacy'), @('cohort-package', 'CohortPackage'))) {
		$actual = Test-Condition $workflow.jobs[$test[0]].if $case
		if ($actual -ne $case[$test[1]]) { throw "Incorrect $($test[0]) routing for $($case.Name)." }
	}
	Write-Output "PASS routing: $($case.Name)"
}
$summary = $workflow.jobs.summary.with
if ($summary.'build-result' -cne '${{ needs.cohort-release.result != ''skipped'' && needs.cohort-release.result || needs.build.result }}' -or
	$summary.'test-result' -cne '${{ needs.cohort-release.result != ''skipped'' && needs.cohort-release.result || needs.build.result }}' -or
	$summary.'package-result' -cne '${{ contains(fromJSON(''["EagleViewEnt/Utilities","EagleViewEnt/Blazor","EagleViewEnt/TaxStationPro"]''), github.repository) && (needs.cohort-release.result != ''skipped'' && needs.cohort-release.result || needs.cohort-package.result) || needs.package.result }}') {
	throw 'Summary does not report the selected release and package jobs.'
}
Write-Output 'PASS summary routing.'
