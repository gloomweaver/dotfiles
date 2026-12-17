# Dotfiles

Personal dotfiles managed with [GNU Stow](https://www.gnu.org/software/stow/). Catppuccin Mocha everywhere.

## Quick Start

Works on **macOS** and **Fedora Linux** (including headless VMs).

```bash
git clone https://github.com/gloomweaver/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh
```

The installer is **idempotent**, **OS-aware**, and styled in Catppuccin Mocha using [gum](https://github.com/charmbracelet/gum) (bootstrapped automatically if missing, with a plain-terminal fallback).

### Installer options

```bash
./install.sh              # Interactive gum wizard (or smart re-run menu if already installed)
./install.sh --all        # Non-interactive with recommended defaults for the current OS
./install.sh --minimal    # Non-interactive minimal setup (core CLI + fish, tmux, nvim, starship)
./install.sh --sync       # Quick sync: re-link dotfiles & skills only
./install.sh --packages   # Manage/add package bundles only (e.g. media, optional apps, gamedev)
./install.sh --force      # Ignore already-installed state and run full setup again
./install.sh --dry-run    # Preview the plan without making changes
./install.sh --no-gum     # Force plain terminal prompts
```

### What `install.sh` does

1. Detects the OS (`macOS` vs `Fedora Linux`), checks if this machine is already configured (`~/.local/state/dotfiles/install.state` or existing dotfiles symlinks), and bootstraps `gum`
   - On an **already-installed** machine, interactive mode opens a quick menu (*Sync dotfiles*, *Add package bundles*, *Pick specific components*, *Reinstall*, *Exit*) instead of running you through full setup again; non-interactive `--all`/`--minimal` exits cleanly unless `--force` is passed
2. Lets you pick **granular package bundles** for your platform:
   - **macOS** (`Brewfile.mac` `# @bundle:` sections):
     - *Defaults*: `core` (CLI & Shell), `terminal` (yazi, gh, lazydocker, httpie), `dev` (mise, go, rustup, uv, buf, deno, duckdb, k6, claude-code), `cloud` (kubectl, helm, k9s, awscli), `desktop` (Ghostty, AeroSpace, OrbStack, FiraCode fonts)
     - *Optional (opt-in)*: `media` (ffmpeg, imagemagick, pandoc, yt-dlp, cdrtools), `apps-extra` (Calibre, DBeaver, KeyCastr), `gamedev` (Blender, Godot, Unity Hub)
   - **Fedora**: `core`, `extras`, `dev`, plus opt-in `cloud` and `media`
3. Lets you pick **dotfile configs** to link (`fish`, `tmux`, `nvim`, `starship`, `mise`, `k9s`, shared AI `skills`, plus `ghostty` & `aerospace` on macOS)
4. Lets you pick **post-install steps**: Fish default shell, Fisher + plugins, TPM, VitePlus, `mise install` (auto-enables `node = "lts"` via machine-local `~/.config/mise/config.local.toml` when VitePlus isn't installed), and macOS defaults (macOS only)

## Structure

```
~/dotfiles/
├── fish/           # Fish shell — config, functions, completions
├── ghostty/        # Ghostty terminal — theme, opacity, titlebar
├── tmux/           # Tmux — Catppuccin status bar, plugins, keybindings
├── nvim/           # Neovim — LSP, completion, snacks picker, treesitter, Claude Code
├── aerospace/      # AeroSpace — tiling window manager
├── starship/       # Starship prompt
├── mise/           # mise — global runtime versions (java, …)
├── k9s/            # k9s — Catppuccin Mocha skin
├── skills/         # Shared AI skills (linked to Claude Code & Antigravity)
├── scripts/        # Helper scripts (link-skills.sh) and installer libraries (lib/)
├── Brewfile.mac    # Homebrew packages (brew bundle dump to update)
├── install.sh      # Interactive OS-aware installer (gum)
└── .gitignore
```

### Stow packages

| Package | Target | Platform |
|---|---|---|
| `fish` | `~/.config/fish/` | macOS, Linux |
| `tmux` | `~/.tmux.conf` | macOS, Linux |
| `nvim` | `~/.config/nvim/` | macOS, Linux |
| `starship` | `~/.config/starship.toml` | macOS, Linux |
| `mise` | `~/.config/mise/config.toml` | macOS, Linux |
| `k9s` | `~/Library/Application Support/k9s/skins/` (macOS) / `~/.config/k9s/skins/` (Linux) | macOS, Linux |
| `ghostty` | `~/.config/ghostty/` | macOS |
| `aerospace` | `~/.aerospace.toml` | macOS |

---

## Fish Shell

Default shell. Config: `fish/.config/fish/config.fish`

### Custom commands

| Command | Description |
|---|---|
| `dotsync` | Restow all packages, commit & push dotfiles |
| `t` | Tmux session picker (fzf) |
| `t .` | New tmux session named after current folder |
| `t <name>` | Create/attach to named tmux session |
| `gpush` | `git push origin HEAD` |
| `branch <name>` | `git checkout -b <name>` |
| `load_env .env` | Export KEY=VALUE pairs from a file |
| `w <name>` | Create git worktree as sibling directory |
| `w close` | Remove current worktree, cd to main |
| `wt <name>` | Create worktree + tmux session in it |

### Aliases

| Alias | Expands to |
|---|---|
| `ls` | `eza -a --icons --group-directories-first` |
| `ll` | `eza -la --icons --group-directories-first` |
| `lg` | `lazygit` |
| `cat` | `bat --style=plain` |

### PATH (configured automatically)

Homebrew, mise, Go, Rust, Bun, pnpm, NVM, Coursier, OrbStack, VitePlus, `~/.local/bin`

---

## Tmux

Prefix: **`Ctrl+a`**

### Keybindings

#### With prefix

| Key | Action |
|---|---|
| `\` | Split horizontal |
| `-` | Split vertical |
| `c` | New window (current path) |
| `h/j/k/l` | Navigate panes |
| `<` / `>` | Move window left/right |
| `,` | Rename window |
| `$` | Rename session |
| `s` | List sessions |
| `z` | Toggle pane zoom |
| `x` | Kill pane |
| `&` | Kill window |
| `d` | Detach |
| `t` | Popup terminal (80%) |
| `g` | Popup lazygit (90%) |
| `Y` | Enter copy mode (vi) |
| `r` | Reload config |
| `I` | Install TPM plugins |

#### No-prefix (global)

| Key | Action | ⚠️ Note |
|---|---|---|
| `Alt+h/j/k/l` | Navigate panes | Aerospace grabs these |
| `Alt+Shift+h/j/k/l` | Resize panes | Aerospace grabs these |
| `Alt+[` / `Alt+]` | Prev/next window | |
| `Alt+1-9` | Jump to window | Aerospace grabs these |

> **Conflict:** Aerospace intercepts all `Alt` keybindings globally. Use prefix versions (`Ctrl+a` then `h/j/k/l`, `1-9`) when inside a terminal.

#### Copy mode (vi)

`Y` → `v` (select) → `y` (copy to clipboard) → `q` (exit)

### Plugins

- **tmux-sensible** — sane defaults
- **tmux-resurrect** — save/restore sessions across restarts
- **tmux-continuum** — auto-save every 15 min, auto-restore
- **vim-tmux-navigator** — seamless `Ctrl+h/j/k/l` between nvim and tmux

---

## Neovim

Leader: **Space**. Press Space and wait — which-key shows all available keybindings.

### Find (Snacks picker)

| Key | Action |
|---|---|
| `Space ff` | Find files |
| `Space fr` | Recent files |
| `Space sg` | Search by grep |
| `Space sw` | Search current word |
| `Space bb` | Switch buffers |
| `Space fh` | Help tags |
| `Space gf` | Git files |
| `Space gc` | Git commits |
| `Space sr` | Resume last search |

Inside the picker: `Ctrl+j/k` navigate, `Esc` close, `Enter` open, `Ctrl+q` send to quickfix.

### Claude Code (claudecode.nvim)

| Key | Action |
|---|---|
| `Space ac` | Toggle Claude |
| `Space af` | Focus Claude |
| `Space ar` / `aC` | Resume a session / continue the last one |
| `Space am` | Select model |
| `Space ab` | Add current buffer to context |
| `Space as` | Send selection (visual) / add file (in explorer) |
| `Space aa` / `ad` | Accept / deny a proposed diff |

### Code (LSP)

| Key | Action |
|---|---|
| `gd` | Go to definition |
| `gD` | Go to declaration |
| `gr` | Go to references |
| `gi` | Go to implementation |
| `gt` | Go to type definition |
| `K` | Hover docs |
| `Ctrl+s` | Signature help |
| `Space ca` | Code action |
| `Space cr` | Rename symbol |
| `Space cf` | Format file |
| `Space cd` | Line diagnostics |
| `[d` / `]d` | Prev/next diagnostic |

### Autocompletion (insert mode)

| Key | Action |
|---|---|
| `Ctrl+j/k` | Navigate menu |
| `Enter` | Accept |
| `Ctrl+e` | Cancel |
| `Ctrl+Space` | Trigger manually |
| `Tab` / `Shift+Tab` | Snippet placeholders |

### File explorer (mini.files)

| Key | Action |
|---|---|
| `Space e` | Explorer at current file |
| `Space E` | Explorer at project root |
| `l` / `Enter` | Open / enter directory |
| `h` | Parent directory |

### Git (gitsigns)

| Key | Action |
|---|---|
| `]h` / `[h` | Next/prev hunk |
| `Space gs` | Stage hunk |
| `Space gu` | Undo stage hunk |
| `Space gr` | Reset hunk |
| `Space gS` / `gR` | Stage/reset entire file |
| `Space gp` | Preview hunk |
| `Space gb` | Blame line |
| `Space gd` | Diff against index |

### Navigation

| Key | Action |
|---|---|
| `Ctrl+h/j/k/l` | Move between splits |
| `Ctrl+d` / `Ctrl+u` | Scroll half-page (centered) |
| `J` / `K` (visual) | Move selection up/down |
| `Space w` | Save |

### Plugin management

`:Lazy` — plugin manager · `:Mason` — LSP server manager · `:TSInstall <lang>` — treesitter parser

### Installed LSP servers

lua, typescript, go, rust, c/c++ (clangd), python, json, yaml, html, css, bash, elixir, tailwindcss

---

## AeroSpace

Tiling window manager. All keybindings are global `Alt+...`.

| Key | Action |
|---|---|
| `Alt+h/j/k/l` | Focus window |
| `Alt+Shift+h/j/k/l` | Move window |
| `Alt+1-9` | Switch workspace |
| `Alt+a-z` | Switch workspace A-Z |
| `Alt+Shift+1-9` | Move window to workspace |
| `Alt+-` / `Alt+=` | Resize |
| `Alt+/` | Toggle tiles layout |
| `Alt+,` | Toggle accordion layout |
| `Alt+Tab` | Previous workspace |
| `Alt+Shift+;` | Enter service mode |

Service mode: `r` reset layout, `f` toggle floating, `Esc` exit.

---

## Updating

### After editing dotfiles

```bash
dotsync
```

### After installing new brew packages

Add the package under the matching `# @bundle: <name>` section in `Brewfile.mac` (you can inspect currently installed formulae/casks with `brew leaves` and `brew list --cask`).

### Re-run installer

```bash
cd ~/dotfiles
./install.sh              # Opens quick re-run menu (sync, add bundles, custom, reinstall)
./install.sh --sync       # Quick dotfile & skills sync
./install.sh --packages   # Add optional package bundles (media, apps-extra, gamedev, …)
./install.sh --force      # Force full setup wizard
```
