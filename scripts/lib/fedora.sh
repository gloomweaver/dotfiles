#!/bin/bash
# Fedora Linux package management (dnf5 / dnf4 + COPR + official installers).
# Compatible with Bash 3.2+ and Bash 5+.

FEDORA_IS_DNF5=0
FEDORA_COPR_READY=0

fedora_detect_dnf() {
    if dnf --version 2>/dev/null | head -n1 | grep -qi "dnf5"; then
        FEDORA_IS_DNF5=1
    else
        FEDORA_IS_DNF5=0
    fi
}

# Install a list of RPM packages, skipping unavailable ones cleanly across Fedora versions
fedora_dnf_install() {
    local pkgs=("$@")
    (( ${#pkgs[@]} == 0 )) && return 0

    if [[ "${DRY_RUN:-0}" == "1" ]]; then
        info "[dry-run] sudo dnf install -y ${pkgs[*]}"
        return 0
    fi

    ensure_sudo || return 1
    fedora_detect_dnf

    local skip_flag="--skip-broken"
    if [[ "$FEDORA_IS_DNF5" == "1" ]]; then
        skip_flag="--skip-unavailable"
    fi

    sudo dnf install -y "$skip_flag" "${pkgs[@]}"
}

fedora_ensure_copr() {
    [[ "$FEDORA_COPR_READY" == "1" ]] && return 0

    if [[ "${DRY_RUN:-0}" == "1" ]]; then
        info "[dry-run] Ensure dnf copr plugin"
        FEDORA_COPR_READY=1
        return 0
    fi

    ensure_sudo || return 1
    fedora_detect_dnf
    if [[ "$FEDORA_IS_DNF5" == "1" ]]; then
        sudo dnf install -y -q dnf5-plugins 2>/dev/null || true
    else
        sudo dnf install -y -q 'dnf-command(copr)' 2>/dev/null || true
    fi
    FEDORA_COPR_READY=1
}

fedora_enable_copr() {
    local repo="$1"
    if [[ "${DRY_RUN:-0}" == "1" ]]; then
        info "[dry-run] sudo dnf copr enable -y $repo"
        return 0
    fi
    fedora_ensure_copr || return 1
    sudo dnf copr enable -y "$repo"
}

# ── Bundle: Core CLI & Shell ─────────────────────────────
fedora_install_core() {
    ui_step "Fedora · Core CLI & Shell"

    local core_pkgs=(
        git
        stow
        fish
        tmux
        neovim
        ripgrep
        fd-find
        fzf
        bat
        eza
        zoxide
        git-delta
        btop
        jq
        tree
        ncdu
        wget
        curl
        unzip
        tar
        util-linux-user
        gcc
        gcc-c++
        make
        ncurses
        procps-ng
    )

    info "Installing core CLI packages via dnf..."
    fedora_dnf_install "${core_pkgs[@]}"
    ok "Core dnf packages installed"

    # Starship prompt (official installer → ~/.local/bin, fast & works on all arches)
    if command_exists starship; then
        ok "starship already installed"
    elif [[ "${DRY_RUN:-0}" == "1" ]]; then
        info "[dry-run] Install starship to ~/.local/bin"
    else
        mkdir -p "$HOME/.local/bin"
        ui_spin "Installing starship" bash -c 'curl -fsSL https://starship.rs/install.sh | sh -s -- -y -b "$HOME/.local/bin"'
    fi

    # Lazygit (COPR: atim/lazygit)
    if command_exists lazygit; then
        ok "lazygit already installed"
    elif [[ "${DRY_RUN:-0}" == "1" ]]; then
        info "[dry-run] Enable COPR atim/lazygit and install lazygit"
    else
        info "Installing lazygit (COPR atim/lazygit)..."
        if fedora_enable_copr "atim/lazygit" && fedora_dnf_install lazygit; then
            ok "lazygit installed"
        else
            warn "Could not install lazygit via COPR — skipping"
        fi
    fi
}

# ── Bundle: Terminal Extras ──────────────────────────────
fedora_install_extras() {
    ui_step "Fedora · Terminal Extras"

    local extra_pkgs=(
        gh
        httpie
        ranger
        rlwrap
        cloc
        nmap
        tree-sitter-cli
    )

    info "Installing terminal extras via dnf..."
    fedora_dnf_install "${extra_pkgs[@]}"
    ok "Terminal extra dnf packages installed"

    # Yazi (COPR: lihaohong/yazi)
    if command_exists yazi; then
        ok "yazi already installed"
    elif [[ "${DRY_RUN:-0}" == "1" ]]; then
        info "[dry-run] Enable COPR lihaohong/yazi and install yazi"
    else
        info "Installing yazi (COPR lihaohong/yazi)..."
        if fedora_enable_copr "lihaohong/yazi" && fedora_dnf_install yazi; then
            ok "yazi installed"
        else
            warn "Could not install yazi via COPR — skipping"
        fi
    fi

    # Lazydocker (official Linux binary installer → ~/.local/bin)
    if command_exists lazydocker; then
        ok "lazydocker already installed"
    elif [[ "${DRY_RUN:-0}" == "1" ]]; then
        info "[dry-run] Install lazydocker to ~/.local/bin"
    else
        mkdir -p "$HOME/.local/bin"
        ui_spin "Installing lazydocker" bash -c 'DIR="$HOME/.local/bin" curl -fsSL https://raw.githubusercontent.com/jesseduffield/lazydocker/master/scripts/install_update_linux.sh | bash' || \
            warn "Could not install lazydocker — skipping"
    fi
}

# ── Bundle: Dev & Languages ──────────────────────────────
fedora_install_dev() {
    ui_step "Fedora · Dev & Languages"

    local dev_pkgs=(
        golang
        rustup
        uv
        pipx
        protobuf-compiler
        pkgconf
        clang-tools-extra
        glibc-devel
    )

    info "Installing dev packages via dnf..."
    fedora_dnf_install "${dev_pkgs[@]}"
    ok "Dev dnf packages installed"

    # mise (official installer → ~/.local/bin/mise)
    if command_exists mise || [[ -x "$HOME/.local/bin/mise" ]]; then
        ok "mise already installed"
    elif [[ "${DRY_RUN:-0}" == "1" ]]; then
        info "[dry-run] Install mise via https://mise.run"
    else
        mkdir -p "$HOME/.local/bin"
        ui_spin "Installing mise" bash -c 'curl -fsSL https://mise.run | sh'
        export PATH="$HOME/.local/bin:$PATH"
    fi
}

# ── Bundle: Cloud & Kubernetes ───────────────────────────
fedora_install_cloud() {
    ui_step "Fedora · Cloud & Kubernetes"

    local cloud_pkgs=(
        kubernetes-client
        helm
        awscli2
        k9s
    )

    info "Installing cloud & k8s packages via dnf..."
    fedora_dnf_install "${cloud_pkgs[@]}"
    ok "Cloud & k8s dnf packages installed"

    # k9s fallback for older Fedora releases where k9s is not yet in official repos
    if ! command_exists k9s; then
        if [[ "${DRY_RUN:-0}" == "1" ]]; then
            info "[dry-run] Fallback: install k9s binary from GitHub releases if not in dnf"
        else
            local k9s_arch=""
            case "$ARCH" in
                x86_64)  k9s_arch="amd64" ;;
                aarch64|arm64) k9s_arch="arm64" ;;
            esac
            if [[ -n "$k9s_arch" ]]; then
                mkdir -p "$HOME/.local/bin"
                ui_spin "Installing k9s (GitHub release fallback)" bash -c "
                    tmp=\$(mktemp -d)
                    trap 'rm -rf \"\$tmp\"' EXIT
                    curl -fsSL \"https://github.com/derailed/k9s/releases/latest/download/k9s_Linux_${k9s_arch}.tar.gz\" | tar -xz -C \"\$tmp\"
                    install -m 755 \"\$tmp/k9s\" \"\$HOME/.local/bin/k9s\"
                " || warn "Could not install k9s fallback — install manually from https://k9scli.io"
            fi
        fi
    fi
}

# ── Bundle: Media, Docs & Image CLI ──────────────────────
fedora_install_media() {
    ui_step "Fedora · Media, Docs & Image CLI"

    local media_pkgs=(
        ImageMagick
        ffmpeg-free
        pandoc
        yt-dlp
    )

    info "Installing media & docs packages via dnf..."
    fedora_dnf_install "${media_pkgs[@]}"
    ok "Media & docs dnf packages installed"
}
