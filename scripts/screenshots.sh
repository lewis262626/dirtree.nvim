#!/usr/bin/env bash
# Regenerates the README screenshots in assets/.
#
# Needs: tmux, ImageMagick, python3, and a monospaced Nerd Font (FONT=...).
# Run from the repository root after `make deps`.
set -euo pipefail

FONT=${FONT:-"$HOME/Library/Fonts/Fira Code Regular Nerd Font Complete Mono.ttf"}
REPO=$(pwd)
WORK=$(mktemp -d)
trap 'tmux kill-session -t dirtree-shot 2>/dev/null || true; rm -rf "$WORK"' EXIT

# A clean copy of this repository is the project shown in the screenshots.
git clone --quiet "$REPO" "$WORK/dirtree.nvim"
rm -rf "$WORK/dirtree.nvim/.git"
mkdir -p "$REPO/assets"

# shot NAME OPTS KEYS...: open the project with dirtree.setup(OPTS), send KEYS, capture.
shot() {
  local name=$1 opts=$2
  shift 2
  cat >"$WORK/init.lua" <<EOF
vim.opt.rtp:prepend('$REPO')
vim.opt.rtp:append('$REPO/deps/nvim-web-devicons')
vim.o.termguicolors = true
vim.o.laststatus = 0
vim.o.cmdheight = 0
vim.o.showmode = false
vim.o.ruler = false
vim.o.cursorline = true
require('dirtree').setup($opts)
EOF
  tmux kill-session -t dirtree-shot 2>/dev/null || true
  tmux -f /dev/null new-session -d -s dirtree-shot -x 54 -y 21 -c "$WORK/dirtree.nvim" \
    "TERM=xterm-256color nvim --clean -n -u '$WORK/init.lua' ."
  tmux set -t dirtree-shot -g default-terminal tmux-256color
  tmux set -t dirtree-shot -ga terminal-overrides ',*:Tc'
  sleep 1.5
  for keys in "$@"; do
    tmux send-keys -t dirtree-shot "$keys"
    sleep 0.3
  done
  sleep 0.5
  tmux capture-pane -t dirtree-shot -e -p -N >"$WORK/$name.txt"
  python3 "$REPO/scripts/ansi2png.py" "$WORK/$name.txt" "$REPO/assets/$name.png" "$FONT"
  echo "assets/$name.png"
}

# Expand lua/, lua/dirtree/ and tests/, then rest the cursor on tree.lua.
EXPAND=(
  ":call search('^lua/$')" Enter Enter
  ":call search('^lua/dirtree/$')" Enter Enter
  ":call search('^tests/$')" Enter Enter
  ":call search('^lua/dirtree/tree.lua$')" Enter
)

shot tree '{}' "${EXPAND[@]}"
shot names-relative "{ names = 'relative' }" "${EXPAND[@]}"
shot no-icons '{ icons = false }' "${EXPAND[@]}"
