# dirrinse TODO

Review of commit `6bcb5e3`. Address the data-integrity findings before the
first stable release.

## High priority

- [x] **Detect source modifications during cross-filesystem moves.**
  Previously, in [Move.swift](Sources/DirrinseCore/Move.swift), the check before
  deleting the source compares only its device and inode. A file that is
  still being written can change without changing its identity, so the
  destination may contain stale or inconsistent data.

  Confirmed with a 256 MiB temporary source file using the existing
  `copyThenDelete` routine. After at least 8 MiB had been copied, the
  beginning of the source was overwritten and synced. The copy succeeded
  and removed the source, but the destination still contained the original
  bytes.

  Fixed by comparing the source's size, modification time and change time
  after copying and again before unlinking. A detected modification preserves
  the source, removes the stale copy when safe, and reports a failure.
  The README documents the remaining race with concurrent writers. Regression
  tests cover same-size overwrites, appends, and replacement of the source.
  Repeating the 256 MiB reproduction now reports a failure, preserves the
  source's modified contents and leaves no destination or temporary file.

## Medium priority

- [ ] **Sync newly created destination directories.**
  [FilePath.swift](Sources/DirrinseCore/FilePath.swift#L52) creates the
  destination directory hierarchy, and
  [Move.swift](Sources/DirrinseCore/Move.swift) syncs the final bucket
  before deleting the source. The parent directories containing newly
  created directory entries also need synchronization. Otherwise, a system
  crash could lose the destination hierarchy after source deletion.

  Ensure each newly created directory entry is durable before removing the
  source. Propagate sync failures on filesystems that support directory
  synchronization and retain the existing handling of unsupported operations.

- [ ] **Run the interrupted-copy test in CI.**
  [Tests/Conformance/run.sh](Tests/Conformance/run.sh#L190) contains an
  opt-in 512 MiB interrupted-copy test, but
  [ci.yml](.github/workflows/ci.yml#L48) does not enable it.

  Set `DIRRINSE_HEAVY_TESTS=1` for suitable CI runners, ensure the secondary
  filesystem has sufficient free space, and verify that interrupted copies
  leave either a complete destination or an intact source.

## Review verification

- Five Swift unit tests passed.
- All 45 locally applicable conformance tests passed.
- SwiftLint and SwiftFormat passed.
- The concurrent-source-modification failure was reproduced using the actual
  copy routine in an isolated temporary directory.
- Linux and actual cross-filesystem behavior were not verified locally.
