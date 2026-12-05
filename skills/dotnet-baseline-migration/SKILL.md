---
name: dotnet-baseline-migration
description: Check or update the EagleViewEnt .NET 11 framework and package baseline for its six allowlisted repositories.
---

# dotnet-baseline-migration

## Purpose

Maintain the EagleViewEnt .NET 11 package and framework baseline for the allowlisted repository cohort.

## Scope

- In scope: EagleViewEnt/Utilities, EagleViewEnt/Hardware, EagleViewEnt/Blazor, EagleViewEnt/TaxStationPro, EagleViewEnt/MedShelf, EagleViewEnt/GoFishAnglers.
- Supporting: EagleViewEnt/.github, EagleViewEnt/Shared, EagleViewEnt/repository-template-dotnet.
- Excluded: EagleViewEnt/WiseCrow, EagleViewEnt/MyGovBill, EagleViewEnt/CSharp and EagleViewEnt/Documents.

## Workflow

Run source and catalog checks in full-cohort scope with `-Workspace <workspace>` containing all six `<repository>-net11` directories, or in repository scope with `-Repository EagleViewEnt/Utilities -RepositoryRoot <root>`. Missing inputs fail. The fixture suite exercises the gate logic; it does not verify a live cohort.

1) Run the positive cohort source gate:

```powershell
$cohortWorkspace = 'D:\path\to\cohort-worktrees'
pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/Test-Net11Cohort.ps1 -Workspace $cohortWorkspace
```

2) Run the negative protection gate:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/Test-Net11NegativeGates.ps1
```

3) Preview catalog drift:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/Sync-Net11PackageCatalog.ps1 -Mode dry-run -Workspace $cohortWorkspace
```

4) Verify catalog declarations:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/Test-Net11Catalog.ps1 -Workspace $cohortWorkspace
```

This evaluates the central package file independently; project-specific evaluation and the resolved dependency graph require separate checks.

5) Apply an approved catalog revision only to the explicit cohort workspace containing the isolated product worktrees:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/Sync-Net11PackageCatalog.ps1 -Mode apply -Workspace $cohortWorkspace
```

6) Restore, build, test, pack and audit affected repositories in producer/consumer order. Use an isolated package cache and no production feed.

7) Restore demonstration changes after verification and commit evidence.

## Drift Rules

- Source scans reject `VersionOverride` metadata in every project. The exact approved Roslyn project has a `netstandard2.0` target-framework exception.
- Catalog scans reject mismatched or duplicate evaluated central package entries and missing required inputs.
- Excluded repositories cannot be selected as migration targets; the gate does not inspect or alter them.
- These scans do not prove evaluated project frameworks, resolved dependency graphs or package contents; validate those separately.
- Preserve repository-specific package entries and target-specific conditions. Do not create a net48 permanent exception.

## Vulnerability Remediation

1) Change the authoritative catalog once.
2) Synchronize allowlisted CPM files.
3) Rebuild affected internal producers in dependency order.
4) Use immutable candidate package identities.
5) Restore consumers with explicit source mapping and isolated cache.
6) Rebuild, test and run direct/transitive audits.
7) Produce hashes and nuspec/consumer graph evidence.

Production publication, push, merge and deployment require separate authorization. Follow the [operator workflow](../../docs/DotNet11-Migration/Operator-Workflow.md#candidate-manifest-and-release-boundary) for the shared release gates.
