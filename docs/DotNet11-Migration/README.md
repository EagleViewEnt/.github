# EagleViewEnt .NET 11 Migration Handoff

## Status

- Code status: isolated migration worktrees prepared
- Release status: not release-ready
- Deployment status: not deployed

## Baseline

- Stable SDK installed: 11.0.100
- SDK pin: 11.0.100 with rollForward latestPatch
- Organization repositories listed: 13
- Organization repositories available locally or by clone: 13
- Existing local worktrees remained untouched

## Isolated Worktrees

- D:\Development\_scratch\Blazor-net11
- D:\Development\_scratch\Hardware-net11
- D:\Development\_scratch\MedShelf-net11
- D:\Development\_scratch\TaxStationPro-net11
- D:\Development\_scratch\Utilities-net11
- D:\Development\_scratch\GoFishAnglers-net11
- D:\Development\_scratch\.github-net11
- D:\Development\_scratch\_shared-net11

## Completed Changes

1) Replaced net10.0 and net10.0-windows project TFMs with net11 equivalents in the local migration worktrees.
2) Replaced 9.0.x and 10.0.x CI SDK selections with 11.0.x in migrated workflow configuration.
3) Added SDK 11.0.100 with rollForward latestPatch to repository global.json files.
4) Aligned Microsoft .NET runtime package trains to 11.0.0 in Utilities, Blazor, TaxStationPro, and Hardware CPM files.
5) Removed confirmed framework-pruned Microsoft.Extensions.Hosting.Abstractions and Microsoft.Extensions.Logging.Abstractions package references.
6) Removed the redundant Microsoft.AspNetCore.WebUtilities 10.0.13 resolution by aligning the Microsoft runtime package family.

## Exceptions

- EagleViewEnt.Hardware/tools/EagleViewEnt.MeiMpostDiscovery/EagleViewEnt.MeiMpostDiscovery.csproj remains net48.
- EagleViewEnt.Hardware/tools/EagleViewEnt.MeiMpostDiscovery.Tests/EagleViewEnt.MeiMpostDiscovery.Tests.csproj remains net48.
- EagleViewEnt.Utilities/src/Analyzers/EagleViewEnt.Utilities.Analyzers.csproj remains netstandard2.0 for Roslyn compiler-host compatibility.

## Validation Results

### TFM Drift

- Result: no net10.0 or net10.0-windows project or props literal remained under D:\Development\_scratch.

### Utilities Release Build

- Result: failed.
- Migration blockers:
  - CS8604 in SpeechService.cs at lines 116 and 285.
  - CS8602 in SpeechService.cs at lines 309 and 329.
- Package pruning NU1510 blockers were removed before the rebuild.
- Vulnerable Microsoft.AspNetCore.WebUtilities 10.0.13 graph was removed from the restored graph and replaced by 11.0.0 package-family alignment.

### Hardware Release Build

- Result: failed.
- Migration blockers:
  - BL0016 JS interop calls in PlexiVra.UI TestHelp and NativeMeiEvidenceDownload.
  - BL0012 StateHasChanged diagnostics in Perivaro.
- Package pruning NU1510 and the vulnerable Microsoft.AspNetCore package graph were resolved before the final rebuild.

### Blazor Release Build

- Result: failed.
- Migration blockers:
  - BL0016 JS interop calls in JSInteropExtensions and RazorComponents services/dialog code.
  - BL0014 loop iterator closure in Carousel.razor.
- The package build and several projects compiled, but the solution is not release-ready.

## Remaining Work

1) Fix the Utilities SpeechService nullable nullability diagnostics or confirm the intended API nullability contract.
2) Fix or intentionally classify the remaining Hardware and Blazor BL0012, BL0014, and BL0016 diagnostics.
3) Complete package vulnerability audits with dotnet package list for every solution and TFM.
4) Build and test all remaining repositories: MedShelf, TaxStationPro, GoFishAnglers, WiseCrow, MyGovBill, repository-template-dotnet, CSharp, and Documents.
5) Run applicable automated tests and hardware smoke or qualification procedures.
6) Create final release commits only after the original dirty worktrees are reconciled with the isolated migration changes.

## Validation Commands

- dotnet build D:\Development\_scratch\Utilities-net11\EagleViewEnt.Utilities.sln --configuration Release --nologo
- dotnet build D:\Development\_scratch\Hardware-net11\EagleViewEnt.Hardware.slnx --configuration Release --nologo
- dotnet build D:\Development\_scratch\Blazor-net11\EagleViewEnt.Blazor.Dev.slnx --configuration Release --nologo
- dotnet package list --project D:\Development\_scratch\Utilities-net11\EagleViewEnt.Utilities.sln --vulnerable --include-transitive --format json

## Continuation Results

### Closed Compilation Blockers

- Utilities SpeechService nullable values are guarded before SelectVoice and culture matching. The Utilities Windows project and full Utilities solution now build in Release; 48 Windows tests pass.
- Hardware PlexiVra JS interop calls and BL0012 Perivaro StateHasChanged calls are addressed. The Hardware solution builds in Release with zero warnings and zero errors.
- Blazor JS interop, loop capture, Authentication lifecycle, and demo-layout diagnostics are addressed. The Blazor development solution builds in Release with zero warnings and zero errors.
- Blazor JS interop tests pass 4/4. Hardware MTP test execution requires separate runtime execution and was not fully summarized due test-run exit code 2.

### Framework Exceptions

- MEI MPOST net48 projects remain unresolved for explicit approval. Their temporary SDK-investigation purpose is recorded, and they remain outside permanent baseline compliance.
- Utilities Roslyn analyzer remains netstandard2.0 as an exact compiler-host-compatible exception.

### Repository Matrix

| Repository | Isolated path | .NET projects | Evaluated TFM | Status |
|---|---|---:|---|---|
| Blazor | D:\Development\_scratch\Blazor-net11 | 10 | net11.0 | Release build passed |
| Hardware | D:\Development\_scratch\Hardware-net11 | 28 | net11.0; net48 | Release build passed; net48 unresolved |
| MedShelf | D:\Development\_scratch\MedShelf-net11 | 10 | net11.0 | Release build passed; 86 warnings; unresolved vulnerable transitive test resolutions |
| TaxStationPro | D:\Development\_scratch\TaxStationPro-net11 | 65 | net11.0; net11.0-windows | Release build passed; 36 warnings; no vulnerable packages reported |
| Utilities | D:\Development\_scratch\Utilities-net11 | 32 | net11.0; net11.0-windows | Release build passed; 48 Windows tests passed |
| GoFishAnglers | D:\Development\_scratch\GoFishAnglers-net11 | 1 | net11.0 | Release build passed; 16 warnings; no vulnerable packages reported |
| .github | D:\Development\_scratch\.github-net11 | 0 | Standards repository | Migration workflow updated |
| Shared | D:\Development\_scratch\_shared-net11 | 0 | Standards repository | Isolated clone prepared |
| WiseCrow | D:\Development\_scratch\org-WiseCrow | 8 | net11.0 | Migrated; build pending |
| MyGovBill | D:\Development\_scratch\org-MyGovBill | 43 | net7.0; net8.0; net8.0-windows; net9.0 | Inventory and migration pending approval per repository scope |
| repository-template-dotnet | D:\Development\_scratch\org-repository-template-dotnet | 0 | Template/non-.NET inventory | SDK/workflow migration not forced |
| CSharp | D:\Development\_scratch\org-CSharp | 74 | Multiple legacy TFMs | Inventory only; full build pending |
| Documents | D:\Development\_scratch\org-Documents | 0 | Documentation repository | No .NET SDK migration applicable |

### Vulnerability Results

- Utilities: no vulnerable resolved packages reported.
- Hardware: no vulnerable resolved packages reported.
- TaxStationPro: no vulnerable resolved packages reported.
- GoFishAnglers: no vulnerable resolved packages reported.
- MedShelf: unresolved WebUtilities 10.0.7 and Pkcs 9.0.11 in test-project resolved graphs. CPM remediation entries were added, but these test-project graphs still resolved vulnerable versions and require dependency-graph investigation and fixed upstream alignment.
- Blazor: direct/transitive audit pending final rerun.

### Release Status

- Code-ready for: Blazor, Hardware, MedShelf build, TaxStationPro, Utilities, GoFishAnglers.
- Not release-ready: all repositories remain isolated; no PR, merge, package publication or deployment occurred.
- Deployed: none.

### Outstanding Decisions and Actions

- Approve retention, retirement or modern replacement of the temporary net48 MEI MPOST utility and test project.
- Investigate MedShelf test-project transitive constraints for WebUtilities and Pkcs.
- Complete WiseCrow and MyGovBill builds and CSharp repository reconciliation.
- Complete standards tooling, catalog synchronization, drift gates and clean-clone negative tests.
- Complete internal package candidate resolution and coordinated release manifest.
- Complete physical hardware, kiosk OS and installer qualification where applicable.

## Mandatory Scope Addendum Results

### Explicit Scope and Exclusions

- In scope: Utilities, Hardware, Blazor, TaxStationPro, MedShelf, and GoFishAnglers.
- Supporting infrastructure: .github, Shared, and repository-template-dotnet.
- No framework migration: Documents.
- Explicit exclusions: WiseCrow, MyGovBill, and CSharp.
- The exclusions received no remaining migration work. Initial migration-only artifacts in isolated WiseCrow, MyGovBill, CSharp, and Documents clones were restored or removed; those excluded clones are clean.

### Scope Opt-In Manifest

- D:\Development\_scratch\.github-net11\configuration\dotnet-11-cohort.json
- Revision: net11-cohort-2026-11-29
- The manifest explicitly allows only the six migration repositories and three supporting repositories.
- WiseCrow, MyGovBill, and CSharp are explicitly denied by the allowlist and were not included in vulnerability audits or build/test work.

### 13-Repository Matrix

| Count | Repository | Classification | Project evidence | Validation |
|---:|---|---|---|---|
| 1 | EagleViewEnt/Utilities | Migration | 32 projects; net11.0/net11.0-windows | Release build passed; 48 Windows tests passed |
| 2 | EagleViewEnt/Hardware | Migration | 28 projects; net11.0 plus two temporary net48 projects | Release build passed; 0 warnings, 0 errors; net48 disposition unresolved |
| 3 | EagleViewEnt/Blazor | Migration | 10 projects; net11.0 | Release build passed; 0 warnings, 0 errors; JS interop 4/4 tests passed; full audit passed |
| 4 | EagleViewEnt/TaxStationPro | Migration | 65 projects; net11.0/net11.0-windows | Release build passed; no vulnerable packages reported |
| 5 | EagleViewEnt/MedShelf | Migration | 10 projects; net11.0 | Release build passed; 78 warnings; full transitive audit now reports no vulnerable resolved packages |
| 6 | EagleViewEnt/GoFishAnglers | Migration | 1 project; net11.0 | Release build passed; 16 warnings; no vulnerable packages reported |
| 7 | EagleViewEnt/.github | Supporting | Workflow and standards repository | Opt-in manifest and workflow migration prepared |
| 8 | EagleViewEnt/Shared | Supporting | Standards repository | No project migration; shared infrastructure isolated |
| 9 | EagleViewEnt/repository-template-dotnet | Supporting | Template | SDK/CPM/workflow inventory prepared; no application projects |
| 10 | EagleViewEnt/Documents | Non-applicable | Documentation repository | No framework migration; no work performed |
| 11 | EagleViewEnt/WiseCrow | Explicitly excluded | 8 projects previously inventoried | Migration artifacts removed; excluded from build and audit |
| 12 | EagleViewEnt/MyGovBill | Explicitly excluded | 43 projects previously inventoried | Migration artifacts removed; excluded from build and audit |
| 13 | EagleViewEnt/CSharp | Explicitly excluded | 74 files previously inventoried | Migration artifacts removed; excluded from build and audit |

### Final Vulnerability Results

- Utilities: no vulnerable resolved packages.
- Hardware: no vulnerable resolved packages.
- Blazor: no vulnerable resolved packages.
- TaxStationPro: no vulnerable resolved packages.
- MedShelf: no vulnerable resolved packages after explicit 11.0.0 transitive pinning and clean restore.
- GoFishAnglers: no vulnerable resolved packages.
- NuGet audit sources succeeded for nuget.org and EagleViewEnt/GitHub sources where configured.

### Release Status

- Code-ready: Hardware, Utilities, Blazor, TaxStationPro, MedShelf and GoFishAnglers have passed isolated Release builds.
- Release-ready: no; approval-dependent net48 disposition, final producer/consumer candidate packaging, clean-clone gates and coordinated release approval remain.
- Deployed: no; no push, merge, publication or deployment occurred.

### Outstanding Required Approvals

- Decide whether the two net48 MEI MPOST projects are retired, archived, or retained with explicit approval.
- Authorize candidate package versions, isolated feed use and the coordinated merge/release window.
- Confirm target Windows kiosk editions and physical hardware qualification availability.
