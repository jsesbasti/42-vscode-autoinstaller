editor_vscode() {
    EDITOR_NAME="VS Code"
    EDITOR_LABEL="Visual Studio Code"
    BIN_NAME="code"
    EXEC_FLAGS="--no-sandbox"
    DESKTOP_ID="code"
    STARTUP_WM_CLASS="Code"
    ICONS=("resources/app/resources/linux/code.png")
    # Settings and logins, extensions, storage shared between windows.
    DATA_DIRS=("$HOME/.config/Code" "$HOME/.vscode" "$HOME/.vscode-shared")
    # Electron keeps the key that encrypts logins in the keyring, under the
    # app's name.
    KEYRING_APP="Code"
    FIND_RELEASE="find_vscode_release"
}

# VS Code's public update API returns the current stable version directly.
find_vscode_release() {
    LATEST_VERSION=$(curl -sSL "https://update.code.visualstudio.com/api/latest/linux-x64/stable" 2>/dev/null \
        | grep -oP '"productVersion"\s*:\s*"\K[^"]+' || true)
    DOWNLOAD_URL="https://code.visualstudio.com/sha/download?build=stable&os=linux-x64"
}
