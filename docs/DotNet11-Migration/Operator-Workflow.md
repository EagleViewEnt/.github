# EagleViewEnt .NET 11 Operator Workflow

## Check Baseline

From the standards checkout, run the source and catalog declaration gates against an explicit cohort workspace containing all six `<repository>-net11` directories:

```powershell
pwsh -NoProfile -File scripts\Test-Net11Cohort.ps1 -Workspace <workspace>
pwsh -NoProfile -File scripts\Test-Net11Catalog.ps1 -Workspace <workspace>
pwsh -NoProfile -File scripts\Test-Net11NegativeGates.ps1
```

For a single allowlisted repository, pass `-Repository EagleViewEnt/Utilities -RepositoryRoot <root>` to either gate. Missing roots and project or catalog inputs fail. The fixture suite tests the gates; it does not inspect a live cohort. Source and catalog declaration scans do not validate evaluated project frameworks, resolved package graphs, archive contents or runtime binaries. Run those checks separately.

The shared `dotnet-ci.yml` runs both declaration gates against the actual product checkout for the six allowlisted repositories and blocks their build if either fails. Other repositories are not included. The standards checkout is pinned to a specific immutable commit: when the catalog or gate changes, update that pin in the shared workflow in the same coordinated change. This gate is not an archive validator or permission to publish.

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

## Candidate Manifest and Release Boundary

The historical `New-Net11CandidateManifest.ps1` is not a release gate: it uses fixed commit identifiers and does not fail closed on every assembly metadata error. Do not publish from its output. Build and inspect every affected producer in dependency order, including customer, vendor and profile pack producers; resolve downstream projects against the exact upstream archive hashes. Verify package identity, assembly and reference metadata, source provenance, dependencies and static assets before recording final archive hashes. Publish only validated bytes, verify fresh production-feed downloads and stop on unexplained differences.

`Test-Net11ArchiveInventory.ps1` checks an explicitly supplied Utilities or Blazor policy against the catalog inventory, clean full-history source, nuspec identity and provenance, producer managed assembly versions in library, reference and runtime-library paths, required paths, internal dependency declarations, primary build-output hashes and any explicitly supplied upstream file hashes. Aside from the primary assembly, standard NuGet envelope and the three mandatory Authentication assets, every archive entry must appear in the policy's `requiredAssets`; unexpected static, native or managed assets fail. It writes a new manifest only after these checks pass. `Test-Net11ArchiveInventoryFixtures.ps1` exercises positive and negative synthetic archives, including Authentication static assets. This is a partial inventory gate: policy and build fingerprints must be independently established; it does not prove the build originated from the claimed checkout, independently determine all required assets, validate other managed assemblies against authoritative policy, inspect native assets, resolve dependency graphs, prove upstream hashes came from the production registry, or authorize publication.

`Test-Net11ManifestArtifacts.ps1` compares an expected manifest hash, producer, source commit, version, inventory, archive sizes and hashes against a supplied directory. The fixture suite exercises mismatched manifest hashes, commits, archive bytes and inventories. This comparison does not authenticate the manifest or bind the hashes to a trusted build, and the archive inventory manifest is not a release sign-off. Neither script is wired to a publication step; validation must be integrated with trusted provenance and the exact-byte publisher before the denial can be removed.

The shared `_package.yml` invokes an unconditional temporary publication block before its push step for the six recovery repositories. A matching tag cannot publish the cohort until the block is replaced by the complete, tested exact-artifact and graph release barrier. The block is intentionally not a successful release path. Publication is limited to version tag refs for all repositories; manually dispatching a branch containing `-v` does not publish. The guard checkout is pinned to an immutable commit and its six-denial and non-cohort fixtures run in standards CI. This protection only applies to callers using a revision that contains the guard; existing callers pinned elsewhere require separate review.

Preserve prior immutable package identities for excluded or released consumers. Application deployment and physical qualification require separate authorization.
