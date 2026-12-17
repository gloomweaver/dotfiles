#!/bin/bash
# System detection, privilege helpers, and gum bootstrap.
# Compatible with Bash 3.2+ (macOS default) and Bash 5+ (Fedora).

OS_TYPE="unknown"
DISTRO="unknown"
OS_VERSION=""
ARCH="$(uname -m)"
OS_PRETTY=""
IS_HEADLESS=0
SUDO_READY=0

command_exists() { command -v "$1" &>/dev/null; }

# Retry a command up to N times (useful for password prompts)
# Usage: retry 3 "description" command arg1 arg2...
retry() {
    local max_attempts="$1" desc="$2"
    shift 2
    local attempt=1
    while (( attempt <= max_attempts )); do
        if "$@"; then
            return 0
        fi
        if (( attempt == max_attempts )); then
            err "$desc failed after $max_attempts attempts"
            return 1
        fi
        warn "$desc failed (attempt $attempt/$max_attempts) — try again"
        ((attempt++))
    done
}

detect_system() {
    local uname_s
    uname_s="$(uname -s)"

    case "$uname_s" in
        Darwin)
            OS_TYPE="macos"
            DISTRO="macos"
            OS_VERSION="$(sw_vers -productVersion 2>/dev/null || echo "")"
            OS_PRETTY="macOS${OS_VERSION:+ $OS_VERSION} ($ARCH)"
            IS_HEADLESS=0
            ;;
        Linux)
            OS_TYPE="linux"
            if [[ -r /etc/os-release ]]; then
                local id="" id_like="" pretty="" ver=""
                # Read safely without polluting global namespace
                id="$(grep -E '^ID=' /etc/os-release | head -n1 | cut -d= -f2- | tr -d '"')"
                id_like="$(grep -E '^ID_LIKE=' /etc/os-release | head -n1 | cut -d= -f2- | tr -d '"')"
                pretty="$(grep -E '^PRETTY_NAME=' /etc/os-release | head -n1 | cut -d= -f2- | tr -d '"')"
                ver="$(grep -E '^VERSION_ID=' /etc/os-release | head -n1 | cut -d= -f2- | tr -d '"')"

                OS_VERSION="$ver"
                if [[ "$id" == "fedora" ]] || [[ " $id_like " == *" fedora "* ]]; then
                    DISTRO="fedora"
                else
                    DISTRO="${id:-linux}"
                fi
                OS_PRETTY="${pretty:-Linux} ($ARCH)"
            else
                DISTRO="linux"
                OS_PRETTY="Linux ($ARCH)"
            fi

            if [[ -n "${SSH_CONNECTION:-}" ]] || [[ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
                IS_HEADLESS=1
            fi
            ;;
        *)
            OS_TYPE="unknown"
            DISTRO="unknown"
            OS_PRETTY="$uname_s ($ARCH)"
            ;;
    esac
}

# Refresh sudo credentials once upfront so spinners / package installs don't stall
ensure_sudo() {
    if [[ "${DRY_RUN:-0}" == "1" ]]; then
        return 0
    fi
    if [[ "$EUID" -eq 0 ]] || [[ "$SUDO_READY" == "1" ]]; then
        SUDO_READY=1
        return 0
    fi
    if sudo -n true 2>/dev/null; then
        SUDO_READY=1
        return 0
    fi
    info "Administrator privileges required for system packages — authenticating sudo..."
    if retry 3 "sudo" sudo -v; then
        SUDO_READY=1
        return 0
    fi
    return 1
}

# Bootstrap Charm's `gum` so the interactive wizard is riced out of the box.
# Falls back silently to plain ANSI prompts if installation fails or is skipped.
ensure_gum() {
    if [[ "${NO_GUM:-0}" == "1" ]] || [[ "${NON_INTERACTIVE:-0}" == "1" ]]; then
        ui_init
        return 0
    fi

    if command_exists gum; then
        ui_init
        return 0
    fi

    # Don't mutate the system during dry-run
    if [[ "${DRY_RUN:-0}" == "1" ]]; then
        ui_init
        return 0
    fi

    # Only bootstrap if we have an interactive TTY
    if ! [[ -t 0 && -t 1 ]]; then
        ui_init
        return 0
    fi

    echo ""
    info "Installing gum for the interactive installer UI..."

    if [[ "$OS_TYPE" == "macos" ]]; then
        # Load Homebrew if already installed in a standard path
        if ! command_exists brew; then
            if [[ -x /opt/homebrew/bin/brew ]]; then
                eval "$(/opt/homebrew/bin/brew shellenv)"
            elif [[ -x /usr/local/bin/brew ]]; then
                eval "$(/usr/local/bin/brew shellenv)"
            fi
        fi
        if command_exists brew; then
            brew install -q gum 2>/dev/null || brew install gum || warn "Could not install gum — falling back to plain prompts"
        else
            warn "Homebrew not installed yet — using plain prompts until Homebrew is set up"
        fi
    elif [[ "$DISTRO" == "fedora" ]]; then
        if ensure_sudo; then
            if sudo dnf install -y -q gum 2>/dev/null; then
                :
            else
                info "Adding Charm official RPM repo for gum..."
                sudo tee /etc/yum.repos.d/charm.repo >/dev/null <<'EOF'
[charm]
name=Charm
baseurl=https://repo.charm.sh/yum/
enabled=1
gpgcheck=1
gpgkey=https://repo.charm.sh/yum/gpg.key
EOF
                sudo rpm --import https://repo.charm.sh/yum/gpg.key 2>/dev/null || true
                sudo dnf install -y gum || warn "Could not install gum — falling back to plain prompts"
            fi
        fi
    fi

    ui_init
}
