# Migrating to Shared .NET CI

## Move to the supported caller

1. Record the current workflow ref, SDK, build and test settings, package projects, permissions, and publication triggers.
2. Point the caller to `EagleViewEnt/.github/.github/workflows/dotnet-ci.yml@<tested-ref>`. The previous `reusable-dotnet-ci.yml` path still forwards to shared CI for callers that need its original input interface.
3. Use the supported [inline inputs](SHARED_WORKFLOWS.md#caller-inputs) or pass `config-file: '.github/workflow-config.json'` and move the settings into the [configuration file](WORKFLOW_CONFIG.md). Remove obsolete `package-access-config` and keep any required package grants in GitHub Packages. [Package access](PACKAGE_ACCESS.md)
4. Set `runner-os: ubuntu-latest` if a repository intentionally moves from the old Linux workflow to the canonical workflow and can build and test on Linux. The canonical default is Windows.
5. Update publishing callers that previously relied on a push to `main`. Add the supported tag trigger and preserve the required package permissions. For the .NET 11 cohort, follow the [operator workflow](DotNet11-Migration/Operator-Workflow.md).

## Validate and roll out

- Run a PR against the tested workflow pin. Confirm restore, build, test selection, coverage settings, and the expected package artifact inventory.
- Check tag routing without publishing by using the release-routing fixtures or the cohort mock release workflow where configured.
- Promote the tested pin to each consuming repository after its checks pass. A repository pinned to an older revision continues using that revision's behavior.

Keep the prior caller configuration available during rollout. If a migration fails, review the earlier caller and publication policy before rolling back a pin, especially in a publishing repository.
