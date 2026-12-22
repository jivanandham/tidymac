# TidyMac

A Mac cleaner that understands developer files. It finds caches, build output and leftovers, shows you what fills your disk, and lets you undo every clean.

[![CI](https://github.com/jivanandham/tidymac/actions/workflows/ci.yml/badge.svg)](https://github.com/jivanandham/tidymac/actions)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)

TidyMac comes as a native Mac app and a command-line tool. Both use the same engine.

## Install

**Homebrew** (command-line tool)

```bash
brew tap jivanandham/tidymac && brew install tidymac
```

**App:** download the DMG from [Releases](https://github.com/jivanandham/tidymac/releases), open it and drag TidyMac onto Applications.

## What it does

- **Clean up**: caches, logs, trash and temporary files, plus developer data such as Xcode DerivedData, simulators, `node_modules`, Cargo targets, Gradle, pip and Homebrew caches.
- **Disk map**: see which folders take up space, and what is in macOS "System Data".
- **Duplicates**: find identical files and similar photos.
- **Apps and leftovers**: uninstall an app with all its files, or remove what deleted apps left behind.
- **Docker**: see what images, containers and build cache use, and clean them.
- **Privacy**: clear browser caches and cookies.
- **Startup items**: see and manage what runs when you log in.

## Safe by design

- You review everything before it is removed. Use `--dry-run` to preview.
- Cleaned files wait in an undo area for 7 days before they are deleted for good.
- System folders, Keychains, iCloud Drive, Mail, Messages, Photos and `~/.ssh` are never touched.
- No network connections, no analytics.

## Command line

```bash
tidymac scan --profile developer             # find what can be cleaned
tidymac clean --profile developer --dry-run  # preview a clean
tidymac clean --profile developer            # clean, with undo
tidymac undo --last                          # bring the last clean back

tidymac map ~/Library                        # biggest folders
tidymac dup ~/Pictures --perceptual          # duplicate and similar photos
tidymac apps remove "Slack" --dry-run        # uninstall an app fully
tidymac docker --prune                       # clean Docker (volumes are kept)
```

Every command accepts `--format json`. Run `tidymac help` to see all commands.

### Profiles

| Profile | Cleans |
| :--- | :--- |
| `quick` | User caches, logs, trash and temporary files |
| `developer` | Developer tool caches, build output and Docker |
| `creative` | Render caches, previews and media scratch files |
| `deep` | All of the above, plus large files and app leftovers |

You can add your own profiles in `~/.tidymac/profiles/<name>.toml`. Settings live in `~/.tidymac/config.toml` (`tidymac config show`).

## Build from source

You need Rust and the Xcode Command Line Tools.

```bash
git clone https://github.com/jivanandham/tidymac.git
cd tidymac

cargo build --release           # command-line tool: target/release/tidymac
./scripts/build-dmg.sh          # Mac app and installer: build/TidyMac.dmg
```

Run the tests:

```bash
cargo test
cd TidyMac && swift test        # needs Xcode
```

The engine is written in Rust (`src/`), and the app in SwiftUI (`TidyMac/`). They talk through a C interface (`ffi/`).

## License

[MIT](LICENSE)
