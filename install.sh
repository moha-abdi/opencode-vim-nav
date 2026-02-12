#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
PATCH_SCRIPT="$REPO_DIR/patch.sh"
BINARY="${OPENCODE_BINARY:-$HOME/.opencode/bin/opencode}"
LINK_DIR="$HOME/.local/bin"
LINK_NAME="patch-opencode-keybinds"
PLIST_LABEL="com.opencode.vim-nav-autopatch"
PLIST_PATH="$HOME/Library/LaunchAgents/$PLIST_LABEL.plist"
LOG_PATH="$HOME/.local/share/opencode-vim-nav/autopatch.log"

echo "opencode-vim-nav installer"
echo "=========================="
echo ""

# ── Step 1: Validate ───────────────────────────────────────────────
if [[ ! -f "$PATCH_SCRIPT" ]]; then
  echo "error: patch.sh not found at $REPO_DIR"
  exit 1
fi

if [[ ! -f "$BINARY" ]]; then
  echo "warning: opencode binary not found at $BINARY"
  echo "         the patch will run when opencode is installed"
fi

# ── Step 2: Global command ─────────────────────────────────────────
mkdir -p "$LINK_DIR"
ln -sf "$PATCH_SCRIPT" "$LINK_DIR/$LINK_NAME"
echo "[+] global command: $LINK_NAME"

# Make sure ~/.local/bin is in PATH
if ! echo "$PATH" | tr ':' '\n' | grep -qx "$LINK_DIR"; then
  echo ""
  echo "    note: add to your shell profile:"
  echo "      export PATH=\"\$HOME/.local/bin:\$PATH\""
  echo ""
fi

# ── Step 3: Run patch now ──────────────────────────────────────────
if [[ -f "$BINARY" ]]; then
  echo ""
  echo "patching current binary..."
  bash "$PATCH_SCRIPT" || true
fi

# ── Step 4: Auto-patch on updates (macOS launchd) ─────────────────
if [[ "$(uname)" == "Darwin" ]]; then
  echo ""
  echo "setting up auto-patch on updates..."

  mkdir -p "$(dirname "$LOG_PATH")"

  # Unload existing agent if present
  launchctl bootout "gui/$(id -u)/$PLIST_LABEL" 2>/dev/null || true

  cat > "$PLIST_PATH" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$PLIST_LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$PATCH_SCRIPT</string>
  </array>
  <key>WatchPaths</key>
  <array>
    <string>$BINARY</string>
  </array>
  <key>StandardOutPath</key>
  <string>$LOG_PATH</string>
  <key>StandardErrorPath</key>
  <string>$LOG_PATH</string>
  <key>ThrottleInterval</key>
  <integer>5</integer>
</dict>
</plist>
PLIST

  launchctl bootstrap "gui/$(id -u)" "$PLIST_PATH"
  echo "[+] auto-patch: watches $BINARY for changes"
  echo "    log: $LOG_PATH"
else
  echo ""
  echo "note: auto-patch on updates is macOS only for now"
  echo "      on Linux, run 'patch-opencode-keybinds' after each update"
fi

echo ""
echo "done! Ctrl+J/K navigation is active in opencode dialogs."
