# EagleViewEnt .NET 11 Operator Workflow

## Check Baseline

```powershell
cd D:\Development\<repository>
pwsh -NoProfile -ExecutionPolicy Bypass -File D:\Development\_scratch\.github-net11\scripts\Test-Net11Cohort.ps1
pwsh -NoProfile -ExecutionPolicy Bypass -File D:\Development\_scratch\.github-net11\scripts\Test-Net11NegativeGates.ps1
pwsh -NoProfile -ExecutionPolicy Bypass -File D:\Development\_scratch\.github-net11\scripts\Sync-Net11PackageCatalog.ps1 -Mode check
```

## Preview Package Update

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File D:\Development\_scratch\.github-net11\scripts\Sync-Net11PackageCatalog.ps1 -Mode dry-run
```

## Apply Reversible Update

1) Create an isolated worktree.
2) Apply the approved catalog revision:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File D:\Development\_scratch\.github-net11\scripts\Sync-Net11PackageCatalog.ps1 -Mode apply
```

3) Restore and build affected producers.
4) Pack immutable candidate identities.
5) Restore and build affected consumers.
6) Run automated tests and vulnerability audits.
7) Restore baseline files and retain command/log evidence.

## Vulnerability Audit

```powershell
dotnet restore <solution-or-project> --configfile D:\Development\_scratch\candidate-net11-NuGet.Config
dotnet package list --project <solution-or-project> --configfile D:\Development\_scratch\candidate-net11-NuGet.Config --no-restore --vulnerable --include-transitive --format json
```

## Candidate Manifest

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File D:\Development\_scratch\.github-net11\scripts\New-Net11CandidateManifest.ps1
```

## Release Boundary

Candidate verification does not authorize production publication, push, merge or deployment. Preserve prior package identities for excluded or released consumers.
