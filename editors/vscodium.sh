editor_vscodium() {
    EDITOR_NAME="VSCodium"
    EDITOR_LABEL="VSCodium"
    BIN_NAME="codium"
    EXEC_FLAGS="--no-sandbox"
    DESKTOP_ID="codium"
    STARTUP_WM_CLASS="VSCodium"
    ICONS=("resources/app/resources/linux/code.png"
        "resources/app/resources/linux/codium.png"
        "resources/app/resources/linux/vscodium.png")
    # Unlike VS Code, it writes its logs outside ~/.config.
    DATA_DIRS=("$HOME/.config/VSCodium" "$HOME/.vscode-oss" "$HOME/.vscode-oss-shared"
        "${XDG_STATE_HOME:-$HOME/.local/state}/VSCodium")
    KEYRING_APP="VSCodium"
    FIND_RELEASE="find_vscodium_release"
}

# VSCodium's release assets include several linux-x64 .tar.gz files, e.g.:
#   VSCodium-linux-x64-<version>.tar.gz       <- full desktop app (what we want)
#   vscodium-reh-linux-x64-<version>.tar.gz   <- headless "Remote Extension
#                                                 Host" server build, just a
#                                                 single CLI binary, no GUI
# A loose "contains linux-x64 and ends in .tar.gz" match can pick the reh
# build instead, which extracts to a single non-functional "codium" binary.
# The real package name is capitalized ("VSCodium-..."), the reh one isn't,
# so match that prefix case-sensitively to grab the right asset.
find_vscodium_release() {
    github_release "VSCodium/vscodium" 'VSCodium-linux-x64-[^"/]*\.tar\.gz'
}
