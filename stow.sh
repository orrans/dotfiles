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

overlay=""
[ -d "$DOTFILES/platforms/$platform" ] && overlay="$platform"

unstowing=0
simulate=""
for arg in "$@"; do
  case "$arg" in
  -D | --delete) unstowing=1 ;;
  -n | --no | --simulate) simulate="-n" ;;
  esac
done

# The shared package is the repo root, so stow claims every link into the repo
# as its own, the overlay's too, and fails reading platforms/ as a package.
# Take the overlay's links down before touching the shared tree.
if [ -n "$overlay" ]; then
  stow $simulate -D -d "$DOTFILES/platforms" -t "$HOME" "$overlay"
fi

stow "$@" -d "$DOTFILES" -t "$HOME" .

if [ -n "$overlay" ] && [ "$unstowing" = 0 ]; then
  stow "$@" -d "$DOTFILES/platforms" -t "$HOME" "$overlay"
fi
