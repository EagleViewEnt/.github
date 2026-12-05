# EagleViewEnt Organization Workflows

Reusable build, test, package, and release workflows for EagleViewEnt .NET repositories.

## Quick start

Start with the [organization workflow template](workflow-templates/dotnet-ci.yml). In the consuming repository, save the caller as `.github/workflows/ci.yml` and set its .NET SDK version and package projects. Set `publish-packages: false` for applications that do not publish NuGet packages.

For repositories with a `.github/workflow-config.json`, use the [configuration guide](docs/WORKFLOW_CONFIG.md). Pin the shared workflow to a tested commit for a controlled rollout.

## Shared workflows and release policy

- [`dotnet-ci.yml`](.github/workflows/dotnet-ci.yml) is the supported CI entry point. [`reusable-dotnet-ci.yml`](.github/workflows/reusable-dotnet-ci.yml) retains the previous caller interface and forwards to it.
- Pull requests and branch pushes build and test the applicable projects. When packaging is enabled, CI can also upload package artifacts. Publishing to GitHub Packages requires an eligible version tag.
- Utilities, Blazor, and TaxStationPro publish through the validated release route on stable version-tag pushes. The generic package publishing guard remains in force for the six .NET 11 cohort repositories. [Operator workflow](docs/DotNet11-Migration/Operator-Workflow.md)
- Callers that still pin a previous shared workflow revision keep that revision's behavior. [Migration guide](docs/MIGRATION_GUIDE.md)

## Documentation

- [Shared workflow inputs, triggers, and authentication](docs/SHARED_WORKFLOWS.md)
- [Configuration file format](docs/WORKFLOW_CONFIG.md)
- [Package access and troubleshooting](docs/PACKAGE_ACCESS.md)
- [How the CI jobs fit together](docs/CENTRALIZED_CICD.md)

## :memo: License

Copyright (c) 2025 Eagle View Enterprises LLC. All rights reserved.
