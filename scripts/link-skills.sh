#!/bin/bash
# Symlink shared AI skills from ~/dotfiles/skills/ into Claude Code and Antigravity.
# Idempotent and safe to re-run from install.sh or dotsync.
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILLS_SRC="$DOTFILES_DIR/skills"

TARGETS=(
    "$HOME/.claude/skills"
    "$HOME/.gemini/config/skills"
)

if [[ ! -d "$SKILLS_SRC" ]]; then
    echo "No skills directory at $SKILLS_SRC, skipping"
    exit 0
fi

for target_dir in "${TARGETS[@]}"; do
    mkdir -p "$target_dir"

    # Remove stale symlinks that previously pointed into dotfiles
    for entry in "$target_dir"/*; do
        [[ -L "$entry" ]] || continue
        link_target="$(readlink "$entry")"
        if [[ ! -e "$entry" ]] && [[ "$link_target" == *"dotfiles/"* ]]; then
            rm "$entry"
        fi
    done

    # Link every skill directory containing a SKILL.md
    for skill_dir in "$SKILLS_SRC"/*/; do
        [[ -f "${skill_dir}SKILL.md" ]] || continue
        skill_dir="${skill_dir%/}"
        name="$(basename "$skill_dir")"
        dest="$target_dir/$name"

        if [[ -e "$dest" ]] && [[ ! -L "$dest" ]]; then
            backup_dir="$HOME/.dotfiles-backups/$(date +%Y%m%d-%H%M%S)"
            rel="${dest#$HOME/}"
            mkdir -p "$backup_dir/$(dirname "$rel")"
            mv "$dest" "$backup_dir/$rel"
            echo "  Backed up $dest → $backup_dir/$rel"
        fi

        ln -sfn "$skill_dir" "$dest"
    done

    echo "  ✓ Linked skills → $target_dir"
done
