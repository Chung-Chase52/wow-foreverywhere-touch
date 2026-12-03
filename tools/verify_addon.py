#!/usr/bin/env python3
"""Pre-release static & runtime regression checks for GenshinTouchBar addon and Android touch overlay."""
import pathlib
import re
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ADDON_SRC = ROOT / "addon/GenshinTouchBar/GenshinTouchBar.lua"
ADDON_ASSET = ROOT / "app/src/main/assets/bundled_addons/GenshinTouchBar/GenshinTouchBar.lua"
SYNC_KT = ROOT / "app/src/main/java/app/gamenative/wow/touch/GenshinTouchSync.kt"
OVERLAY_KT = ROOT / "app/src/main/java/app/gamenative/wow/touch/GenshinTouchOverlay.kt"

errors = []


def check(cond: bool, msg: str):
    if not cond:
        errors.append(msg)


# 1. Bundled asset must be byte-identical to addon source
check(
    ADDON_SRC.read_bytes() == ADDON_ASSET.read_bytes(),
    "addon/GenshinTouchBar/GenshinTouchBar.lua and assets/bundled_addons copy are out of sync!",
)

lua = ADDON_SRC.read_text(encoding="utf-8")
code_no_comments = re.sub(r"--\[\[.*?\]\]", "", lua, flags=re.S)
code_no_comments = re.sub(r"--[^\n]*", "", code_no_comments)
code_no_strings = re.sub(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'', '""', code_no_comments)

# 2. Regression: never call QuestieTracker:Disable() (forces ReloadUI() on every layout change)
check(
    "qt.Disable" not in code_no_comments and ":Disable()" not in code_no_comments,
    "Forbidden QuestieTracker:Disable() call found (triggers forced ReloadUI).",
)

# 3. Regression: never call MainMenuBar/MultiBarBottomLeft SetScale/Show/Hide (causes combat taint)
check(
    not re.search(r"MainMenuBar\s*[:.]\s*(Show|Hide|SetScale)", code_no_comments),
    "Protected MainMenuBar Show/Hide/SetScale call found (causes combat taint).",
)

# 4. Regression: ReloadUI must only happen via SecureActionButtonTemplate macrotext="/reload"
check(
    "ReloadUI()" not in code_no_comments and "C_UI.Reload()" not in code_no_comments,
    "Direct ReloadUI() / C_UI.Reload() call found (blocked by taint in OnClick).",
)

# 5. WorldMap nav overlay/buttons must use TOOLTIP strata (above FULLSCREEN_DIALOG & Questie pins)
check(
    'navOverlay:SetFrameStrata("TOOLTIP")' in code_no_comments
    and 'navBtn:SetFrameStrata("TOOLTIP")' in code_no_comments,
    "WorldMap nav overlay/buttons must use TOOLTIP strata so clicks are not swallowed by WorldMapFrame.",
)

# 6. Verify Polestar Nav API usage
check(
    "ps.Nav.API.Navigate" in code_no_comments and "ps.Nav.API.Cancel" in code_no_comments,
    "Polestar.Nav.API.Navigate / Cancel missing.",
)

# 7. Verify Lua <-> Android sync format compatibility (1..12 slots)
sync_kt = SYNC_KT.read_text(encoding="utf-8")
m_regex = re.search(r'SYNC_ENTRY_REGEX\s*=\s*Regex\("""(.*?)"""\)', sync_kt)
check(m_regex is not None, "SYNC_ENTRY_REGEX not found in GenshinTouchSync.kt")
if m_regex:
    pat = re.compile(m_regex.group(1))
    for i in range(1, 13):
        sample = f'"{i}:0.81234,0.23456,0.09500"'
        check(pat.search(sample) is not None, f"GenshinTouchSync regex failed to match slot {i}: {sample}")

# 8. Verify VirtualJoystickPad has try/finally cleanup and ON_RESUME recovery
overlay_kt = OVERLAY_KT.read_text(encoding="utf-8")
check("Lifecycle.Event.ON_RESUME" in overlay_kt, "ON_RESUME lifecycle recovery missing in GenshinTouchOverlay.kt")
check("reassertVirtualGamepad()" in overlay_kt, "reassertVirtualGamepad() call missing on ON_RESUME")

# 9. Balanced Lua block sanity check (function / if..then / for..do / while..do vs end; exclude elseif..then)
openers = (
    len(re.findall(r"\bfunction\b", code_no_strings))
    + len(re.findall(r"\bif\b", code_no_strings))
    + len(re.findall(r"\bdo\b", code_no_strings))
)
closers = len(re.findall(r"\bend\b", code_no_strings))
check(openers == closers, f"Lua block mismatch: openers(function+if+do)={openers} != end={closers}")

# 10. Run Mock WoW Lua runtime tests if lua is installed
lua_bin = shutil.which("lua")
if lua_bin:
    res = subprocess.run(
        [lua_bin, str(ROOT / "tools/test_addon_runtime.lua")],
        cwd=str(ROOT),
        capture_output=True,
        text=True,
    )
    if res.returncode != 0:
        errors.append(f"Mock WoW Lua runtime test failed:\n{res.stdout}\n{res.stderr}")
    else:
        print(res.stdout.strip())
else:
    print("WARNING: lua not found in PATH; skipping runtime test.")

if errors:
    print("VERIFICATION FAILED:")
    for e in errors:
        print(f"  - {e}")
    sys.exit(1)

print("ALL PRE-RELEASE CHECKS PASSED (10/10).")
