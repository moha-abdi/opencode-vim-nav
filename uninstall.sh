#!/usr/bin/env bash
set -euo pipefail

BINARY="${OPENCODE_BINARY:-$HOME/.opencode/bin/opencode}"
LINK_DIR="$HOME/.local/bin"
LINK_NAME="patch-opencode-keybinds"
PLIST_LABEL="com.opencode.vim-nav-autopatch"
PLIST_PATH="$HOME/Library/LaunchAgents/$PLIST_LABEL.plist"
LOG_PATH="$HOME/.local/share/opencode-vim-nav/autopatch.log"

echo "opencode-vim-nav uninstaller"
echo "============================"
echo ""

if [[ "$(uname)" == "Darwin" ]]; then
  launchctl bootout "gui/$(id -u)/$PLIST_LABEL" 2>/dev/null && \
    echo "[-] stopped auto-patch watcher" || true
  rm -f "$PLIST_PATH" && echo "[-] removed launchd plist" || true
  rm -f "$LOG_PATH" 2>/dev/null
  rmdir "$(dirname "$LOG_PATH")" 2>/dev/null || true
fi

rm -f "$LINK_DIR/$LINK_NAME" && echo "[-] removed global command" || true

if [[ -f "$BINARY.bak" ]]; then
  echo ""
  read -rp "restore original opencode binary from backup? [y/N] " answer
  if [[ "$answer" =~ ^[Yy]$ ]]; then
    mv "$BINARY.bak" "$BINARY"
    if [[ "$(uname)" == "Darwin" ]]; then
      xattr -cr "$BINARY" 2>/dev/null || true
      codesign -fs - "$BINARY" 2>/dev/null || true
    fi
    echo "[+] restored original binary"
  fi
fi

echo ""
echo "done! opencode-vim-nav has been removed."
