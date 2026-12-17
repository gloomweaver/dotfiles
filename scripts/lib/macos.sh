#!/bin/bash
# macOS package management (Homebrew + Brewfile.mac) and system defaults.
# Compatible with Bash 3.2+.

ensure_homebrew() {
    if command_exists brew; then
        ok "Homebrew already installed"
        return 0
    fi

    # Check standard install locations before installing fresh
    if [[ -x /opt/homebrew/bin/brew ]]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
        ok "Homebrew loaded from /opt/homebrew"
        return 0
    elif [[ -x /usr/local/bin/brew ]]; then
        eval "$(/usr/local/bin/brew shellenv)"
        ok "Homebrew loaded from /usr/local"
        return 0
    fi

    if [[ "${DRY_RUN:-0}" == "1" ]]; then
        info "[dry-run] Install Homebrew"
        return 0
    fi

    info "Installing Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    eval "$(/opt/homebrew/bin/brew shellenv)" 2>/dev/null || eval "$(/usr/local/bin/brew shellenv)"
    ok "Homebrew installed"
}

# Install selected Brewfile.mac bundles:
#   want_cli=1   -> taps + brew formulae + uv tools
#   want_casks=1 -> taps + GUI casks & fonts
macos_install_brewfile() {
    local want_cli="$1"
    local want_casks="$2"
    local brewfile="$DOTFILES_DIR/Brewfile.mac"

    if [[ ! -f "$brewfile" ]]; then
        warn "Brewfile.mac not found, skipping"
        return 0
    fi

    if [[ "$want_cli" == "0" && "$want_casks" == "0" ]]; then
        return 0
    fi

    ui_step "macOS · Homebrew Packages"
    ensure_homebrew

    if [[ "$want_cli" == "1" && "$want_casks" == "1" ]]; then
        if [[ "${DRY_RUN:-0}" == "1" ]]; then
            info "[dry-run] brew bundle --file=$brewfile"
            return 0
        fi
        info "Running full Brewfile.mac (formulae + casks + fonts)..."
        brew bundle --file="$brewfile"
        rm -f "${brewfile}.lock.json"
        ok "Brewfile.mac applied"
        return 0
    fi

    local tmp_brewfile
    tmp_brewfile="$(mktemp "${TMPDIR:-/tmp}/Brewfile.XXXXXX")"
    if [[ "$want_cli" == "1" ]]; then
        grep -v -E '^[[:space:]]*cask[[:space:]]' "$brewfile" > "$tmp_brewfile"
        if [[ "${DRY_RUN:-0}" == "1" ]]; then
            info "[dry-run] brew bundle (CLI formulae only from Brewfile.mac)"
            rm -f "$tmp_brewfile"
            return 0
        fi
        info "Running Brewfile.mac (CLI formulae & tools)..."
    else
        grep -E '^[[:space:]]*(tap|cask)[[:space:]]' "$brewfile" > "$tmp_brewfile"
        if [[ "${DRY_RUN:-0}" == "1" ]]; then
            info "[dry-run] brew bundle (GUI casks & fonts only from Brewfile.mac)"
            rm -f "$tmp_brewfile"
            return 0
        fi
        info "Running Brewfile.mac (GUI casks & fonts)..."
    fi

    brew bundle --file="$tmp_brewfile"
    rm -f "$tmp_brewfile" "${tmp_brewfile}.lock.json"
    ok "Selected Brewfile.mac bundle applied"
}

macos_apply_defaults() {
    ui_step "macOS · System Defaults"

    if [[ "${DRY_RUN:-0}" == "1" ]]; then
        info "[dry-run] Apply macOS defaults (keyboard, Finder, Dock, screenshots)"
        return 0
    fi

    # Fast key repeat
    defaults write NSGlobalDomain KeyRepeat -int 2
    defaults write NSGlobalDomain InitialKeyRepeat -int 15
    defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool false

    # Finder: show all files, extensions, path bar
    defaults write com.apple.finder AppleShowAllFiles -bool true
    defaults write NSGlobalDomain AppleShowAllExtensions -bool true
    defaults write com.apple.finder ShowPathbar -bool true
    defaults write com.apple.finder ShowStatusBar -bool true
    defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false

    # Dock: autohide, no recents
    defaults write com.apple.dock autohide -bool true
    defaults write com.apple.dock autohide-delay -float 0
    defaults write com.apple.dock show-recents -bool false

    # Disable auto-correct annoyances
    defaults write NSGlobalDomain NSAutomaticCapitalizationEnabled -bool false
    defaults write NSGlobalDomain NSAutomaticSpellingCorrectionEnabled -bool false
    defaults write NSGlobalDomain NSAutomaticQuoteSubstitutionEnabled -bool false
    defaults write NSGlobalDomain NSAutomaticDashSubstitutionEnabled -bool false
    defaults write NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled -bool false

    # Window behavior: disable animations, allow drag from anywhere with Ctrl+Cmd
    defaults write NSGlobalDomain NSAutomaticWindowAnimationsEnabled -bool false
    defaults write NSGlobalDomain NSWindowShouldDragOnGesture -bool true

    # Screenshots: png, no shadow
    defaults write com.apple.screencapture type -string "png"
    defaults write com.apple.screencapture disable-shadow -bool true

    for app in "Dock" "Finder"; do
        killall "$app" &>/dev/null || true
    done

    ok "macOS defaults applied (keyboard, Finder, Dock, screenshots)"
}
