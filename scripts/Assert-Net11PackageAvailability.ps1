[CmdletBinding()]
param(
	[Parameter(Mandatory)][string[]]$PackageIds,
	[Parameter(Mandatory)][string]$Version,
	[string]$MockRegistryPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$mockRegistry = $null
if ($MockRegistryPath) {
	$mockRegistry = Get-Content -Raw -LiteralPath $MockRegistryPath | ConvertFrom-Json -AsHashtable
	if ($mockRegistry -isnot [System.Collections.IDictionary]) { throw 'Invalid mock registry.' }
} elseif ([string]::IsNullOrWhiteSpace($env:PACKAGES_READ_TOKEN)) { throw 'A classic package-read token is required for the GitHub Packages REST API.' }
if ($Version -cnotmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:\.(0|[1-9][0-9]*))?$') { throw 'A canonical stable release version is required.' }
$expected = [version]$Version
$expected = [version]::new($expected.Major, $expected.Minor, $expected.Build, [Math]::Max(0, $expected.Revision))
$ids = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$headers = if ($null -eq $mockRegistry) { @{ Authorization = "Bearer $env:PACKAGES_READ_TOKEN"; Accept = 'application/vnd.github+json'; 'X-GitHub-Api-Version' = '2022-11-28' } } else { $null }
foreach ($id in $PackageIds) {
	if ($id -cnotmatch '^EagleViewEnt\.[A-Za-z0-9][A-Za-z0-9.-]*$' -or -not $ids.Add($id)) { throw 'Invalid or duplicate package identity.' }
	$encodedId = [Uri]::EscapeDataString($id)
	$complete = $false
	for ($page = 1; $page -le 100; $page++) {
		if ($null -ne $mockRegistry) {
			if (-not $mockRegistry.ContainsKey($id) -or $mockRegistry[$id] -isnot [array]) { throw "Missing mock package inventory: $id" }
			$allVersions = $mockRegistry[$id]
			$versions = @($allVersions | Select-Object -Skip (($page - 1) * 100) -First 100)
		} else {
			$uri = "https://api.github.com/orgs/EagleViewEnt/packages/nuget/$encodedId/versions?per_page=100&page=$page"
			$response = Invoke-WebRequest -Uri $uri -Headers $headers -Method Get
			if ($response.StatusCode -ne 200) { throw "Package versions could not be enumerated: $id" }
			$versions = ConvertFrom-Json -InputObject $response.Content -AsHashtable -NoEnumerate
		}
		if ($versions -isnot [array] -or $versions.Count -gt 100) { throw "Invalid package version response: $id" }
		foreach ($entry in $versions) {
			if ($entry -isnot [System.Collections.IDictionary] -or $entry.name -isnot [string] -or
				$entry.name -notmatch '^(?<core>(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*))?)(?:-(?<prerelease>[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?$') {
				throw "Unrecognized package version in registry: $id"
			}
			if ($Matches['prerelease']) { continue }
			$actual = $null
			if (-not [version]::TryParse($Matches['core'], [ref]$actual)) { throw "Unrecognized package version in registry: $id" }
			$actual = [version]::new($actual.Major, $actual.Minor, $actual.Build, [Math]::Max(0, $actual.Revision))
			if ($actual -eq $expected) { throw "Package version already exists: $id $Version" }
		}
		if ($versions.Count -lt 100) { $complete = $true; break }
	}
	if (-not $complete) { throw "Package version enumeration exceeded its limit: $id" }
}
if ($ids.Count -eq 0) { throw 'A nonempty package inventory is required.' }
Write-Output "Checked all registry versions for $($ids.Count) package identities."
