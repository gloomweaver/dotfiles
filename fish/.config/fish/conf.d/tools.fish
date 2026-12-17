# ── Tool integrations ────────────────────────────────────
# Loaded via conf.d — each tool inits only if present

# Starship prompt
if status is-interactive && command -q starship
    starship init fish | source
end

# fzf — handled by patrickf1/fzf.fish plugin (conf.d/fzf.fish)
# Provides: Ctrl+R (history), Ctrl+Alt+F (files), Ctrl+Alt+L (git log),
#           Ctrl+Alt+S (git status), Ctrl+Alt+P (processes), Ctrl+V (variables)

# zoxide (smart cd)
if command -q zoxide
    zoxide init --cmd cd fish | source
end

# mise (runtime versions)
# On macOS/Homebrew, vendor_conf.d/mise-activate.fish handles this; on Linux activate directly.
if command -q mise; and not test -f "$HOMEBREW_PREFIX/share/fish/vendor_conf.d/mise-activate.fish"
    if status is-interactive
        mise activate fish | source
    else
        mise activate fish --shims | source
    end
end
