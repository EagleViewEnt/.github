[CmdletBinding(DefaultParameterSetName = 'FullCohort')]
param(
	[Parameter(ParameterSetName = 'FullCohort')]
	[string]$Workspace = 'D:\Development\_scratch',

	[Parameter(Mandatory, ParameterSetName = 'Repository')]
	[string]$Repository,

	[Parameter(Mandatory, ParameterSetName = 'Repository')]
	[string]$RepositoryRoot
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$catalog = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..\configuration\package-catalog-net11.json') -Raw | ConvertFrom-Json
$allowed = @($catalog.allowlist)
if ($allowed.Count -ne 6 -or @($allowed | Select-Object -Unique).Count -ne 6) { throw 'Invalid package catalog allowlist.' }

$targets = @()
if ($PSCmdlet.ParameterSetName -eq 'Repository') {
	if ($Repository -notin $allowed) { throw "Repository is not in the package catalog allowlist: $Repository" }
	$targets += [pscustomobject]@{ Name = $Repository; Root = $RepositoryRoot }
} else {
	foreach ($name in $allowed) {
		$shortName = ($name -split '/')[-1]
		$targets += [pscustomobject]@{ Name = $name; Root = (Join-Path $Workspace "$shortName-net11") }
	}
}

foreach ($target in $targets) {
	if (-not (Test-Path -LiteralPath $target.Root -PathType Container)) {
		throw "Required repository root is missing: $($target.Name): $($target.Root)"
	}
	$propsPath = Join-Path $target.Root 'Directory.Packages.props'
	if (-not (Test-Path -LiteralPath $propsPath -PathType Leaf)) {
		throw "Required central package file is missing: $($target.Name): $propsPath"
	}
	$output = @(& dotnet msbuild $propsPath -nologo -getItem:PackageVersion 2>&1)
	if ($LASTEXITCODE -ne 0) { throw "MSBuild evaluation failed: $($target.Name): $($output -join [Environment]::NewLine)" }
	$evaluated = ($output -join [Environment]::NewLine) | ConvertFrom-Json
	$items = @($evaluated.Items.PackageVersion)
	if ($items.Count -eq 0) { throw "Central package file has no PackageVersion entries: $($target.Name): $propsPath" }
	foreach ($entry in $catalog.packageVersions.PSObject.Properties) {
		$matches = @($items | Where-Object { $_.Identity -eq $entry.Name })
		if ($matches.Count -gt 1) { throw "Duplicate catalog entry: $($target.Name): $($entry.Name)" }
		if ($matches.Count -eq 1) {
			$versionProperty = $matches[0].PSObject.Properties['Version']
			$version = if ($null -eq $versionProperty) { '' } else { [string]$versionProperty.Value }
			if ($version -ne [string]$entry.Value) {
				throw "Catalog drift: $($target.Name): $($entry.Name): expected $($entry.Value), found '$version'"
			}
		}
	}
	Write-Output "Catalog declarations checked: $($target.Name): $propsPath"
}
Write-Output "Catalog declaration scan passed for revision $($catalog.revision), scope $($PSCmdlet.ParameterSetName). Resolved dependencies require separate verification."
