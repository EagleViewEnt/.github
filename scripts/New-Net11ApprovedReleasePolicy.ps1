<#
.SYNOPSIS
Creates a strict archive policy from the reviewed release inventory and trusted build evidence.
.DESCRIPTION
EvaluationPath is JSON produced independently by the trusted same-checkout release build:
{ schemaVersion: 1, producer, sourceCommit, version, assemblyVersion, fileVersion,
  informationalVersion, packages: [{ id, tfm, buildPath, assetsPath, dependencies:
  [{ tfm, id, version }] }], upstream: [{ id, sha256 }] }.
Paths are relative to BuildRoot. Each assetsPath identifies that project's restore
project.assets.json; buildPath identifies its Release DLL. Dependencies are evaluated
package dependency declarations, not archive contents; upstream hashes must be
independently approved, not merely calculated from untrusted input. Empty lists must
be present. Version and assembly properties must be the evaluated values used before
compilation, consistent with restore, build and pack. Retain the same evidence and
archives and run Test-Net11ArchiveInventory.ps1 with this policy before publication.
This script validates consistency, not the authenticity of supplied evidence, the
authorized tag/ref, source graph, remote upstream, or publication authorization.
The caller must establish these separately in a trusted, clean build workflow.
#>
[CmdletBinding()]
param(
	[Parameter(Mandatory)][ValidateSet('Utilities','Blazor')][string]$Producer,
	[Parameter(Mandatory)][string]$RepositoryRoot,
	[Parameter(Mandatory)][string]$BuildRoot,
	[Parameter(Mandatory)][string]$EvaluationPath,
	[Parameter(Mandatory)][string]$OutputPolicy,
	[string]$UpstreamDirectory
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Reflection.Metadata

# Fixed approved inventories from the validated 2026-11-29 release policies. Changes
# to assets or dependency shape require a separately reviewed change to this baseline.
$baseline = @'
{
  "Utilities": [
    {
      "id": "EagleViewEnt.Utilities.Core",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.Core.dll",
        "lib/net11.0/EagleViewEnt.Utilities.Core.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.Core.xml",
        "README.md"
      ],
      "dependencies": []
    },
    {
      "id": "EagleViewEnt.Utilities.EFCore",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.EFCore.dll",
        "lib/net11.0/EagleViewEnt.Utilities.EFCore.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.EFCore.xml",
        "README.md"
      ],
      "dependencies": [
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Core"
        },
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Financial"
        },
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Serialization.Json"
        }
      ]
    },
    {
      "id": "EagleViewEnt.Utilities.Encryption",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.Encryption.dll",
        "lib/net11.0/EagleViewEnt.Utilities.Encryption.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.Encryption.xml",
        "README.md"
      ],
      "dependencies": []
    },
    {
      "id": "EagleViewEnt.Utilities.External",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.External.dll",
        "lib/net11.0/EagleViewEnt.Utilities.External.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.External.xml",
        "README.md"
      ],
      "dependencies": [
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Core"
        },
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Serialization.Json"
        }
      ]
    },
    {
      "id": "EagleViewEnt.Utilities.Financial",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.Financial.dll",
        "lib/net11.0/EagleViewEnt.Utilities.Financial.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.Financial.xml",
        "README.md"
      ],
      "dependencies": [
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Core"
        },
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Encryption"
        }
      ]
    },
    {
      "id": "EagleViewEnt.Utilities.IO.Core",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.IO.Core.dll",
        "lib/net11.0/EagleViewEnt.Utilities.IO.Core.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.IO.Core.xml",
        "README.md"
      ],
      "dependencies": []
    },
    {
      "id": "EagleViewEnt.Utilities.IO.Infrastructure",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.IO.Infrastructure.dll",
        "lib/net11.0/EagleViewEnt.Utilities.IO.Infrastructure.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.IO.Infrastructure.xml",
        "README.md"
      ],
      "dependencies": [
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.IO.Core"
        }
      ]
    },
    {
      "id": "EagleViewEnt.Utilities.Localization",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.Localization.dll",
        "lib/net11.0/EagleViewEnt.Utilities.Localization.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.Localization.xml",
        "README.md"
      ],
      "dependencies": []
    },
    {
      "id": "EagleViewEnt.Utilities.Logging",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.Logging.dll",
        "lib/net11.0/EagleViewEnt.Utilities.Logging.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.Logging.xml",
        "README.md"
      ],
      "dependencies": []
    },
    {
      "id": "EagleViewEnt.Utilities.Mapping",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.Mapping.dll",
        "lib/net11.0/EagleViewEnt.Utilities.Mapping.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.Mapping.xml",
        "README.md"
      ],
      "dependencies": [
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Core"
        },
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Serialization.Json"
        }
      ]
    },
    {
      "id": "EagleViewEnt.Utilities.Media",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.Media.dll",
        "lib/net11.0/EagleViewEnt.Utilities.Media.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.Media.xml",
        "README.md"
      ],
      "dependencies": [
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Core"
        }
      ]
    },
    {
      "id": "EagleViewEnt.Utilities.Security",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.Security.dll",
        "lib/net11.0/EagleViewEnt.Utilities.Security.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.Security.xml"
      ],
      "dependencies": []
    },
    {
      "id": "EagleViewEnt.Utilities.Serialization.Json",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.Serialization.Json.dll",
        "lib/net11.0/EagleViewEnt.Utilities.Serialization.Json.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.Serialization.Json.xml",
        "README.md"
      ],
      "dependencies": [
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Core"
        }
      ]
    },
    {
      "id": "EagleViewEnt.Utilities.Serialization.Xml",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.Serialization.Xml.dll",
        "lib/net11.0/EagleViewEnt.Utilities.Serialization.Xml.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.Serialization.Xml.xml",
        "README.md"
      ],
      "dependencies": [
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.EFCore"
        }
      ]
    },
    {
      "id": "EagleViewEnt.Utilities.Testing",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.Testing.dll",
        "lib/net11.0/EagleViewEnt.Utilities.Testing.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.Testing.xml",
        "README.md"
      ],
      "dependencies": []
    },
    {
      "id": "EagleViewEnt.Utilities.Websockets",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Utilities.Websockets.dll",
        "lib/net11.0/EagleViewEnt.Utilities.Websockets.pdb",
        "lib/net11.0/EagleViewEnt.Utilities.Websockets.xml",
        "README.md"
      ],
      "dependencies": [
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Core"
        },
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Logging"
        },
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Serialization.Json"
        }
      ]
    },
    {
      "id": "EagleViewEnt.Utilities.Windows",
      "tfm": "net11.0-windows7.0",
      "requiredAssets": [
        "lib/net11.0-windows7.0/EagleViewEnt.Utilities.Windows.dll",
        "lib/net11.0-windows7.0/EagleViewEnt.Utilities.Windows.pdb",
        "lib/net11.0-windows7.0/EagleViewEnt.Utilities.Windows.xml",
        "README.md"
      ],
      "dependencies": [
        {
          "tfm": "net11.0-windows7.0",
          "id": "EagleViewEnt.Utilities.Core"
        },
        {
          "tfm": "net11.0-windows7.0",
          "id": "EagleViewEnt.Utilities.Logging"
        }
      ]
    }
  ],
  "Blazor": [
    {
      "id": "EagleViewEnt.Blazor.Authentication",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Blazor.Authentication.dll",
        "lib/net11.0/EagleViewEnt.Blazor.Authentication.xml",
        "README.md",
        "CHANGELOG.md",
        "QUICKSTART.md",
        "docs/CONTRIBUTING.md",
        "docs/GETTING-STARTED.md",
        "docs/MIGRATION-HISTORY-IN-AUTH-SCHEMA.md",
        "docs/MIGRATIONS-FIXED-SCHEMA-SEPARATION.md",
        "docs/ROUTING-TROUBLESHOOTING.md",
        "docs/SCHEMA-SEPARATION-GUIDE.md",
        "staticwebassets/background.png",
        "staticwebassets/exampleJsInterop.js",
        "staticwebassets/js/auth-login.js",
        "staticwebassets/scss/_admin-users.scss",
        "staticwebassets/scss/_auth-base.scss",
        "staticwebassets/scss/_auth-dialog.scss",
        "staticwebassets/scss/_authentication-layout.scss",
        "staticwebassets/scss/_error-summary.scss",
        "staticwebassets/scss/_evui-layers.scss",
        "staticwebassets/scss/_forgot-password.scss",
        "staticwebassets/scss/_loading-button.scss",
        "staticwebassets/scss/_login.scss",
        "staticwebassets/scss/_register.scss",
        "staticwebassets/scss/_user-profile.scss",
        "staticwebassets/scss/authentication.css",
        "staticwebassets/scss/authentication.min.css",
        "staticwebassets/scss/authentication.scss",
        "build/EagleViewEnt.Blazor.Authentication.PackageAssets.json",
        "build/Microsoft.AspNetCore.StaticWebAssets.targets",
        "build/EagleViewEnt.Blazor.Authentication.targets",
        "buildMultiTargeting/EagleViewEnt.Blazor.Authentication.targets",
        "buildTransitive/EagleViewEnt.Blazor.Authentication.targets"
      ],
      "dependencies": [
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Blazor.UI"
        },
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Core"
        },
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Logging"
        },
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Blazor.RazorComponents"
        }
      ]
    },
    {
      "id": "EagleViewEnt.Blazor.JSInterop",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Blazor.JSInterop.dll",
        "lib/net11.0/EagleViewEnt.Blazor.JSInterop.xml",
        "README.md",
        "CHANGELOG.md"
      ],
      "dependencies": []
    },
    {
      "id": "EagleViewEnt.Blazor.RazorComponents",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Blazor.RazorComponents.dll",
        "lib/net11.0/EagleViewEnt.Blazor.RazorComponents.xml",
        "README.md",
        "CHANGELOG.md",
        "staticwebassets/EagleViewEnt.Blazor.RazorComponents.4k44n3q89o.bundle.scp.css",
        "staticwebassets/assets/img/background.png",
        "staticwebassets/assets/js/razor-component.js",
        "staticwebassets/assets/js/tab-panel.js",
        "staticwebassets/scss/carousel.css",
        "staticwebassets/scss/carousel.min.css",
        "staticwebassets/scss/dialog.css",
        "staticwebassets/scss/dialog.min.css",
        "staticwebassets/scss/radio-btn.css",
        "staticwebassets/scss/radio-btn.min.css",
        "staticwebassets/scss/razor-components-all.css",
        "staticwebassets/scss/razor-components-all.min.css",
        "staticwebassets/scss/tab-panel.css",
        "staticwebassets/scss/tab-panel.min.css",
        "build/EagleViewEnt.Blazor.RazorComponents.PackageAssets.json",
        "build/Microsoft.AspNetCore.StaticWebAssets.targets",
        "build/EagleViewEnt.Blazor.RazorComponents.targets",
        "buildMultiTargeting/EagleViewEnt.Blazor.RazorComponents.targets",
        "buildTransitive/EagleViewEnt.Blazor.RazorComponents.targets"
      ],
      "dependencies": [
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Blazor.UI"
        },
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Core"
        },
        {
          "tfm": "net11.0",
          "id": "EagleViewEnt.Utilities.Logging"
        }
      ]
    },
    {
      "id": "EagleViewEnt.Blazor.UI",
      "tfm": "net11.0",
      "requiredAssets": [
        "lib/net11.0/EagleViewEnt.Blazor.UI.dll",
        "lib/net11.0/EagleViewEnt.Blazor.UI.xml",
        "README.md",
        "CHANGELOG.md",
        "staticwebassets/assets/textures/dark-marble.png",
        "staticwebassets/assets/textures/light-marble.png",
        "staticwebassets/scss/blazor-ui-core.css",
        "staticwebassets/scss/blazor-ui-core.min.css",
        "staticwebassets/scss/themes/bluestone.css",
        "staticwebassets/scss/themes/bluestone.min.css",
        "staticwebassets/scss/themes/foundry.css",
        "staticwebassets/scss/themes/foundry.min.css",
        "staticwebassets/scss/themes/glass.css",
        "staticwebassets/scss/themes/glass.min.css",
        "staticwebassets/scss/themes/marble.css",
        "staticwebassets/scss/themes/marble.min.css",
        "staticwebassets/scss/themes/phosphor.css",
        "staticwebassets/scss/themes/phosphor.min.css",
        "build/EagleViewEnt.Blazor.UI.PackageAssets.json",
        "build/Microsoft.AspNetCore.StaticWebAssets.targets",
        "build/EagleViewEnt.Blazor.UI.targets",
        "buildMultiTargeting/EagleViewEnt.Blazor.UI.targets",
        "buildTransitive/EagleViewEnt.Blazor.UI.targets"
      ],
      "dependencies": []
    }
  ]
}
'@ | ConvertFrom-Json -AsHashtable

function RequiredString([object]$Value, [string]$Name) {
	if ($Value -isnot [string] -or [string]::IsNullOrWhiteSpace($Value)) { throw "Missing or invalid $Name" }
	return $Value
}
function UnderRoot([string]$Root, [string]$Path) {
	if ([IO.Path]::IsPathRooted($Path)) { throw "Expected relative build evidence path: $Path" }
	$prefix = [IO.Path]::GetFullPath($Root).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
	$full = [IO.Path]::GetFullPath((Join-Path $prefix $Path))
	$comparison = if ([OperatingSystem]::IsWindows()) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
	if (-not $full.StartsWith($prefix, $comparison) -or -not (Test-Path -LiteralPath $full -PathType Leaf)) { throw "Missing or out-of-root build evidence: $Path" }
	return $full
}
function ReadAssembly([string]$Path) {
	$stream = [IO.File]::OpenRead($Path)
	try {
		$pe = [System.Reflection.PortableExecutable.PEReader]::new($stream)
		try {
			if (-not $pe.HasMetadata) { throw "Not a managed assembly: $Path" }
			$reader = [System.Reflection.Metadata.PEReaderExtensions]::GetMetadataReader($pe)
			if (-not $reader.IsAssembly) { throw "Not an assembly: $Path" }
			$def = $reader.GetAssemblyDefinition()
			$attrs = @{}
			foreach ($handle in $def.GetCustomAttributes()) {
				$attribute = $reader.GetCustomAttribute($handle)
				if ($attribute.Constructor.Kind -ne 'MemberReference') { continue }
				$constructor = $reader.GetMemberReference([System.Reflection.Metadata.MemberReferenceHandle]$attribute.Constructor)
				if ($constructor.Parent.Kind -ne 'TypeReference') { continue }
				$type = $reader.GetTypeReference([System.Reflection.Metadata.TypeReferenceHandle]$constructor.Parent)
				if ($reader.GetString($type.Namespace) -ne 'System.Reflection') { continue }
				$name = $reader.GetString($type.Name)
				if ($name -notin @('AssemblyFileVersionAttribute','AssemblyInformationalVersionAttribute')) { continue }
				if ($attrs.ContainsKey($name)) { throw "Duplicate assembly attribute in $Path" }
				$blob = $reader.GetBlobReader($attribute.Value)
				if ($blob.ReadUInt16() -ne 1) { throw "Invalid assembly attribute in $Path" }
				$attrs[$name] = $blob.ReadSerializedString()
			}
			return @{ name=$reader.GetString($def.Name); version=$def.Version.ToString(); file=$attrs['AssemblyFileVersionAttribute']; informational=$attrs['AssemblyInformationalVersionAttribute'] }
		} finally { $pe.Dispose() }
	} finally { $stream.Dispose() }
}

if (Test-Path -LiteralPath $OutputPolicy) { throw "Policy output already exists: $OutputPolicy" }
if (-not (Test-Path -LiteralPath (Split-Path -Parent ([IO.Path]::GetFullPath($OutputPolicy))) -PathType Container)) { throw 'Policy output parent does not exist.' }
if (-not (Test-Path -LiteralPath $RepositoryRoot -PathType Container) -or -not (Test-Path -LiteralPath $BuildRoot -PathType Container)) { throw 'Missing repository or build root.' }
$head = & git -C $RepositoryRoot rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $head -notmatch '^[0-9a-f]{40}$') { throw 'Cannot determine source commit.' }
$shallow = & git -C $RepositoryRoot rev-parse --is-shallow-repository
if ($LASTEXITCODE -ne 0 -or $shallow -ne 'false') { throw 'Complete repository history is required.' }
$status = @(& git -C $RepositoryRoot status --porcelain=v1 --untracked-files=normal)
if ($LASTEXITCODE -ne 0 -or $status.Count -ne 0) { throw 'Source checkout must be clean.' }
$e = Get-Content -Raw -LiteralPath $EvaluationPath | ConvertFrom-Json -AsHashtable
if ($e.schemaVersion -ne 1 -or $e.producer -ne $Producer -or $e.sourceCommit -cne $head) { throw 'Evaluation scope or source commit mismatch.' }
$version = RequiredString $e.version 'version'
$assemblyVersion = RequiredString $e.assemblyVersion 'assemblyVersion'
$fileVersion = RequiredString $e.fileVersion 'fileVersion'
$informationalVersion = RequiredString $e.informationalVersion 'informationalVersion'
if ($version -notmatch '^\d+\.\d+\.\d+(?:\.\d+)?(?:-[0-9A-Za-z.-]+)?$') { throw 'Invalid release version.' }
$expected = @($baseline[$Producer])
$catalog = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\configuration\package-catalog-net11.json') | ConvertFrom-Json -AsHashtable
$catalogIds = @($catalog.packageVersions.Keys | Where-Object { $_ -like "EagleViewEnt.$Producer.*" } | Sort-Object)
if (Compare-Object $catalogIds @($expected.id | Sort-Object)) { throw 'Approved baseline differs from catalog inventory.' }
$inputs = @{}
foreach ($item in @($e.packages)) {
	$id = RequiredString $item.id 'package id'
	if ($inputs.ContainsKey($id) -or $id -notin $catalogIds) { throw "Unexpected or duplicate evaluated package: $id" }
	$inputs[$id] = $item
}
if ($inputs.Count -ne $expected.Count) { throw 'Incomplete evaluated package inventory.' }
$external = @{}
$records = @()
foreach ($approved in $expected) {
	$id = $approved.id
	$item = $inputs[$id]
	if ($item.tfm -cne $approved.tfm) { throw "Evaluated TFM drift for $id" }
	$buildPath = RequiredString $item.buildPath "$id buildPath"
	$dll = UnderRoot $BuildRoot $buildPath
	if ([IO.Path]::GetFileName($dll) -cne "$id.dll") { throw "Unexpected build output name for $id" }
	$metadata = ReadAssembly $dll
	if ($metadata.name -cne $id -or $metadata.version -cne $assemblyVersion -or $metadata.file -cne $fileVersion -or $metadata.informational -cne $informationalVersion) { throw "Compiled assembly metadata differs from evaluated release properties for $id" }
	$assetsPath = RequiredString $item.assetsPath "$id assetsPath"
	$assets = Get-Content -Raw -LiteralPath (UnderRoot $BuildRoot $assetsPath) | ConvertFrom-Json -AsHashtable
	$restoreTfm = $approved.tfm
	if ($restoreTfm -ceq 'net11.0-windows7.0' -and -not $assets.targets.ContainsKey($restoreTfm)) { $restoreTfm = 'net11.0-windows' }
	if ($assets.project.restore.projectName -cne $id -or -not $assets.targets.ContainsKey($restoreTfm)) { throw "Restore evidence identity or TFM mismatch for $id" }
	if ($assets.project.version -cne $version) { throw "Restore and release versions differ for $id" }
	$target = $assets.targets[$restoreTfm]
	$actual = @{}
	foreach ($dep in @($item.dependencies)) {
		$depId = RequiredString $dep.id "$id dependency id"
		$depTfm = RequiredString $dep.tfm "$id dependency tfm"
		$depVersion = RequiredString $dep.version "$id dependency version"
		$key = "$depTfm|$depId"
		if ($actual.ContainsKey($key)) { throw "Duplicate dependency for ${id}: $key" }
		if (-not $target.ContainsKey("$depId/$depVersion")) { throw "Dependency not present at evaluated version in restore evidence for ${id}: $depId/$depVersion" }
		if ($depId -like "EagleViewEnt.$Producer.*" -and $depVersion -cne $version) { throw "Sibling dependency version differs from release version for ${id}: $depId" }
		if ($depId -notlike "EagleViewEnt.$Producer.*") {
			if ($external.ContainsKey($depId) -and $external[$depId] -cne $depVersion) { throw "Conflicting upstream versions: $depId" }
			$external[$depId] = $depVersion
		}
		$actual[$key] = [ordered]@{ tfm=$depTfm; id=$depId; version=$depVersion }
	}
	$shape = @($approved.dependencies | ForEach-Object { "$($_.tfm)|$($_.id)" } | Sort-Object)
	if (Compare-Object $shape @($actual.Keys | Sort-Object)) { throw "Unapproved dependency shape drift for $id" }
	$records += [ordered]@{ id=$id; tfm=$approved.tfm; requiredAssets=@($approved.requiredAssets); buildPath=$buildPath; buildSha256=(Get-FileHash -LiteralPath $dll -Algorithm SHA256).Hash; dependencies=@($actual.Values | Sort-Object id) }
}
$upstream = @()
$upstreamById = @{}
foreach ($u in @($e.upstream)) {
	$id = RequiredString $u.id 'upstream id'
	$hash = RequiredString $u.sha256 'upstream sha256'
	if ($upstreamById.ContainsKey($id) -or -not $external.ContainsKey($id) -or $hash -notmatch '^[0-9a-fA-F]{64}$') { throw "Invalid or unexpected upstream record: $id" }
	$name = "$id.$($external[$id]).nupkg"
	if ([string]::IsNullOrWhiteSpace($UpstreamDirectory) -or -not (Test-Path -LiteralPath (Join-Path $UpstreamDirectory $name) -PathType Leaf)) { throw "Missing approved upstream archive: $name" }
	if ((Get-FileHash -LiteralPath (Join-Path $UpstreamDirectory $name) -Algorithm SHA256).Hash -ne $hash) { throw "Upstream digest mismatch: $name" }
	$upstreamById[$id] = $true
	$upstream += [ordered]@{file=$name; sha256=$hash.ToUpperInvariant()}
}
if ($upstreamById.Count -ne $external.Count) { throw 'Incomplete approved upstream digest inventory.' }
$policy = [ordered]@{ schemaVersion=1; producer=$Producer; version=$version; sourceCommit=$head; repositoryUrl="https://github.com/EagleViewEnt/$Producer"; assemblyVersion=$assemblyVersion; fileVersion=$fileVersion; informationalVersion=$informationalVersion; packages=$records; upstream=$upstream }
[IO.File]::WriteAllText([IO.Path]::GetFullPath($OutputPolicy), ($policy | ConvertTo-Json -Depth 20), [Text.UTF8Encoding]::new($false))
Write-Output "Policy created from approved $Producer baseline: $OutputPolicy"
Write-Output 'Evaluation and restore/build evidence must come from the trusted, same-source release build; this tool does not authorize publishing.'
