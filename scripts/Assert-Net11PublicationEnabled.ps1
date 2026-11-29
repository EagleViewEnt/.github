[CmdletBinding()]
param([Parameter(Mandatory)][string]$Repository)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$path = Join-Path $PSScriptRoot '..\configuration\dotnet-11-cohort.json'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw 'Required cohort configuration is missing.' }
$manifest = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
$repositories = @($manifest.migrationRepositories)
if ($repositories.Count -ne 6 -or @($repositories | Select-Object -Unique).Count -ne 6) { throw 'Invalid cohort publication configuration.' }
if ([string]::IsNullOrWhiteSpace($Repository)) { throw 'Repository is required.' }
if ($Repository -in $repositories) {
	throw "Publication disabled for $Repository until exact-artifact, resolved-graph and remote-verification barriers are integrated."
}
Write-Output "Repository is outside the .NET 11 recovery cohort: $Repository"
