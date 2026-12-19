# dirrinse

Organize files by extension in Swift. The `dr` command moves regular files
from one directory into extension-named subdirectories.

```
./report.pdf     -> Documents/pdf/report.pdf
./notes.md       -> Documents/md/notes.md
./archive.tar.gz -> Documents/gz/archive.tar.gz
```

Based on the Rust utility [extmv](https://github.com/mikemadden42/extmv).

## Usage

```
dr [source_dir] [dest_base]
dr -h | --help
```

- The source defaults to `.` and the destination to `Documents`. Relative
  paths are resolved against the current working directory.
- Dotfiles, symlinks, directories, other non-regular files, and names with
  no extension or a trailing dot are skipped.
- The final extension is used verbatim, including its case.
- Existing destination files (including dangling symlinks) are left intact
  and reported. Entries are processed in bytewise filename order.
- Use `--` before paths beginning with a dash.
- Errors are printed to stderr. The exit status is 0 on success and 1 if
  any operation or argument fails.

Moves use exclusive rename on macOS and Linux, with a hard-link fallback
where exclusive rename is unavailable. On filesystems supporting neither
(such as FAT/exFAT), the fallback checks for an existing destination before
renaming, so concurrent creation of the same destination can race the check.

Each newly created destination directory is synced in its parent directory
before files are moved. Cross-filesystem moves copy to a hidden temporary
file in the destination directory, sync it, rename it into place, sync the
directory, and delete the source. Directory synchronization is performed
where the filesystem supports it. Permission bits and timestamps are
preserved where supported.
Ownership, ACLs, extended attributes and special permission bits are dropped.
An interrupted copy may leave a hidden `.dr-*.tmp` file that can be removed.
If source deletion fails, the destination copy is removed when both paths
still refer to the original files.

Finish writing files before organizing them. For cross-filesystem moves,
`dr` checks the source file's size, modification time and change time after
copying and again before deleting it. If a modification is detected, the
move fails, keeping the source and removing the stale copy when safe.
There is still a race between checking the source and unlinking it.

## Building and testing

Requires Swift 6.0 or newer. Supports macOS 12 and newer and Linux.

```sh
swift build -c release
swift test
bash Tests/Conformance/run.sh .build/release/dr
```

Install by copying `.build/release/dr` to a directory on your `PATH`.

On macOS, build a universal binary with Xcode installed:

```sh
swift build -c release --arch arm64 --arch x86_64
```

CI runs SwiftLint, SwiftFormat, tests and release builds on macOS and Linux,
and verifies both architectures of the macOS universal binary. CI runs the
512 MiB interrupted-copy test on an exFAT RAM disk on macOS and a dedicated
tmpfs on Linux.

The conformance suite probes for another filesystem. Set
`DIRRINSE_OTHERFS` to a writable directory on a different filesystem to
exercise cross-filesystem moves, and `DIRRINSE_HEAVY_TESTS=1` to enable the
512 MiB interrupted-copy test. The interrupted-copy test requires a second
filesystem with at least 640 MiB of free space and fails if it cannot run.
