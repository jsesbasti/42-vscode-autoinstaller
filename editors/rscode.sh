# RSCode (https://github.com/rokartur/rscode) is VS Code rebuilt in Rust, not
# Electron, so it doesn't take --no-sandbox. Its .tar.gz is linked against the
# system's WebKitGTK 4.1 and a recent glibc, which 42 machines may lack (and
# we can't sudo apt install). The AppImage bundles those libraries and is
# built on an older Ubuntu, so we use that.
editor_rscode() {
    EDITOR_NAME="RSCode"
    EDITOR_LABEL="RSCode"
    BIN_NAME="rscode"
    DESKTOP_ID="com.rokartur.rscode"
    STARTUP_WM_CLASS="com.rokartur.rscode"
    ICONS=("rscode.png")
    # ~/.rscode holds settings and extensions too. RSCode isn't Electron and
    # keeps no key in the keyring. ~/.config/RSCode is for installs from older
    # versions of RSCode.
    DATA_DIRS=("$HOME/.rscode" "$HOME/.vscode-gpui-shared" "$HOME/.cache/rscode" "$HOME/.config/RSCode")
    # It used to go through a launcher/ wrapper around AppRun.
    LEGACY_PATH_DIRS=("launcher")
    FIND_RELEASE="find_rscode_release"
    UNPACK="unpack_appimage"
    SETUP="setup_rscode"
    PATCH="patch_rscode_detach"
    NEEDS_REINSTALL="rscode_lacks_setup"
}

find_rscode_release() {
    github_release "rokartur/rscode" 'RSCode-[^"/]*-linux-x64\.AppImage'
}

# RSCode installs made by older versions of this script use a launcher/
# wrapper and leave bin/rscode without the WebKit setup: those have to be
# reinstalled even when the version matches, so they move to bin/rscode.
# The marks this script leaves in bin/rscode keep its old name, update-vscode:
# changing them would reinstall and patch again the installs that have them.
rscode_lacks_setup() {
    ! grep -q "Added by update-vscode" "$TARGET_DIR/bin/$BIN_NAME" 2>/dev/null
}

setup_rscode() {
    # PATH and the desktop launcher use the AppImage's own bin/rscode, the CLI
    # script that opens files and folders and returns to the terminal. The
    # bundled WebKit only finds its helper processes through the descriptor
    # and variables that AppRun sets up (RSCode's bundle-appimage points it at
    # /proc/self/fd/9), so the same setup goes at the top of bin/rscode. The
    # CLI starts the window with its own environment and descriptors, so the
    # window gets them too.
    RSCODE_CLI="$TARGET_DIR/bin/$BIN_NAME"
    if [ ! -f "$RSCODE_CLI" ]; then
        echo -e "${RED}The RSCode AppImage has no bin/$BIN_NAME; can't set up the command.${RESET}"
        exit 1
    fi
    RSCODE_SETUP=$(cat <<'EOF'
# --- Added by update-vscode: set up the bundled WebKit as the AppImage's AppRun does ---
__rscode_root="$(dirname "$(dirname "$(readlink -f "$0")")")"
if [ -d "$__rscode_root/webkit" ]; then
    # Mesa's software Vulkan can show black frames under X11 without a GPU.
    __rscode_render_node=0
    for __rscode_node in /dev/dri/renderD* /dev/nvidiactl; do
        [ -c "$__rscode_node" ] && __rscode_render_node=1
    done
    if [ -n "$DISPLAY" ] && [ -z "$WAYLAND_DISPLAY" ] && [ "$__rscode_render_node" = 0 ] &&
       [ -z "${VK_ICD_FILENAMES+x}${VK_DRIVER_FILES+x}${VK_ADD_DRIVER_FILES+x}" ]; then
        for __rscode_driver in /usr/share/vulkan/icd.d/lvp_icd*.json; do
            [ -f "$__rscode_driver" ] && export VK_ICD_FILENAMES=/dev/null
        done
    fi
    exec 9<"$__rscode_root/webkit"
    export WEBKIT_INJECTED_BUNDLE_PATH="$__rscode_root/webkit/injected-bundle"
    export GIO_EXTRA_MODULES="$__rscode_root/gio${GIO_EXTRA_MODULES:+:$GIO_EXTRA_MODULES}"
    export GSETTINGS_SCHEMA_DIR="$__rscode_root/schemas"
fi
unset __rscode_root __rscode_render_node __rscode_node __rscode_driver
# --- End of update-vscode block ---
EOF
)
    # Insert it right after the shebang line.
    { head -n1 "$RSCODE_CLI"; printf '%s\n' "$RSCODE_SETUP"; tail -n +2 "$RSCODE_CLI"; } > "$RSCODE_CLI.new"
    chmod +x "$RSCODE_CLI.new"
    mv "$RSCODE_CLI.new" "$RSCODE_CLI"
}

# Makes RSCode's window independent of the terminal that opens it.
# bin/rscode comes from VS Code, whose last line runs resources/app/out/cli.js
# with ELECTRON_RUN_AS_NODE. VS Code's cli.js starts the window with
# spawn({ detached: true }), so it gets its own session (setsid) and closing
# the terminal doesn't touch it. RSCode ships no cli.js: its binary opens the
# window itself and stays in the terminal's session, so closing the terminal
# sends it SIGHUP and the editor dies, or freezes if it was still starting.
# This puts setsid in front of that line, as cli.js would. Commands that print
# to the terminal or wait on it (--version, --wait, --install-extension...)
# still run in it. Running it again on a patched file changes nothing.
RSCODE_DETACH_MARKER="# --- Added by update-vscode: detach the window from the terminal ---"
RSCODE_LAUNCH_LINE='ELECTRON_RUN_AS_NODE=1 "$ELECTRON" "$CLI" "$@"'
patch_rscode_detach() {
    local cli="$TARGET_DIR/bin/$BIN_NAME"
    grep -Fq "$RSCODE_DETACH_MARKER" "$cli" 2>/dev/null && return 0
    if ! grep -Fxq "$RSCODE_LAUNCH_LINE" "$cli" 2>/dev/null; then
        echo -e "${YELLOW}Warning: $cli doesn't have the expected launch line, so closing the terminal may still close $EDITOR_LABEL.${RESET}"
        return 0
    fi
    RSCODE_DETACH_BLOCK="$RSCODE_DETACH_MARKER"$'\n'$(cat <<'EOF'
# RSCode has no cli.js to start the window in its own session, as VS Code's
# does, so do it here: otherwise closing the terminal kills or freezes it.
__rscode_detach=1
case "$1" in
    tunnel|serve-web) __rscode_detach=0 ;;
esac
for __rscode_arg in "$@"; do
    case "$__rscode_arg" in
        -|-h|--help|-v|--version|-s|--status|-w|--wait|--verbose|--telemetry)
            __rscode_detach=0 ;;
        --list-extensions|--show-versions|--update-extensions)
            __rscode_detach=0 ;;
        --install-extension|--install-extension=*|--uninstall-extension|--uninstall-extension=*)
            __rscode_detach=0 ;;
        --locate-extension|--locate-extension=*)
            __rscode_detach=0 ;;
        --locate-shell-integration-path|--locate-shell-integration-path=*)
            __rscode_detach=0 ;;
    esac
done
if [ "$__rscode_detach" = 1 ] && command -v setsid >/dev/null 2>&1; then
    unset __rscode_detach __rscode_arg
    ELECTRON_RUN_AS_NODE=1 setsid -f "$ELECTRON" "$CLI" "$@" </dev/null >/dev/null 2>&1
    exit $?
fi
unset __rscode_detach __rscode_arg
# --- End of update-vscode block ---
EOF
)
    RSCODE_DETACH_BLOCK="$RSCODE_DETACH_BLOCK" awk -v line="$RSCODE_LAUNCH_LINE" \
        '$0 == line { print ENVIRON["RSCODE_DETACH_BLOCK"] } { print }' "$cli" > "$cli.new"
    chmod +x "$cli.new"
    mv "$cli.new" "$cli"
}
