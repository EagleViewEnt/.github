# Shared GitHub Actions Workflows

Use [`dotnet-ci.yml`](dotnet-ci.yml) for new consumers. [`reusable-dotnet-ci.yml`](reusable-dotnet-ci.yml) forwards existing callers to the same CI and release policy.

The underscore-prefixed workflows implement individual jobs. [Caller instructions](../../docs/SHARED_WORKFLOWS.md) · [Release operator workflow](../../docs/DotNet11-Migration/Operator-Workflow.md)
