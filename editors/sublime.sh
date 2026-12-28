# Sublime Text (https://www.sublimetext.com) is paid software with a free trial
# that has no time limit, only a reminder to buy it now and then.
editor_sublime() {
    EDITOR_NAME="Sublime Text"
    EDITOR_LABEL="Sublime Text"
    EDITOR_COMMENT="Sophisticated text editor for code, markup and prose"
    BIN_NAME="subl"
    DESKTOP_ID="sublime_text"
    # It takes the class from the command that starts it.
    STARTUP_WM_CLASS="Subl"
    ICONS=("Icon/256x256/sublime-text.png")
    # Settings, packages and license; cache.
    DATA_DIRS=("$HOME/.config/sublime-text" "$HOME/.cache/sublime-text")
    FIND_RELEASE="find_sublime_release"
    SETUP="setup_sublime"
}

# Its versions are build numbers, like "4215". This is the file Sublime Text
# itself reads to look for updates.
find_sublime_release() {
    LATEST_VERSION=$(curl -sSL "https://www.sublimetext.com/updates/4/stable_update_check" 2>/dev/null \
        | grep -oP '"latest_version"\s*:\s*\K[0-9]+' | head -n1 || true)
    DOWNLOAD_URL=""
    if [ -n "$LATEST_VERSION" ]; then
        DOWNLOAD_URL="https://download.sublimetext.com/sublime_text_build_${LATEST_VERSION}_x64.tar.xz"
    fi
}

# The download has no bin/ folder, and only its bin/ goes on PATH.
setup_sublime() {
    mkdir -p "$TARGET_DIR/bin"
    ln -s ../sublime_text "$TARGET_DIR/bin/subl"
}
