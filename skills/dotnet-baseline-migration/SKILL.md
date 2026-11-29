# dotnet-baseline-migration

## Purpose

Maintain the EagleViewEnt .NET 11 package and framework baseline for the allowlisted repository cohort.

## Scope

- In scope: EagleViewEnt/Utilities, EagleViewEnt/Hardware, EagleViewEnt/Blazor, EagleViewEnt/TaxStationPro, EagleViewEnt/MedShelf, EagleViewEnt/GoFishAnglers.
- Supporting: EagleViewEnt/.github, EagleViewEnt/Shared, EagleViewEnt/repository-template-dotnet.
- Excluded: EagleViewEnt/WiseCrow, EagleViewEnt/MyGovBill, EagleViewEnt/CSharp.

## Workflow

1) Run the positive cohort gate:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/Test-Net11Cohort.ps1
```

2) Run the negative protection gate:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/Test-Net11NegativeGates.ps1
```

3) Preview catalog drift:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/Sync-Net11PackageCatalog.ps1 -Mode dry-run
```

4) Verify catalog consistency:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/Sync-Net11PackageCatalog.ps1 -Mode check
```

5) Apply an approved catalog revision only in an isolated worktree:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/Sync-Net11PackageCatalog.ps1 -Mode apply
```

6) Restore, build, test, pack and audit affected repositories in producer/consumer order. Use an isolated package cache and no production feed.

7) Restore demonstration changes after verification and commit evidence.

## Drift Rules

- Fail on net10.0 project literals in allowlisted repositories.
- Fail on `<VersionOverride>` in allowlisted CPM files.
- Fail when an allowlisted package is pinned outside the authoritative catalog.
- Fail on exclusions containing migration global.json or project changes.
- Preserve repository-specific package entries and target-specific conditions.
- Preserve exact approved Roslyn netstandard2.0 exceptions.
- Do not create a net48 permanent exception.

## Vulnerability Remediation

1) Change the authoritative catalog once.
2) Synchronize allowlisted CPM files.
3) Rebuild affected internal producers in dependency order.
4) Use immutable candidate package identities.
5) Restore consumers with explicit source mapping and isolated cache.
6) Rebuild, test and run direct/transitive audits.
7) Produce hashes and nuspec/consumer graph evidence.

Production publication, push, merge and deployment require separate authorization.
