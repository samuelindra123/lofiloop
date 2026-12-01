# Linux AppImage Release Baseline

## Baseline record

- Repository: `samuelindra123/lofiloop`
- Audited branch: `origin/main`
- Baseline commit: `04881aa67c121bab785cb546455dc323861e831c`
- Working tree at inspection: clean
- Current application/release version: `0.2.3` (`v0.2.3` exists)
- Proposed release: `0.3.0` (`v0.3.0` was absent at inspection)
- Open pull requests at inspection: none
- Main branch protection: none configured; squash merge is enabled

## Findings

### BLOCKER

- Tauri bundling is disabled (`bundle.active = false`); no Linux AppImage workflow or asset exists.
- Rust configuration and multimedia download paths assume Windows `APPDATA`, `LOCALAPPDATA`, PowerShell, `.exe` names, and ZIP extraction.
- The update checker shells out to PowerShell and only selects the Windows installer asset.
- CI runs Rust, frontend, and desktop compilation on Windows only; release generation produces Windows artifacts only.
- The setup UI tells all users to install Windows FFmpeg and uses Windows-only executable names.

### HIGH

- Linux config/data paths do not honor XDG directories, and runtime FFmpeg discovery does not target Tauri's bundled resource directory.
- Machine inspection calls PowerShell for GPU and disk details; hardware encoding can be reported from encoder presence without proving initialization.
- `aac_mf` and `h264_qsv` are Windows or hardware-specific choices; Linux needs a tested `libx264`/native AAC software path.
- The current release workflow grants `contents: write` to all jobs and publishes without checking tag ancestry, manifest consistency, asset validation, or checksum generation.
- Windows' on-demand FFmpeg download accepts a missing checksum response instead of requiring checksum verification.
- There is no deterministic media fixture/integration suite for the requested Linux processing matrix or a GUI smoke test of the packaged desktop application.

### MEDIUM

- Linux executable permission, AppImage extraction, runtime-library baseline, FUSE launch, and arbitrary-working-directory behavior are not checked.
- Existing output files are passed to FFmpeg with `-y`; output ownership/overwrite behavior and concurrent jobs need explicit protection.
- Update version comparison ignores semantic-version prerelease ordering and malformed release payload handling is only partially covered.
- README and the Astro release page describe Windows-only installation. Historical benchmarks describe Windows hardware and must remain distinct from Linux CI measurements.
- No repository `AGENTS.md` or other repository-specific agent instruction file was present.

### LOW

- Existing PowerShell installer scripts and `.exe` references are intentionally Windows-specific and must remain isolated to the Windows packaging jobs.
- Existing benchmark scripts are PowerShell or Windows-environment oriented; they are historical evidence, not Linux performance qualification.

## Governance and release facts

- Git remote origin: `https://github.com/samuelindra123/lofiloop.git`
- Latest `origin/main` at inspection: `04881aa67c121bab785cb546455dc323861e831c`
- Existing release tags: `v0.1.0`, `v0.1.1`, `v0.2.0`, `v0.2.1`, `v0.2.2`, `v0.2.3`
- GitHub allows merge commits, rebase, and squash; this mission uses squash only.
- No branch protection or required review/check rules were returned by GitHub for `main` at inspection. The PR-only mission rule still applies.

## Implementation plan

1. Make config/data directories, executable discovery, subprocess helpers, machine inspection, and FFmpeg resolution work on Linux while preserving Windows paths and packaging.
2. Pin and verify a Linux FFmpeg/FFprobe distribution with a software `libx264` and native AAC path, package its notices/source information, and expose it as a Tauri resource.
3. Enable the Tauri 2 AppImage target and add Linux runtime/package smoke and media qualification jobs alongside Windows regression CI.
4. Make update selection, release publishing, checksums, changelog extraction, README, and website metadata platform-aware and version-consistent.
5. Build and inspect the actual AppImage in Actions, run GUI/runtime qualification where supported, repair failures on this branch, then merge and release only after mandatory checks pass.

## Compatibility evidence policy

The Tauri 2 AppImage documentation identifies Ubuntu 22.04 and Debian 12 as baseline examples that provide WebKitGTK 4.1, and warns that the build host sets the minimum glibc compatibility. The planned build baseline is Ubuntu 22.04. Debian/Ubuntu jobs can qualify CI runtime behavior; they do not prove physical-device or MX Linux compatibility. Native FUSE launch and extract-and-run launch must be reported separately.
