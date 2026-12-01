function dotsync
  cd ~/dotfiles

  # Standard packages
  set packages fish ghostty tmux nvim aerospace starship mise k9s

  # Restow all packages to pick up new files
  for pkg in $packages
    if test -d $pkg
      stow -R $pkg 2>/dev/null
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
