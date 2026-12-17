#!/bin/bash
# Dotfiles installer — OS-aware (macOS & Fedora Linux), interactive (gum), idempotent.
# Usage: ./install.sh [--all|-y] [--minimal] [--dry-run] [--no-gum] [--help]
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$SCRIPT_DIR"

# Ensure ~/.local/bin is in PATH for tools installed during this session
export PATH="$HOME/.local/bin:$PATH"

# ── Defaults & CLI Flags ─────────────────────────────────
DRY_RUN=0
NO_GUM=0
NON_INTERACTIVE=0
PRESET="interactive"

usage() {
    cat <<'EOF'
Dotfiles Installer (macOS & Fedora Linux)

Usage:
  ./install.sh [options]

Options:
  -y, --yes, --all   Non-interactive install with recommended defaults for this OS
      --minimal      Non-interactive minimal setup (core CLI + fish, tmux, nvim, starship)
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

    # Restow: removes old symlinks, re-creates them
    if stow -d "$DOTFILES_DIR" -t "$HOME" -R "$pkg" 2>/dev/null; then
        ok "Stowed $pkg"
        return 0
    fi

    # Conflict — real files exist where stow wants symlinks.
    # --adopt moves those files into the repo, overwriting our versions, so only
    # do it on a clean package, save what differed, then restore our versions.
    if [[ -n "$(git -C "$DOTFILES_DIR" status --porcelain -- "$pkg")" ]]; then
        err "Conflicts for $pkg, and $pkg has uncommitted changes — commit or stash them, then re-run"
        return 1
    fi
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

    local current_shell="$SHELL"
    if [[ "$OS_TYPE" == "linux" ]] && command_exists getent; then
        current_shell="$(getent passwd "$USER" 2>/dev/null | cut -d: -f7 || echo "$SHELL")"
    fi

    if [[ "$current_shell" == *"fish"* ]]; then
        ok "Fish is already the default shell ($current_shell)"
        return 0
    fi

    if [[ "$DRY_RUN" == "1" ]]; then
        info "[dry-run] Ensure $fish_path in /etc/shells and set as default shell"
        return 0
    fi

    if ! grep -qF "$fish_path" /etc/shells 2>/dev/null; then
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

setup_fisher() {
    ui_step "Fisher · Fish Plugins"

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
        ui_spin "Syncing fish plugins" fish -c "fisher update" || warn "fisher update reported warnings"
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

setup_mise_runtimes() {
    ui_step "mise · Runtimes"

    if command_exists mise; then
        ui_spin "Installing runtimes from ~/.config/mise/config.toml" mise install
    else
        warn "mise not found — install the dev/CLI package bundle first"
    fi
}

setup_viteplus() {
    ui_step "VitePlus"

    if command_exists vp; then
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

# ══════════════════════════════════════════════════════════
#  Main
# ══════════════════════════════════════════════════════════
detect_system
ensure_gum

MODE_LABEL="interactive"
if [[ "$DRY_RUN" == "1" ]]; then
    MODE_LABEL="dry-run ($PRESET)"
elif [[ "$PRESET" != "interactive" ]]; then
    MODE_LABEL="$PRESET"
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
        "cli — Brewfile CLI & Formulae (shell · dev · k8s · uv tools)"
        "casks — Brewfile GUI Apps & Fonts (Ghostty · AeroSpace · OrbStack · FiraCode)"
    )
    if [[ "$PRESET" == "minimal" ]]; then
        PKG_DEFAULTS=("${PKG_OPTIONS[0]}")
    else
        PKG_DEFAULTS=("${PKG_OPTIONS[0]}" "${PKG_OPTIONS[1]}")
    fi
elif [[ "$DISTRO" == "fedora" ]]; then
    PKG_OPTIONS=(
        "core — Core CLI & Shell (fish · tmux · nvim · starship · lazygit · rg · fd · fzf · bat · eza)"
        "extras — Terminal Extras (yazi · ranger · gh · lazydocker · cloc · nmap · tree-sitter)"
        "dev — Dev & Languages (mise · go · rustup · uv · pipx · protobuf)"
        "cloud — Cloud & Kubernetes (kubectl · helm · k9s · awscli2)"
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
    # Fedora default: everything except k9s unless user opts in (still easy to toggle!)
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

# ── Wizard Prompts (or Preset Selection) ─────────────────
SELECTED_PKG_LABELS=()
SELECTED_DOT_LABELS=()
SELECTED_EXTRA_LABELS=()

if ui_is_interactive; then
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

# ── Plan Summary & Confirmation ──────────────────────────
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

ui_box "$CTP_BLUE" "Installation Plan" \
    "System   : $SYS_BANNER" \
    "Packages : $(fmt_list "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}")" \
    "Dotfiles : $(fmt_list "${SELECTED_DOTS[@]+"${SELECTED_DOTS[@]}"}")" \
    "Extras   : $(fmt_list "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}")"

if ui_is_interactive; then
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
    want_cli=0
    want_casks=0
    if has_item "cli" "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}"; then want_cli=1; fi
    if has_item "casks" "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}"; then want_casks=1; fi
    macos_install_brewfile "$want_cli" "$want_casks"

    # If user didn't have Homebrew before, refresh gum now if it was just installed
    ui_init
elif [[ "$DISTRO" == "fedora" ]]; then
    if (( ${#SELECTED_PKGS[@]} > 0 )); then
        ensure_sudo || { err "sudo authentication required for dnf packages"; exit 1; }
    fi
    if has_item "core" "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}"; then fedora_install_core; fi
    if has_item "extras" "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}"; then fedora_install_extras; fi
    if has_item "dev" "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}"; then fedora_install_dev; fi
    if has_item "cloud" "${SELECTED_PKGS[@]+"${SELECTED_PKGS[@]}"}"; then fedora_install_cloud; fi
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
            backup_for_package "$pkg"
            stow_package "$pkg"
        fi
    done
fi

# ── Phase 3: Post-Install Extras ─────────────────────────
if has_item "default-shell" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then setup_default_shell; fi
if has_item "fisher" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then setup_fisher; fi
if has_item "tpm" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then setup_tpm; fi
if has_item "mise-install" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then setup_mise_runtimes; fi
if has_item "viteplus" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then setup_viteplus; fi
if [[ "$OS_TYPE" == "macos" ]] && has_item "macos-defaults" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then
    macos_apply_defaults
fi

# ── Done ─────────────────────────────────────────────────
NEXT_STEPS=(
    "1. Restart your terminal (or run: exec fish)"
)
if has_item "tpm" "${SELECTED_EXTRAS[@]+"${SELECTED_EXTRAS[@]}"}"; then
    NEXT_STEPS+=("2. In tmux, press Ctrl+a I to install TPM plugins")
fi
if has_item "fish" "${SELECTED_DOTS[@]+"${SELECTED_DOTS[@]}"}"; then
    NEXT_STEPS+=("3. starship, zoxide, and mise activate automatically in fish")
fi
if [[ -d "$HOME/.dotfiles-backups" ]]; then
    NEXT_STEPS+=("   Backups saved in ~/.dotfiles-backups/")
fi

DONE_TITLE="✦ Installation Complete!"
if [[ "$DRY_RUN" == "1" ]]; then
    DONE_TITLE="✦ Dry Run Complete (no changes made)"
fi

echo ""
ui_box "$CTP_GREEN" "$DONE_TITLE" "${NEXT_STEPS[@]}"
echo ""
