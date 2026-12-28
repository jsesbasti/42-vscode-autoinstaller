# 42 VSCode AutoInstaller

Automated VS Code, VSCodium, RSCode and Zed installer and updater designed for **42 students**.  
This script installs your editor in your sgoinfre (`~/sgoinfre/<editor>`) or home directory (`~/opt/<editor>`) if you don't have access to the sgoinfre, adds it to your PATH, and creates a desktop launcher. It works on **Linux** with **Bash** or **Zsh**.

## Supported editors

| Editor | Option | Command | Source |
| --- | --- | --- | --- |
| [Visual Studio Code](https://code.visualstudio.com/) | `--vscode` | `code` | Official stable `.tar.gz` |
| [VSCodium](https://vscodium.com/) | `--vscodium` | `codium` | Latest GitHub release |
| [RSCode](https://github.com/rokartur/rscode) | `--rscode` | `rscode` | Latest GitHub release (AppImage, extracted so FUSE isn't needed) |
| [Zed](https://zed.dev/) | `--zed` | `zed` | Latest GitHub release. Needs a graphics driver with Vulkan |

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

Run `update-vscode` with no options to get a menu:

```
What do you want to do?
  1) Install or update an editor
  2) Uninstall an editor
  3) Clean leftover files
  0) Exit
```

Install and uninstall then ask which editor; `0` goes back to this menu. Or skip the menus and choose directly:

```bash
update-vscode --vscode
update-vscode --vscodium
update-vscode --rscode
update-vscode --zed
update-vscode -e zed
```

Run the same command again later to update. Zed's own updates are turned off, because they would install a second copy in your home: update it with `update-vscode --zed` too.

## Clean up leftovers

An update that gets interrupted, or that runs while the editor is open on another machine, can leave files behind. To delete them:

```bash
update-vscode --clean            # leftovers of every editor
update-vscode --clean --rscode   # only RSCode's
```

It removes old installs moved aside during an update (`<editor>.old-ide.<time>` in sgoinfre or `~/opt`, or `<editor>.old.<time>` from older versions of the script), half-done RSCode extractions, downloads left in `/tmp` and temp files of an interrupted self-update. It never touches the installed editors, your settings or your `.bashrc` / `.zshrc`. An old install that an editor open on this machine still runs from is kept. It shows the list and asks first (`-y` skips the question).

## Uninstall

```bash
update-vscode -u --rscode     # remove one editor (or pick it from a menu with: update-vscode -u)
update-vscode -u -a           # remove every editor and update-vscode itself
```

| Option | What it does |
| --- | --- |
| `-u`, `--uninstall` | Removes the chosen editor: its folder in sgoinfre or `~/opt`, leftovers of interrupted updates, its desktop launcher, its applications menu entry and the PATH lines this script added to `.bashrc` / `.zshrc` (a `.bak` copy is kept). |
| `-a`, `--all` | With `-u`, removes every editor and `update-vscode` itself. `~/bin` leaves your PATH only if nothing else is in it. |
| `-y`, `--yes` | Skips the confirmation (needed when not running in a terminal). |
| `-k`, `--keep-data` | With `-u`, keeps the editor's settings, extensions and logins. |

Uninstalling deletes everything the editor left in your home, **including settings, extensions and logins**, unless you add `-k`:

| Editor | Data deleted |
| --- | --- |
| VS Code | `~/.config/Code`, `~/.vscode`, `~/.vscode-shared` and its keyring entry |
| VSCodium | `~/.config/VSCodium`, `~/.vscode-oss`, `~/.vscode-oss-shared`, `~/.local/state/VSCodium` and its keyring entry |
| RSCode | `~/.rscode`, `~/.vscode-gpui-shared`, `~/.cache/rscode`, `~/.config/RSCode` |
| Zed | `~/.config/zed`, `~/.local/share/zed`, `~/.cache/zed`, `~/.local/state/zed`, `~/.zed_server` and its keyring entries |

It also unpins the editor from the GNOME dock. The full list is shown before anything is deleted. `--purge`, from older versions, is still accepted but no longer needed.

## Development

`update-vscode` is the only file people download, and it's generated: don't edit it by hand.

- `src/update-vscode.sh`: the script itself.
- `editors/<id>.sh`: everything specific to one editor.
- `./build.sh`: joins them into `update-vscode`. Run it after every change and commit the result; GitHub checks that it's up to date.

To add an editor, follow the steps in the *Editors* section of `src/update-vscode.sh`.
