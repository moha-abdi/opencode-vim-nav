#!/usr/bin/env bash
set -euo pipefail

BINARY="${OPENCODE_BINARY:-$HOME/.opencode/bin/opencode}"

if [[ ! -f "$BINARY" ]]; then
  echo "error: opencode binary not found at $BINARY"
  echo "       set OPENCODE_BINARY to override"
  exit 1
fi

python3 - "$BINARY" << 'PYTHON'
import sys, re, shutil

binary_path = sys.argv[1]

with open(binary_path, 'rb') as f:
    data = f.read()

original_size = len(data)

# ── Idempotency check ──────────────────────────────────────────────
ALREADY_PATCHED = b'"pk".includes(evt.name)'
if ALREADY_PATCHED in data:
    print(f"already patched: {binary_path}")
    sys.exit(0)

# ── How this works ─────────────────────────────────────────────────
# OpenTUI's key parser maps terminal bytes to key events:
#   Ctrl+K (0x0B) → {name:"k", ctrl:true}  ← works as ctrl+letter
#   Ctrl+J (0x0A) → {name:"linefeed"}      ← intercepted before ctrl handler
# So for UP we add ctrl+k check, for DOWN we add "linefeed" name check.
# Replacements must be EXACT same byte length (binary patching).

# ── Validate dialog-select pattern ─────────────────────────────────
DIALOG_NAV_OLD = (
    b'if (evt.name === "up" || evt.ctrl && evt.name === "p")\n'
    b'      move(-1);\n'
    b'    if (evt.name === "down" || evt.ctrl && evt.name === "n")\n'
    b'      move(1);\n'
    b'    if (evt.name === "pageup")\n'
    b'      move(-10);\n'
    b'    if (evt.name === "pagedown")\n'
    b'      move(10);\n'
    b'    if (evt.name === "home")\n'
    b'      moveTo(0);\n'
    b'    if (evt.name === "end")\n'
    b'      moveTo(flat().length - 1);'
)

if DIALOG_NAV_OLD not in data:
    print("error: dialog-select navigation pattern not found", file=sys.stderr)
    print("       opencode version may need an updated patch script", file=sys.stderr)
    sys.exit(1)

# ── Backup ─────────────────────────────────────────────────────────
shutil.copy2(binary_path, binary_path + ".bak")
print(f"backup: {binary_path}.bak")

patches = []

# ── Patch 1: dialog-select (model selector, session list, etc.) ───
DIALOG_NAV_NEW = (
    b'if(evt.name==="up"||evt.ctrl&&"pk".includes(evt.name))\n'
    b'      move(-1);\n'
    b'    if(evt.name==="down"||evt.name==="linefeed"||evt.ctrl&&evt.name==="n")\n'
    b'    move(1);\n'
    b'    if(evt.name==="pageup")\n'
    b'      move(-10);\n'
    b'    if(evt.name==="pagedown")\n'
    b'      move(10);\n'
    b'    if(evt.name==="home")\n'
    b'      moveTo(0);\n'
    b'    if(evt.name==="end")\n'
    b'      moveTo(flat().length - 1);'
)
assert len(DIALOG_NAV_OLD) == len(DIALOG_NAV_NEW), \
    f"dialog length mismatch: {len(DIALOG_NAV_OLD)} vs {len(DIALOG_NAV_NEW)}"
patches.append((DIALOG_NAV_OLD, DIALOG_NAV_NEW))

# ── Patch 2: autocomplete (file mentions, slash commands) ─────────
# Match the isNavUp/isNavDown block with any minified variable name.
AC_PAT = re.compile(
    rb'(const isNavUp = (\w+) === "up" \|\| ctrlOnly && \2 === "p";\n'
    rb'          const isNavDown = \2 === "down" \|\| ctrlOnly && \2 === "n";\n'
    rb'          if \(isNavUp\) \{\n'
    rb'            setStore\("input", "keyboard"\);\n'
    rb'            move\(-1\);\n'
    rb'            (\w+)\.preventDefault\(\);\n'
    rb'            return;\n'
    rb'          \}\n'
    rb'          if \(isNavDown\) \{\n'
    rb'            setStore\("input", "keyboard"\);\n'
    rb'            move\(1\);\n'
    rb'            \3\.preventDefault\(\);\n'
    rb'            return;\n'
    rb'          \}\n'
    rb'          if \(\2 === "escape"\) \{)'
)

m = AC_PAT.search(data)
if m:
    old_block = m.group(0)
    var = m.group(2).decode()   # key name variable (e.g. name18)
    evt = m.group(3).decode()   # event variable (e.g. e4)

    new_block = (
        f'const isNavUp={var}==="up"||ctrlOnly&&/[pk]/.test({var});\n'
        f'          const isNavDown={var}==="down"||{var}==="linefeed"||ctrlOnly&&{var}==="n";\n'
        f'          if (isNavUp) {{\n'
        f'          setStore("input", "keyboard");\n'
        f'           move(-1);\n'
        f'           {evt}.preventDefault();\n'
        f'           return;\n'
        f'          }}\n'
        f'          if (isNavDown) {{\n'
        f'          setStore("input", "keyboard");\n'
        f'           move(1);\n'
        f'           {evt}.preventDefault();\n'
        f'           return;\n'
        f'          }}\n'
        f'          if ({var} === "escape") {{'
    ).encode()

    diff = len(old_block) - len(new_block)
    if diff > 0:
        # Pad before trailing "if" with spaces
        last_if = new_block.rfind(b'if (')
        new_block = new_block[:last_if] + b' ' * diff + new_block[last_if:]
    elif diff < 0:
        print(f"  warning: autocomplete patch {-diff}b too long, skipping", file=sys.stderr)
        m = None

    if m:
        assert len(old_block) == len(new_block), \
            f"autocomplete length mismatch: {len(old_block)} vs {len(new_block)}"
        patches.append((old_block, new_block))
else:
    print("  note: autocomplete nav pattern not found, skipping")

# ── Apply patches ──────────────────────────────────────────────────
total = 0
for old, new in patches:
    assert len(old) == len(new), f"length mismatch: {len(old)} vs {len(new)}"
    count = data.count(old)
    if count == 0:
        continue
    data = data.replace(old, new)
    total += count
    label = old[:60].decode(errors='replace').replace('\n', '\\n')
    print(f"  patched ({count}x): {label}")

if total == 0:
    print("error: no patterns matched — binary may already be patched differently", file=sys.stderr)
    sys.exit(1)

assert len(data) == original_size, "FATAL: binary size changed"

with open(binary_path, 'wb') as f:
    f.write(data)

print(f"\npatched {total} pattern(s), size unchanged ({original_size:,} bytes)")
PYTHON

if [[ "$(uname)" == "Darwin" ]]; then
  xattr -cr "$BINARY" 2>/dev/null || true
  codesign -fs - "$BINARY" 2>/dev/null && echo "re-signed binary (macOS)" || true
fi

echo ""
echo "done! restart opencode to use:"
echo "  Ctrl+J (down) / Ctrl+K (up) in scrollable dialogs"
echo "  (also works: Ctrl+N/P and arrow keys)"
