#!/bin/bash
# Catppuccin Mocha UI helpers powered by Charm's `gum` (with plain ANSI fallback).
# Compatible with Bash 3.2+ (macOS default) and Bash 5+ (Fedora).

# ── Catppuccin Mocha Palette ─────────────────────────────
CTP_BASE="#1e1e2e"
CTP_SURFACE0="#313244"
CTP_SURFACE1="#45475a"
CTP_OVERLAY0="#6c7086"
CTP_SUBTEXT0="#a6adc8"
CTP_TEXT="#cdd6f4"
CTP_MAUVE="#cba6f7"
CTP_BLUE="#89b4fa"
CTP_LAVENDER="#b4befe"
CTP_GREEN="#a6e3a1"
CTP_YELLOW="#f9e2af"
CTP_PEACH="#fab387"
CTP_RED="#f38ba8"
CTP_TEAL="#94e2d5"

# ANSI fallbacks (used when gum is unavailable or --no-gum is set)
ANSI_RED='\033[0;31m'
ANSI_GREEN='\033[0;32m'
ANSI_YELLOW='\033[0;33m'
ANSI_BLUE='\033[0;34m'
ANSI_MAGENTA='\033[0;35m'
ANSI_CYAN='\033[0;36m'
ANSI_DIM='\033[2m'
ANSI_BOLD='\033[1m'
ANSI_NC='\033[0m'

# Global UI flags (set by install.sh)
USE_GUM=0
NO_GUM="${NO_GUM:-0}"
NON_INTERACTIVE="${NON_INTERACTIVE:-0}"

ui_init() {
    if [[ "$NO_GUM" == "1" ]]; then
        USE_GUM=0
        return
    fi
    if command -v gum &>/dev/null && [[ -t 1 ]]; then
        USE_GUM=1
        # Theme all gum subcommands consistently in Catppuccin Mocha
        export GUM_CHOOSE_CURSOR_FOREGROUND="$CTP_MAUVE"
        export GUM_CHOOSE_SELECTED_FOREGROUND="$CTP_GREEN"
        export GUM_CHOOSE_HEADER_FOREGROUND="$CTP_BLUE"
        export GUM_CHOOSE_ITEM_FOREGROUND="$CTP_TEXT"
        export GUM_CHOOSE_CURSOR_PREFIX="❯ "
        export GUM_CHOOSE_SELECTED_PREFIX="✓ "
        export GUM_CHOOSE_UNSELECTED_PREFIX="○ "

        export GUM_CONFIRM_PROMPT_FOREGROUND="$CTP_LAVENDER"
        export GUM_CONFIRM_SELECTED_FOREGROUND="$CTP_BASE"
        export GUM_CONFIRM_SELECTED_BACKGROUND="$CTP_MAUVE"
        export GUM_CONFIRM_UNSELECTED_FOREGROUND="$CTP_SUBTEXT0"
        export GUM_CONFIRM_UNSELECTED_BACKGROUND="$CTP_SURFACE0"

        export GUM_SPIN_SPINNER_FOREGROUND="$CTP_MAUVE"
        export GUM_SPIN_TITLE_FOREGROUND="$CTP_TEXT"
    else
        USE_GUM=0
    fi
}

ui_is_interactive() {
    [[ "$NON_INTERACTIVE" != "1" ]] && [[ -t 0 ]] && [[ -t 1 ]]
}

# ── Status Messages ──────────────────────────────────────
info() {
    if [[ "$USE_GUM" == "1" ]]; then
        printf "  %s %s\n" \
            "$(gum style --foreground "$CTP_BLUE" --bold "›")" \
            "$(gum style --foreground "$CTP_TEXT" "$1")"
    else
        echo -e "  ${ANSI_CYAN}›${ANSI_NC} $1"
    fi
}

ok() {
    if [[ "$USE_GUM" == "1" ]]; then
        printf "  %s %s\n" \
            "$(gum style --foreground "$CTP_GREEN" --bold "✓")" \
            "$(gum style --foreground "$CTP_TEXT" "$1")"
    else
        echo -e "  ${ANSI_GREEN}✓${ANSI_NC} $1"
    fi
}

warn() {
    if [[ "$USE_GUM" == "1" ]]; then
        printf "  %s %s\n" \
            "$(gum style --foreground "$CTP_YELLOW" --bold "!")" \
            "$(gum style --foreground "$CTP_YELLOW" "$1")"
    else
        echo -e "  ${ANSI_YELLOW}!${ANSI_NC} ${ANSI_YELLOW}$1${ANSI_NC}"
    fi
}

err() {
    if [[ "$USE_GUM" == "1" ]]; then
        printf "  %s %s\n" \
            "$(gum style --foreground "$CTP_RED" --bold "✗")" \
            "$(gum style --foreground "$CTP_RED" "$1")" >&2
    else
        echo -e "  ${ANSI_RED}✗${ANSI_NC} ${ANSI_RED}$1${ANSI_NC}" >&2
    fi
}

dim() {
    if [[ "$USE_GUM" == "1" ]]; then
        gum style --foreground "$CTP_OVERLAY0" "    $1"
    else
        echo -e "    ${ANSI_DIM}$1${ANSI_NC}"
    fi
}

# ── Banners & Section Headers ────────────────────────────
ui_banner() {
    local sys_label="$1"
    local mode_label="$2"
    echo ""
    if [[ "$USE_GUM" == "1" ]]; then
        local title subtitle meta
        title="$(gum style --foreground "$CTP_MAUVE" --bold "✦  DOTFILES INSTALLER")"
        subtitle="$(gum style --foreground "$CTP_SUBTEXT0" "Catppuccin Mocha · GNU Stow · Idempotent")"
        meta="$(gum style --foreground "$CTP_TEAL" "$sys_label")  $(gum style --foreground "$CTP_OVERLAY0" "·")  $(gum style --foreground "$CTP_PEACH" "$mode_label")"

        gum style \
            --border rounded \
            --border-foreground "$CTP_MAUVE" \
            --padding "1 3" \
            --margin "0 1" \
            --align center \
            "$title" \
            "$subtitle" \
            "" \
            "$meta"
    else
        echo -e "  ${ANSI_MAGENTA}╭──────────────────────────────────────────────────────────${ANSI_NC}"
        echo -e "  ${ANSI_MAGENTA}│${ANSI_NC}  ${ANSI_BOLD}✦ DOTFILES INSTALLER${ANSI_NC}"
        echo -e "  ${ANSI_MAGENTA}│${ANSI_NC}  ${ANSI_DIM}Catppuccin Mocha · GNU Stow · Idempotent${ANSI_NC}"
        echo -e "  ${ANSI_MAGENTA}│${ANSI_NC}  ${ANSI_CYAN}${sys_label}${ANSI_NC} ${ANSI_DIM}·${ANSI_NC} ${ANSI_YELLOW}${mode_label}${ANSI_NC}"
        echo -e "  ${ANSI_MAGENTA}╰──────────────────────────────────────────────────────────${ANSI_NC}"
    fi
    echo ""
}

ui_step() {
    local title="$1"
    echo ""
    if [[ "$USE_GUM" == "1" ]]; then
        gum style \
            --foreground "$CTP_LAVENDER" \
            --bold \
            --border normal \
            --border-foreground "$CTP_SURFACE1" \
            --padding "0 2" \
            --margin "0 1" \
            "◆ $title"
    else
        echo -e "${ANSI_CYAN}═══ $title ═══${ANSI_NC}"
    fi
}

ui_box() {
    local border_color="$1"
    local heading="$2"
    shift 2
    if [[ "$USE_GUM" == "1" ]]; then
        local header_styled
        header_styled="$(gum style --foreground "$border_color" --bold "$heading")"
        gum style \
            --border rounded \
            --border-foreground "$border_color" \
            --padding "1 2" \
            --margin "0 1" \
            "$header_styled" \
            "" \
            "$@"
    else
        echo ""
        echo -e "${ANSI_BOLD}── $heading ──${ANSI_NC}"
        local line
        for line in "$@"; do
            echo -e "  $line"
        done
        echo ""
    fi
}

# ── Interactive Prompts ──────────────────────────────────
# ui_confirm "Prompt message" [default: y|n]
ui_confirm() {
    local msg="$1" default="${2:-y}"
    if ! ui_is_interactive; then
        [[ "$default" == "y" ]]
        return $?
    fi

    if [[ "$USE_GUM" == "1" ]]; then
        if [[ "$default" == "y" ]]; then
            gum confirm --default=true "$msg"
        else
            gum confirm --default=false "$msg"
        fi
        return $?
    fi

    local prompt="[Y/n]"
    [[ "$default" == "n" ]] && prompt="[y/N]"
    local response=""
    read -r -p "  $msg $prompt " response
    response="${response:-$default}"
    [[ "$response" =~ ^[Yy]$ ]]
}

# ui_choose_multi RESULT_VAR "Header" "comma,separated,defaults" "opt1" "opt2" ...
# Sets array variable via eval (Bash 3.2 safe). Exits 130 if user cancels with Ctrl+C/Esc.
ui_choose_multi() {
    local _out_var="$1"
    local _header="$2"
    local _defaults="$3"
    shift 3
    local _options=("$@")

    eval "$_out_var=()"

    if [[ "$USE_GUM" == "1" ]] && ui_is_interactive; then
        local _hint="Space: toggle · a: all · Enter: confirm"
        local _full_header
        _full_header="$(printf "%s\n%s" "$_header" "$(gum style --foreground "$CTP_OVERLAY0" "$_hint")")"

        local _selected_output="" _rc=0
        if [[ -n "$_defaults" ]]; then
            _selected_output="$(gum choose --no-limit --height 14 --header "$_full_header" --selected="$_defaults" "${_options[@]}")" || _rc=$?
        else
            _selected_output="$(gum choose --no-limit --height 14 --header "$_full_header" "${_options[@]}")" || _rc=$?
        fi
        if (( _rc != 0 )); then
            return "$_rc"
        fi

        local _line
        while IFS= read -r _line; do
            [[ -n "$_line" ]] && eval "$_out_var+=(\"\$_line\")"
        done <<< "$_selected_output"
        return 0
    fi

    # Fallback interactive checklist (numbered toggle or accept defaults)
    if ui_is_interactive; then
        echo ""
        echo -e "  ${ANSI_BOLD}$_header${ANSI_NC}"
        local _i=1 _opt _is_def _mark
        for _opt in "${_options[@]}"; do
            _mark=" "
            if [[ ",$_defaults," == *",$_opt,"* ]]; then
                _mark="x"
            fi
            printf "    [%s] %d) %s\n" "$_mark" "$_i" "$_opt"
            ((_i++))
        done
        echo -e "  ${ANSI_DIM}Enter numbers separated by spaces to pick custom set, 'none' to skip, or Enter for [x] defaults:${ANSI_NC}"
        local _input=""
        read -r -p "  > " _input
        if [[ "$_input" == "none" ]]; then
            return 0
        elif [[ -z "$_input" ]]; then
            for _opt in "${_options[@]}"; do
                if [[ ",$_defaults," == *",$_opt,"* ]]; then
                    eval "$_out_var+=(\"\$_opt\")"
                fi
            done
        else
            local _num _idx
            for _num in $_input; do
                if [[ "$_num" =~ ^[0-9]+$ ]]; then
                    _idx=$((_num - 1))
                    if (( _idx >= 0 && _idx < ${#_options[@]} )); then
                        local _picked="${_options[$_idx]}"
                        eval "$_out_var+=(\"\$_picked\")"
                    fi
                fi
            done
        fi
        return 0
    fi

    # Non-interactive fallback: return defaults
    local _opt
    for _opt in "${_options[@]}"; do
        if [[ ",$_defaults," == *",$_opt,"* ]]; then
            eval "$_out_var+=(\"\$_opt\")"
        fi
    done
}

# ui_choose_one RESULT_VAR "Header" "opt1" "opt2" ...
# Sets scalar variable via eval (Bash 3.2 safe). Returns non-zero if cancelled.
ui_choose_one() {
    local _out_var="$1"
    local _header="$2"
    shift 2
    local _options=("$@")

    eval "$_out_var=\"\""

    if [[ "$USE_GUM" == "1" ]] && ui_is_interactive; then
        local _hint="↑/↓: move · Enter: select · Esc: cancel"
        local _full_header
        _full_header="$(printf "%s\n%s" "$_header" "$(gum style --foreground "$CTP_OVERLAY0" "$_hint")")"

        local _selected="" _rc=0
        _selected="$(gum choose --height 10 --header "$_full_header" "${_options[@]}")" || _rc=$?
        if (( _rc != 0 )); then
            return "$_rc"
        fi
        eval "$_out_var=\"\$_selected\""
        return 0
    fi

    if ui_is_interactive; then
        echo ""
        echo -e "  ${ANSI_BOLD}$_header${ANSI_NC}"
        local _i=1 _opt
        for _opt in "${_options[@]}"; do
            printf "    %d) %s\n" "$_i" "$_opt"
            ((_i++))
        done
        local _input=""
        read -r -p "  Choice [1]: " _input
        _input="${_input:-1}"
        if [[ "$_input" =~ ^[0-9]+$ ]]; then
            local _idx=$((_input - 1))
            if (( _idx >= 0 && _idx < ${#_options[@]} )); then
                local _picked="${_options[$_idx]}"
                eval "$_out_var=\"\$_picked\""
                return 0
            fi
        fi
        return 1
    fi

    # Non-interactive fallback: first option
    local _first="${_options[0]}"
    eval "$_out_var=\"\$_first\""
}

# ── Spinner Wrapper ──────────────────────────────────────
# Runs a non-interactive command behind a gum spinner; prints log tail on failure.
# Usage: ui_spin "Title" command arg1 arg2...
ui_spin() {
    local title="$1"
    shift

    if [[ "${DRY_RUN:-0}" == "1" ]]; then
        info "[dry-run] $title"
        dim "$*"
        return 0
    fi

    local log_file
    log_file="$(mktemp "${TMPDIR:-/tmp}/dotfiles-step.XXXXXX")"
    local rc=0

    if [[ "$USE_GUM" == "1" ]]; then
        LOG_FILE="$log_file" gum spin --spinner dot --title " $title" -- \
            bash -c '"$@" >"$LOG_FILE" 2>&1' _ "$@" || rc=$?
    else
        info "$title..."
        "$@" >"$log_file" 2>&1 || rc=$?
    fi

    if (( rc != 0 )); then
        err "$title failed (exit $rc)"
        if [[ -s "$log_file" ]]; then
            tail -n 15 "$log_file" | while IFS= read -r line; do
                dim "$line"
            done
        fi
        rm -f "$log_file"
        return "$rc"
    fi

    rm -f "$log_file"
    ok "$title"
    return 0
}

# ── Helper: array membership (Bash 3.2 safe) ─────────────
# Usage: has_item "needle" "${haystack[@]}"
has_item() {
    local needle="$1"
    shift
    local item
    for item in "$@"; do
        [[ "$item" == "$needle" ]] && return 0
    done
    return 1
}

# Extract key prefix before " — " from a menu label
# e.g. "core — Core CLI & Shell" -> "core"
label_key() {
    printf '%s' "${1%% — *}"
}
