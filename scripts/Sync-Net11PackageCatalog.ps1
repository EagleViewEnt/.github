param(
	[ValidateSet('dry-run','apply','check')]
	[string]$Mode = 'check',
	[string]$Workspace = 'D:\Development\_scratch'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ($Mode -eq 'check') {
	& (Join-Path $PSScriptRoot 'Test-Net11Catalog.ps1') -Workspace $Workspace
	return
}

$catalogPath = Join-Path $PSScriptRoot '..\configuration\package-catalog-net11.json'
$catalog = Get-Content -LiteralPath $catalogPath -Raw | ConvertFrom-Json
$roots = @('Utilities-net11','Hardware-net11','Blazor-net11','TaxStationPro-net11','MedShelf-net11','GoFishAnglers-net11')
$changes = @()
$violations = @()

foreach ($rootName in $roots) {
	$propsPath = Join-Path (Join-Path $Workspace $rootName) 'Directory.Packages.props'
	if (-not (Test-Path -LiteralPath $propsPath -PathType Leaf)) { throw "Required central package file is missing: $propsPath" }
}

foreach ($rootName in $roots) {
	$root = Join-Path $Workspace $rootName
	$propsPath = Join-Path $root 'Directory.Packages.props'
	$changedThisFile = $false

	[xml]$props = Get-Content -LiteralPath $propsPath -Raw
	$nsManager = [Xml.XmlNamespaceManager]::new($props.NameTable)
	$items = @($props.Project.ItemGroup | ForEach-Object { $_.PackageVersion })

	foreach ($package in $catalog.packageVersions.PSObject.Properties) {
		$existing = @($items | Where-Object { $_.Include -eq $package.Name })
		if ($existing.Count -eq 0) { continue }

		$target = [string]$package.Value
		$different = @($existing | Where-Object { [string]$_.Version -ne $target -and [string]$_.Version -notmatch '^\$\(' })
		if ($different.Count -gt 0) {
			$changes += "$rootName $($package.Name): $([string]$different[0].Version) -> $target"
			$changedThisFile = $true
			if ($Mode -eq 'apply') {
				foreach ($node in $different) {
					$node.SetAttribute('Version', $target)
				}
			}
		}
	}

	foreach ($item in $items) {
		$overrideText = [string]$item.GetAttribute('VersionOverride')
		if ([string]::IsNullOrWhiteSpace($overrideText)) {
			$overrideText = [string]$item.OuterXml
		}
		if ($overrideText -match 'VersionOverride') {
			$violations += "$rootName unauthorized VersionOverride: $($item.Include)"
		}
	}

	if ($Mode -eq 'apply' -and $changedThisFile) {
		$props.Save($propsPath)
	}
}

if ($Mode -eq 'check' -and $changes.Count -gt 0) {
	throw "Catalog drift detected:`n$($changes -join [Environment]::NewLine)"
}

if ($violations.Count -gt 0) {
	throw "Unauthorized package overrides detected:`n$($violations -join [Environment]::NewLine)"
}

if ($Mode -eq 'dry-run') {
	Write-Output ($changes -join [Environment]::NewLine)
} elseif ($Mode -eq 'apply') {
	Write-Output "Catalog $($catalog.revision) applied. $($changes.Count) package entries changed."
} else {
	Write-Output "Catalog $($catalog.revision) matches all allowlisted repositories."
}
