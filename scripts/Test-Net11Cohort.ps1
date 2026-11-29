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

$manifestPath = Join-Path $PSScriptRoot '..\configuration\dotnet-11-cohort.json'
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$allowed = @($manifest.migrationRepositories)
if ($allowed.Count -ne 6 -or @($allowed | Select-Object -Unique).Count -ne 6) { throw 'Invalid cohort manifest: expected six distinct migration repositories.' }

$targets = @()
if ($PSCmdlet.ParameterSetName -eq 'Repository') {
	if ($Repository -notin $allowed) { throw "Repository is not in the migration allowlist: $Repository" }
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
	$root = (Resolve-Path -LiteralPath $target.Root).Path
	$files = @(Get-ChildItem -LiteralPath $root -Recurse -File -Include '*.csproj','*.props','*.targets' |
		Where-Object { $_.FullName -notmatch '[\\/](bin|obj|node_modules|\.git)[\\/]' })
	if (@($files | Where-Object Extension -eq '.csproj').Count -eq 0) {
		throw "Required project files are missing: $($target.Name): $root"
	}

	$frameworkCount = 0
	foreach ($file in $files) {
		[xml]$xml = Get-Content -LiteralPath $file.FullName -Raw
		$relative = [IO.Path]::GetRelativePath($root, $file.FullName).Replace('\', '/')
		$overrides = @($xml.SelectNodes("//*[local-name()='VersionOverride'] | //@VersionOverride"))
		if ($overrides.Count -gt 0) { throw "Unauthorized VersionOverride: $($target.Name): $relative" }
		foreach ($node in $xml.SelectNodes("//*[local-name()='TargetFramework' or local-name()='TargetFrameworks']")) {
			$frameworkCount++
			foreach ($framework in ($node.InnerText -split ';')) {
				$framework = $framework.Trim()
				$exception = @($manifest.exceptions.compilerHost | Where-Object {
					$_.repository -eq $target.Name -and $_.project -eq $relative -and $_.tfm -eq $framework
				}).Count -eq 1
				if (-not $exception -and $framework -notmatch '^net11\.0(?:-[a-zA-Z0-9.]+)?$') {
					throw "Unauthorized target framework '$framework': $($target.Name): $relative"
				}
			}
		}
	}
	if ($frameworkCount -eq 0) { throw "Target framework declarations are missing: $($target.Name): $root" }
	Write-Output "Cohort source scan passed: $($target.Name): $root"
}
Write-Output "Net11 source scan passed for revision $($manifest.revision), scope $($PSCmdlet.ParameterSetName). Evaluated project properties and package graphs require separate verification."
