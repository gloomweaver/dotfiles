#!/bin/bash
# Dotfiles installer — OS-aware (macOS & Fedora Linux), interactive (gum), idempotent.
# Usage: ./install.sh [--all|-y] [--minimal] [--sync] [--packages] [--force] [--dry-run] [--no-gum] [--help]
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$SCRIPT_DIR"

# Ensure ~/.local/bin and VitePlus bin are in PATH during this session
export PATH="$HOME/.local/bin:$HOME/.vite-plus/bin:$PATH"

# Machine-local install state (outside the git repo)
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"
STATE_FILE="$STATE_DIR/install.state"

# ── Defaults & CLI Flags ─────────────────────────────────
DRY_RUN=0
NO_GUM=0
NON_INTERACTIVE=0
FORCE_INSTALL=0
PRESET="interactive"
RUN_ACTION=""

usage() {
    cat <<'EOF'
Dotfiles Installer (macOS & Fedora Linux)

Usage:
  ./install.sh [options]

Options:
  -y, --yes, --all   Non-interactive install with recommended defaults for this OS
      --minimal      Non-interactive minimal setup (core CLI + fish, tmux, nvim, starship)
      --sync         Quick sync: re-link dotfiles & skills only (skip packages & post-install)
      --packages     Manage/add package bundles only (skip dotfiles & post-install)
  -f, --force        Ignore already-installed state and run full setup again
      --dry-run      Preview plan and actions without changing the system
      --no-gum       Disable gum TUI and use plain terminal prompts
  -h, --help         Show this help message
EOF
}

while (( $# > 0 )); do
    case "$1" in
        -y|--yes|--all)
            NON_INTERACTIVE=1
            PRESET="all"
            ;;
        --minimal)
            NON_INTERACTIVE=1
            PRESET="minimal"
            ;;
        --sync)
            RUN_ACTION="sync"
            ;;
        --packages)
            RUN_ACTION="packages"
            ;;
        -f|--force)
            FORCE_INSTALL=1
            ;;
        --dry-run)
            DRY_RUN=1
            ;;
        --no-gum)
            NO_GUM=1
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            echo "Run './install.sh --help' for usage." >&2
            exit 1
            ;;
    esac
    shift
done

# ── Load Libraries ───────────────────────────────────────
source "$DOTFILES_DIR/scripts/lib/ui.sh"
source "$DOTFILES_DIR/scripts/lib/os.sh"
source "$DOTFILES_DIR/scripts/lib/fedora.sh"
source "$DOTFILES_DIR/scripts/lib/macos.sh"

# ── Install State Detection & Persistence ────────────────
ALREADY_INSTALLED=0
DETECTED_VIA=""
STATE_INSTALLED_AT=""
STATE_COMMIT=""
STATE_PKGS=""
STATE_DOTS=""
STATE_EXTRAS=""

is_linked_to_dotfiles() {
    local target="$1"
    if [[ -L "$target" ]]; then
        local raw
        raw="$(readlink "$target" 2>/dev/null || true)"
        if [[ "$raw" == "$DOTFILES_DIR"* ]] || [[ "$raw" == *"dotfiles/"* ]]; then
            return 0
        fi
    fi
    local parent
    parent="$(dirname "$target")"
    if [[ -L "$parent" ]]; then
        local praw
        praw="$(readlink "$parent" 2>/dev/null || true)"
        if [[ "$praw" == "$DOTFILES_DIR"* ]] || [[ "$praw" == *"dotfiles/"* ]]; then
            return 0
        fi
    fi
    return 1
}

read_state_value() {
    local key="$1"
    [[ -f "$STATE_FILE" ]] || return 0
    grep -E "^${key}=" "$STATE_FILE" 2>/dev/null | head -n1 | cut -d= -f2- | sed 's/^"//; s/"$//' || true
}

detect_existing_install() {
    if [[ -f "$STATE_FILE" ]]; then
        ALREADY_INSTALLED=1
        DETECTED_VIA="state"
        STATE_INSTALLED_AT="$(read_state_value INSTALLED_AT)"
        STATE_COMMIT="$(read_state_value DOTFILES_COMMIT)"
        STATE_PKGS="$(read_state_value INSTALLED_PKGS)"
        STATE_DOTS="$(read_state_value INSTALLED_DOTS)"
        STATE_EXTRAS="$(read_state_value INSTALLED_EXTRAS)"
        return 0
    fi

    # Fallback heuristic for machines installed before install.state existed
    local linked_dots=()
    is_linked_to_dotfiles "$HOME/.config/fish/config.fish" && linked_dots+=("fish")
    is_linked_to_dotfiles "$HOME/.tmux.conf" && linked_dots+=("tmux")
    is_linked_to_dotfiles "$HOME/.config/nvim/init.lua" && linked_dots+=("nvim")
    is_linked_to_dotfiles "$HOME/.config/starship.toml" && linked_dots+=("starship")
    is_linked_to_dotfiles "$HOME/.config/mise/config.toml" && linked_dots+=("mise")
    is_linked_to_dotfiles "$HOME/.config/ghostty/config" && linked_dots+=("ghostty")
    is_linked_to_dotfiles "$HOME/.aerospace.toml" && linked_dots+=("aerospace")

    if (( ${#linked_dots[@]} >= 2 )); then
        ALREADY_INSTALLED=1
        DETECTED_VIA="symlinks"
        STATE_DOTS="$(join_csv "${linked_dots[@]}")"
    fi
}

merge_csv() {
    local existing="$1"
    shift
    local merged=()
    local item

    if [[ -n "$existing" ]]; then
        local old_ifs="$IFS"
        IFS=","
        for item in $existing; do
            [[ -n "$item" ]] && ! has_item "$item" "${merged[@]+"${merged[@]}"}" && merged+=("$item")
        done
        IFS="$old_ifs"
    fi

    for item in "$@"; do
        [[ -n "$item" ]] && ! has_item "$item" "${merged[@]+"${merged[@]}"}" && merged+=("$item")
    done

    join_csv "${merged[@]+"${merged[@]}"}"
}

save_install_state() {
    if [[ "$DRY_RUN" == "1" ]]; then
        return 0
    fi
    if (( ${#SELECTED_PKGS[@]} == 0 && ${#SELECTED_DOTS[@]} == 0 && ${#SELECTED_EXTRAS[@]} == 0 )); then
        return 0
    fi

    mkdir -p "$STATE_DIR"
    local now commit merged_pkgs merged_dots merged_extras
    now="$(date '+%Y-%m-%d %H:%M:%S')"
    commit="$(git -C "$DOTFILES_DIR" rev-parse --short HEAD 2>/dev/null || echo "unknown")"
    merged_pkgs="$(merge_csv "$STATE_PKGS" "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}")"
    merged_dots="$(merge_csv "$STATE_DOTS" "${SELECTED_DOTS[@]+"${SELECTED_DOTS[@]}"}")"
    merged_extras="$(merge_csv "$STATE_EXTRAS" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}")"

    cat > "$STATE_FILE" <<EOF
# Managed by $DOTFILES_DIR/install.sh
INSTALLED_AT="$now"
INSTALL_OS="$OS_TYPE"
DOTFILES_COMMIT="$commit"
INSTALLED_PKGS="$merged_pkgs"
INSTALLED_DOTS="$merged_dots"
INSTALLED_EXTRAS="$merged_extras"
EOF
}

# ── Backup & Stow Helpers (idempotent) ───────────────────
backup_if_needed() {
    local path="$1"
    # Only back up real files/dirs, not symlinks (symlinks mean stow already ran)
    if [[ -e "$path" ]] && [[ ! -L "$path" ]]; then
        if [[ "$DRY_RUN" == "1" ]]; then
            info "[dry-run] Backup $path → ~/.dotfiles-backups/"
            return 0
        fi
        local backup_dir="$HOME/.dotfiles-backups/$(date +%Y%m%d-%H%M%S)"
        mkdir -p "$backup_dir"
        local rel="${path#$HOME/}"
        mkdir -p "$backup_dir/$(dirname "$rel")"
        cp -R "$path" "$backup_dir/$rel"
        info "Backed up $path → $backup_dir/$rel"
    fi
}

backup_for_package() {
    local pkg="$1"
    case "$pkg" in
        fish)      backup_if_needed "$HOME/.config/fish" ;;
        ghostty)   backup_if_needed "$HOME/.config/ghostty" ;;
        starship)  backup_if_needed "$HOME/.config/starship.toml" ;;
        tmux)      backup_if_needed "$HOME/.tmux.conf" ;;
        nvim)      backup_if_needed "$HOME/.config/nvim" ;;
        mise)      backup_if_needed "$HOME/.config/mise" ;;
        aerospace) backup_if_needed "$HOME/.aerospace.toml" ;;
        k9s)       backup_if_needed "$HOME/Library/Application Support/k9s/skins" ;;
    esac
}

stow_package() {
    local pkg="$1"
    if [[ ! -d "$DOTFILES_DIR/$pkg" ]]; then
        warn "Package '$pkg' not found, skipping"
        return 0
    fi
    if [[ "$DRY_RUN" == "1" ]]; then
        info "[dry-run] stow -R $pkg"
        return 0
    fi
    if ! command_exists stow; then
        err "GNU stow is not installed — cannot link '$pkg'"
        return 1
    fi

    # Dry-run stow first: if clean, no conflicts exist so skip backup (avoids
    # repeated backups on unfolded dirs like ~/.config/fish) and restow directly.
    if stow -n -d "$DOTFILES_DIR" -t "$HOME" -R "$pkg" 2>/dev/null; then
        stow -d "$DOTFILES_DIR" -t "$HOME" -R "$pkg" 2>/dev/null
        ok "Stowed $pkg"
        return 0
    fi

    # Real conflict detected — back up once before replacing with dotfiles versions.
    # --adopt moves conflicting files into the repo, so require a clean git state first.
    if [[ -n "$(git -C "$DOTFILES_DIR" status --porcelain -- "$pkg")" ]]; then
        err "Conflicts for $pkg, and $pkg has uncommitted changes — commit or stash them, then re-run"
        return 1
    fi
    backup_for_package "$pkg"
    warn "Conflicts for $pkg — replacing existing files with dotfiles versions..."
    stow -d "$DOTFILES_DIR" -t "$HOME" --adopt "$pkg"
    if ! git -C "$DOTFILES_DIR" diff --quiet -- "$pkg"; then
        local backup_dir="$HOME/.dotfiles-backups/$(date +%Y%m%d-%H%M%S)"
        mkdir -p "$backup_dir"
        git -C "$DOTFILES_DIR" diff -- "$pkg" > "$backup_dir/$pkg-replaced.patch"
        info "Saved what the replaced files had → $backup_dir/$pkg-replaced.patch"
        git -C "$DOTFILES_DIR" checkout -- "$pkg"
    fi
    stow -d "$DOTFILES_DIR" -t "$HOME" -R "$pkg"
    ok "Stowed $pkg (replaced conflicting files)"
}

link_k9s_linux() {
    local src_dir="$DOTFILES_DIR/k9s/Library/Application Support/k9s/skins"
    local dest_dir="${XDG_CONFIG_HOME:-$HOME/.config}/k9s/skins"
    if [[ ! -d "$src_dir" ]]; then
        warn "k9s skins directory not found, skipping"
        return 0
    fi
    if [[ "$DRY_RUN" == "1" ]]; then
        info "[dry-run] Link k9s skins → $dest_dir"
        return 0
    fi
    mkdir -p "$dest_dir"
    local skin name dest
    for skin in "$src_dir"/*.yaml; do
        [[ -f "$skin" ]] || continue
        name="$(basename "$skin")"
        dest="$dest_dir/$name"
        backup_if_needed "$dest"
        ln -sfn "$skin" "$dest"
    done
    ok "Linked k9s skins → $dest_dir"
}

# ── Post-install Steps ───────────────────────────────────
setup_default_shell() {
    ui_step "Fish Default Shell"

    local fish_path
    fish_path="$(command -v fish 2>/dev/null || true)"
    if [[ -z "$fish_path" ]]; then
        warn "fish is not installed — skipping default shell switch"
        return 0
    fi

    local username="${USER:-$(id -un)}"
    local current_shell=""
    if [[ "$OS_TYPE" == "macos" ]] && command_exists dscl; then
        current_shell="$(dscl . -read "/Users/$username" UserShell 2>/dev/null | awk '/^UserShell:/ {print $2}' || true)"
    elif [[ "$OS_TYPE" == "linux" ]] && command_exists getent; then
        current_shell="$(getent passwd "$username" 2>/dev/null | cut -d: -f7 || true)"
    fi
    current_shell="${current_shell:-$SHELL}"

    if [[ "$current_shell" == *"fish"* ]]; then
        ok "Fish is already the default shell ($current_shell)"
        return 0
    fi

    if [[ "$DRY_RUN" == "1" ]]; then
        info "[dry-run] Ensure $fish_path in /etc/shells and set as default shell"
        return 0
    fi

    if ! grep -qxF "$fish_path" /etc/shells 2>/dev/null; then
        info "Adding $fish_path to /etc/shells (needs sudo)..."
        if ! retry 3 "sudo" sudo sh -c "echo '$fish_path' >> /etc/shells"; then
            warn "Could not add fish to /etc/shells — run manually:"
            dim "echo $fish_path | sudo tee -a /etc/shells"
        fi
    fi

    if command_exists chsh; then
        if ! retry 3 "chsh" chsh -s "$fish_path"; then
            warn "Could not change shell — run manually: chsh -s $fish_path"
        else
            ok "Default shell changed to $fish_path"
        fi
    elif [[ "$OS_TYPE" == "linux" ]] && command_exists usermod; then
        if retry 3 "usermod" sudo usermod -s "$fish_path" "$USER"; then
            ok "Default shell changed to $fish_path (via usermod)"
        else
            warn "Could not change shell — run manually: sudo usermod -s $fish_path $USER"
        fi
    else
        warn "Neither chsh nor usermod found — set default shell manually to $fish_path"
    fi
}

fisher_plugins_synced() {
    local plugins_file="$DOTFILES_DIR/fish/.config/fish/fish_plugins"
    [[ -f "$plugins_file" ]] || return 0

    local installed
    installed="$(fish -c "fisher list" 2>/dev/null | tr '[:upper:]' '[:lower:]' || true)"
    [[ -n "$installed" ]] || return 1

    local plugin lower
    while IFS= read -r plugin || [[ -n "$plugin" ]]; do
        plugin="${plugin#"${plugin%%[![:space:]]*}"}"
        [[ -z "$plugin" || "$plugin" == \#* ]] && continue
        lower="$(printf '%s' "$plugin" | tr '[:upper:]' '[:lower:]')"
        if ! printf '%s\n' "$installed" | grep -qxF "$lower"; then
            return 1
        fi
    done < "$plugins_file"
    return 0
}

setup_fisher() {
    ui_step "Fisher · Fish Plugins"

    if [[ "$DRY_RUN" == "1" ]]; then
        info "[dry-run] Ensure Fisher is installed and sync Fish plugins"
        return 0
    fi

    if ! command_exists fish; then
        warn "fish is not installed — skipping Fisher"
        return 0
    fi

    if fish -c "type -q fisher" 2>/dev/null; then
        ok "Fisher already installed"
    else
        ui_spin "Installing Fisher" fish -c "curl -fsSL https://raw.githubusercontent.com/jorgebucaran/fisher/main/functions/fisher.fish | source && fisher install jorgebucaran/fisher"
    fi

    if [[ -f "$DOTFILES_DIR/fish/.config/fish/fish_plugins" ]]; then
        if [[ "$FORCE_INSTALL" != "1" ]] && fisher_plugins_synced; then
            ok "Fish plugins already synced"
        else
            ui_spin "Syncing fish plugins" fish -c "fisher update" || warn "fisher update reported warnings"
        fi
    fi
}

setup_tpm() {
    ui_step "Tmux Plugin Manager (TPM)"

    if [[ -d "$HOME/.tmux/plugins/tpm" ]]; then
        ok "TPM already installed"
    else
        ui_spin "Cloning TPM" git clone --depth 1 https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"
        dim "Press Ctrl+a I inside tmux to install plugins"
    fi
}

has_viteplus() {
    command_exists vp || [[ -x "$HOME/.vite-plus/bin/vp" ]] || [[ -f "$HOME/.vite-plus/env" ]] || [[ -f "$HOME/.vite-plus/env.fish" ]]
}

configure_mise_node_fallback() {
    local mise_dir="$HOME/.config/mise"
    local local_cfg="$mise_dir/config.local.toml"
    local marker="# Managed by dotfiles/install.sh"

    if has_viteplus || has_item "viteplus" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then
        # VitePlus manages Node — clean up our auto-generated fallback if present
        if [[ -f "$local_cfg" ]] && head -n1 "$local_cfg" 2>/dev/null | grep -qF "$marker"; then
            if [[ "$DRY_RUN" == "1" ]]; then
                info "[dry-run] Remove $local_cfg (VitePlus manages Node)"
            else
                rm -f "$local_cfg"
                info "Removed $local_cfg (VitePlus manages Node)"
            fi
        fi
        return 0
    fi

    # VitePlus is not installed — enable Node LTS via machine-local mise override
    if [[ "$DRY_RUN" == "1" ]]; then
        info "[dry-run] Enable Node (lts) via $local_cfg (VitePlus not installed)"
        return 0
    fi

    # If ~/.config/mise was tree-folded by Stow into the dotfiles repo, unfold it
    # first so config.local.toml stays machine-local and never dirties git.
    if [[ -L "$mise_dir" ]]; then
        rm "$mise_dir"
        mkdir -p "$mise_dir"
        if command_exists stow && [[ -d "$DOTFILES_DIR/mise" ]]; then
            stow -d "$DOTFILES_DIR" -t "$HOME" -R mise 2>/dev/null || true
        fi
    else
        mkdir -p "$mise_dir"
    fi

    if [[ -f "$local_cfg" ]] && ! head -n1 "$local_cfg" 2>/dev/null | grep -qF "$marker"; then
        ok "Keeping custom $local_cfg"
        return 0
    fi

    local desired
    desired="$(cat <<EOF
$marker (VitePlus not installed — use mise for Node)
[tools]
node = "lts"

[settings]
disable_tools = []
EOF
)"

    if [[ -f "$local_cfg" ]] && [[ "$(cat "$local_cfg")" == "$desired" ]]; then
        ok "mise Node (lts) fallback already configured in $local_cfg"
        return 0
    fi

    printf '%s\n' "$desired" > "$local_cfg"
    ok "Enabled Node (lts) via $local_cfg (VitePlus not installed)"
}

setup_mise_runtimes() {
    ui_step "mise · Runtimes"

    configure_mise_node_fallback

    if command_exists mise; then
        ui_spin "Installing runtimes from ~/.config/mise/" mise install
    else
        warn "mise not found — install the dev/CLI package bundle first"
    fi
}

setup_viteplus() {
    ui_step "VitePlus"

    if has_viteplus; then
        ok "VitePlus already installed"
    else
        ui_spin "Installing VitePlus" bash -c 'curl -fsSL https://vite.plus | bash'
    fi
}

# ── Selection Helper ─────────────────────────────────────
join_csv() {
    local IFS=","
    echo "$*"
}

extract_keys() {
    local _dest_var="$1"
    shift
    eval "$_dest_var=()"
    local _item _key
    for _item in "$@"; do
        _key="$(label_key "$_item")"
        eval "$_dest_var+=(\"\$_key\")"
    done
}

fmt_list() {
    if (( $# == 0 )); then
        echo "none"
        return
    fi
    local out="$1"
    shift
    local item
    for item in "$@"; do
        out="$out, $item"
    done
    echo "$out"
}

# ══════════════════════════════════════════════════════════
#  Main
# ══════════════════════════════════════════════════════════
detect_system
detect_existing_install
ensure_gum

MODE_LABEL="interactive"
if [[ -n "$RUN_ACTION" ]]; then
    MODE_LABEL="$RUN_ACTION"
elif [[ "$PRESET" != "interactive" ]]; then
    MODE_LABEL="$PRESET"
fi
if [[ "$DRY_RUN" == "1" ]]; then
    MODE_LABEL="dry-run ($MODE_LABEL)"
elif [[ "$FORCE_INSTALL" == "1" ]]; then
    MODE_LABEL="$MODE_LABEL · force"
fi
if [[ "$OS_TYPE" == "linux" && "$IS_HEADLESS" == "1" ]]; then
    SYS_BANNER="$OS_PRETTY · headless/VM"
else
    SYS_BANNER="$OS_PRETTY"
fi

ui_banner "$SYS_BANNER" "$MODE_LABEL"

if [[ "$OS_TYPE" == "linux" && "$DISTRO" != "fedora" ]]; then
    warn "Detected Linux distro '$DISTRO' (native package bundles target Fedora dnf)."
    dim "Package installation will be skipped; dotfile linking & cross-platform tools still work."
fi

# ── Build OS-Specific Option Catalogs ────────────────────
PKG_OPTIONS=()
PKG_DEFAULTS=()

if [[ "$OS_TYPE" == "macos" ]]; then
    PKG_OPTIONS=(
        "core — Core CLI & Shell (fish · tmux · nvim · starship · lazygit · rg · fd · fzf · bat · eza)"
        "terminal — Terminal Extras (yazi · ranger · gh · lazydocker · httpie · cloc · nmap)"
        "dev — Dev, Languages & Testing (mise · go · rustup · uv · buf · deno · duckdb · k6 · claude-code)"
        "cloud — Cloud & Kubernetes (kubectl · helm · k9s · awscli)"
        "desktop — Essential macOS Apps & Fonts (Ghostty · AeroSpace · OrbStack · FiraCode)"
        "media — Media & Docs CLI [optional] (ffmpeg · imagemagick · pandoc · yt-dlp · cdrtools)"
        "apps-extra — Optional GUI Apps [optional] (Calibre · DBeaver · KeyCastr)"
        "gamedev — Game Dev & 3D [optional] (Blender · Godot · Unity Hub)"
    )
    if [[ "$PRESET" == "minimal" ]]; then
        PKG_DEFAULTS=("${PKG_OPTIONS[0]}")
    else
        PKG_DEFAULTS=(
            "${PKG_OPTIONS[0]}"
            "${PKG_OPTIONS[1]}"
            "${PKG_OPTIONS[2]}"
            "${PKG_OPTIONS[3]}"
            "${PKG_OPTIONS[4]}"
        )
    fi
elif [[ "$DISTRO" == "fedora" ]]; then
    PKG_OPTIONS=(
        "core — Core CLI & Shell (fish · tmux · nvim · starship · lazygit · rg · fd · fzf · bat · eza)"
        "extras — Terminal Extras (yazi · ranger · gh · lazydocker · httpie · cloc · nmap · tree-sitter)"
        "dev — Dev & Languages (mise · clangd · go · rustup · uv · pipx · protobuf)"
        "cloud — Cloud & Kubernetes [optional] (kubectl · helm · k9s · awscli2)"
        "media — Media & Docs CLI [optional] (ImageMagick · ffmpeg · pandoc · yt-dlp)"
    )
    if [[ "$PRESET" == "minimal" ]]; then
        PKG_DEFAULTS=("${PKG_OPTIONS[0]}")
    else
        PKG_DEFAULTS=("${PKG_OPTIONS[0]}" "${PKG_OPTIONS[1]}" "${PKG_OPTIONS[2]}")
    fi
fi

DOT_OPTIONS=(
    "fish — Fish shell (~/.config/fish)"
    "tmux — Tmux (~/.tmux.conf)"
    "nvim — Neovim (~/.config/nvim)"
    "starship — Starship prompt (~/.config/starship.toml)"
    "mise — mise config (~/.config/mise)"
    "k9s — k9s Catppuccin Mocha skin"
    "skills — Shared AI skills (Claude Code & Antigravity)"
)
if [[ "$OS_TYPE" == "macos" ]]; then
    DOT_OPTIONS+=(
        "ghostty — Ghostty terminal (~/.config/ghostty)"
        "aerospace — AeroSpace tiling WM (~/.aerospace.toml)"
    )
fi

if [[ "$PRESET" == "minimal" ]]; then
    DOT_DEFAULTS=(
        "${DOT_OPTIONS[0]}"
        "${DOT_OPTIONS[1]}"
        "${DOT_OPTIONS[2]}"
        "${DOT_OPTIONS[3]}"
    )
elif [[ "$OS_TYPE" == "macos" ]]; then
    DOT_DEFAULTS=("${DOT_OPTIONS[@]}")
else
    DOT_DEFAULTS=(
        "${DOT_OPTIONS[0]}"
        "${DOT_OPTIONS[1]}"
        "${DOT_OPTIONS[2]}"
        "${DOT_OPTIONS[3]}"
        "${DOT_OPTIONS[4]}"
        "${DOT_OPTIONS[6]}"
    )
fi

EXTRA_OPTIONS=(
    "default-shell — Set Fish as default shell"
    "fisher — Install Fisher & sync Fish plugins"
    "tpm — Install Tmux Plugin Manager (TPM)"
    "mise-install — Install runtimes via mise"
    "viteplus — Install VitePlus (vp)"
)
if [[ "$OS_TYPE" == "macos" ]]; then
    EXTRA_OPTIONS+=(
        "macos-defaults — Apply macOS defaults (keyboard · Finder · Dock)"
    )
fi

if [[ "$PRESET" == "minimal" ]]; then
    EXTRA_DEFAULTS=(
        "${EXTRA_OPTIONS[0]}"
        "${EXTRA_OPTIONS[1]}"
        "${EXTRA_OPTIONS[2]}"
    )
elif [[ "$OS_TYPE" == "macos" ]]; then
    EXTRA_DEFAULTS=(
        "${EXTRA_OPTIONS[0]}"
        "${EXTRA_OPTIONS[1]}"
        "${EXTRA_OPTIONS[2]}"
        "${EXTRA_OPTIONS[3]}"
        "${EXTRA_OPTIONS[4]}"
        "${EXTRA_OPTIONS[5]}"
    )
else
    EXTRA_DEFAULTS=(
        "${EXTRA_OPTIONS[0]}"
        "${EXTRA_OPTIONS[1]}"
        "${EXTRA_OPTIONS[2]}"
        "${EXTRA_OPTIONS[3]}"
    )
fi

# ── Already-Installed Detection & Re-run Flow ────────────
if [[ "$ALREADY_INSTALLED" == "1" && "$FORCE_INSTALL" != "1" && -z "$RUN_ACTION" ]]; then
    STATUS_LINES=()
    if [[ "$DETECTED_VIA" == "state" ]]; then
        STATUS_LINES+=("Last run : ${STATE_INSTALLED_AT:-unknown} (commit ${STATE_COMMIT:-unknown})")
    else
        STATUS_LINES+=("Detected : existing dotfiles symlinks pointing to $DOTFILES_DIR")
    fi
    [[ -n "$STATE_PKGS" ]] && STATUS_LINES+=("Packages : ${STATE_PKGS//,/, }")
    [[ -n "$STATE_DOTS" ]] && STATUS_LINES+=("Dotfiles : ${STATE_DOTS//,/, }")
    [[ -n "$STATE_EXTRAS" ]] && STATUS_LINES+=("Extras   : ${STATE_EXTRAS//,/, }")

    ui_box "$CTP_TEAL" "Dotfiles Already Installed" "${STATUS_LINES[@]}"

    if ! ui_is_interactive; then
        echo ""
        ok "Already installed — skipping full setup."
        dim "Run './install.sh --sync' to re-link dotfiles, './install.sh --packages' to add bundles, or '--force' to run full setup."
        echo ""
        exit 0
    fi

    echo ""
    RERUN_CHOICE=""
    ui_choose_one RERUN_CHOICE \
        "What would you like to do?" \
        "sync — Sync dotfiles & skills only (quick)" \
        "packages — Add / manage package bundles (media · optional apps · gamedev · …)" \
        "custom — Pick specific components (nothing pre-selected)" \
        "reinstall — Run full setup wizard again" \
        "exit — Exit (nothing to do)" || { warn "Cancelled by user"; exit 130; }

    RUN_ACTION="$(label_key "$RERUN_CHOICE")"
    echo ""
    if [[ "$RUN_ACTION" == "exit" || -z "$RUN_ACTION" ]]; then
        ok "Nothing changed"
        exit 0
    fi
fi

# ── Wizard Prompts (or Preset / Action Selection) ────────
SELECTED_PKG_LABELS=()
SELECTED_DOT_LABELS=()
SELECTED_EXTRA_LABELS=()

if [[ "$RUN_ACTION" == "sync" ]]; then
    # Quick sync: re-link all default dotfiles for this OS, no packages or post-install
    SELECTED_DOT_LABELS=("${DOT_DEFAULTS[@]+"${DOT_DEFAULTS[@]}"}")
elif [[ "$RUN_ACTION" == "packages" ]]; then
    if (( ${#PKG_OPTIONS[@]} == 0 )); then
        warn "No native package bundles configured for '$DISTRO'"
        exit 0
    fi
    if ui_is_interactive; then
        pkg_header="Select package bundles to install:"
        if [[ -n "$STATE_PKGS" ]]; then
            pkg_header="Select package bundles to install (already installed: ${STATE_PKGS//,/, }):"
        fi
        ui_choose_multi SELECTED_PKG_LABELS \
            "$pkg_header" \
            "" \
            "${PKG_OPTIONS[@]}" || { warn "Cancelled by user"; exit 130; }
        echo ""
    else
        SELECTED_PKG_LABELS=("${PKG_DEFAULTS[@]+"${PKG_DEFAULTS[@]}"}")
    fi
elif [[ "$RUN_ACTION" == "custom" ]]; then
    # Custom pick: nothing pre-selected so you only run what you explicitly choose
    if (( ${#PKG_OPTIONS[@]} > 0 )); then
        ui_choose_multi SELECTED_PKG_LABELS \
            "1/3 · Select package bundles to install:" \
            "" \
            "${PKG_OPTIONS[@]}" || { warn "Cancelled by user"; exit 130; }
        echo ""
    fi

    ui_choose_multi SELECTED_DOT_LABELS \
        "2/3 · Select dotfile configs to link:" \
        "" \
        "${DOT_OPTIONS[@]}" || { warn "Cancelled by user"; exit 130; }
    echo ""

    ui_choose_multi SELECTED_EXTRA_LABELS \
        "3/3 · Select post-install steps:" \
        "" \
        "${EXTRA_OPTIONS[@]}" || { warn "Cancelled by user"; exit 130; }
    echo ""
elif ui_is_interactive; then
    if (( ${#PKG_OPTIONS[@]} > 0 )); then
        ui_choose_multi SELECTED_PKG_LABELS \
            "1/3 · Select package bundles to install:" \
            "$(join_csv "${PKG_DEFAULTS[@]}")" \
            "${PKG_OPTIONS[@]}" || { warn "Cancelled by user"; exit 130; }
        echo ""
    fi

    ui_choose_multi SELECTED_DOT_LABELS \
        "2/3 · Select dotfile configs to link:" \
        "$(join_csv "${DOT_DEFAULTS[@]}")" \
        "${DOT_OPTIONS[@]}" || { warn "Cancelled by user"; exit 130; }
    echo ""

    ui_choose_multi SELECTED_EXTRA_LABELS \
        "3/3 · Select post-install steps:" \
        "$(join_csv "${EXTRA_DEFAULTS[@]}")" \
        "${EXTRA_OPTIONS[@]}" || { warn "Cancelled by user"; exit 130; }
    echo ""
else
    SELECTED_PKG_LABELS=("${PKG_DEFAULTS[@]+"${PKG_DEFAULTS[@]}"}")
    SELECTED_DOT_LABELS=("${DOT_DEFAULTS[@]+"${DOT_DEFAULTS[@]}"}")
    SELECTED_EXTRA_LABELS=("${EXTRA_DEFAULTS[@]+"${EXTRA_DEFAULTS[@]}"}")
fi

SELECTED_PKGS=()
SELECTED_DOTS=()
SELECTED_EXTRAS=()
extract_keys SELECTED_PKGS "${SELECTED_PKG_LABELS[@]+"${SELECTED_PKG_LABELS[@]}"}"
extract_keys SELECTED_DOTS "${SELECTED_DOT_LABELS[@]+"${SELECTED_DOT_LABELS[@]}"}"
extract_keys SELECTED_EXTRAS "${SELECTED_EXTRA_LABELS[@]+"${SELECTED_EXTRA_LABELS[@]}"}"

if (( ${#SELECTED_PKGS[@]} == 0 && ${#SELECTED_DOTS[@]} == 0 && ${#SELECTED_EXTRAS[@]} == 0 )); then
    warn "Nothing selected — exiting without changes"
    exit 0
fi

# ── Plan Summary & Confirmation ──────────────────────────
ui_box "$CTP_BLUE" "Installation Plan" \
    "System   : $SYS_BANNER" \
    "Packages : $(fmt_list "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}")" \
    "Dotfiles : $(fmt_list "${SELECTED_DOTS[@]+"${SELECTED_DOTS[@]}"}")" \
    "Extras   : $(fmt_list "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}")"

if ui_is_interactive && [[ "$RUN_ACTION" != "sync" ]]; then
    echo ""
    if ! ui_confirm "Proceed with this installation plan?" "y"; then
        warn "Installation cancelled — nothing was changed"
        exit 0
    fi
fi

# ── Ensure ~/.local/bin Exists ───────────────────────────
if [[ "$DRY_RUN" != "1" ]]; then
    mkdir -p "$HOME/.local/bin"
fi

# ── Phase 1: System Packages ─────────────────────────────
if [[ "$OS_TYPE" == "macos" ]]; then
    if (( ${#SELECTED_PKGS[@]} > 0 )); then
        macos_install_brewfile "${SELECTED_PKGS[@]}"
        # If user didn't have Homebrew before, refresh gum now if it was just installed
        ui_init
    fi
elif [[ "$DISTRO" == "fedora" ]]; then
    if (( ${#SELECTED_PKGS[@]} > 0 )); then
        ensure_sudo || { err "sudo authentication required for dnf packages"; exit 1; }
    fi
    if has_item "core" "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}"; then fedora_install_core; fi
    if has_item "extras" "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}"; then fedora_install_extras; fi
    if has_item "dev" "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}"; then fedora_install_dev; fi
    if has_item "cloud" "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}"; then fedora_install_cloud; fi
    if has_item "media" "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}"; then fedora_install_media; fi
fi

# ── Phase 2: Backup & Link Dotfiles ──────────────────────
if (( ${#SELECTED_DOTS[@]} > 0 )); then
    ui_step "Linking Dotfiles"

    # Make sure stow is available if any stowable package was selected
    need_stow=0
    for pkg in "${SELECTED_DOTS[@]}"; do
        if [[ "$pkg" != "skills" ]] && ! [[ "$pkg" == "k9s" && "$OS_TYPE" == "linux" ]]; then
            need_stow=1
            break
        fi
    done

    if [[ "$need_stow" == "1" ]] && ! command_exists stow && [[ "$DRY_RUN" != "1" ]]; then
        if [[ "$DISTRO" == "fedora" ]]; then
            info "Installing GNU stow (required to link dotfiles)..."
            fedora_dnf_install stow
        elif [[ "$OS_TYPE" == "macos" ]] && command_exists brew; then
            info "Installing GNU stow (required to link dotfiles)..."
            brew install stow
        fi
    fi

    for pkg in "${SELECTED_DOTS[@]}"; do
        if [[ "$pkg" == "skills" ]]; then
            if [[ "$DRY_RUN" == "1" ]]; then
                info "[dry-run] $DOTFILES_DIR/scripts/link-skills.sh"
            else
                "$DOTFILES_DIR/scripts/link-skills.sh"
            fi
        elif [[ "$pkg" == "k9s" && "$OS_TYPE" == "linux" ]]; then
            link_k9s_linux
        else
            stow_package "$pkg"
        fi
    done
fi

# ── Phase 3: Post-Install Extras ─────────────────────────
if has_item "default-shell" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then setup_default_shell; fi
if has_item "fisher" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then setup_fisher; fi
if has_item "tpm" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then setup_tpm; fi
if has_item "viteplus" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then setup_viteplus; fi
if has_item "mise-install" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then setup_mise_runtimes; fi
if [[ "$OS_TYPE" == "macos" ]] && has_item "macos-defaults" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then
    macos_apply_defaults
fi

# ── Record Install State ─────────────────────────────────
save_install_state

# ── Done ─────────────────────────────────────────────────
NEXT_STEPS=()
if [[ "$RUN_ACTION" == "sync" ]]; then
    NEXT_STEPS+=("All dotfiles and shared AI skills are up to date.")
elif [[ "$RUN_ACTION" == "packages" ]]; then
    NEXT_STEPS+=("Selected package bundles are installed.")
else
    NEXT_STEPS+=("1. Restart your terminal (or run: exec fish)")
    if has_item "tpm" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then
        NEXT_STEPS+=("2. In tmux, press Ctrl+a I to install TPM plugins")
    fi
    if has_item "fish" "${SELECTED_DOTS[@]+"${SELECTED_DOTS[@]}"}"; then
        NEXT_STEPS+=("3. starship, zoxide, and mise activate automatically in fish")
    fi
fi
if [[ -d "$HOME/.dotfiles-backups" ]]; then
    NEXT_STEPS+=("   Backups saved in ~/.dotfiles-backups/")
fi

DONE_TITLE="✦ Installation Complete!"
if [[ "$DRY_RUN" == "1" ]]; then
    DONE_TITLE="✦ Dry Run Complete (no changes made)"
elif [[ "$RUN_ACTION" == "sync" ]]; then
    DONE_TITLE="✦ Dotfiles Synced!"
fi

echo ""
ui_box "$CTP_GREEN" "$DONE_TITLE" "${NEXT_STEPS[@]}"
echo ""
