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

- [x] **Sync newly created destination directories.**
  Previously, [FilePath.swift](Sources/DirrinseCore/FilePath.swift) created
  the destination directory hierarchy without syncing the containing
  directories. A system crash could lose the hierarchy after the source was
  deleted despite the final sync in [Move.swift](Sources/DirrinseCore/Move.swift).

  Fixed by syncing each newly created directory entry in its parent before
  proceeding with the move. Sync failures abort directory creation and
  roll back an empty directory when safe, allowing a retry to sync the
  entry again. Unsupported directory-sync operations retain their existing
  handling. Regression tests cover nested directories, repeated slashes,
  parent synchronization order, and retry after an injected sync failure.

- [x] **Run the interrupted-copy test in CI.**
  [ci.yml](.github/workflows/ci.yml) enables `DIRRINSE_HEAVY_TESTS=1` on
  macOS and Linux, using an exFAT RAM disk and a dedicated 1 GiB tmpfs,
  respectively. [Tests/Conformance/run.sh](Tests/Conformance/run.sh) requires
  a second filesystem with at least 640 MiB of free space, observes the
  temporary copy, verifies that the process received SIGTERM, and checks
  that either the destination is complete or the source remains intact.
  The enabled test fails if it cannot run or interrupt the copy. Verified on
  a disposable macOS exFAT RAM disk, with 57 conformance checks passing.

## Review verification

- Nine Swift unit tests passed after the directory-sync fix.
- All 45 locally applicable conformance tests passed.
- SwiftLint and SwiftFormat passed.
- The concurrent-source-modification failure was reproduced using the actual
  copy routine in an isolated temporary directory.
- The full macOS cross-filesystem conformance suite passed 57 checks,
  including the interrupted-copy test. Linux verification is pending CI.
