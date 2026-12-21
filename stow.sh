#!/usr/bin/env sh
# Stow this repo into $HOME: the shared tree first, then the overlay for the
# current platform from platforms/<name>/.
#
#   platforms/macos/    macOS only (Ghostty, WezTerm, AutoRaise, Hammerspoon, ...)
#   platforms/windows/  WSL and native Windows (Git Bash / MSYS)
#   platforms/linux/    plain Linux
#
# A platform directory that does not exist is skipped. Every argument is passed
# to both stow runs, so the usual flags work: ./stow.sh -R, ./stow.sh -D,
# ./stow.sh --adopt, ./stow.sh -n -v.
#
# Override the detected platform with DOTFILES_PLATFORM=macos|windows|linux.

set -eu

DOTFILES="${DOTFILES:-$(cd "$(dirname "$0")" && pwd)}"

detect_platform() {
  case "$(uname -s)" in
  Darwin) echo macos ;;
  MINGW* | MSYS* | CYGWIN*) echo windows ;;
  Linux)
    if grep -qi microsoft /proc/version 2>/dev/null; then
      echo windows
    else
      echo linux
    fi
    ;;
  *) echo unknown ;;
  esac
}

platform="${DOTFILES_PLATFORM:-$(detect_platform)}"

stow "$@" -d "$DOTFILES" -t "$HOME" .

if [ -d "$DOTFILES/platforms/$platform" ]; then
  stow "$@" -d "$DOTFILES/platforms" -t "$HOME" "$platform"
fi
