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

# Extract entries from Brewfile.mac for the requested `# @bundle: <name>` sections.
# Usage: macos_extract_brewfile "$brewfile" "$out_file" bundle1 bundle2 ...
macos_extract_brewfile() {
    local brewfile="$1"
    local out_file="$2"
    shift 2
    local bundles=("$@")

    : > "$out_file"
    local current_bundle="" line trimmed
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^#[[:space:]]*@bundle:[[:space:]]*([a-zA-Z0-9_-]+) ]]; then
            current_bundle="${BASH_REMATCH[1]}"
            continue
        fi
        # Skip comments and blank lines in generated Brewfile
        trimmed="${line#"${line%%[![:space:]]*}"}"
        [[ -z "$trimmed" || "$trimmed" == \#* ]] && continue

        if [[ -n "$current_bundle" ]] && has_item "$current_bundle" "${bundles[@]}"; then
            printf '%s\n' "$line" >> "$out_file"
        fi
    done < "$brewfile"
}

# Install selected Brewfile.mac bundles (parsed via `# @bundle: <name>` headers).
# Usage: macos_install_brewfile bundle1 bundle2 ...
macos_install_brewfile() {
    local bundles=("$@")
    local brewfile="$DOTFILES_DIR/Brewfile.mac"

    if (( ${#bundles[@]} == 0 )); then
        return 0
    fi

    if [[ ! -f "$brewfile" ]]; then
        warn "Brewfile.mac not found, skipping"
        return 0
    fi

    local bundle_list
    bundle_list="$(printf '%s, ' "${bundles[@]}")"
    bundle_list="${bundle_list%, }"

    ui_step "macOS · Homebrew Packages ($bundle_list)"
    ensure_homebrew

    local tmp_brewfile
    tmp_brewfile="$(mktemp "${TMPDIR:-/tmp}/Brewfile.XXXXXX")"
    macos_extract_brewfile "$brewfile" "$tmp_brewfile" "${bundles[@]}"

    if [[ ! -s "$tmp_brewfile" ]]; then
        warn "No Brewfile entries matched bundles: $bundle_list"
        rm -f "$tmp_brewfile"
        return 0
    fi

    local entry_count
    entry_count="$(wc -l < "$tmp_brewfile" | tr -d ' ')"

    if [[ "${DRY_RUN:-0}" == "1" ]]; then
        info "[dry-run] brew bundle install --no-upgrade ($entry_count entries from: $bundle_list)"
        rm -f "$tmp_brewfile"
        return 0
    fi

    if brew bundle check --file="$tmp_brewfile" --no-upgrade &>/dev/null; then
        ok "Homebrew bundles already satisfied ($bundle_list)"
        rm -f "$tmp_brewfile" "${tmp_brewfile}.lock.json"
        return 0
    fi

    info "Installing missing packages from Brewfile.mac ($bundle_list)..."
    brew bundle install --file="$tmp_brewfile" --no-upgrade
    rm -f "$tmp_brewfile" "${tmp_brewfile}.lock.json"
    ok "Brewfile.mac bundles applied ($bundle_list)"
}

# Write a macOS default only if its current value differs; tracks changes in MACOS_DEFAULTS_CHANGED.
macos_default_set() {
    local domain="$1" key="$2" type="$3" value="$4"
    local expected="$value" current=""
    if [[ "$type" == "-bool" ]]; then
        [[ "$value" == "true" ]] && expected="1" || expected="0"
    fi

    current="$(defaults read "$domain" "$key" 2>/dev/null || echo "__UNSET__")"
    if [[ "$current" != "$expected" ]]; then
        defaults write "$domain" "$key" "$type" "$value"
        MACOS_DEFAULTS_CHANGED=1
    fi
}

macos_apply_defaults() {
    ui_step "macOS · System Defaults"

    if [[ "${DRY_RUN:-0}" == "1" ]]; then
        info "[dry-run] Apply macOS defaults (keyboard, Finder, Dock, screenshots)"
        return 0
    fi

    MACOS_DEFAULTS_CHANGED=0

    # Fast key repeat
    macos_default_set NSGlobalDomain KeyRepeat -int 2
    macos_default_set NSGlobalDomain InitialKeyRepeat -int 15
    macos_default_set NSGlobalDomain ApplePressAndHoldEnabled -bool false

    # Finder: show all files, extensions, path bar
    macos_default_set com.apple.finder AppleShowAllFiles -bool true
    macos_default_set NSGlobalDomain AppleShowAllExtensions -bool true
    macos_default_set com.apple.finder ShowPathbar -bool true
    macos_default_set com.apple.finder ShowStatusBar -bool true
    macos_default_set com.apple.finder FXEnableExtensionChangeWarning -bool false

    # Dock: autohide, no recents
    macos_default_set com.apple.dock autohide -bool true
    macos_default_set com.apple.dock autohide-delay -float 0
    macos_default_set com.apple.dock show-recents -bool false

    # Disable auto-correct annoyances
    macos_default_set NSGlobalDomain NSAutomaticCapitalizationEnabled -bool false
    macos_default_set NSGlobalDomain NSAutomaticSpellingCorrectionEnabled -bool false
    macos_default_set NSGlobalDomain NSAutomaticQuoteSubstitutionEnabled -bool false
    macos_default_set NSGlobalDomain NSAutomaticDashSubstitutionEnabled -bool false
    macos_default_set NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled -bool false

    # Window behavior: disable animations, allow drag from anywhere with Ctrl+Cmd
    macos_default_set NSGlobalDomain NSAutomaticWindowAnimationsEnabled -bool false
    macos_default_set NSGlobalDomain NSWindowShouldDragOnGesture -bool true

    # Screenshots: png, no shadow
    macos_default_set com.apple.screencapture type -string "png"
    macos_default_set com.apple.screencapture disable-shadow -bool true

    if [[ "$MACOS_DEFAULTS_CHANGED" == "1" ]]; then
        for app in "Dock" "Finder"; do
            killall "$app" &>/dev/null || true
        done
        ok "macOS defaults applied (keyboard, Finder, Dock, screenshots)"
    else
        ok "macOS defaults already configured"
    fi
}
