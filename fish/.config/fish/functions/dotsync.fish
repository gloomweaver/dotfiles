function dotsync
  cd ~/dotfiles

  # OS-aware stow packages
  set packages fish tmux nvim starship mise
  if test (uname) = Darwin
    set -a packages ghostty aerospace k9s
  end

  # Restow packages to pick up new files
  for pkg in $packages
    if test -d $pkg
      stow -R $pkg 2>/dev/null
    end
  end

  # On Linux, link k9s skins into XDG config dir if k9s is present
  if test (uname) = Linux
    if test -d "$HOME/.config/k9s"; or command -q k9s
      set -l k9s_src "$HOME/dotfiles/k9s/Library/Application Support/k9s/skins"
      set -l k9s_dest (set -q XDG_CONFIG_HOME; and echo "$XDG_CONFIG_HOME"; or echo "$HOME/.config")/k9s/skins
      if test -d "$k9s_src"
        mkdir -p "$k9s_dest"
        for skin in "$k9s_src"/*.yaml
          ln -sfn "$skin" "$k9s_dest/"(basename "$skin")
        end
      end
    end
  end

  # Re-link shared AI skills (Claude Code + Antigravity)
  if test -x ~/dotfiles/scripts/link-skills.sh
    ~/dotfiles/scripts/link-skills.sh
  end

  git add -A

  # Check if there are changes to commit
  if test -z "$(git status --porcelain)"
    echo "✓ Dotfiles synced (nothing to commit)"
    return 0
  end

  git status
  read -P "Commit message: " msg
  if test -n "$msg"
    git commit -m "$msg"
    git push
    echo "✓ Dotfiles synced"
  else
    echo "Cancelled"
  end
end
