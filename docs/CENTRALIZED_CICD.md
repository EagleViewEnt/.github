# Centralized CI and Package Authentication

The organization repository owns the reusable workflows and the authentication action. A product repository owns the event triggers, workflow pin, settings, and token permissions for its caller.

## Job flow

1. The workflow selects a full or incremental build. Incremental pushes compare the full push range. Shared build files and unavailable comparison history select a full build.
2. Setup reads the caller settings and discovers package projects in configuration-file mode. The .NET 11 declaration checks run against the cohort product checkout.
3. Build and test share a runner. The job restores the solution for a full build or the selected project graphs for an incremental build.
4. When packaging is enabled, ordinary runs can upload package artifacts. Eligible version tags use the applicable publication route. Utilities, Blazor, and TaxStationPro have a separate validated release workflow.
5. The summary records build mode and job status.

## Authentication

The [authentication action](../.github/actions/authenticate-github-packages/action.yml) prefers an available organization package-read token for private dependencies and falls back to the run token. The publish step uses the run token for the producing repository. GitHub Package permissions are managed separately. [Package access](PACKAGE_ACCESS.md)

## Validation

The [workflow validation job](../.github/workflows/validate-workflows.yml) checks workflow and starter-template contracts and runs CI and release-routing fixtures. The [standards job](../.github/workflows/net11-standards.yml) exercises the cohort declaration gate and the publication block.

- [Caller examples and supported inputs](SHARED_WORKFLOWS.md)
- [Configuring a consumer](WORKFLOW_CONFIG.md)
- [Changing a consumer's workflow pin](MIGRATION_GUIDE.md)
- [Operating the .NET 11 release route](DotNet11-Migration/Operator-Workflow.md)
