# Workflow Configuration Guide

Use `.github/workflow-config.json` to keep build and package settings with the consuming repository.

## Example

```json
{
  "workflow": {
    "dotnet-version": "11.0.x",
    "build-configuration": "Release",
    "run-tests": true,
    "enable-code-coverage": false
  },
  "packages": {
    "publish": true,
    "auto-discover": true,
    "discovery": {
      "search-pattern": "src/*.csproj",
      "property-filter": "IsPackable",
      "exclude-patterns": ["Tests", "Samples"]
    }
  },
  "authentication": {
    "org-name": "EagleViewEnt"
  }
}
```

The discovery step recursively searches for the configured project pattern, excludes paths containing the configured strings, and uses MSBuild to evaluate the named property. With `auto-discover: false`, the ordinary package job receives an empty project list. For an explicit list of package projects, use inline inputs. [Shared workflow inputs](SHARED_WORKFLOWS.md#caller-inputs)

## Call the workflow

```yaml
jobs:
  ci:
    uses: EagleViewEnt/.github/.github/workflows/dotnet-ci.yml@main
    with:
      config-file: '.github/workflow-config.json'
      runner-os: windows-latest
    secrets: inherit
```

When `config-file` is supplied, the workflow reads the build, test, and package settings from that file. To vary them by workflow, point each caller to its own configuration file or use inline settings without `config-file`. The `runner-os` input still applies to ordinary build and package jobs in either mode.

The workflow reads the fields shown in the example. Configure additional package sources in NuGet configuration and manage package visibility and repository access in GitHub Packages. [Package access](PACKAGE_ACCESS.md)

## Check a configuration change

1. Parse the file with `Get-Content .github/workflow-config.json -Raw | ConvertFrom-Json`.
2. Confirm that the configuration path is relative to the repository checkout, and that the SDK and build configuration match the product.
3. Run a caller PR and verify test settings and the discovered package projects in its workflow summary.
4. For a publishing repository, check tag triggers and release routing separately. [Operator workflow](DotNet11-Migration/Operator-Workflow.md)
