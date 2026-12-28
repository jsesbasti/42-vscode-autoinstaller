# Zed (https://zed.dev) isn't based on VS Code. It draws its windows with
# Vulkan, so it needs a working graphics driver: without one it's slow or
# doesn't open.
editor_zed() {
    EDITOR_NAME="Zed"
    EDITOR_LABEL="Zed"
    EDITOR_COMMENT="A high-performance, multiplayer code editor."
    BIN_NAME="zed"
    DESKTOP_ID="dev.zed.Zed"
    STARTUP_WM_CLASS="dev.zed.Zed"
    ICONS=("share/icons/hicolor/512x512/apps/zed.png")
    # Settings; extensions, database and logs; cache; state; and the server it
    # leaves here when someone connects to this machine from another Zed.
    DATA_DIRS=("$HOME/.config/zed" "$HOME/.local/share/zed" "$HOME/.cache/zed"
        "${XDG_STATE_HOME:-$HOME/.local/state}/zed" "$HOME/.zed_server")
    # The Zed login and the API keys of AI providers all have this label.
    KEYRING_LABEL="zed-github-account"
    FIND_RELEASE="find_zed_release"
    SETUP="setup_zed"
}

find_zed_release() {
    github_release "zed-industries/zed" 'zed-linux-x86_64\.tar\.gz'
}

# Zed updates itself, but only in place if its folder is called zed.app:
# otherwise it installs a second copy in ~/.local/zed.app, which takes about
# 250 MB of 42's small $HOME, and this one stays old. ZED_UPDATE_EXPLANATION
# is Zed's own way to turn that off for packaged installs, and it's the text
# shown if you look for updates from its menu. So bin/zed becomes a small
# script that sets it and runs the real command, kept next to it because that
# one finds the rest of Zed from its own folder.
setup_zed() {
    local bin="$TARGET_DIR/bin"
    mv "$bin/zed" "$bin/zed-cli"
    cat > "$bin/zed" <<'SCRIPT'
#!/bin/sh
# --- Added by update-vscode: turn off Zed's own updates ---
export ZED_UPDATE_EXPLANATION="Zed was installed with update-vscode. To update it, close Zed and run: update-vscode --zed"
exec "$(dirname "$(readlink -f "$0")")/zed-cli" "$@"
SCRIPT
    chmod +x "$bin/zed"
}
