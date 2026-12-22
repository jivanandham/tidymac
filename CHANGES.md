# TidyMac 1.2.0

## New app interface
- Every page has the same header, loading, empty and error states. Errors are shown
  where they happen instead of being swallowed, and a failed refresh keeps the old data.
- Overview: a storage bar that adds up to what the disk really holds, the undo area,
  and the way into a scan. The made-up "health score" is gone.
- Scan: live progress with the amount found so far, search, sorting, custom profiles.
- Sidebar in sections with badges; pages on ⌘1…⌘0, refresh on ⌘R, a "Go" menu.
- Undo straight from the result of a clean. Partly failed undos say what is left.
- Real app icons, "least recently opened" sorting, breadcrumbs in the disk map.
- Docker can be cleaned from the app. Startup items whose program is gone are flagged,
  and items only an administrator can change no longer show a switch that fails.
- Settings really apply: limits, undo window, exclusions and default profile are saved
  to `~/.tidymac/config.toml`, which the CLI and scheduled reports share.

## Behaviour changes
- `docker --prune` keeps volumes. Add `--volumes` to delete unused ones too.
- The app deletes cleans whose undo window is over when it opens, as the interface always
  said it did. Turn off with `auto_purge_expired = false` or in Settings › Cleaning.
- A config file that can't be read stops a scan with an error, so that exclusions are
  never silently ignored.
- `--profile` defaults to `default_profile` from the config.

## Fixes
- Cancelling a scan made every later measurement (disk map, app sizes) return almost
  nothing until restart.
- An undo that could only put back some files marked the session as restored; the
  remaining files were lost at the next purge.
- A crash during a clean could leave moved files out of the undo list.
- `purge --session ../..` could leave the staging folder.
- Exclusions were ignored for node_modules, virtual environments and large files.
- `tidymac viz` crashed when nothing could be measured.
- `--format json` printed text mixed into the JSON for ten commands.
- Turning on a schedule reported success when launchd had refused it.
- "Last opened" of an app used the folder's access time, which backups and scans change;
  it now comes from Spotlight.
- Volumes were reported as reclaimable Docker space.
- `config set` accepted any value; it now validates.

## Under the hood
- Startup items need one `launchctl` call per domain instead of one per item; Docker
  one instead of five; storage categories and apps are measured in parallel, and looking
  for leftovers no longer measures every installed app first.
- CI compiles and tests the Swift app on every push and uploads the DMG. Formatting and
  Clippy really fail the build now. Releases include CLI archives for `install.sh`.
- A test compares the Rust exports, both C headers and the Swift declarations.

# TidyMac 1.1.0 — safety rework and new features

## Critical fixes (could delete the wrong data)
- **Cache hits deleted whole folders.** Items served from the scan cache had no
  entry list, and the cleaner then removed the item's root (e.g. all of
  `~/Library/Caches`). Cached items are now display-only (`from_cache`) and the
  cleaner never removes a root — only entries inside it.
- **Docker target** walked `Docker.raw` and `~/.docker` (credentials) as files.
  Removed; Docker cleanup now only uses `docker … prune`.
- **Large-file scan** ran on every scan, ignored the profile, didn't prune hidden
  folders/`~/Library`, and was bulk-cleanable. Now opt-in, pruned, review-only.
- **Three deletion paths bypassed safety** (uninstaller, leftovers, privacy).
  Everything goes through `cleaner::deleter::execute` now.
- **App matching** used substrings and `matches[0]`. Now exact bundle id / path /
  unique exact name; name-only matches require confirmation.
- **Safety guard** compared raw strings. Now canonicalized, case-insensitive,
  root-scoped allowlist plus denylist (Keychains, iCloud Drive, Mail, Messages,
  Safari, Photos libraries, credentials…), with per-flow policies.
- **"Clean leftovers"** on an installed app deleted Application Support,
  Preferences and Containers (resets the app). Now only rebuildable data.
- **GUI empty selection / stale scan**: an empty selection meant "clean all" and
  the GUI rescanned before cleaning. Now the GUI cleans exactly the reviewed scan
  (by `scan_id`, minus unticked entries); empty selection removes nothing.

## Correctness
- node_modules finder never found anything; venv finder accepted `.env` files.
- One protected path aborted the whole clean (now skipped and reported).
- Double counting between ~/Library/Caches and per-tool targets.
- Dead targets (/var/log, /var/folders) replaced by your own `$TMPDIR`.
- Soft delete reported "freed" space; now "staged" with expiry.
- Manifest written incrementally with a crash journal; atomic writes; unique
  session ids; `is_dir` recorded before the move.
- Simulators via `xcrun simctl`, Go cache via `go clean -modcache`, sbt keeps
  settings, read-only trees handled.
- `--max-safety` / `--categories` now work; `validate_clean_operation` enforced.
- `launchctl` uses the real uid; startup toggles need an exact label.
- Full Disk Access detected via TCC.db; containers labelled as TCC, not SIP.
- Tools found outside the GUI's minimal PATH (Homebrew, Docker, Go).

## Build & signing
- Removed fake/weakening entitlements; strict rpaths (no CWD-relative paths).
- `build-dmg.sh` auto-selects a real signing identity, bundles the CLI, optional
  notarization. Sentry, jwalk and ignore removed.
- CI fails on warnings, Clippy and rustfmt; all test files and Swift tests run.

## New
- Disk map (treemap) and System Data explainer — `tidymac map`, `system-data`.
- APFS clone-aware sizes everywhere (scan, map, duplicates).
- Leftovers of uninstalled apps — `tidymac apps orphans`.
- Homebrew cask `zap` paths and `pkgutil` receipts in app info/uninstall.
- Custom `[[rules]]` in profiles (see `profiles/custom_example.toml`).
- Duplicates in the GUI with keep-one-copy removal; `tidymac dup --remove`.
- Scheduled dry-run reports via launchd — `tidymac schedule …`.
- Menu bar extra; privacy clean and "empty undo area" in the GUI.
