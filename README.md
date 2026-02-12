# opencode-vim-nav

Adds **Ctrl+J** (down) and **Ctrl+K** (up) navigation to all scrollable dialogs in [OpenCode](https://github.com/anomalyco/opencode) TUI.

Works in: model selector, session list, MCP list, autocomplete (file mentions, slash commands), and any other scrollable dialog.

Existing keys (Arrow keys, Ctrl+N/P, PageUp/Down, Home/End) are preserved.

## Install

```bash
git clone https://github.com/moha-abdi/opencode-vim-nav.git
cd opencode-vim-nav
bash install.sh
```

This will:
1. Patch your current OpenCode binary
2. Create a global `patch-opencode-keybinds` command
3. **(macOS)** Set up auto-patching so the patch re-applies whenever OpenCode updates

### Manual patch only

If you just want to patch once without the auto-updater:

```bash
bash patch.sh
```

### Custom binary location

```bash
OPENCODE_BINARY=/path/to/opencode bash patch.sh
```

## Uninstall

```bash
bash uninstall.sh
```

Removes the auto-patcher, global command, and optionally restores the original binary from backup.

## How it works

OpenCode is a Bun-compiled single binary with embedded JavaScript source. This tool binary-patches the navigation handlers in-place using exact same-length byte replacement (the file size never changes).

**Two components are patched:**

| Component | What it covers | UP keybind added | DOWN keybind added |
|-----------|---------------|------------------|-------------------|
| dialog-select | Model selector, session list, MCP list | Ctrl+K | Ctrl+J |
| autocomplete | File mentions, slash commands | Ctrl+K | Ctrl+J |

### Why Ctrl+J needs special handling

OpenCode uses [@opentui/core](https://www.npmjs.com/package/@opentui/core) for terminal input. Its key parser intercepts `Ctrl+J` (byte `0x0A`) as `{name: "linefeed"}` before the generic ctrl+letter handler runs. So instead of checking `ctrl && name === "j"`, the patch checks `name === "linefeed"`.

`Ctrl+K` (`0x0B`) passes through normally as `{name: "k", ctrl: true}`.

### Auto-patching (macOS)

The installer creates a macOS launchd agent that watches `~/.opencode/bin/opencode` using `WatchPaths`. When the binary changes (i.e., OpenCode updates itself), the patch re-applies automatically within seconds.

Logs: `~/.local/share/opencode-vim-nav/autopatch.log`

## Requirements

- Python 3
- macOS (for auto-patching; manual `bash patch.sh` works on Linux too)
- OpenCode installed at `~/.opencode/bin/opencode` (default location)

## Troubleshooting

**"dialog-select navigation pattern not found"**
OpenCode changed its internal structure. The patch script needs updating for the new version. Open an issue with your `opencode --version` output.

**Binary gets killed after patching (macOS)**
The patch script runs `codesign -fs -` automatically. If it still fails, try:
```bash
xattr -cr ~/.opencode/bin/opencode
codesign -fs - ~/.opencode/bin/opencode
```

**"already patched"**
The patch is idempotent. This message means Ctrl+J/K are already active.

## License

MIT
