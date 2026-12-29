#!/usr/bin/env bash
set -e

# Color definitions
RED="\033[1;31m"
GREEN="\033[1;32m"
YELLOW="\033[1;33m"
BLUE="\033[1;34m"
MAGENTA="\033[1;35m"
CYAN="\033[1;36m"
BOLD="\033[1m"
RESET="\033[0m"

# --- Self-update: replace this script with the latest one from GitHub ---
# Runs before the header so a re-exec doesn't print it twice. Any failure
# (no network, timeout, GitHub error, broken download, read-only install)
# just keeps the current version. Set UPDATE_IDE_SKIP_SELF_UPDATE=1 to
# turn it off; the re-exec sets it too, so it can't loop.
SELF_UPDATE_URL="https://raw.githubusercontent.com/jsesbasti/42-vscode-autoinstaller/master/update-ide"
SELF_PATH="$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || true)"

if [ -z "${UPDATE_IDE_SKIP_SELF_UPDATE:-}" ] && [ -n "$SELF_PATH" ] \
    && [ -f "$SELF_PATH" ] && [ -w "$SELF_PATH" ] && [ -w "$(dirname "$SELF_PATH")" ]; then
    # Temp file in the same folder, so the mv below is an atomic rename.
    NEW_SCRIPT="$(mktemp "$(dirname "$SELF_PATH")/.update-ide.XXXXXX" 2>/dev/null || true)"
    if [ -n "$NEW_SCRIPT" ]; then
        if curl -fsSL --max-time 5 "$SELF_UPDATE_URL" -o "$NEW_SCRIPT" 2>/dev/null \
            && head -n1 "$NEW_SCRIPT" | grep -q '^#!' \
            && bash -n "$NEW_SCRIPT" 2>/dev/null \
            && ! cmp -s "$NEW_SCRIPT" "$SELF_PATH"; then
            echo -e "${MAGENTA}New version of update-ide found, updating itself...${RESET}"
            chmod +x "$NEW_SCRIPT"
            mv "$NEW_SCRIPT" "$SELF_PATH"
            UPDATE_IDE_SKIP_SELF_UPDATE=1 exec "$SELF_PATH" "$@"
        fi
        rm -f "$NEW_SCRIPT"
    fi
fi
# Not for the shell this script leaves open, or it wouldn't update from there.
unset UPDATE_IDE_SKIP_SELF_UPDATE

# Header
echo -e "${CYAN}"
echo "╔═══════════════════════════════════════════════╗"
echo -e "║${BOLD}          42 Code Editor Installer             ${RESET}${CYAN}║"
echo -e "║${BOLD}      Created by tomaquet18 (alefern2)         ${RESET}${CYAN}║"
echo -e "║${BOLD}         Edited by jsebasti (jsebasti)         ${RESET}${CYAN}║"
echo -e "╚═══════════════════════════════════════════════╝"
echo -e "${RESET}"

# --- Editors ---
# Everything specific to one editor lives in editors/<id>.sh; the rest of the
# script only uses the variables and functions set there. To add an editor:
#   1. Create editors/<id>.sh with an editor_<id> function that sets the
#      variables load_editor lists, plus any functions they name. The id is
#      also its --option and the name of its install folder, so use lowercase
#      letters, digits and "-".
#   2. Add the id to EDITOR_IDS below and run ./build.sh.
#   3. Install it, open it and look at what it leaves in $HOME and in the
#      keyring, to fill in DATA_DIRS and KEYRING_APP or KEYRING_LABEL.
#   4. Add it to the README.
# The menus show the editors in this order, and the first one is the default
# when there's no terminal to ask in.
EDITOR_IDS=(vscode vscodium rscode zed sublime)

# Sets every variable below for the editor with id $1.
load_editor() {
    if ! is_editor "$1"; then
        local quoted=("${EDITOR_IDS[@]/#/\'}")
        quoted=("${quoted[@]/%/\'}")
        echo -e "${RED}Unknown editor: $1 (expected $(join_or "${quoted[@]}"))${RESET}"
        exit 1
    fi
    # Reset them all first, so nothing is left from the previous editor.
    EDITOR_SUBDIR="$1"       # install folder, in sgoinfre or ~/opt
    EDITOR_NAME=""           # name in the menus
    EDITOR_LABEL=""          # full name, for messages and launchers
    EDITOR_COMMENT="Code Editing. Redefined."  # description in the launchers
    BIN_NAME=""              # command, inside the install's bin/
    EXEC_FLAGS=""            # flags the launchers start it with
    DESKTOP_ID=""            # app id of its windows; names its menu entry
    STARTUP_WM_CLASS=""      # window class, to match windows to the launcher
    ICONS=()                 # where its icon may be, inside the install
    DATA_DIRS=()             # what it writes in $HOME; uninstalling deletes it
    KEYRING_APP=""           # "application" of its keyring entry, if any
    KEYRING_LABEL=""         # or the label its keyring entries have, if any
    LEGACY_PATH_DIRS=()      # folders older versions of this script put on PATH
    FIND_RELEASE=""          # function that sets LATEST_VERSION and DOWNLOAD_URL
    UNPACK="unpack_tarball"  # function that puts $TMPFILE in $TARGET_DIR
    # Optional functions:
    SETUP=""                 # changes to a fresh install, after UNPACK
    PATCH=""                 # changes also made to installs already up to date;
                             # running it twice must be harmless
    NEEDS_REINSTALL=""       # true if the install has to be redone even though
                             # its version is the latest
    "editor_$1"
}

is_editor() {
    local id
    for id in "${EDITOR_IDS[@]}"; do
        if [ "$id" = "$1" ]; then return 0; fi
    done
    return 1
}

# Joins its arguments as "a, b or c".
join_or() {
    local out="$1"
    shift
    while [ $# -gt 1 ]; do
        out+=", $1"
        shift
    done
    if [ $# -eq 1 ]; then out+=" or $1"; fi
    echo "$out"
}

# --- Editors: finding the latest release ---
# Finds the latest release of the GitHub repo $1 and, among its files, the one
# whose whole name matches the regex $2 (so "x.AppImage" doesn't also match
# "x.AppImage.zsync"). Tags may be "1.2.3" or "v1.2.3"; the version is always
# "1.2.3", as --version prints it.
github_release() {
    local json
    json=$(curl -sSL "https://api.github.com/repos/$1/releases/latest" 2>/dev/null || true)
    LATEST_VERSION=$(echo "$json" | grep -oP '"tag_name"\s*:\s*"v?\K[^"]+' | head -n1 || true)
    DOWNLOAD_URL=$(echo "$json" \
        | grep -oP '"browser_download_url"\s*:\s*"\K[^"]*/'"$2"'(?=")' \
        | head -n1 || true)
}

# --- Editors: unpacking the download ---
unpack_tarball() {
    mkdir -p "$TARGET_DIR"
    tar -xf "$TMPFILE" -C "$TARGET_DIR" --strip-components=1
}

# Extracts the AppImage instead of running it, so FUSE isn't needed.
unpack_appimage() {
    local extract_dir appimage
    # Extract next to the target (same filesystem, so the final mv is a
    # rename, and sgoinfre has more room than /tmp).
    mkdir -p "$(dirname "$TARGET_DIR")"
    extract_dir=$(mktemp -d "$(dirname "$TARGET_DIR")/.${EDITOR_SUBDIR}-extract.XXXXXX")
    # Run it from there too: /tmp is often mounted noexec.
    appimage="$extract_dir/${EDITOR_SUBDIR}.AppImage"
    mv "$TMPFILE" "$appimage"
    chmod +x "$appimage"
    ( cd "$extract_dir" && "$appimage" --appimage-extract >/dev/null )
    mv "$extract_dir/squashfs-root" "$TARGET_DIR"
    rm -rf "$extract_dir"
}

#@EDITORS@

# --- Options ---
#   Editor:    --<id> or -e|--editor <id>, with an id from EDITOR_IDS
#   Uninstall: -u|--uninstall [editor] removes one editor;
#              -u -a|--all removes every editor and update-ide itself.
#              It deletes everything the editor left in $HOME: settings,
#              extensions, caches, its keyring entry and its dock icon.
#              -k|--keep-data keeps settings, extensions and logins.
#              -y|--yes skips the confirmation.
#   Clean:     -c|--clean [editor] deletes what interrupted installs and
#              updates left behind, for every editor or just the one given.
EDITOR_CHOICE=""
CLEAN=0
UNINSTALL=0
UNINSTALL_ALL=0
ASSUME_YES=0
KEEP_DATA=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        -u|--uninstall)
            UNINSTALL=1
            shift
            ;;
        -a|--all)
            UNINSTALL_ALL=1
            shift
            ;;
        -y|--yes)
            ASSUME_YES=1
            shift
            ;;
        -k|--keep-data)
            KEEP_DATA=1
            shift
            ;;
        --purge)
            # Deleting everything is the default now; kept so old commands work.
            shift
            ;;
        -c|--clean)
            CLEAN=1
            shift
            ;;
        -e|--editor)
            EDITOR_CHOICE="${2,,}"
            shift 2
            ;;
        *)
            if [[ "$1" == --* ]] && is_editor "${1#--}"; then
                EDITOR_CHOICE="${1#--}"
            else
                echo -e "${YELLOW}Unknown option: $1 (ignored)${RESET}"
            fi
            shift
            ;;
    esac
done

if [ "$CLEAN" = 1 ] && [ "$UNINSTALL" = 1 ]; then
    echo -e "${RED}--clean and --uninstall can't go together (--uninstall already removes the leftovers).${RESET}"
    exit 1
fi
if [ "$KEEP_DATA" = 1 ] && [ "$UNINSTALL" = 0 ]; then
    echo -e "${RED}--keep-data only works with --uninstall (use: update-ide -u -k)${RESET}"
    exit 1
fi
if [ "$UNINSTALL_ALL" = 1 ] && [ "$UNINSTALL" = 0 ]; then
    echo -e "${RED}--all only works with --uninstall (use: update-ide -u -a)${RESET}"
    exit 1
fi
if [ "$UNINSTALL_ALL" = 1 ] && [ -n "$EDITOR_CHOICE" ]; then
    echo -e "${YELLOW}--all removes every editor, ignoring the editor you chose ($EDITOR_CHOICE).${RESET}"
    EDITOR_CHOICE=""
fi

# --- Menus ---
EDITOR_NAMES=()
for ed in "${EDITOR_IDS[@]}"; do
    load_editor "$ed"
    EDITOR_NAMES+=("$EDITOR_NAME")
done

# Shows the title in $1, the options from $3 on numbered from 1 and "0) $2",
# and asks until it gets one. Leaves its number in MENU_CHOICE, or "" if
# input ended (Ctrl+D).
ask_menu() {
    local title="$1" zero_label="$2" i opt
    shift 2
    while true; do
        echo -e "\n${BLUE}${title}${RESET}"
        i=1
        for opt in "$@"; do
            echo "  $i) $opt"
            i=$((i + 1))
        done
        echo "  0) $zero_label"
        if ! read -r -p "Choose an option: " MENU_CHOICE; then
            MENU_CHOICE=""
            echo
            return 0
        fi
        case "$MENU_CHOICE" in
            ''|*[!0-9]*) ;;
            *)
                MENU_CHOICE=$((10#$MENU_CHOICE))
                if [ "$MENU_CHOICE" -le $# ]; then
                    return 0
                fi
                ;;
        esac
        echo -e "${YELLOW}Invalid option, try again.${RESET}"
    done
}

quit_menu() {
    echo -e "${YELLOW}Nothing done.${RESET}"
    exit 0
}

# With nothing to do on the command line, ask: first the action, then the
# editor, where 0 goes back to the first menu. -u alone goes straight to the
# uninstall menu, where 0 exits. --clean without an editor cleans them all.
if [ -z "$EDITOR_CHOICE" ] && [ "$UNINSTALL_ALL" = 0 ] && [ "$CLEAN" = 0 ]; then
    if [ -t 0 ]; then
        UNINSTALL_FROM_ARGS="$UNINSTALL"
        while true; do
            if [ "$UNINSTALL_FROM_ARGS" = 1 ]; then
                ZERO_LABEL="Exit"
            else
                ask_menu "What do you want to do?" "Exit" \
                    "Install or update an editor" \
                    "Uninstall an editor" \
                    "Clean leftover files"
                # Forget what was chosen before coming back to this menu.
                UNINSTALL=0
                case "$MENU_CHOICE" in
                    1) ;;
                    2) UNINSTALL=1 ;;
                    3) CLEAN=1; break ;;
                    *) quit_menu ;;
                esac
                ZERO_LABEL="Back"
            fi

            if [ "$UNINSTALL" = 1 ]; then
                ask_menu "Which editor do you want to uninstall?" "$ZERO_LABEL" \
                    "${EDITOR_NAMES[@]}" "All of them, and update-ide itself"
            else
                ask_menu "Which editor do you want to install or update?" "$ZERO_LABEL" \
                    "${EDITOR_NAMES[@]}"
            fi
            case "$MENU_CHOICE" in
                "") quit_menu ;;
                0)
                    if [ "$UNINSTALL_FROM_ARGS" = 1 ]; then
                        quit_menu
                    fi
                    ;;
                *)
                    # The option after the last editor is "All of them".
                    if [ "$MENU_CHOICE" -gt ${#EDITOR_IDS[@]} ]; then
                        UNINSTALL_ALL=1
                    else
                        EDITOR_CHOICE="${EDITOR_IDS[$((MENU_CHOICE - 1))]}"
                    fi
                    break
                    ;;
            esac
        done
    elif [ "$UNINSTALL" = 1 ]; then
        # Never guess which editor to delete.
        echo -e "${RED}No editor specified and not running interactively.${RESET}"
        echo -e "${YELLOW}Use $(join_or "${EDITOR_IDS[@]/#/--}" --all) with --uninstall.${RESET}"
        exit 1
    else
        echo -e "${YELLOW}No editor specified and not running interactively, defaulting to ${EDITOR_NAMES[0]}.${RESET}"
        echo -e "${YELLOW}(use $(join_or "${EDITOR_IDS[@]/#/--}") to choose explicitly)${RESET}"
        EDITOR_CHOICE="${EDITOR_IDS[0]}"
    fi
fi

# Folder that goes on PATH for an install in $1 (every editor uses bin/).
editor_bin_path() {
    echo "$1/bin"
}

# PATH lines older versions of this script wrote for an install of the loaded
# editor in $1.
legacy_rc_exports() {
    local dir
    for dir in "${LEGACY_PATH_DIRS[@]}"; do
        echo "export PATH=\"$1/$dir:\$PATH\""
    done
}

# Removes from rc file $1 the PATH lines this script added: each export line
# listed in $2 (newline-separated), the "# Add ... to PATH" comment right
# above it and the blank line above that. Nothing else in the file changes.
remove_rc_lines() {
    local rc="$1" exports="$2" cleaned
    [ -f "$rc" ] || return 0
    cleaned=$(awk -v exports="$exports" '
        BEGIN { n = split(exports, e, "\n"); for (i = 1; i <= n; i++) if (e[i] != "") E[e[i]] = 1 }
        { line[NR] = $0 }
        END {
            for (i = 1; i <= NR; i++) {
                if (line[i] in E) {
                    drop[i] = 1
                    if (i > 1 && line[i-1] ~ /^# Add .* to PATH$/) {
                        drop[i-1] = 1
                        if (i > 2 && line[i-2] == "") drop[i-2] = 1
                    }
                }
            }
            for (i = 1; i <= NR; i++) if (!drop[i]) print line[i]
        }' "$rc")
    if [ "$cleaned" != "$(cat "$rc")" ]; then
        cp "$rc" "$rc.update-ide.bak"
        printf '%s\n' "$cleaned" > "$rc"
        echo -e "${GREEN}Cleaned PATH lines from $rc (backup: $rc.update-ide.bak)${RESET}"
    fi
}

# --- Desktop entries ---
# Desktops look up a window's name and icon in this folder, not in ~/Desktop.
APPS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"

# Prints the .desktop content for the loaded editor, installed in $TARGET_DIR.
desktop_entry() {
    local icon="" candidate
    for candidate in "${ICONS[@]}"; do
        if [ -f "$TARGET_DIR/$candidate" ]; then
            icon="$TARGET_DIR/$candidate"
            break
        fi
    done
    if [ -z "$icon" ]; then
        echo -e "${YELLOW}Warning: could not find the $EDITOR_LABEL icon, so the launcher may not show one.${RESET}" >&2
        icon="$TARGET_DIR/${ICONS[0]}"
    fi
    cat <<EOF
[Desktop Entry]
Name=${EDITOR_LABEL}
Comment=${EDITOR_COMMENT}
Exec=${EDITOR_BIN_PATH}/${BIN_NAME}${EXEC_FLAGS:+ $EXEC_FLAGS} %F
Icon=${icon}
Type=Application
Terminal=false
Categories=Development;IDE;
StartupWMClass=${STARTUP_WM_CLASS}
EOF
}

# True if the .desktop file $1 starts the loaded editor from a folder this
# script installs to, so entries the user made are never touched.
is_our_entry() {
    grep -Fq -e "Exec=$HOME/sgoinfre/$EDITOR_SUBDIR/" -e "Exec=$HOME/opt/$EDITOR_SUBDIR/" "$1" 2>/dev/null
}

# Adds the loaded editor to the applications menu. The file is named after the
# app id its windows use, which is how Wayland desktops match them. A failure
# here is only a warning: the editor itself is already installed.
install_menu_entry() {
    local file="$APPS_DIR/$DESKTOP_ID.desktop" content
    if [ -e "$file" ] && ! is_our_entry "$file"; then
        echo -e "${YELLOW}$file already exists and isn't ours, leaving it as it is.${RESET}"
        return 0
    fi
    content="$(desktop_entry)"
    if [ -f "$file" ] && [ "$content" = "$(cat "$file")" ]; then
        return 0
    fi
    if mkdir -p "$APPS_DIR" 2>/dev/null && { printf '%s\n' "$content" > "$file"; } 2>/dev/null; then
        echo -e "${GREEN}Applications menu entry created: $file${RESET}"
    else
        echo -e "${YELLOW}Warning: could not write $file${RESET}"
    fi
}

# --- Leftovers and deleting ---
# Prints, one per line, what interrupted installs and updates of the loaded
# editor left behind: old installs moved aside on update
# (<editor>.old-ide.<time>) whose background rm failed, usually because a file
# in them was open on another machine; half-done AppImage extractions;
# downloads left in /tmp. Older versions of this script named the old
# installs <editor>.old.<time>: those count only if <time> is all digits, so
# other .old folders are never taken for them.
editor_leftovers() {
    local base p
    for base in "$HOME/sgoinfre" "$HOME/opt"; do
        for p in "$base/$EDITOR_SUBDIR".old-ide.* "$base/.${EDITOR_SUBDIR}-extract."*; do
            if [ -e "$p" ]; then echo "$p"; fi
        done
        for p in "$base/$EDITOR_SUBDIR".old.*; do
            case "${p##*.old.}" in
                ''|*[!0-9]*) ;;
                *) if [ -e "$p" ]; then echo "$p"; fi ;;
            esac
        done
    done
    find /tmp -maxdepth 1 -user "$(id -u)" -name "${EDITOR_SUBDIR}_????????????.tar.gz" 2>/dev/null || true
}

# True if a process on this machine runs a program from inside folder $1, as
# an editor left open while it was updated does: deleting it would break it.
# Processes on other machines can't be seen from here.
in_use_here() {
    local exe target
    for exe in /proc/[0-9]*/exe; do
        target="$(readlink "$exe" 2>/dev/null || true)"
        case "$target" in
            "$1"/*) return 0 ;;
        esac
    done
    return 1
}

# Asks before deleting, unless -y was given. $1 names the action for the
# message shown when there's no terminal to ask in.
confirm_or_exit() {
    if [ "$ASSUME_YES" = 1 ]; then
        return 0
    fi
    if [ -t 0 ]; then
        read -r -p "Continue? [y/N] " answer
        case "$answer" in
            y|Y|yes|YES|s|S|si|SI) ;;
            *) echo -e "${YELLOW}Cancelled, nothing was removed.${RESET}"; exit 0 ;;
        esac
    else
        echo -e "${RED}Not running interactively: add -y to confirm the $1.${RESET}"
        exit 1
    fi
}

# Deletes every path given and lists in FAILED the ones still there: on 42's
# NFS $HOME, files still open on another machine can't go yet.
remove_paths() {
    local p
    FAILED=()
    for p in "$@"; do
        rm -rf "$p" 2>/dev/null || true
        if [ -e "$p" ]; then FAILED+=("$p"); fi
    done
}

# Prints the keyring entries of the loaded editor, one object path per line.
# Electron apps keep there the key that encrypts their logins, with the app's
# name in "application" (KEYRING_APP); others are found by their exact label
# (KEYRING_LABEL). busctl talks to the keyring without secret-tool, which 42
# machines don't have.
keyring_items() {
    local item
    command -v busctl >/dev/null 2>&1 || return 0
    if [ -n "$KEYRING_APP" ]; then
        busctl --user call org.freedesktop.secrets /org/freedesktop/secrets \
            org.freedesktop.Secret.Service SearchItems "a{ss}" 2 \
            application "$KEYRING_APP" xdg:schema chrome_libsecret_os_crypt_password_v2 2>/dev/null \
            | grep -oE '"/[^"]+"' | tr -d '"' || true
    fi
    if [ -n "$KEYRING_LABEL" ]; then
        while IFS= read -r item; do
            if [ "$(busctl --user get-property org.freedesktop.secrets "$item" \
                org.freedesktop.Secret.Item Label 2>/dev/null)" = "s \"$KEYRING_LABEL\"" ]; then
                echo "$item"
            fi
        done < <(busctl --user get-property org.freedesktop.secrets \
            /org/freedesktop/secrets/aliases/default org.freedesktop.Secret.Collection Items 2>/dev/null \
            | grep -oE '"/[^"]+"' | tr -d '"' || true)
    fi
}

# Deletes the keyring entry at object path $1. A locked keyring would ask for
# the password instead, so that one stays; the caller checks afterwards.
delete_keyring_item() {
    busctl --user call org.freedesktop.secrets "$1" \
        org.freedesktop.Secret.Item Delete >/dev/null 2>&1 || true
}

# True if the GNOME dock has the menu entry $1 (e.g. code.desktop) pinned.
is_dock_favorite() {
    command -v gsettings >/dev/null 2>&1 \
        && gsettings get org.gnome.shell favorite-apps 2>/dev/null | grep -Fq "'$1'"
}

# Unpins the menu entry $1 from the GNOME dock, keeping the other icons.
remove_dock_favorite() {
    local favs id_re
    favs="$(gsettings get org.gnome.shell favorite-apps 2>/dev/null)" || return 0
    id_re="$(printf '%s' "$1" | sed 's/[.]/\\./g')"
    favs="$(printf '%s' "$favs" | sed -e "s/'$id_re', //" -e "s/, '$id_re'//" -e "s/'$id_re'//")"
    gsettings set org.gnome.shell favorite-apps "$favs" 2>/dev/null || true
}

# Lists what remove_paths couldn't delete, if anything, and exits with 1.
exit_if_failed() {
    local p
    if [ ${#FAILED[@]} -gt 0 ]; then
        echo -e "${YELLOW}\nSome files couldn't be deleted, probably because the editor is still open"
        echo -e "(maybe on another machine). Close it and run the same command again:${RESET}"
        for p in "${FAILED[@]}"; do
            echo "    $p"
        done
        exit 1
    fi
}

# --- Uninstall ---
if [ "$UNINSTALL" = 1 ]; then
    if [ "$UNINSTALL_ALL" = 1 ]; then
        EDITORS=("${EDITOR_IDS[@]}")
    else
        EDITORS=("$EDITOR_CHOICE")
    fi

    REMOVE_PATHS=()   # files and folders to delete
    RC_EXPORTS=""     # exact export lines to drop from .bashrc / .zshrc
    KEYRING_ITEMS=()  # "<editor>|<object path>" of keyring entries to delete
    DOCK_IDS=()       # menu entries to unpin from the dock
    LABELS=()
    shopt -s nullglob
    for ed in "${EDITORS[@]}"; do
        load_editor "$ed"
        LABELS+=("$EDITOR_LABEL")
        # The install folder depends on whether sgoinfre was writable at the
        # time, so look in both places.
        for base in "$HOME/sgoinfre" "$HOME/opt"; do
            dir="$base/$EDITOR_SUBDIR"
            [ -e "$dir" ] && REMOVE_PATHS+=("$dir")
            RC_EXPORTS+="export PATH=\"$(editor_bin_path "$dir"):\$PATH\""$'\n'
            RC_EXPORTS+="$(legacy_rc_exports "$dir")"$'\n'
        done
        # Also what interrupted updates and installs left behind.
        while IFS= read -r p; do
            REMOVE_PATHS+=("$p")
        done < <(editor_leftovers)
        [ -e "$HOME/Desktop/${EDITOR_SUBDIR}.desktop" ] && REMOVE_PATHS+=("$HOME/Desktop/${EDITOR_SUBDIR}.desktop")
        is_our_entry "$APPS_DIR/$DESKTOP_ID.desktop" && REMOVE_PATHS+=("$APPS_DIR/$DESKTOP_ID.desktop")
        # The dock icon goes even with --keep-data: it would point at nothing.
        is_dock_favorite "$DESKTOP_ID.desktop" && DOCK_IDS+=("$DESKTOP_ID.desktop")
        if [ "$KEEP_DATA" = 0 ]; then
            for p in "${DATA_DIRS[@]}"; do
                [ -e "$p" ] && REMOVE_PATHS+=("$p")
            done
            while IFS= read -r item; do
                [ -n "$item" ] && KEYRING_ITEMS+=("$EDITOR_LABEL|$item")
            done < <(keyring_items)
        fi
    done

    # With --all, update-ide removes itself too, and update-vscode, its old
    # name. ~/bin leaves PATH only if there was nothing else in it, since other
    # tools may live there.
    BIN_DIR="$HOME/bin"
    REMOVE_BIN_DIR=0
    if [ "$UNINSTALL_ALL" = 1 ]; then
        for p in "$BIN_DIR/update-ide" "$BIN_DIR"/.update-ide.* \
            "$BIN_DIR/update-vscode" "$BIN_DIR"/.update-vscode.*; do
            [ -e "$p" ] && REMOVE_PATHS+=("$p")
        done
        OTHER_BIN_FILES=()
        if [ -d "$BIN_DIR" ]; then
            for p in "$BIN_DIR"/* "$BIN_DIR"/.*; do
                case "$(basename "$p")" in
                    .|..|update-ide|.update-ide.*|update-vscode|.update-vscode.*) ;;
                    *) OTHER_BIN_FILES+=("$p") ;;
                esac
            done
            if [ ${#OTHER_BIN_FILES[@]} -eq 0 ]; then
                REMOVE_BIN_DIR=1
                RC_EXPORTS+="export PATH=\"$BIN_DIR:\$PATH\""$'\n'
            fi
        fi
    fi
    shopt -u nullglob

    RC_FILES=()
    for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
        [ -f "$rc" ] || continue
        while IFS= read -r line; do
            if [ -n "$line" ] && grep -Fxq -- "$line" "$rc"; then
                RC_FILES+=("$rc")
                break
            fi
        done <<< "$RC_EXPORTS"
    done

    echo -e "${BOLD}Uninstalling: $(IFS=,; echo "${LABELS[*]}" | sed 's/,/, /g')${RESET}"
    if [ ${#REMOVE_PATHS[@]} -eq 0 ] && [ ${#RC_FILES[@]} -eq 0 ] && [ "$REMOVE_BIN_DIR" = 0 ] \
        && [ ${#KEYRING_ITEMS[@]} -eq 0 ] && [ ${#DOCK_IDS[@]} -eq 0 ]; then
        echo -e "${YELLOW}Nothing to remove: no installation found.${RESET}"
        exit 0
    fi

    echo -e "${BLUE}This will delete:${RESET}"
    for p in "${REMOVE_PATHS[@]}"; do
        echo "    $p"
    done
    [ "$REMOVE_BIN_DIR" = 1 ] && echo "    $BIN_DIR (empty folder)"
    for rc in "${RC_FILES[@]}"; do
        echo "    PATH lines added by this script in $rc (a .bak copy is kept)"
    done
    for entry in "${KEYRING_ITEMS[@]}"; do
        echo "    ${entry%%|*}'s entry in the keyring (used for its logins)"
    done | sort -u
    for id in "${DOCK_IDS[@]}"; do
        echo "    $id from the dock's favorites"
    done
    if [ "$KEEP_DATA" = 1 ]; then
        echo -e "${YELLOW}Settings, extensions and logins are kept (--keep-data).${RESET}"
    else
        echo -e "${YELLOW}This includes settings, extensions and logins (add -k to keep them).${RESET}"
    fi
    if [ "$UNINSTALL_ALL" = 1 ] && [ "$REMOVE_BIN_DIR" = 0 ] && [ -d "$BIN_DIR" ]; then
        echo -e "${YELLOW}$BIN_DIR has other files, so it stays on your PATH.${RESET}"
    fi

    confirm_or_exit "uninstall"

    remove_paths "${REMOVE_PATHS[@]}"
    [ "$REMOVE_BIN_DIR" = 1 ] && rmdir "$BIN_DIR" 2>/dev/null || true
    for rc in "${RC_FILES[@]}"; do
        remove_rc_lines "$rc" "$RC_EXPORTS"
    done
    for entry in "${KEYRING_ITEMS[@]}"; do
        delete_keyring_item "${entry#*|}"
    done
    for id in "${DOCK_IDS[@]}"; do
        remove_dock_favorite "$id"
    done

    # Entries in a locked keyring couldn't be deleted without its password.
    KEYRING_LEFT=()
    for ed in "${EDITORS[@]}"; do
        load_editor "$ed"
        if [ "$KEEP_DATA" = 0 ] && [ -n "$(keyring_items)" ]; then
            KEYRING_LEFT+=("$EDITOR_LABEL")
        fi
    done
    if [ ${#KEYRING_LEFT[@]} -gt 0 ]; then
        echo -e "${YELLOW}Couldn't delete the keyring entry of: $(IFS=,; echo "${KEYRING_LEFT[*]}" | sed 's/,/, /g') (is the keyring locked?)."
        echo -e "You can delete it in the Passwords and Keys app, under \"Login\".${RESET}"
    fi

    exit_if_failed
    echo -e "${GREEN}\n✔ Uninstalled: $(IFS=,; echo "${LABELS[*]}" | sed 's/,/, /g')${RESET}"
    echo -e "Open a new terminal for the PATH change to take effect."
    exit 0
fi

# --- Clean up leftovers ---
# Deletes only what interrupted installs and updates left behind: the editors,
# their settings and the rc files are never touched.
if [ "$CLEAN" = 1 ]; then
    if [ -n "$EDITOR_CHOICE" ]; then
        EDITORS=("$EDITOR_CHOICE")
    else
        EDITORS=("${EDITOR_IDS[@]}")
    fi

    REMOVE_PATHS=()
    IN_USE=()
    for ed in "${EDITORS[@]}"; do
        load_editor "$ed"
        while IFS= read -r p; do
            if in_use_here "$p"; then
                IN_USE+=("$p")
            else
                REMOVE_PATHS+=("$p")
            fi
        done < <(editor_leftovers)
    done
    # Temp files of an interrupted self-update belong to no editor.
    if [ -z "$EDITOR_CHOICE" ] && [ -n "$SELF_PATH" ]; then
        for p in "$(dirname "$SELF_PATH")"/.update-ide.* "$(dirname "$SELF_PATH")"/.update-vscode.*; do
            if [ -e "$p" ]; then REMOVE_PATHS+=("$p"); fi
        done
    fi

    if [ ${#IN_USE[@]} -gt 0 ]; then
        echo -e "${YELLOW}Kept, because an editor open on this machine still runs from them"
        echo -e "(close it and run this again to delete them):${RESET}"
        for p in "${IN_USE[@]}"; do
            echo "    $p"
        done
    fi
    if [ ${#REMOVE_PATHS[@]} -eq 0 ]; then
        if [ ${#IN_USE[@]} -eq 0 ]; then
            echo -e "${GREEN}No leftover files found. Nothing to clean.${RESET}"
        else
            echo -e "${GREEN}Nothing else to clean.${RESET}"
        fi
        exit 0
    fi

    echo -e "${BLUE}This will delete:${RESET}"
    for p in "${REMOVE_PATHS[@]}"; do
        echo "    $p ($(du -sh "$p" 2>/dev/null | cut -f1))"
    done
    confirm_or_exit "cleanup"

    remove_paths "${REMOVE_PATHS[@]}"
    exit_if_failed
    echo -e "${GREEN}\n✔ Leftover files deleted.${RESET}"
    exit 0
fi

load_editor "$EDITOR_CHOICE"
echo -e "${GREEN}Selected editor: $EDITOR_LABEL${RESET}"

# Generate random temp filename
TMPFILE="/tmp/${EDITOR_SUBDIR}_$(tr -dc A-Za-z0-9 </dev/urandom | head -c 12).tar.gz"

# Target directory
# Prefer sgoinfre (42 campus storage) if it exists and is writable,
# otherwise fall back to ~/opt/<editor> for non-42 / no-sgoinfre setups.
if [ -d "$HOME/sgoinfre" ] && [ -w "$HOME/sgoinfre" ]; then
    TARGET_DIR="$HOME/sgoinfre/$EDITOR_SUBDIR"
    echo -e "${BLUE}sgoinfre detected, installing there.${RESET}"
else
    TARGET_DIR="$HOME/opt/$EDITOR_SUBDIR"
    echo -e "${YELLOW}sgoinfre not found or not writable, falling back to $TARGET_DIR${RESET}"
fi
EDITOR_BIN_PATH="$(editor_bin_path "$TARGET_DIR")"

# Detect shell and choose rc file
case "$SHELL" in
    */zsh)
        RC_FILE="$HOME/.zshrc"
        ;;
    */bash)
        RC_FILE="$HOME/.bashrc"
        ;;
    *)
        echo -e "${YELLOW}Unknown shell ($SHELL), defaulting to .bashrc${RESET}"
        RC_FILE="$HOME/.bashrc"
        ;;
esac
echo -e "${BLUE}Using rc file:${RESET} $RC_FILE"

# --- Version check: skip the whole update dance if already on latest stable ---
"$FIND_RELEASE"

CURRENT_VERSION=""
if [ -x "$EDITOR_BIN_PATH/$BIN_NAME" ]; then
    # Only the number: some print more, like "Zed 1.2.3 <commit> - <path>".
    CURRENT_VERSION=$("$EDITOR_BIN_PATH/$BIN_NAME" --version 2>/dev/null \
        | head -n1 | grep -oE '[0-9]+(\.[0-9]+)*' | head -n1 || true)
fi

if [ -n "$NEEDS_REINSTALL" ] && [ -d "$TARGET_DIR" ] && "$NEEDS_REINSTALL"; then
    echo -e "${YELLOW}$EDITOR_LABEL was installed by an older version of this script; reinstalling to update its setup.${RESET}"
elif [ -n "$LATEST_VERSION" ] && [ -n "$CURRENT_VERSION" ] && [ "$CURRENT_VERSION" = "$LATEST_VERSION" ]; then
    echo -e "${GREEN}Already up to date (version $CURRENT_VERSION). Nothing to do.${RESET}"
    # Installs made before this script wrote the menu entry don't have one.
    install_menu_entry
    # Nor do they have the latest patches, which need no download.
    if [ -n "$PATCH" ]; then "$PATCH"; fi
    exit 0
fi

if [ -n "$LATEST_VERSION" ]; then
    if [ -n "$CURRENT_VERSION" ]; then
        echo -e "${YELLOW}Installed version: $CURRENT_VERSION — latest stable: $LATEST_VERSION. Updating...${RESET}"
    else
        echo -e "${YELLOW}No existing installation detected. Installing latest stable ($LATEST_VERSION)...${RESET}"
    fi
else
    echo -e "${YELLOW}Could not reach the update API, proceeding with install/update anyway.${RESET}"
fi

if [ -z "$DOWNLOAD_URL" ]; then
    echo -e "${RED}Could not determine the $EDITOR_LABEL download URL.${RESET}"
    echo -e "${YELLOW}Check your connection. It can also happen if GitHub limits your requests: try again later.${RESET}"
    exit 1
fi

# --- Handle existing installation (update case) ---
if [ -d "$TARGET_DIR" ]; then
    echo -e "${YELLOW}Existing installation found at $TARGET_DIR${RESET}"

    # Best-effort: kill anything *on this machine* with open file handles
    # inside TARGET_DIR. This helps in the common local case, but on 42's
    # NFS-shared $HOME it often finds nothing, because the process holding
    # the file can be running on a *different* cluster machine entirely
    # (e.g. the editor left open on another PC on campus) — invisible to
    # fuser/lsof here and impossible to kill from this host.
    if command -v fuser >/dev/null 2>&1; then
        echo -e "${YELLOW}Checking for local processes with open files in $TARGET_DIR...${RESET}"
        fuser -k "$TARGET_DIR" >/dev/null 2>&1 || true
        sleep 1
    elif command -v lsof >/dev/null 2>&1; then
        PIDS=$(lsof -t +D "$TARGET_DIR" 2>/dev/null || true)
        if [ -n "$PIDS" ]; then
            echo -e "${YELLOW}Killing local processes with open files in $TARGET_DIR: $PIDS${RESET}"
            kill $PIDS 2>/dev/null || true
            sleep 1
            kill -9 $PIDS 2>/dev/null || true
        fi
    fi

    # Rather than requiring a full rm -rf to succeed before updating (which
    # blocks forever if a handle is held open on another machine), rename
    # the old install out of the way. A rename is just a metadata change on
    # the parent directory entry, so it succeeds even if files inside it
    # are still open elsewhere on the NFS share.
    # "old-ide" so it can't be mistaken for other .old folders (see
    # editor_leftovers).
    OLD_DIR="${TARGET_DIR}.old-ide.$(date +%s)"
    echo -e "${MAGENTA}Moving previous installation aside for update...${RESET}"
    mv "$TARGET_DIR" "$OLD_DIR"

    # Try to clean up the old copy in the background without blocking the
    # install. If it's still busy (remote handle), it's simply left behind
    # as leftover .nfsXXXXXXXX debris until that handle is released — it
    # doesn't stop the new installation from proceeding.
    ( rm -rf "$OLD_DIR" >/dev/null 2>&1 & )
fi

echo -e "${MAGENTA}Downloading $EDITOR_LABEL to $TMPFILE ...${RESET}"
curl -fsSL "$DOWNLOAD_URL" -o "$TMPFILE"

echo -e "${MAGENTA}Extracting $EDITOR_LABEL...${RESET}"
"$UNPACK"
if [ -n "$SETUP" ]; then "$SETUP"; fi
if [ -n "$PATCH" ]; then "$PATCH"; fi

echo -e "${MAGENTA}Cleaning up...${RESET}"
rm -f "$TMPFILE"

# Drop PATH lines that older versions of this script wrote for this editor, in
# both rc files.
LEGACY_EXPORTS="$(legacy_rc_exports "$TARGET_DIR")"
if [ -n "$LEGACY_EXPORTS" ]; then
    for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
        remove_rc_lines "$rc" "$LEGACY_EXPORTS"
    done
fi

# Add PATH entry only if not already in rc file
if ! grep -q "$EDITOR_BIN_PATH" "$RC_FILE" 2>/dev/null; then
    echo -e "${BLUE}Adding $EDITOR_LABEL path to $RC_FILE${RESET}"
    {
        echo ""
        echo "# Add $EDITOR_LABEL to PATH"
        echo "export PATH=\"$EDITOR_BIN_PATH:\$PATH\""
    } >> "$RC_FILE"
else
    echo -e "${YELLOW}$EDITOR_LABEL path already present in $RC_FILE, skipping.${RESET}"
fi

# Create desktop entry
DESKTOP_FILE="$HOME/Desktop/${EDITOR_SUBDIR}.desktop"
DESKTOP_FILE_CONTENT="$(desktop_entry)"

mkdir -p "$HOME/Desktop"
echo -e "${BLUE}Creating desktop entry at $DESKTOP_FILE ...${RESET}"
echo "$DESKTOP_FILE_CONTENT" > "$DESKTOP_FILE"
chmod +x "$DESKTOP_FILE"

# Mark the .desktop file as trusted on GNOME/Nautilus so it doesn't
# show up as "untrusted" and require a manual right-click > Allow Launching
if command -v gio >/dev/null 2>&1; then
    gio set "$DESKTOP_FILE" metadata::trusted true 2>/dev/null || true
fi

install_menu_entry

echo -e "${GREEN}\n✔ $EDITOR_LABEL installed in $TARGET_DIR${RESET}"
echo -e "${GREEN}Desktop launcher created: $DESKTOP_FILE${RESET}"

# Automatically apply the new PATH to the current terminal session.
# A plain `source "$RC_FILE"` here would only affect this script's own
# subshell and be lost the moment the script exits, so instead we
# `exec` a fresh login shell in its place. This replaces the script's
# process with a new shell that re-reads "$RC_FILE" itself, meaning
# the updated PATH shows up immediately in the same terminal window
# with no manual "source" step needed.
echo -e "${MAGENTA}Reloading shell to apply PATH changes...${RESET}"
exec "$SHELL" -l
