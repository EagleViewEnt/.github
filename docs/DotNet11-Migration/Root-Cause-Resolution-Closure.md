# EagleViewEnt .NET 11 — Root-Cause Resolution and Closure

## Status

- Development closure: complete for source, candidate and applicable automated migration verification.
- Production release: not authorized.
- Deployment: not authorized.
- Physical hardware, kiosk OS/build and installer qualification: separate deployment prerequisites.

## Resolved Root Cause

- The 15 assembly-load Hardware failures were stale/mixed candidate output in test hosts, not a required AssemblyVersion change.
- Utilities preserve the established AssemblyVersion 3.0.0.0 policy.
- Final candidates use stable package identities 3.0.1.3 and 6.0.6.3 with internally consistent 3.0.0.0 assembly identities.
- A clean restore/build/candidate graph removed the missing Encryption assembly and stale type-loading failures.
- Final full Hardware run: 2441 total, 2441 succeeded, 0 failed, 0 skipped.
- Clean-clone Hardware run: 2441 total, 2441 succeeded, 0 failed, 0 skipped.

## Hardware Closure

- Native evidence download: 3/3 passed; JSException propagates explicitly and JSDisconnectedException remains circuit-safe.
- 13 simulated bill acceptor tests: 15/15 passed with the two SimulationRuntime tests in the same focused reproduction.
- Hosting registration: 8/8 passed after request-application-shutdown behavior was preserved for DI-hosted faults.
- SandboxHub: 20/20 passed.
- Architecture boundary: 4/4 passed after the stale net10.0 artifact path was changed to net11.0.
- JUnit artifact: D:\Development\_scratch\hardware-test-results-resolved\hardware-junit-resolved.xml

## TaxStationPro Closure

- 23 test projects executed: 2231 total, 2222 succeeded, 9 skipped, 0 failed.
- Key source fixes:
  - linked-worktree `.git` file/directory repository-root discovery in style tests;
  - decimal-safe test data and exact decimal assertions;
  - exact SmartEnum denomination fixtures.
- Vulnerability audit: explicit restore plus project and solution `--no-restore` package-list audits succeeded; no vulnerable resolved packages reported.
- Clean-clone representative Cash Core suite: 193/193 passed.

## MedShelf Closure

- Domain: 127 passed.
- Application: 1 passed.
- API: 20 passed.
- Web: 55 passed.
- Total: 203 passed, 0 failed, 0 skipped.
- Clean-clone Domain suite: 127 passed.

## Utilities Closure

- Windows: 48 passed, 0 failed, 0 skipped.
- Remaining 14 suites: 676 passed, 3 skipped, 0 failed; 679 total.
- Combined Utilities: 724 passed, 3 skipped, 0 failed; 727 total.

## Blazor Closure

- JSInterop: 4 passed.
- RazorComponents: 346 passed.
- UI: 182 passed.
- Authentication: 639 passed.
- Demo: 29 passed.
- Blazor total: 1200 passed, 0 failed, 0 skipped.

## Candidate Integrity

- Final package identities: 21 unique ID/version pairs.
- Utilities: EagleViewEnt.Utilities.* 3.0.1.3.
- Blazor: EagleViewEnt.Blazor.* 6.0.6.3.
- Candidate manifest: D:\Development\_scratch\.github-net11\configuration\candidate-manifest-net11.json
- Candidate feed: D:\Development\LocalPackages\candidates-net11
- Rejected or superseded identities are isolated outside the active feed root.
- Authentication 6.0.6.3 static assets are source-generated and packed normally.
- Assembly identities are preserved as 3.0.0.0 for Utilities producer DLLs; package identities are independently 3.0.1.3.

## Clean-Clone Evidence

- Hardware: clean build, 2441/2441 tests, no vulnerable packages.
- Blazor: clean build; JSInterop 4/4 representative tests.
- TaxStationPro: clean build and representative 193/193 Cash Core tests.
- MedShelf: clean build and Domain 127/127 tests.
- GoFishAnglers: clean build, no test project.
- Utilities: clean build and Windows 48/48 tests.

## Permanent Standards

- Cohort manifest: D:\Development\_scratch\.github-net11\configuration\dotnet-11-cohort.json
- Positive drift gate: passed.
- Negative gate: passed for old TFMs, unauthorized overrides and excluded repositories.
- Candidate manifest generator: D:\Development\_scratch\.github-net11\scripts\New-Net11CandidateManifest.ps1
- Cohort gate: D:\Development\_scratch\.github-net11\scripts\Test-Net11Cohort.ps1
- Negative gate: D:\Development\_scratch\.github-net11\scripts\Test-Net11NegativeGates.ps1
- Existing .github and Shared infrastructure were reused; no excluded repository was modified.

## Remaining Work

- Windows kiosk OS/build, installer, runtime and physical hardware qualification remain production prerequisites.
- Production stable package identities require final separate repack/revalidation.
- Production feed publication, push, merge and deployment remain unauthorized.
- TaxStationPro warning cleanup was not expanded beyond migration-relevant fixes.

## Closure Status

- Development-ready: yes for source, candidates and applicable automated verification.
- Production release-ready: no until separate physical/installer/production release authorization.
- Deployed: no.
