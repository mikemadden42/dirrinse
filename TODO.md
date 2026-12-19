# dirrinse TODO

Review of commit `2756b55`. The data-integrity findings from the previous
review (`6bcb5e3`) are fixed; see the git history for details.

## High priority

- [ ] **Test the chmod fallback on a real FAT filesystem in CI.**
  [Move.swift](Sources/DirrinseCore/Move.swift) now ignores `EPERM` and
  unsupported errors from `fchmod`, so cross-filesystem copies succeed on
  filesystems without permission bits, such as Linux vfat mounted without
  `quiet`. The unit tests only inject the error. Add a step to
  [ci.yml](.github/workflows/ci.yml) on Linux that creates a small FAT image
  (`mkfs.vfat`), loop-mounts it without `quiet`, and runs the conformance
  suite's cross-filesystem cases against it.

## Medium priority

- [ ] **Avoid following symlinks in the hard-link fallback.**
  In [Move.swift](Sources/DirrinseCore/Move.swift), `renameExclusively` falls
  back to `link()`, which follows symlinks on macOS (Linux does not). If the
  source is replaced with a symlink between the regular-file check and the
  link, the symlink's target would be linked instead. Use
  `linkat(AT_FDCWD, src, AT_FDCWD, dst, 0)`, which never follows symlinks on
  either platform.

## Low priority

- [ ] **Use faster copy primitives for cross-filesystem moves.**
  `copyContents` uses a plain read/write loop with a 128 KiB buffer.
  `copy_file_range` on Linux and `fcopyfile` on macOS would speed up large
  copies. Keep the read/write loop as a fallback for unsupported cases.

- [ ] **Support musl for static Linux builds.**
  The sources assume glibc: `import Glibc`, and `RENAME_NOREPLACE` from
  `<fcntl.h>` in [rename.c](Sources/DirrinsePOSIX/rename.c). Add
  `canImport(Musl)` branches and a fallback definition of `RENAME_NOREPLACE`
  so the Swift static Linux SDK can build `dr`.

## Completed

- [x] Detect source modifications during cross-filesystem moves.
- [x] Sync newly created destination directories.
- [x] Run the interrupted-copy test in CI.
- [x] Report entries whose metadata cannot be read instead of silently
  skipping them (previously exited 0 when the source directory was listable
  but not searchable).
- [x] Continue cross-filesystem copies when the destination refuses `chmod`.

## Release

Once the high-priority item is done, tag a first stable release (`v1.0.0`).
