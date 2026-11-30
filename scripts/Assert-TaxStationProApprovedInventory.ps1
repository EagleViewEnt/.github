<#
.SYNOPSIS
Check the fixed discovery snapshot and independently approved asset/dependency policy.
.DESCRIPTION
Snapshot: TaxStationPro 4c86922ccab6088b4e46766608094cf587d66d42, using
_setup-and-discovery.yml and workflow-config.json. Discovery is not approval to publish.
ApprovedBaselinePath is reviewed JSON: schemaVersion: 1 and packages: [{project, id,
assemblyName, tfm, requiredAssets: [...], dependencies: [{tfm,id,version}]}]. Its hash
must be pinned by the trusted caller, not supplied by an untrusted artifact. TFM uses
nuspec names (net11.0-windows7.0); dependencies use exact nuspec version strings.
The release policy must match all assets and dependencies. Archives are not consulted.
#>
[CmdletBinding()]
param(
 [Parameter(Mandatory)][string]$RepositoryRoot,
 [Parameter(Mandatory)][string]$PolicyPath,
 [Parameter(Mandatory)][string]$ApprovedBaselinePath,
 [Parameter(Mandatory)][string]$ApprovedBaselineSha256
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$fixed = @'
App\src\EagleViewEnt.TaxStationPro.App.Application\EagleViewEnt.TaxStationPro.App.Application.csproj|EagleViewEnt.TaxStationPro.App.Application|EagleViewEnt.TaxStationPro.App.Application|net11.0-windows
App\src\EagleViewEnt.TaxStationPro.App.Domain\EagleViewEnt.TaxStationPro.App.Domain.csproj|EagleViewEnt.TaxStationPro.App.Domain|EagleViewEnt.TaxStationPro.App.Domain|net11.0-windows
App\src\EagleViewEnt.TaxStationPro.App.Infrastructure\EagleViewEnt.TaxStationPro.App.Infrastructure.csproj|EagleViewEnt.TaxStationPro.App.Infrastructure|EagleViewEnt.TaxStationPro.App.Infrastructure|net11.0-windows
App\src\EagleViewEnt.TaxStationPro.App.Razor.LayoutPrimitives\EagleViewEnt.TaxStationPro.Razor.LayoutPrimitives.csproj|EagleViewEnt.TaxStationPro.Razor.LayoutPrimitives|EagleViewEnt.TaxStationPro.Razor.LayoutPrimitives|net11.0-windows
App\src\EagleViewEnt.TaxStationPro.App.Razor\EagleViewEnt.TaxStationPro.App.Razor.csproj|EagleViewEnt.TaxStationPro.App.Razor|EagleViewEnt.TaxStationPro.App.Razor|net11.0-windows
App\src\EagleViewEnt.TaxStationPro.App.Shared.UI\EagleViewEnt.TaxStationPro.App.Shared.UI.csproj|EagleViewEnt.TaxStationPro.App.Shared.UI|EagleViewEnt.TaxStationPro.App.Shared.UI|net11.0-windows
Cart\src\EagleViewEnt.TaxStationPro.CartServices.Abstractions\EagleViewEnt.TaxStationPro.CartServices.Abstraction.csproj|EagleViewEnt.TaxStationPro.CartServices.Abstractions|EagleViewEnt.TaxStationPro.CartServices.Abstractions|net11.0-windows
Cart\src\EagleViewEnt.TaxStationPro.CartServices.Core\EagleViewEnt.TaxStationPro.CartServices.Core.csproj|EagleViewEnt.TaxStationPro.CartServices.Core|EagleViewEnt.TaxStationPro.CartServices.Core|net11.0-windows
Cart\src\EagleViewEnt.TaxStationPro.CartServices.Infrastructure\EagleViewEnt.TaxStationPro.CartServices.Infrastructure.csproj|EagleViewEnt.TaxStationPro.CartServices.Infrastructure|EagleViewEnt.TaxStationPro.CartServices.Infrastructure|net11.0-windows
Cart\src\EagleViewEnt.TaxStationPro.CartServices.Razor\EagleViewEnt.TaxStationPro.CartServices.Razor.csproj|EagleViewEnt.TaxStationPro.CartServices.Razor|EagleViewEnt.TaxStationPro.CartServices.Razor|net11.0-windows
Customers\Navajo\src\EagleViewEnt.Customer.Navajo.TaxStationPro.Composition\EagleViewEnt.Customer.Navajo.TaxStationPro.Composition.csproj|EagleViewEnt.Customer.Navajo.TaxStationPro.Composition|EagleViewEnt.Customer.Navajo.TaxStationPro.Composition|net11.0-windows
Customers\Navajo\src\EagleViewEnt.Customer.Navajo.TaxStationPro.Infrastructure\EagleViewEnt.Customer.Navajo.TaxStationPro.Infrastructure.csproj|EagleViewEnt.Customer.Navajo.TaxStationPro.Infrastructure|EagleViewEnt.Customer.Navajo.TaxStationPro.Infrastructure|net11.0-windows
Customers\Riverside\src\EagleViewEnt.Customer.Riverside.TaxStationPro.Abstractions\EagleViewEnt.Customer.Riverside.TaxStationPro.Abstractions.csproj|EagleViewEnt.Customer.Riverside.TaxStationPro.Abstractions|EagleViewEnt.Customer.Riverside.TaxStationPro.Abstractions|net11.0-windows
Customers\Riverside\src\EagleViewEnt.Customer.Riverside.TaxStationPro.Composition\EagleViewEnt.Customer.Riverside.TaxStationPro.Composition.csproj|EagleViewEnt.Customer.Riverside.TaxStationPro.Composition|EagleViewEnt.Customer.Riverside.TaxStationPro.Composition|net11.0-windows
Customers\Riverside\src\EagleViewEnt.Customer.Riverside.TaxStationPro.Core\EagleViewEnt.Customer.Riverside.TaxStationPro.Core.csproj|EagleViewEnt.Customer.Riverside.TaxStationPro.Core|EagleViewEnt.Customer.Riverside.TaxStationPro.Core|net11.0-windows
Customers\Riverside\src\EagleViewEnt.Customer.Riverside.TaxStationPro.Diagnostics.Razor\EagleViewEnt.Customer.Riverside.TaxStationPro.Diagnostics.Razor.csproj|EagleViewEnt.Customer.Riverside.TaxStationPro.Diagnostics.Razor|EagleViewEnt.Customer.Riverside.TaxStationPro.Diagnostics.Razor|net11.0-windows
Customers\Riverside\src\EagleViewEnt.Customer.Riverside.TaxStationPro.Infrastructure\EagleViewEnt.Customer.Riverside.TaxStationPro.Infrastructure.csproj|EagleViewEnt.Customer.Riverside.TaxStationPro.Infrastructure|EagleViewEnt.Customer.Riverside.TaxStationPro.Infrastructure|net11.0-windows
Customers\Riverside\src\EagleViewEnt.Customer.Riverside.TaxStationPro.Razor\EagleViewEnt.Customer.Riverside.TaxStationPro.Razor.csproj|EagleViewEnt.Customer.Riverside.TaxStationPro.Razor|EagleViewEnt.Customer.Riverside.TaxStationPro.Razor|net11.0-windows
Customers\Riverside\src\EagleViewEnt.Customer.Riverside.TaxStationPro.Reports\EagleViewEnt.Customer.Riverside.TaxStationPro.Reports.csproj|EagleViewEnt.Customer.Riverside.TaxStationPro.Reports|EagleViewEnt.Customer.Riverside.TaxStationPro.Reports|net11.0-windows
Payments\src\Ach\EagleViewEnt.TaxStationPro.Payments.Ach.Abstractions\EagleViewEnt.TaxStationPro.Payments.Ach.Abstraction.csproj|EagleViewEnt.TaxStationPro.Payments.Ach.Abstraction|EagleViewEnt.TaxStationPro.Payments.Ach.Abstraction|net11.0-windows
Payments\src\Ach\EagleViewEnt.TaxStationPro.Payments.Ach.Core\EagleViewEnt.TaxStationPro.Payments.Ach.Core.csproj|EagleViewEnt.TaxStationPro.Payments.Ach.Core|EagleViewEnt.TaxStationPro.Payments.Ach.Core|net11.0-windows
Payments\src\Ach\EagleViewEnt.TaxStationPro.Payments.Ach.Infrastructure\EagleViewEnt.TaxStationPro.Payments.Ach.Infrastructure.csproj|EagleViewEnt.TaxStationPro.Payments.Ach.Infrastructure|EagleViewEnt.TaxStationPro.Payments.Ach.Infrastructure|net11.0-windows
Payments\src\Ach\EagleViewEnt.TaxStationPro.Payments.Ach.Razor\EagleViewEnt.TaxStationPro.Payments.Ach.Razor.csproj|EagleViewEnt.TaxStationPro.Payments.Ach.Razor|EagleViewEnt.TaxStationPro.Payments.Ach.Razor|net11.0-windows
Payments\src\Card\EagleViewEnt.TaxStationPro.Payments.Card.Abstractions\EagleViewEnt.TaxStationPro.Payments.Card.Abstraction.csproj|EagleViewEnt.TaxStationPro.Payments.Card.Abstraction|EagleViewEnt.TaxStationPro.Payments.Card.Abstraction|net11.0-windows
Payments\src\Card\EagleViewEnt.TaxStationPro.Payments.Card.Core\EagleViewEnt.TaxStationPro.Payments.Card.Core.csproj|EagleViewEnt.TaxStationPro.Payments.Card.Core|EagleViewEnt.TaxStationPro.Payments.Card.Core|net11.0-windows
Payments\src\Card\EagleViewEnt.TaxStationPro.Payments.Card.Diagnostics.Razor\EagleViewEnt.TaxStationPro.Payments.Card.Diagnostics.Razor.csproj|EagleViewEnt.TaxStationPro.Payments.Card.Diagnostics.Razor|EagleViewEnt.TaxStationPro.Payments.Card.Diagnostics.Razor|net11.0-windows
Payments\src\Card\EagleViewEnt.TaxStationPro.Payments.Card.Infrastructure\EagleViewEnt.TaxStationPro.Payments.Card.Infrastructure.csproj|EagleViewEnt.TaxStationPro.Payments.Card.Infrastructure|EagleViewEnt.TaxStationPro.Payments.Card.Infrastructure|net11.0-windows
Payments\src\Card\EagleViewEnt.TaxStationPro.Payments.Card.Razor\EagleViewEnt.TaxStationPro.Payments.Card.Razor.csproj|EagleViewEnt.TaxStationPro.Payments.Card.Razor|EagleViewEnt.TaxStationPro.Payments.Card.Razor|net11.0-windows
Payments\src\Cash\EagleViewEnt.TaxStationPro.Payments.Cash.Abstractions\EagleViewEnt.TaxStationPro.Payments.Cash.Abstraction.csproj|EagleViewEnt.TaxStationPro.Payments.Cash.Abstraction|EagleViewEnt.TaxStationPro.Payments.Cash.Abstraction|net11.0-windows
Payments\src\Cash\EagleViewEnt.TaxStationPro.Payments.Cash.Core\EagleViewEnt.TaxStationPro.Payments.Cash.Core.csproj|EagleViewEnt.TaxStationPro.Payments.Cash.Core|EagleViewEnt.TaxStationPro.Payments.Cash.Core|net11.0-windows
Payments\src\Cash\EagleViewEnt.TaxStationPro.Payments.Cash.Infrastructure\EagleViewEnt.TaxStationPro.Payments.Cash.Infrastructure.csproj|EagleViewEnt.TaxStationPro.Payments.Cash.Infrastructure|EagleViewEnt.TaxStationPro.Payments.Cash.Infrastructure|net11.0-windows
Payments\src\Cash\EagleViewEnt.TaxStationPro.Payments.Cash.Razor\EagleViewEnt.TaxStationPro.Payments.Cash.Razor.csproj|EagleViewEnt.TaxStationPro.Payments.Cash.Razor|EagleViewEnt.TaxStationPro.Payments.Cash.Razor|net11.0-windows
Profiles\src\EagleViewEnt.TaxStationPro.Profiles\Merced\EagleViewEnt.TaxStationPro.Profiles.Merced.csproj|EagleViewEnt.TaxStationPro.Profiles.Merced|EagleViewEnt.TaxStationPro.Profiles.Merced|net11.0-windows
Profiles\src\EagleViewEnt.TaxStationPro.Profiles\Riverside\EagleViewEnt.TaxStationPro.Profiles.Riverside.csproj|EagleViewEnt.TaxStationPro.Profiles.Riverside|EagleViewEnt.TaxStationPro.Profiles.Riverside|net11.0-windows
Vendors\Kiosk\src\EagleViewEnt.Vendor.Kiosk.TaxStationPro.Abstractions\EagleViewEnt.Vendor.Kiosk.TaxStationPro.Abstractions.csproj|EagleViewEnt.Vendor.Kiosk.TaxStationPro.Abstractions|EagleViewEnt.Vendor.Kiosk.TaxStationPro.Abstractions|net11.0-windows
Vendors\Kiosk\src\EagleViewEnt.Vendor.Kiosk.TaxStationPro.Diagnostics.Razor\EagleViewEnt.Vendor.Kiosk.TaxStationPro.Diagnostics.Razor.csproj|EagleViewEnt.Vendor.Kiosk.TaxStationPro.Diagnostics.Razor|EagleViewEnt.Vendor.Kiosk.TaxStationPro.Diagnostics.Razor|net11.0-windows
Vendors\Kiosk\src\EagleViewEnt.Vendor.Kiosk.TaxStationPro.Infrastructure\EagleViewEnt.Vendor.Kiosk.TaxStationPro.Infrastructure.csproj|EagleViewEnt.Vendor.Kiosk.TaxStationPro.Infrastructure|EagleViewEnt.Vendor.Kiosk.TaxStationPro.Infrastructure|net11.0-windows
Vendors\PointAndPay\src\EagleViewEnt.Vendor.PointAndPay.TaxStationPro.Abstractions\EagleViewEnt.Vendor.PointAndPay.TaxStationPro.Abstractions.csproj|EagleViewEnt.Vendor.PointAndPay.TaxStationPro.Abstractions|EagleViewEnt.Vendor.PointAndPay.TaxStationPro.Abstractions|net11.0-windows
Vendors\PointAndPay\src\EagleViewEnt.Vendor.PointAndPay.TaxStationPro.Infrastructure\EagleViewEnt.Vendor.PointAndPay.TaxStationPro.Infrastructure.csproj|EagleViewEnt.Vendor.PointAndPay.TaxStationPro.Infrastructure|EagleViewEnt.Vendor.PointAndPay.TaxStationPro.Infrastructure|net11.0-windows
'@ -split "`r?`n" | Where-Object { $_ }
$expected = @{}
foreach ($row in $fixed) {
 $parts=$row.Split('|')
 if ($parts.Count -ne 4 -or $expected.ContainsKey($parts[0])) { throw 'Invalid built-in inventory.' }
 $expected[$parts[0]]=@{id=$parts[1]; assemblyName=$parts[2]; tfm=$parts[3]}
}
if ($expected.Count -ne 39) { throw 'Invalid built-in inventory count.' }
if ($ApprovedBaselineSha256 -notmatch '^[0-9a-fA-F]{64}$') { throw 'Invalid approved baseline digest.' }
$baselineBytes=[IO.File]::ReadAllBytes([IO.Path]::GetFullPath($ApprovedBaselinePath))
if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($baselineBytes)) -ne $ApprovedBaselineSha256) { throw 'Approved baseline digest mismatch.' }
$baseline=[Text.Encoding]::UTF8.GetString($baselineBytes) | ConvertFrom-Json -AsHashtable
if ($baseline.schemaVersion -ne 1 -or $baseline.packages -isnot [array] -or $baseline.packages.Count -ne $expected.Count) { throw 'Approved baseline inventory mismatch.' }
foreach ($entry in $baseline.packages) {
 if ($entry -isnot [System.Collections.IDictionary] -or $entry.requiredAssets -isnot [array] -or $entry.dependencies -isnot [array]) { throw 'Incomplete approved asset or dependency policy.' }
}
$policy=Get-Content -LiteralPath $PolicyPath -Raw | ConvertFrom-Json -AsHashtable
if ($policy.schemaVersion -ne 1 -or $policy.producer -cne 'TaxStationPro' -or $policy.packages -isnot [array] -or $policy.packages.Count -ne $expected.Count) { throw 'Release policy inventory mismatch.' }
if ($policy.version -isnot [string] -or $policy.version -notmatch '^\d+\.\d+\.\d+(?:\.\d+)?(?:-[0-9A-Za-z.-]+)?$') { throw 'Invalid release policy version.' }
$config=Get-Content -Raw -LiteralPath (Join-Path $RepositoryRoot '.github\workflow-config.json') | ConvertFrom-Json -AsHashtable
$discovery=$config.packages.discovery
if ($config.packages.'auto-discover' -ne $true -or $discovery.'search-pattern' -cne '**/*.csproj' -or $discovery.'property-filter' -cne 'IsPackable' -or (Compare-Object @($discovery.'exclude-patterns') @('**/obj/**','**/bin/**','**/artifacts/**'))) { throw 'Discovery configuration drift.' }
$found=@{}
Push-Location $RepositoryRoot
try {
 $projects=@(Get-ChildItem -Path $discovery.'search-pattern' -Recurse -ErrorAction Stop)
 foreach($file in $projects){
  $excluded=$false
  foreach($pattern in $discovery.'exclude-patterns'){ if ($file.FullName -like "*$pattern*") { $excluded=$true } }
  if ($excluded) { continue }
  $output=@(& dotnet msbuild $file.FullName '-getProperty:IsPackable,PackageId,AssemblyName,TargetFramework,TargetFrameworks' -v:quiet -nologo 2>&1)
  if ($LASTEXITCODE -ne 0) { throw "Project evaluation failed: $($file.FullName)" }
  try { $properties=(($output -join "`n") | ConvertFrom-Json -AsHashtable).Properties } catch { throw "Invalid project evaluation: $($file.FullName)" }
  if ($properties.IsPackable -ne 'true') { continue }
  $relative=[IO.Path]::GetRelativePath((Get-Location).Path,$file.FullName).Replace('/','\')
  if (-not $expected.ContainsKey($relative) -or $found.ContainsKey($relative)) { throw "Unexpected discovered project: $relative" }
  $approved=$expected[$relative]
  if ($properties.PackageId -cne $approved.id -or $properties.AssemblyName -cne $approved.assemblyName -or $properties.TargetFramework -cne $approved.tfm -or -not [string]::IsNullOrEmpty($properties.TargetFrameworks)) { throw "Project identity or framework drift: $relative" }
  $releaseOutput=@(& dotnet msbuild $file.FullName '-p:Configuration=Release' '-getProperty:IsPackable,PackageId,AssemblyName,TargetFramework,TargetFrameworks' -v:quiet -nologo 2>&1)
  if ($LASTEXITCODE -ne 0) { throw "Release evaluation failed: $relative" }
  try { $r=(($releaseOutput -join "`n") | ConvertFrom-Json -AsHashtable).Properties } catch { throw "Invalid release evaluation: $relative" }
  if ($r.IsPackable -ne 'true' -or $r.PackageId -cne $approved.id -or $r.AssemblyName -cne $approved.assemblyName -or $r.TargetFramework -cne $approved.tfm -or -not [string]::IsNullOrEmpty($r.TargetFrameworks)) { throw "Release identity or framework drift: $relative" }
  $found[$relative]=$true
 }
} finally { Pop-Location }
if ($found.Count -ne $expected.Count) { throw 'Discovered project inventory is incomplete.' }
$baselineIds=@{}
foreach ($b in $baseline.packages) {
 if ($b -isnot [System.Collections.IDictionary] -or $b.project -isnot [string] -or -not $expected.ContainsKey($b.project)) { throw 'Unapproved baseline project.' }
 $fixedEntry=$expected[$b.project]
 if ($b.id -cne $fixedEntry.id -or $b.assemblyName -cne $fixedEntry.assemblyName -or $b.tfm -cne 'net11.0-windows7.0' -or $baselineIds.ContainsKey($b.id)) { throw "Baseline identity or TFM drift: $($b.project)" }
 if ($b.requiredAssets -isnot [array] -or $b.dependencies -isnot [array]) { throw "Missing approved assets or dependencies: $($b.id)" }
 $baselineIds[$b.id]=$b
}
function Canonical-Assets($items, $name) {
 $set=[System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($item in $items) {
  if ($item -isnot [string] -or [string]::IsNullOrWhiteSpace($item) -or $item -match '(^/|\\|(^|/)\.\.?(/|$))' -or $item.EndsWith('/') -or -not $set.Add($item)) { throw "Invalid or duplicate approved asset in $name" }
 }
 return ,@($set | Sort-Object -CaseSensitive)
}
function Canonical-Dependencies($items, $name, [bool]$isBaseline) {
 $set=[System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($item in $items) {
  if ($item -isnot [System.Collections.IDictionary] -or $item.tfm -isnot [string] -or $item.id -isnot [string] -or $item.version -isnot [string] -or $item.tfm -cne 'net11.0-windows7.0' -or $item.id -cnotmatch '^EagleViewEnt\.[A-Za-z0-9][A-Za-z0-9.-]*$' -or [string]::IsNullOrWhiteSpace($item.version) -or $item.version.Contains('|')) { throw "Invalid approved dependency in $name" }
  $version=$item.version
  if ($version -ceq '$release') {
   if (-not $isBaseline -or -not $baselineIds.ContainsKey($item.id)) { throw "Invalid release-version dependency in $name" }
   $version=$policy.version
  }
  if (-not $set.Add("$($item.tfm)|$($item.id)|$version")) { throw "Duplicate approved dependency in $name" }
 }
 return ,@($set | Sort-Object -CaseSensitive)
}
$seen=@{}
foreach($p in $policy.packages){
 if ($p -isnot [System.Collections.IDictionary] -or $p.id -isnot [string] -or -not $baselineIds.ContainsKey($p.id) -or $seen.ContainsKey($p.id)) { throw 'Unexpected release policy package.' }
 $b=$baselineIds[$p.id]
 if ($p.id -cne $b.id -or $p.assemblyName -cne $b.assemblyName -or $p.tfm -cne $b.tfm -or $p.requiredAssets -isnot [array] -or $p.dependencies -isnot [array]) { throw "Release policy identity drift: $($p.id)" }
 $ba=Canonical-Assets $b.requiredAssets $p.id; $pa=Canonical-Assets $p.requiredAssets $p.id
 $bd=Canonical-Dependencies $b.dependencies $p.id $true; $pd=Canonical-Dependencies $p.dependencies $p.id $false
 if ((Compare-Object $ba $pa -CaseSensitive) -or (Compare-Object $bd $pd -CaseSensitive)) { throw "Release policy assets or dependencies drift: $($p.id)" }
 $seen[$p.id]=$true
}
if($seen.Count -ne $expected.Count){throw 'Release policy inventory incomplete.'}
Write-Output "TaxStationPro approved inventory and policy match ($($seen.Count) projects)."
