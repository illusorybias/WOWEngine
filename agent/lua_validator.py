#!/usr/bin/env python3
"""
WOWEngine Lua Syntax, Escape, Block-Balance & Blizzard TOS Validator.
Runs in GitHub Actions CI and inside the automated Error-Triage Agent before any PR is opened.
"""
import re
import shutil
import subprocess
import sys
from pathlib import Path

ADDON_DIRS = ["WOWEngine", "HordeEngine", "AllianceEngine", "Modules", "Libs"]

# Strictly forbidden patterns under Blizzard Terms of Service & IllusoryBias rules
FORBIDDEN_TOS_PATTERNS = [
    (r"\bRunScript\s*\(", "Protected RunScript() call violates Blizzard TOS"),
    (r"\bSendMail\s*\(", "Automated SendMail() call violates Blizzard TOS"),
    (r"\bBuyMerchantItem\s*\(", "Automated BuyMerchantItem() call violates Blizzard TOS"),
    (r"\bBuyTrainerService\s*\(", "Automated BuyTrainerService() call violates Blizzard TOS"),
    (r"\bCastSpellByName\s*\(", "Protected CastSpellByName() call violates Blizzard TOS"),
    (r"\bCastSpellByID\s*\(", "Protected CastSpellByID() call violates Blizzard TOS"),
    (r"\bUseAction\s*\(", "Protected UseAction() call violates Blizzard TOS"),
    (r"\bTargetUnit\s*\(", "Protected TargetUnit() call violates Blizzard TOS"),
    (r"\bMoveForwardStart\s*\(", "Automated movement violates Blizzard TOS"),
    (r'"/run\b', "Slash /run command violates IllusoryBias TOS guardrail"),
    (r"'/run\b", "Slash /run command violates IllusoryBias TOS guardrail"),
    (r'"/script\b', "Slash /script command violates IllusoryBias TOS guardrail"),
    (r"'/script\b", "Slash /script command violates IllusoryBias TOS guardrail"),
]

# ERR-106: Strictly forbidden WoW 12.0 (Interface 16001 / WoW: Forever 1.60.1) BlizzardOnly APIs & Events.
# Registering or calling these from any addon triggers C++ ADDON_ACTION_FORBIDDEN even inside pcall!
FORBIDDEN_INTERFACE_16001_PATTERNS = [
    (
        r"\bCOMBAT_LOG_EVENT_UNFILTERED\b",
        "P0 Interface 16001 Forbidden Blizzard-Only API: COMBAT_LOG_EVENT_UNFILTERED triggers ADDON_ACTION_FORBIDDEN",
    ),
    (
        r"\bCOMBAT_LOG_EVENT\b",
        "P0 Interface 16001 Forbidden Blizzard-Only API: COMBAT_LOG_EVENT triggers ADDON_ACTION_FORBIDDEN",
    ),
    (
        r"\bCombatLogGetCurrentEventInfo\b",
        "P0 Interface 16001 Forbidden Blizzard-Only API: CombatLogGetCurrentEventInfo is restricted to Blizzard UI",
    ),
    (
        r"\bC_CombatLog\b",
        "P0 Interface 16001 Forbidden Blizzard-Only API: C_CombatLog namespace is restricted to Blizzard UI",
    ),
]

# ERR-108: Standard WoW C++ Region / Frame / FontString / Texture / Button / StatusBar / ScrollFrame / GameTooltip
# widget methods that MUST be invoked with colon ':' (passing self) rather than dot '.' (unless passed to pcall/xpcall/hooksecurefunc
# or defined as `function obj.Method(...)`). Calling `widget.SetWordWrap(false)` with a dot crashes C++ (`bad self`) mid-frame build!
CPP_WIDGET_COLON_METHODS = (
    "SetWordWrap", "SetMaxLines", "SetNonSpaceWrap", "SetJustifyH", "SetJustifyV",
    "SetText", "SetFormattedText", "SetTextColor", "SetFont", "SetFontObject",
    "SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "SetWidth", "SetHeight",
    "SetAlpha", "SetFrameStrata", "SetFrameLevel", "SetToplevel", "SetMovable",
    "EnableMouse", "EnableMouseWheel", "SetClampedToScreen", "SetClipsChildren",
    "SetTexture", "SetColorTexture", "SetVertexColor", "SetTexCoord", "SetBlendMode",
    "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor",
    "Show", "Hide", "SetShown", "Raise", "Lower",
    "RegisterEvent", "UnregisterEvent", "UnregisterAllEvents", "RegisterUnitEvent",
    "SetScript", "GetScript", "HookScript", "RegisterForClicks", "RegisterForDrag",
    "SetAttribute", "GetAttribute", "SetEnabled", "Enable", "Disable",
    "SetChecked", "GetChecked", "SetValue", "GetValue", "SetMinMaxValues", "SetValueStep", "SetObeyStepOnDrag",
    "SetStatusBarTexture", "SetStatusBarColor",
    "SetOwner", "GetOwner", "AddLine", "AddDoubleLine", "ClearLines", "NumLines",
    "SetHyperlink", "SetBagItem", "SetInventoryItem",
    "CreateFontString", "CreateTexture", "SetScrollChild", "UpdateScrollChildRect", "SetVerticalScroll",
    "StartMoving", "StopMovingOrSizing",
    "GetWidth", "GetHeight", "GetSize", "GetPoint", "GetNumPoints", "GetCenter", "GetLeft", "GetRight", "GetTop", "GetBottom",
    "GetEffectiveScale", "SetScale", "GetScale", "GetParent", "SetParent", "GetFontString",
    "SetNormalTexture", "SetPushedTexture", "SetHighlightTexture", "SetDisabledTexture", "SetHitRectInsets",
    "SetMaxLetters", "SetAutoFocus", "SetTextInsets", "ClearFocus", "HasFocus",
)
DOT_WIDGET_METHOD_RE = re.compile(
    r"([A-Za-z_][A-Za-z0-9_\[\]\.]*)\.(" + "|".join(CPP_WIDGET_COLON_METHODS) + r")\s*\("
)


def strip_comments_and_strings(txt: str, keep_strings: bool = False) -> str:
    """Single-pass Lua scanner that accurately distinguishes -- comments from -- inside strings."""
    out: list[str] = []
    i = 0
    n = len(txt)
    while i < n:
        ch = txt[i]
        if ch == "-" and i + 1 < n and txt[i + 1] == "-":
            # Skip to end of line
            while i < n and txt[i] != "\n":
                i += 1
            continue
        elif ch in ('"', "'"):
            quote = ch
            start = i
            i += 1
            while i < n and txt[i] != "\n":
                if txt[i] == "\\":
                    i += 2
                    continue
                if txt[i] == quote:
                    i += 1
                    break
                i += 1
            if keep_strings:
                out.append(txt[start:i])
            else:
                out.append('""')
            continue
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def validate_lua_file(path: Path) -> list[str]:
    errors: list[str] = []
    try:
        txt = path.read_text(encoding="utf-8")
    except Exception as exc:
        return [f"{path}: failed to read UTF-8 text ({exc})"]

    lines = txt.splitlines()

    # 1. Character-by-character string & escape sequence check
    for idx, line in enumerate(lines, 1):
        i = 0
        n = len(line)
        in_str = None
        while i < n:
            ch = line[i]
            if in_str is None:
                if ch == "-" and i + 1 < n and line[i + 1] == "-":
                    break
                elif ch in ('"', "'"):
                    in_str = ch
            else:
                if ch == "\\":
                    if i + 1 >= n:
                        errors.append(f"{path}:{idx}: trailing backslash in string")
                        break
                    nxt = line[i + 1]
                    if nxt not in ("n", "t", "r", "\\", '"', "'", "a", "b", "f", "v", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9"):
                        errors.append(f"{path}:{idx}: invalid Lua escape \\{nxt}")
                    i += 1
                elif ch == in_str:
                    in_str = None
            i += 1
        if in_str is not None:
            errors.append(f"{path}:{idx}: unclosed string literal")

    # 2. Structural block & delimiter balance check (single-pass stripped)
    cleaned = strip_comments_and_strings(txt, keep_strings=False)
    opens = len(re.findall(r"\b(function|if|do)\b", cleaned))
    ends = len(re.findall(r"\bend\b", cleaned))
    if opens != ends:
        errors.append(f"{path}: Lua block mismatch (opens={opens}, ends={ends})")
    if cleaned.count("(") != cleaned.count(")"):
        errors.append(f"{path}: unmatched parentheses")
    if cleaned.count("{") != cleaned.count("}"):
        errors.append(f"{path}: unmatched curly braces")

    # 3. Blizzard TOS & Interface 16001 Forbidden BlizzardOnly API check (comments stripped, strings preserved)
    no_comments = strip_comments_and_strings(txt, keep_strings=True)
    for pattern, reason in FORBIDDEN_TOS_PATTERNS:
        if re.search(pattern, no_comments):
            errors.append(f"{path}: TOS GUARDRAIL FAILED — {reason}")
    for pattern, reason in FORBIDDEN_INTERFACE_16001_PATTERNS:
        if re.search(pattern, no_comments):
            errors.append(f"{path}: INTERFACE 16001 FORBIDDEN API — {reason}")

    # 3B. ERR-108: P0 Dot-Instead-of-Colon C++ Widget Method Call Detector
    for ln_no, stripped_line in enumerate(cleaned.splitlines(), 1):
        for m in DOT_WIDGET_METHOD_RE.finditer(stripped_line):
            recv = m.group(1)
            method_nm = m.group(2)
            # Exclude Blizzard static C_* namespaces (e.g. C_Item, C_TooltipInfo, C_Map)
            top_ident = recv.split(".", 1)[0].split("[", 1)[0]
            if top_ident.startswith("C_"):
                continue
            before = stripped_line[: m.start()].rstrip()
            if before.endswith(("pcall(", "xpcall(", "hooksecurefunc(", "function")):
                continue
            errors.append(
                f"{path}:{ln_no}: P0 DOT-VS-COLON WIDGET CALL (ERR-108) — "
                f"`{recv}.{method_nm}(...)` uses '.' instead of ':' (`{recv}:{method_nm}(...)`)"
            )

    # 4. Real Lua bytecode parse check via luac -p if available
    luac_bin = shutil.which("luac") or shutil.which("luac5.1") or shutil.which("luac5.4")
    if luac_bin:
        proc = subprocess.run([luac_bin, "-p", str(path)], capture_output=True, text=True)
        if proc.returncode != 0:
            errors.append(f"{path}: luac syntax error: {proc.stderr.strip()}")

    return errors


def validate_repo(root: Path) -> list[str]:
    all_errors: list[str] = []
    seen: set[Path] = set()

    # Scan repository-root Lua files (standard BigWigs packager layout)
    for lua_file in sorted(root.glob("*.lua")):
        resolved = lua_file.resolve()
        if resolved not in seen:
            seen.add(resolved)
            all_errors.extend(validate_lua_file(lua_file))

    # Also scan legacy subdirectories if present
    for folder in ADDON_DIRS:
        target = root / folder
        if not target.exists():
            continue
        for lua_file in sorted(target.rglob("*.lua")):
            resolved = lua_file.resolve()
            if resolved not in seen:
                seen.add(resolved)
                all_errors.extend(validate_lua_file(lua_file))

    if not seen:
        all_errors.append(f"{root}: no .lua files found to validate")
    return all_errors


def main() -> int:
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(".")
    errs = validate_repo(root)
    if errs:
        print("VALIDATION FAILED:")
        for e in errs:
            print("  -", e)
        return 1
    print("OK: All WOWEngine Lua files passed syntax, escape, balance, and Blizzard TOS checks.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
