# 42 VSCode AutoInstaller

Automated VS Code, VSCodium and RSCode installer and updater designed for **42 students**.  
This script installs your editor in your sgoinfre (`~/sgoinfre/<editor>`) or home directory (`~/opt/<editor>`) if you don't have access to the sgoinfre, adds it to your PATH, and creates a desktop launcher. It works on **Linux** with **Bash** or **Zsh**.

## Supported editors

| Editor | Option | Command | Source |
| --- | --- | --- | --- |
| [Visual Studio Code](https://code.visualstudio.com/) | `--vscode` | `code` | Official stable `.tar.gz` |
| [VSCodium](https://vscodium.com/) | `--vscodium` | `codium` | Latest GitHub release |
| [RSCode](https://github.com/rokartur/rscode) | `--rscode` | `rscode` | Latest GitHub release (AppImage, extracted so FUSE isn't needed) |

## Features

- Downloads the latest stable release of the editor you choose.
- Skips the download if you're already on the latest version.
- Keeps itself up to date: `update-vscode` replaces itself with the latest version from this repository before running (set `UPDATE_VSCODE_SKIP_SELF_UPDATE=1` to turn this off).
- Installs it in `~/sgoinfre/<editor>` or `~/opt/<editor>` (no sudo required).
- Updates your shell configuration (`.bashrc` or `.zshrc`) to include the editor in PATH.
- Creates a `<editor>.desktop` launcher on your Desktop and adds the editor to your applications menu (`~/.local/share/applications`), so its windows show the right name and icon.
- Fully automated and colorized terminal output.

## Installation

Run the installer in a single line:

```bash
curl -sSL https://raw.githubusercontent.com/jsesbasti/42-vscode-autoinstaller/refs/heads/master/installer.sh | bash; update-vscode
```

## Usage

Run `update-vscode` to pick an editor from a menu, or choose it directly:

```bash
update-vscode --vscode
update-vscode --vscodium
update-vscode --rscode
update-vscode -e rscode
```

Run the same command again later to update.

## Uninstall

```bash
update-vscode -u --rscode     # remove one editor (or pick it from the menu with: update-vscode -u)
update-vscode -u -a           # remove every editor and update-vscode itself
```

| Option | What it does |
| --- | --- |
| `-u`, `--uninstall` | Removes the chosen editor: its folder in sgoinfre or `~/opt`, leftovers of interrupted updates, its desktop launcher, its applications menu entry and the PATH lines this script added to `.bashrc` / `.zshrc` (a `.bak` copy is kept). |
| `-a`, `--all` | With `-u`, removes all three editors and `update-vscode` itself. `~/bin` leaves your PATH only if nothing else is in it. |
| `-y`, `--yes` | Skips the confirmation (needed when not running in a terminal). |
| `--purge` | Also deletes the editor's settings and extensions (`~/.config/Code`, `~/.vscode`, `~/.config/VSCodium`, `~/.vscode-oss`, `~/.config/RSCode`, `~/.rscode`). |

The list of files is shown before anything is deleted. Your settings and extensions are kept unless you add `--purge`.
