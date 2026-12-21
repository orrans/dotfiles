# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this
repository.

## What this repo is

Personal dotfiles, installed onto `$HOME` via GNU Stow. There is no build step and no test suite —
changes are validated by reloading the relevant tool (shell, tmux, nvim) and observing behaviour.

## Install / update workflow

```bash
# Initial install — symlinks the shared tree and this platform's overlay into ~
cd ~/.dotfiles && ./stow.sh

# After pulling new changes / adding new files
cd ~/.dotfiles && ./stow.sh -R

# Provision tools (brew, github releases, language runtimes, etc.)
sofmani
```

Stow links each top-level path into `$HOME` **except** entries listed in `.stow-local-ignore`.
Anything ignored there is not symlinked — instead it is sourced directly from `$DOTFILES` (e.g.
`exports.zsh`, `aliases.zsh`, `completions/`, `_plugins/`). When adding a new top-level file, decide
whether it should be symlinked (add nothing) or sourced (add a regex to `.stow-local-ignore`).

## Architecture: the two layers

1. **Stowed configs** — everything under `.config/`, plus `.zshrc`, `.editorconfig`, `.local/`, etc.
   These become live `~/.foo` symlinks after `stow`. Editing the file in this repo immediately
   affects the user's environment.
2. **Sourced-from-$DOTFILES files** — listed in `.stow-local-ignore`. They live only inside the repo
   and are pulled in by `.zshrc` via `$DOTFILES` (which is set to `~/.dotfiles` in `.zshrc`). Key
   examples: `exports.zsh`, `aliases.zsh`, `dirs.zsh`, `completions/`, `_plugins/loader.zsh`,
   `_plugins/motd/`.

### Platform overlays

The repo serves macOS and Windows (WSL plus native Git Bash). Configs for one platform only live
in `platforms/<platform>/`, laid out like `$HOME`, and `stow.sh` stows the shared tree first and
then the overlay for the detected platform (`macos`, `windows` for WSL/Git Bash, `linux`; override
with `DOTFILES_PLATFORM`). `platforms/` itself is in `.stow-local-ignore`. Always stow through
`stow.sh` — a bare `stow -t ~ .` skips the overlay.

- `platforms/macos/` — Ghostty, WezTerm, AutoRaise, opencode and Hammerspoon configs.
- A directory an overlay adds must not also exist in the shared tree: stow folds it into one
  symlink per package and the two would collide. Move the whole directory into the overlay.
- Shell code that differs per platform stays in the shared files behind the `is_mac` / `is_wsl` /
  `is_windows` helpers in `.local/share/zsh/plugins/local/common/os_utils.zsh`; sofmani steps use
  `platforms:` (plus `enabled: test "$(uname -s)" = Darwin` on brew casks).
- AeroSpace is not used on this fork: its config is gone and sofmani installs neither AeroSpace
  nor Hammerspoon (whose config only drives AeroSpace).

`.zshrc` is the entry point and wires the second layer together — it sets
`$DOTFILES`/`$CFG`/`$DOTBIN`, loads the plugin loader, then sources `exports.zsh` → `dirs.zsh` →
`aliases.zsh`.

## Tooling-specific layout

- **Tmux** — `.config/tmux/tmux.conf` (entry), `.config/tmux/theme.tmux` (Catppuccin + status bar +
  pane styles), `.config/tmux/modules/*.tmux` (status bar segments). Plugin manager is **tpack**
  (not tpm) — see the `run 'tpack init'` line at the bottom of `tmux.conf`. Catppuccin theme
  variables (e.g. `#{@thm_sky}`, `#{@thm_teal}`, `#{@thm_surface_0}`) come from the catppuccin/tmux
  plugin and are the right way to reference colors — don't hard-code hex. Plugins are cloned into
  `~/.config/tmux/plugins` and must stay out of the repo: stow never links a `.git` directory, so a
  copy under `.config/tmux/plugins/` gets mirrored into `$HOME` as a symlink farm with no `.git`,
  which tpack reads as "not installed" and then fails to clone over. `.config/tmux/plugins` is in
  both `.gitignore` and `.stow-local-ignore` to keep that from happening.
- **Alacritty** — `.config/alacritty/shared.toml` holds fonts, colors and platform-neutral
  bindings; `alacritty.toml` is the macOS entry (Cmd/Opt bindings) and `windows.toml` the Windows
  binding set (Cmd→Ctrl, Cmd+Shift→Ctrl+Shift, Opt→Ctrl+Alt). Both import `shared.toml`. Alacritty on
  Windows reads `%APPDATA%\alacritty\alacritty.toml` and nothing else — the stow symlinks under
  `~/.config/alacritty` never reach it. `.config/alacritty/install-windows.sh` generates that entry
  file so it imports `windows.toml` from the WSL checkout and launches `wsl.exe`; the
  `alacritty-config` sofmani step and `install.sh` both call it, and it is the only thing that
  should write it. TOML `chars` values use `\uXXXX` escapes; the Write/Edit tools decode those into
  raw bytes, so write them via a script. Binding `key` values are winit names (`Enter`, `Backspace`,
  `Digit`-less plain `"1"`), and a binding with `Shift` matches the *shifted* character — Ctrl+Shift+0
  is `key = ")"`, Ctrl+Shift+= is `key = "+"`.
- **Neovim** — entry at `.config/nvim/init.lua`, all user config under `.config/nvim/lua/casraf/`,
  plugins under `.config/nvim/lua/casraf/plugins/` (lazy.nvim). The README has a per-plugin map;
  consult it before adding new plugin files.
- **sofmani** — `.config/sofmani.yml` is the source of truth for installed software. New tools that
  should be reproducible across machines belong here, not in ad-hoc brew commands. There is a
  `sofmani` skill available (see `.claude/skills/sofmani/`) — prefer it when editing this file.
- **Device-specific config** — `.config/tmux_<alias>.yml` files (e.g. `tmux_m1.yml`,
  `tmux_planck.yml`) are copied into `tmux_local.yml` by the `tx-config` sofmani step based on
  `DeviceIDAlias`. `.device_uid` identifies the current machine.
- **Claude settings** — `.claude/settings.json` is **generated**, not edited. It is the deep merge
  of `.claude/settings.base.json` (tracked, shared) with `.claude/settings.local.json` (untracked,
  per-device override — local wins, recursively) produced by `.claude/settings-merge.sh` (jq `*`).
  Arrays are replaced, not merged: a `permissions.allow`/`deny` list in `settings.local.json`
  must repeat the base entries it should keep.
  Edit `settings.base.json` for shared changes, `settings.local.json` for machine-only overrides;
  never edit the generated `settings.json`. The `claude-settings` sofmani step regenerates it and
  re-stows. Both `settings.json` and `settings.local.json` are git- and stow-ignored.

- **`_patches/`** — stow-ignored fixes for third-party apps, one directory per app with a README
  and an idempotent `apply.sh`, run by a sofmani step that reapplies it after the app updates.

- **agent-browser** — Claude's browser (see `.claude/rules/agent-browser.md`). Its config,
  `.agent-browser/config.json`, is stow-ignored and linked into `~/.agent-browser/` by the
  `agent-browser-config` sofmani step: that directory also holds the Chrome build, profile and
  daemon sockets, which must stay out of the repo.

## Editing rule: never touch `~/.config` directly

Every config under `~/.config/*` is a stow symlink back into this repo's `.config/`. Edit the file
**here**, not the one in `$HOME`. Do not `Read`, `grep`, or `Edit` paths like `~/.config/tmux/...`,
`~/.zshrc`, `~/.editorconfig` — go straight to `/Users/chen/.dotfiles/.config/tmux/...`,
`/Users/chen/.dotfiles/.zshrc`, etc. The same applies to anything else stowed from this repo.

If you genuinely can't find the file inside the repo, ask the user where it lives before reaching
into `$HOME`.

## Conventions

- **Commit messages** — see `.claude/rules/commit-messages.md` (loaded automatically). Title-only
  conventional commits by default; never add a `Co-Authored-By` trailer.
- **No build/test commands.** Validate changes by reloading the affected tool:
  - zsh: `exec zsh` or `source ~/.zshrc`
  - tmux: `tmux source ~/.config/tmux/tmux.conf` (or `prefix + r` if bound)
  - nvim: restart, or `:source %` for the file you edited
- **Prettier/editorconfig** apply to files in the repo; there is no `package.json` script —
  `package.json` is intentionally `{}`.
- The `node_modules/` directory exists only because `prettier` is pulled in as a dev tool; do not
  treat this as a JS project.
