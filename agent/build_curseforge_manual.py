#!/usr/bin/env python3
"""
WOWEngine — Official CurseForge Player Manual PDF Builder
Target: World of Warcraft: Forever (1.60.1 / Interface 16001) | Brand: IllusoryBias

Generates:
  agent/dist/WOWEngine_CurseForge_Manual_v1.60.14.pdf

Design & Compliance:
- Rich Dark Navy (#0A192F) & Gold (#F5A623) IllusoryBias palette, high-contrast callout cards
  (#0F2342 / #102A4A), Emerald (#10B981 / #064E3B) status badges, and Amber Capstone TOS boxes
  (#FEF3C7 / #78350F).
- 100% Free & Blizzard TOS Compliant (visual guidance & manual user actions only; zero /run or
  /script commands; zero dynamic script execution; zero protected function hooks; zero automated
  mail/buying/selling; zero runtime HTTP calls).
- Strictly WoW: Forever (1.60.1 / Interface 16001) — zero Classic, TBC, MoP, or Retail bleed.
- Clean reserved screenshot placeholder boxes (SHOT-01 .. SHOT-06) with optional --screenshots-dir
  auto-slotting (via Pillow) so final in-game screenshots drop in without altering layout structure.
"""

import argparse
import importlib
import io
import os
import re
import sys
import textwrap
from datetime import datetime, timezone

try:
    _PILImage = importlib.import_module("PIL.Image")
except ImportError:
    _PILImage = None

try:
    _ExternalPdfReader = importlib.import_module("pypdf").PdfReader
except ImportError:
    _ExternalPdfReader = None


# ==============================================================================
# ILLUSORYBIAS BLIZZARD PALETTE (EXACT RGB 0..1)
# ==============================================================================
def hex_rgb(h: str):
    h = h.lstrip("#")
    return (int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0)


C_NAVY       = hex_rgb("#0A192F")  # Primary page canvas
C_CARD_A     = hex_rgb("#0F2342")  # High-contrast card / row A
C_CARD_B     = hex_rgb("#102A4A")  # Alternating card / row B
C_DEEP       = hex_rgb("#071224")  # Deep inset well (screenshot slots / code blocks)
C_GOLD       = hex_rgb("#F5A623")  # Primary IllusoryBias Gold
C_GOLD_SOFT  = hex_rgb("#FBBF24")  # Secondary warm gold
C_EMERALD    = hex_rgb("#10B981")  # Emerald status badge border/accent
C_EMERALD_BG = hex_rgb("#064E3B")  # Emerald status badge fill
C_CAP_BG     = hex_rgb("#FEF3C7")  # Capstone / TOS callout fill
C_CAP_FG     = hex_rgb("#78350F")  # Capstone / TOS dark amber text & border
C_CYAN       = (0.22, 0.78, 0.98)
C_WHITE      = (0.96, 0.98, 1.00)
C_MUTED      = (0.74, 0.82, 0.92)
C_BORDER     = (0.18, 0.34, 0.56)

PAGE_W = 612.0  # US Letter Portrait width (pt)
PAGE_H = 792.0  # US Letter Portrait height (pt)


# ==============================================================================
# STRICT PDF 1.4 OBJECT-GRAPH VERIFIER
# ==============================================================================
class _BuiltinPdfPage:
    def __init__(self, width: float, height: float, obj_num: int):
        self.width = width
        self.height = height
        self.obj_num = obj_num
        self.mediabox = (0.0, 0.0, width, height)


class _BuiltinPdfReader:
    def __init__(self, stream):
        data = stream.read() if hasattr(stream, "read") else bytes(stream)
        if not data.startswith(b"%PDF-1.4") or b"%%EOF" not in data[-64:]:
            raise ValueError("Invalid PDF 1.4 header or %%EOF trailer")
        sx_m = re.search(rb"startxref\s+(\d+)\s+%%EOF", data)
        if not sx_m:
            raise ValueError("Missing startxref offset")
        xref_off = int(sx_m.group(1))
        if data[xref_off:xref_off + 4] != b"xref":
            raise ValueError("Invalid xref table offset")

        objs = {}
        for om in re.finditer(rb"(\d+)\s+0\s+obj\s*(.*?)\s*endobj", data, re.S):
            objs[int(om.group(1))] = om.group(2)

        root_m = re.search(rb"/Root\s+(\d+)\s+0\s+R", data[xref_off:])
        catalog = objs.get(int(root_m.group(1)), b"") if root_m else b""
        pages_ref = re.search(rb"/Pages\s+(\d+)\s+0\s+R", catalog)
        pages_obj = objs.get(int(pages_ref.group(1)), b"") if pages_ref else b""
        cnt_m = re.search(rb"/Count\s+(\d+)", pages_obj)
        kids_m = re.search(rb"/Kids\s*\[([^\]]+)\]", pages_obj)
        if not cnt_m or not kids_m:
            raise ValueError("Missing /Count or /Kids in /Pages")
        declared = int(cnt_m.group(1))
        kid_nums = [int(n) for n in re.findall(rb"(\d+)\s+0\s+R", kids_m.group(1))]
        if declared != len(kid_nums):
            raise ValueError(f"Declared /Count {declared} != /Kids {len(kid_nums)}")

        self.pages = []
        for knum in kid_nums:
            pobj = objs.get(knum, b"")
            mb = re.search(rb"/MediaBox\s*\[\s*([\d.]+)\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)\s*\]", pobj)
            if not mb:
                raise ValueError(f"Page {knum} missing /MediaBox")
            w = float(mb.group(3)) - float(mb.group(1))
            h = float(mb.group(4)) - float(mb.group(2))
            self.pages.append(_BuiltinPdfPage(w, h, knum))


PdfReader = _ExternalPdfReader or _BuiltinPdfReader


# ==============================================================================
# PURE-PYTHON VECTOR PDF 1.4 CANVAS (WITH OPTIONAL JPEG SCREENSHOT EMBEDDING)
# ==============================================================================
def pdf_escape(text: str) -> str:
    rep = {
        "\u2014": "--", "\u2013": "-", "\u2022": "*", "\u2019": "'",
        "\u2018": "'", "\u201c": '"', "\u201d": '"', "\u2192": "->",
        "\u00b7": "*", "\u2026": "...",
    }
    for k, v in rep.items():
        text = text.replace(k, v)
    text = text.encode("latin-1", "replace").decode("latin-1")
    return text.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")


class ManualPage:
    def __init__(self, page_num: int, total_pages: int, screenshots_dir=None):
        self.page_num = page_num
        self.total_pages = total_pages
        self.screenshots_dir = screenshots_dir
        self.w = PAGE_W
        self.h = PAGE_H
        self.ops = []
        self.images = []  # list of (name, jpeg_bytes, px_w, px_h)

        # Page canvas + outer gold frame
        self.rect(0, 0, PAGE_W, PAGE_H, fill=C_NAVY)
        self.rect(14, 14, PAGE_W - 28, PAGE_H - 28, stroke=C_GOLD, lw=1.2)

    def rect(self, x, y_top, w, h, fill=None, stroke=None, lw=1.0, dashed=False):
        y = self.h - y_top - h
        parts = ["q"]
        if dashed:
            parts.append("[5 3] 0 d")
        if fill:
            parts.append(f"{fill[0]:.3f} {fill[1]:.3f} {fill[2]:.3f} rg")
        if stroke:
            parts.append(f"{stroke[0]:.3f} {stroke[1]:.3f} {stroke[2]:.3f} RG")
            parts.append(f"{lw:.2f} w")
        parts.append(f"{x:.2f} {y:.2f} {w:.2f} {h:.2f} re")
        if fill and stroke:
            parts.append("B")
        elif fill:
            parts.append("f")
        elif stroke:
            parts.append("S")
        parts.append("Q")
        self.ops.append(" ".join(parts))

    def line(self, x1, y1_top, x2, y2_top, stroke=C_GOLD, lw=0.8):
        y1 = self.h - y1_top
        y2 = self.h - y2_top
        self.ops.append(
            f"q {stroke[0]:.3f} {stroke[1]:.3f} {stroke[2]:.3f} RG {lw:.2f} w "
            f"{x1:.2f} {y1:.2f} m {x2:.2f} {y2:.2f} l S Q"
        )

    def text(self, x, y_top, txt, size=8.5, color=C_WHITE, bold=False, mono=False):
        font = "F3" if mono else ("F2" if bold else "F1")
        y = self.h - y_top - size * 0.85
        esc = pdf_escape(str(txt))
        self.ops.append(
            f"q BT /{font} {size:.1f} Tf {color[0]:.3f} {color[1]:.3f} {color[2]:.3f} rg "
            f"1 0 0 1 {x:.2f} {y:.2f} Tm ({esc}) Tj ET Q"
        )

    def wrapped_text(self, x, y_top, txt, max_chars, size=8.0, leading=10.8, color=C_WHITE, bold=False, mono=False, max_lines=10):
        raw_lines = str(txt or "").replace("\r", "").split("\n")
        out = []
        for rl in raw_lines:
            rl = rl.strip()
            if not rl:
                continue
            wrapped = textwrap.wrap(rl, width=max_chars, break_long_words=True, break_on_hyphens=False)
            out.extend(wrapped or [""])
        if len(out) > max_lines:
            out = out[:max_lines]
            if len(out[-1]) > 3:
                out[-1] = out[-1][:-3] + "..."
        cy = y_top
        for line in out:
            self.text(x, cy, line, size=size, color=color, bold=bold, mono=mono)
            cy += leading
        return cy

    def badge(self, x, y_top, label, fill=C_EMERALD_BG, stroke=C_EMERALD, text_color=C_WHITE):
        w = max(56.0, len(label) * 4.7 + 14.0)
        self.rect(x, y_top, w, 15, fill=fill, stroke=stroke, lw=0.8)
        self.text(x + 6, y_top + 4.0, label, size=7.0, color=text_color, bold=True)
        return x + w + 6

    def section_header(self, x, y_top, w, num_tag, title):
        self.rect(x, y_top, w, 20, fill=C_CARD_B, stroke=C_GOLD, lw=0.8)
        self.rect(x, y_top, 26, 20, fill=C_GOLD)
        self.text(x + 7, y_top + 6, num_tag, size=8.5, color=C_NAVY, bold=True)
        self.text(x + 34, y_top + 6, title, size=9.2, color=C_GOLD, bold=True)

    def step_block(self, x, y_top, w, h, step_num, heading, body, fill=C_CARD_A):
        self.rect(x, y_top, w, h, fill=fill, stroke=C_BORDER, lw=0.7)
        self.rect(x + 6, y_top + 6, 18, 18, fill=C_EMERALD_BG, stroke=C_EMERALD, lw=0.8)
        self.text(x + 12, y_top + 11, str(step_num), size=8.5, color=C_WHITE, bold=True)
        self.text(x + 30, y_top + 7, heading, size=8.5, color=C_GOLD, bold=True)
        self.wrapped_text(x + 30, y_top + 19, body, max_chars=int((w - 38) / 4.35), size=7.6, leading=9.8, color=C_WHITE, max_lines=4)

    def screenshot_slot(self, x, y_top, w, h, slot_id, title, caption, filename_hint):
        """Render a clean reserved screenshot placeholder box, or embed the final screenshot if present."""
        self.rect(x, y_top, w, h, fill=C_DEEP, stroke=C_GOLD, lw=0.9)
        inner_x, inner_y, inner_w, inner_h = x + 6, y_top + 6, w - 12, h - 24

        embedded = False
        if self.screenshots_dir and _PILImage is not None:
            for ext in ("", ".png", ".jpg", ".jpeg"):
                cand = os.path.join(self.screenshots_dir, filename_hint + ext)
                if os.path.isfile(cand):
                    try:
                        img = _PILImage.open(cand).convert("RGB")
                        img_w, img_h = img.size
                        # Preserve aspect ratio inside inner box
                        scale = min(inner_w / float(img_w), inner_h / float(img_h))
                        draw_w = img_w * scale
                        draw_h = img_h * scale
                        dx = inner_x + (inner_w - draw_w) * 0.5
                        dy_top = inner_y + (inner_h - draw_h) * 0.5
                        dy_pdf = self.h - dy_top - draw_h
                        jbuf = io.BytesIO()
                        img.save(jbuf, format="JPEG", quality=88)
                        im_name = f"Im{len(self.images) + 1}"
                        self.images.append((im_name, jbuf.getvalue(), img_w, img_h))
                        self.ops.append(
                            f"q {draw_w:.2f} 0 0 {draw_h:.2f} {dx:.2f} {dy_pdf:.2f} cm /{im_name} Do Q"
                        )
                        embedded = True
                        break
                    except Exception:
                        embedded = False

        if not embedded:
            # Clean dashed placeholder frame ready for drop-in screenshot replacement
            self.rect(inner_x, inner_y, inner_w, inner_h, fill=C_CARD_A, stroke=C_EMERALD, lw=0.9, dashed=True)
            # Corner framing brackets in gold
            b = 10
            self.line(inner_x, inner_y, inner_x + b, inner_y, C_GOLD, 1.4)
            self.line(inner_x, inner_y, inner_x, inner_y + b, C_GOLD, 1.4)
            self.line(inner_x + inner_w - b, inner_y, inner_x + inner_w, inner_y, C_GOLD, 1.4)
            self.line(inner_x + inner_w, inner_y, inner_x + inner_w, inner_y + b, C_GOLD, 1.4)
            self.line(inner_x, inner_y + inner_h - b, inner_x, inner_y + inner_h, C_GOLD, 1.4)
            self.line(inner_x, inner_y + inner_h, inner_x + b, inner_y + inner_h, C_GOLD, 1.4)
            self.line(inner_x + inner_w - b, inner_y + inner_h, inner_x + inner_w, inner_y + inner_h, C_GOLD, 1.4)
            self.line(inner_x + inner_w, inner_y + inner_h - b, inner_x + inner_w, inner_y + inner_h, C_GOLD, 1.4)

            self.badge(inner_x + 10, inner_y + 10, f"SCREENSHOT SLOT: {slot_id}", fill=C_EMERALD_BG, stroke=C_EMERALD)
            self.badge(inner_x + 138, inner_y + 10, "16:9 DROP-IN READY", fill=C_CARD_B, stroke=C_GOLD, text_color=C_GOLD)
            mid_y = inner_y + max(34, (inner_h * 0.42))
            self.text(inner_x + 14, mid_y, f"[ IN-GAME SCREENSHOT PLACEHOLDER -- {title} ]", size=9.0, color=C_GOLD, bold=True)
            self.wrapped_text(
                inner_x + 14, mid_y + 15,
                f"Drop file: wowengine_shots/{filename_hint}.png (or .jpg) and re-run build_curseforge_manual.py --screenshots-dir wowengine_shots",
                max_chars=int((inner_w - 28) / 4.2), size=7.4, leading=9.8, color=C_MUTED, mono=True, max_lines=2
            )

        # Caption strip at bottom of screenshot frame
        self.text(x + 8, y_top + h - 14, f"{slot_id} Caption: {caption}", size=7.4, color=C_GOLD_SOFT, bold=True)

    def footer(self, section_label: str):
        self.line(22, PAGE_H - 36, PAGE_W - 22, PAGE_H - 36, stroke=C_GOLD, lw=0.7)
        self.text(24, PAGE_H - 30, f"WOWEngine v1.60.14  |  WoW: Forever (1.60.1 / Interface 16001)  |  IllusoryBias  |  {section_label}", size=7.2, color=C_MUTED)
        self.text(PAGE_W - 86, PAGE_H - 30, f"Page {self.page_num} of {self.total_pages}", size=7.4, color=C_GOLD, bold=True)

    def stream_bytes(self) -> bytes:
        return ("\n".join(self.ops) + "\n").encode("latin-1")


def assemble_pdf(pages, doc_title: str) -> bytes:
    """Assemble multi-page PDF 1.4 document with optional embedded JPEG XObjects."""
    objects = []
    # 1: Catalog, 2: Pages, 3..5: Fonts F1/F2/F3
    objects.append(None)  # placeholder 1
    objects.append(None)  # placeholder 2
    objects.append(b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")
    objects.append(b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>")
    objects.append(b"<< /Type /Font /Subtype /Type1 /BaseFont /Courier /Encoding /WinAnsiEncoding >>")

    page_obj_nums = []
    for p in pages:
        xobj_refs = []
        for im_name, jbytes, iw, ih in p.images:
            im_num = len(objects) + 1
            im_obj = (
                f"<< /Type /XObject /Subtype /Image /Width {iw} /Height {ih} "
                f"/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length {len(jbytes)} >>\nstream\n"
            ).encode("ascii") + jbytes + b"\nendstream"
            objects.append(im_obj)
            xobj_refs.append(f"/{im_name} {im_num} 0 R")

        stream = p.stream_bytes()
        content_num = len(objects) + 1
        objects.append(f"<< /Length {len(stream)} >>\nstream\n".encode("ascii") + stream + b"endstream")

        xobj_dict = f" /XObject << {' '.join(xobj_refs)} >>" if xobj_refs else ""
        page_num_obj = len(objects) + 1
        page_obj_nums.append(page_num_obj)
        objects.append(
            (
                f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {int(PAGE_W)} {int(PAGE_H)}] "
                f"/Resources << /Font << /F1 3 0 R /F2 4 0 R /F3 5 0 R >>{xobj_dict} >> "
                f"/Contents {content_num} 0 R >>"
            ).encode("ascii")
        )

    info_num = len(objects) + 1
    esc_title = pdf_escape(doc_title)
    objects.append(
        f"<< /Title ({esc_title}) /Author (IllusoryBias) "
        f"/Subject (WOWEngine v1.60.14 CurseForge Player Manual - WoW Forever 1.60.1 / Interface 16001) "
        f"/Creator (WOWEngine CurseForge Manual Builder) >>".encode("latin-1")
    )

    kids_str = " ".join(f"{n} 0 R" for n in page_obj_nums)
    objects[0] = b"<< /Type /Catalog /Pages 2 0 R >>"
    objects[1] = f"<< /Type /Pages /Kids [{kids_str}] /Count {len(page_obj_nums)} >>".encode("ascii")

    buf = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
    offsets = [0]
    for idx, obj in enumerate(objects, start=1):
        offsets.append(len(buf))
        buf.extend(f"{idx} 0 obj\n".encode("ascii"))
        buf.extend(obj)
        buf.extend(b"\nendobj\n")

    xref_pos = len(buf)
    buf.extend(f"xref\n0 {len(objects) + 1}\n".encode("ascii"))
    buf.extend(b"0000000000 65535 f \n")
    for off in offsets[1:]:
        buf.extend(f"{off:010d} 00000 n \n".encode("ascii"))

    buf.extend(
        f"trailer\n<< /Size {len(objects) + 1} /Root 1 0 R /Info {info_num} 0 R >>\n"
        f"startxref\n{xref_pos}\n%%EOF\n".encode("ascii")
    )
    return bytes(buf)


# ==============================================================================
# BUILD THE 6-PAGE CURSEFORGE PLAYER MANUAL (WOW: FOREVER 1.60.1 / 16001 ONLY)
# ==============================================================================
def build_manual_pages(screenshots_dir=None):
    total = 6
    pages = []

    # ------------------------------------------------------------------
    # PAGE 1: COVER, FEATURE OVERVIEW & BLIZZARD TOS COMPLIANCE CHARTER
    # ------------------------------------------------------------------
    p1 = ManualPage(1, total, screenshots_dir)
    # Hero Banner
    p1.rect(22, 22, PAGE_W - 44, 92, fill=C_CARD_A, stroke=C_GOLD, lw=1.2)
    p1.rect(22, 22, 8, 92, fill=C_GOLD)
    p1.text(40, 31, "ILLUSORYBIAS  //  OFFICIAL CURSEFORGE PLAYER MANUAL", size=8.5, color=C_CYAN, bold=True)
    p1.text(40, 46, "WOWEngine  v1.60.14", size=22.0, color=C_GOLD, bold=True)
    p1.text(40, 74, "Unified Horde & Alliance Suite Exclusively for World of Warcraft: Forever (Patch 1.60.1 / Interface 16001)", size=8.8, color=C_WHITE, bold=True)
    bx = p1.badge(40, 91, "100% FREE ADDON")
    bx = p1.badge(bx, 91, "BLIZZARD TOS COMPLIANT")
    bx = p1.badge(bx, 91, "INTERFACE 16001 ONLY")
    p1.badge(bx, 91, "ZERO AUTOMATION")

    # Hero Screenshot Placeholder (SHOT-01)
    p1.screenshot_slot(
        22, 124, PAGE_W - 44, 196,
        slot_id="SHOT-01",
        title="WOWEngine Setup Wizard & Dual Theme Hero Showcase",
        caption="6-Step Setup Wizard, Matrices Hub, and Minimap Quick Menu running live on WoW: Forever (1.60.1).",
        filename_hint="shot_01_hero_overview",
    )

    # Core Pillars Grid (2 x 2 high-contrast cards)
    p1.section_header(22, 330, PAGE_W - 44, "01", "BUILT EXCLUSIVELY FOR WORLD OF WARCRAFT: FOREVER (1.60.1)")
    pillars = [
        ("Dual Visual Themes (No /reload)",
         "Switch live between IllusoryBias Default (#0A192F Navy, #F5A623 Gold, THICKOUTLINE) and Standard WoW In-Game Theme via header toggle or /wowengine theme."),
        ("Analytics & Account Wealth Ledger",
         "Live XP/hr, Gold/hr, Quests/hr graphs, Idle % efficiency HUD, and cross-character Total Max Profit Matrix with strict < 24h AH freshness guards."),
        ("Merchant's Favor & Map Pin Guidance",
         "Dedicated Durotar Supply and Logistics & Azeroth Commerce Authority tracking, default-off World/Minimap pins, and 3-tier Alert Mute controls."),
        ("BoP Badges & Safe Alt-Mail Staging",
         "Visual [BoP] merchant recipe badges, verified alt-mail staging (12 slots/click, manual Send), Custom Exclusions, Comprehension Scrolls & Rep BoE routing."),
    ]
    cw = (PAGE_W - 52) / 2.0
    for idx, (pt, pb) in enumerate(pillars):
        col = idx % 2
        row = idx // 2
        cx = 22 + col * (cw + 8)
        cy = 358 + row * 72
        p1.rect(cx, cy, cw, 65, fill=C_CARD_A if idx % 2 == 0 else C_CARD_B, stroke=C_BORDER, lw=0.8)
        p1.rect(cx, cy, cw, 3, fill=C_EMERALD if idx % 2 == 0 else C_GOLD)
        p1.text(cx + 10, cy + 9, pt, size=8.6, color=C_GOLD, bold=True)
        p1.wrapped_text(cx + 10, cy + 23, pb, max_chars=56, size=7.6, leading=9.8, color=C_WHITE, max_lines=4)

    # Explicit Blizzard TOS & Zero-Bleed Compliance Charter (Capstone Card #FEF3C7 / #78350F)
    p1.rect(22, 510, PAGE_W - 44, 146, fill=C_CAP_BG, stroke=C_CAP_FG, lw=1.3)
    p1.text(32, 518, "BLIZZARD TERMS OF SERVICE & STRICT WOW: FOREVER (1.60.1) COMPLIANCE CHARTER", size=9.2, color=C_CAP_FG, bold=True)
    p1.line(32, 532, PAGE_W - 32, 532, stroke=C_CAP_FG, lw=0.8)
    p1.wrapped_text(
        32, 538,
        "* 100% Free Forever: Zero paywalls, zero premium tiers, zero external subscriptions or telemetry.\n"
        "* Visual Guidance & Manual User Actions Only: Every mail Send, vendor purchase, auction scan, and map navigation requires an explicit player click.\n"
        "* Zero Prohibited Execution: Zero /run or /script commands, zero dynamic script execution (RunScript/loadstring), zero protected function hooks.\n"
        "* Zero Automation: Zero automated SendMail(), zero automated vendor buying/selling, zero automated Auction House posting or sniping.\n"
        "* Zero Runtime HTTP Calls: All Lua code operates 100% offline inside the Blizzard API using local SavedVariables only.\n"
        "* Zero Expansion Bleed: Strictly targets World of Warcraft: Forever (1.60.1 / Interface 16001) -- zero Classic Era, TBC, MoP, or Retail data.",
        max_chars=100, size=7.8, leading=11.0, color=C_CAP_FG, max_lines=10
    )

    # Quick Install Strip
    p1.rect(22, 666, PAGE_W - 44, 78, fill=C_EMERALD_BG, stroke=C_EMERALD, lw=1.0)
    p1.text(32, 674, "INSTALLATION & FIRST LAUNCH (INTERFACE 16001)", size=8.6, color=C_GOLD, bold=True)
    p1.wrapped_text(
        32, 688,
        "1. Install WOWEngine via CurseForge App (or extract into Interface/AddOns/WOWEngine/) and enable on Character Select.\n"
        "2. Type /he or Left-Click the WOWEngine Minimap Icon to launch the 6-Step Onboarding Wizard & Plan Builder.\n"
        "3. Optional Companion Addons (read-only local bridges): Altoholic (+ DataStore), Mastercraft, Questie, and Auctionator/Auctioneer.",
        max_chars=98, size=7.8, leading=11.0, color=C_WHITE, max_lines=4
    )
    p1.footer("Cover & Blizzard TOS Charter")
    pages.append(p1)

    # ------------------------------------------------------------------
    # PAGE 2: DUAL VISUAL THEMES & STRICT MATRIX MUTUAL EXCLUSION
    # ------------------------------------------------------------------
    p2 = ManualPage(2, total, screenshots_dir)
    p2.section_header(22, 24, PAGE_W - 44, "02", "DUAL VISUAL THEMES (LIVE SWITCH -- ZERO /reload)")

    # Theme Side-by-Side Comparison
    tw = (PAGE_W - 52) / 2.0
    # Left: IllusoryBias Default Theme
    p2.rect(22, 52, tw, 134, fill=C_CARD_A, stroke=C_GOLD, lw=1.1)
    p2.badge(32, 60, "DEFAULT THEME", fill=C_EMERALD_BG, stroke=C_EMERALD)
    p2.text(32, 81, "IllusoryBias Default Theme", size=10.0, color=C_GOLD, bold=True)
    p2.wrapped_text(
        32, 97,
        "* Deep Navy (#0A192F) solid opaque underlays preventing world-text bleed-through.\n"
        "* Blizzard Gold (#F5A623) window borders, headers, and THICKOUTLINE title typography.\n"
        "* High-contrast alternating slate rows (#0F2342 / #102A4A) & emerald status badges.",
        max_chars=54, size=7.7, leading=10.5, color=C_WHITE, max_lines=7
    )

    # Right: Standard WoW In-Game Theme
    rx = 22 + tw + 8
    p2.rect(rx, 52, tw, 134, fill=hex_rgb("#1E1913"), stroke=hex_rgb("#D4AF37"), lw=1.1)
    p2.badge(rx + 10, 60, "STANDARD WOW THEME", fill=hex_rgb("#3B2F1E"), stroke=hex_rgb("#D4AF37"), text_color=C_GOLD_SOFT)
    p2.text(rx + 10, 81, "Standard WoW In-Game Theme", size=10.0, color=C_GOLD_SOFT, bold=True)
    p2.wrapped_text(
        rx + 10, 97,
        "* Classic Blizzard DialogBox stone borders & warm parchment-slate panels.\n"
        "* Dynamic close-button inset offset and standard Blizzard title font flags.\n"
        "* Switches live across every open window, matrix, HUD, and WorldMap button on click or /wowengine theme.",
        max_chars=54, size=7.7, leading=10.5, color=C_WHITE, max_lines=7
    )

    # Matrix Mutual Exclusion Section
    p2.section_header(22, 196, PAGE_W - 44, "03", "STRICT MATRIX MUTUAL EXCLUSION & ZERO X-BUTTON BLEED-THROUGH")
    p2.rect(22, 222, PAGE_W - 44, 248, fill=C_CARD_A, stroke=C_BORDER, lw=0.8)
    p2.wrapped_text(
        32, 230,
        "Opening any WOWEngine Matrix, Hub, or secondary window automatically closes all other open matrices via NS:CloseOtherMatrices(keepId). "
        "Every frame, child region, and close button is IsForbidden()-guarded with elevated close-button frame layering so frames never stack or bleed through.",
        max_chars=98, size=7.8, leading=10.5, color=C_WHITE, max_lines=3
    )

    # Matrix Table Header
    p2.rect(28, 268, PAGE_W - 56, 17, fill=C_NAVY, stroke=C_GOLD, lw=0.6)
    p2.text(34, 273, "MATRIX / WINDOW", size=7.4, color=C_GOLD, bold=True)
    p2.text(196, 273, "SLASH COMMAND", size=7.4, color=C_GOLD, bold=True)
    p2.text(308, 273, "PRIMARY PURPOSE (FOREVER 1.60.1)", size=7.4, color=C_GOLD, bold=True)

    matrix_rows = [
        ("Matrices Hub", "/he matrices", "Unified launchpad with 1-click jump cards to all matrices"),
        ("Master Profession Matrix", "/he mastermatrix", "Vendors + Trainers + Quests + Drops completionism view"),
        ("Vendor Recipe Matrix", "/he recipematrix", "Zone-by-character unlearned vendor recipes & skill gates"),
        ("Trainer & Quest Matrix", "/he tqmatrix", "Profession trainers, Cooking/First Aid & spec quest recipes"),
        ("Reputation Recipe Matrix", "/he repmatrix", "Merchant's Favor, Hyjal, Thorium, Nightclaw & Timbermaw"),
        ("BoE Recipe Resale Matrix", "/he resale", "AH resale profit, 8-column header sorting & 3D vendor preview"),
        ("Reagents & Bank Profit", "/he matsprofit", "Per-profession mats profit, Bank Valuation & Easy-Farm rank"),
        ("Account Wealth Ledger", "/he ledger profit", "Cross-character Gold Ledger & Total Max Profit Matrix"),
        ("Bag Priority & Map Pins", "/he bagmatrix / /he pins", "Smart bag-slot upgrade planner & default-off pin controls"),
    ]
    my = 287
    for idx, (mname, mcmd, mdesc) in enumerate(matrix_rows):
        p2.rect(28, my, PAGE_W - 56, 19, fill=C_CARD_B if idx % 2 == 0 else C_CARD_A, stroke=C_BORDER, lw=0.35)
        p2.text(34, my + 5, mname, size=7.5, color=C_WHITE, bold=True)
        p2.text(196, my + 5, mcmd, size=7.3, color=C_CYAN, mono=True)
        p2.text(308, my + 5, mdesc, size=7.3, color=C_MUTED)
        my += 20

    # Screenshot Placeholder (SHOT-02)
    p2.screenshot_slot(
        22, 480, PAGE_W - 44, 260,
        slot_id="SHOT-02",
        title="Dual Visual Theme Comparison (Default Navy/Gold vs. Standard WoW) & Matrices Hub",
        caption="Live theme switch showing IllusoryBias Default Theme side-by-side with Standard WoW In-Game Theme.",
        filename_hint="shot_02_dual_themes_hub",
    )
    p2.footer("Dual Visual Themes & Matrix Mutual Exclusion")
    pages.append(p2)

    # ------------------------------------------------------------------
    # PAGE 3: PERFORMANCE GRAPHS (XP/hr, Gold/hr, Quests/hr, Idle %) & WEALTH LEDGER
    # ------------------------------------------------------------------
    p3 = ManualPage(3, total, screenshots_dir)
    p3.section_header(22, 24, PAGE_W - 44, "04", "PERFORMANCE ANALYTICS: XP/hr, GOLD/hr, QUESTS/hr & IDLE %")

    # 4 Compact Metric Cards across top
    mw = (PAGE_W - 68) / 4.0
    metrics = [
        ("XP / HOUR", "Live rolling & session XP rate with level-up ETA & wave-gate milestones."),
        ("GOLD / HOUR", "Tracks net looted coin, vendor sales, and gathered material AH value."),
        ("QUESTS / HOUR", "Measures quest completion pace across solo, dungeon, and wave runs."),
        ("IDLE %", "Detects AFK/stationary time so you see true active-play farming efficiency."),
    ]
    for i, (mt, md) in enumerate(metrics):
        mx = 22 + i * (mw + 8)
        p3.rect(mx, 52, mw, 76, fill=C_CARD_A if i % 2 == 0 else C_CARD_B, stroke=C_EMERALD if i == 3 else C_GOLD, lw=0.9)
        p3.text(mx + 8, 60, mt, size=8.4, color=C_EMERALD if i == 3 else C_GOLD, bold=True)
        p3.line(mx + 8, 72, mx + mw - 8, 72, stroke=C_BORDER, lw=0.6)
        p3.wrapped_text(mx + 8, 77, md, max_chars=25, size=7.2, leading=9.5, color=C_WHITE, max_lines=5)

    p3.step_block(
        22, 136, PAGE_W - 44, 52, 1,
        "Running Time-Series Graphs & FPS-Style HUD Overlay (/he perf graph | /he perf hud)",
        "Toggle movable, lockable HUD overlay counters (top-docked or right-docked clear of Minimap & Questie) and click any metric to open the live time-series graph (XP/hr, Gold/hr, Quests/hr, or Idle %).",
        fill=C_CARD_A,
    )

    # Account Wealth Ledger Section
    p3.section_header(22, 198, PAGE_W - 44, "05", "ACCOUNT WEALTH LEDGER & TOTAL MAX PROFIT MATRIX")
    p3.step_block(
        22, 226, PAGE_W - 44, 62, 1,
        "Gold Ledger View (/hordebank or /he ledger)",
        "Aggregates live gold across all logged-in characters and Altoholic/DataStore alts with realm/faction filters, class coloring, sort modes (Gold / Name / Level), and automatic updates on PLAYER_MONEY.",
        fill=C_CARD_B,
    )
    p3.step_block(
        22, 294, PAGE_W - 44, 72, 2,
        "Total Max Profit Matrix by Character (/he ledger profit | /hordebank profit)",
        "Displays 8 profit categories as rows (BoE Recipe Resale, Herbalism, Mining/Ore, Skinning/Leather, Tailoring/Cloth, Enchanting, Cooking/Fishing, Other Trade Goods) x 4 paged roster columns + an All Characters roll-up column and TOTAL MAX PROFIT bottom row.",
        fill=C_CARD_A,
    )
    p3.rect(22, 372, PAGE_W - 44, 54, fill=C_EMERALD_BG, stroke=C_EMERALD, lw=0.9)
    p3.text(32, 380, "STRICT < 24h AH FRESHNESS & ZERO HOT-EVENT OVERHEAD", size=8.4, color=C_GOLD, bold=True)
    p3.wrapped_text(
        32, 394,
        "All BoE Resale, Reagents & Bank Profit, and Total Max Profit valuations enforce a strict < 24-hour scan freshness window per AH hub (Orgrimmar, Stormwind, Ironforge, Booty Bay/Neutral). "
        "Bulk AH full-scan dumps are skipped mid-scan and captured cleanly on ScanComplete / AUCTION_HOUSE_CLOSED.",
        max_chars=98, size=7.5, leading=9.8, color=C_WHITE, max_lines=3
    )

    # Screenshot Placeholder (SHOT-03)
    p3.screenshot_slot(
        22, 436, PAGE_W - 44, 304,
        slot_id="SHOT-03",
        title="Performance Graphs (XP/hr, Gold/hr, Quests/hr, Idle %) & Account Wealth Ledger Profit Matrix",
        caption="HUD counters, running performance graph, and Account Wealth Ledger Total Max Profit Matrix.",
        filename_hint="shot_03_performance_wealth_ledger",
    )
    p3.footer("Performance Analytics & Account Wealth Ledger")
    pages.append(p3)

    # ------------------------------------------------------------------
    # PAGE 4: MERCHANT'S FAVOR CAMPS, MAP PINS & ALERT MUTE CONTROLS
    # ------------------------------------------------------------------
    p4 = ManualPage(4, total, screenshots_dir)
    p4.section_header(22, 24, PAGE_W - 44, "06", "MERCHANT'S FAVOR CAMPS (WOW: FOREVER 1.60.1)")

    # Structured Camps Table
    p4.rect(22, 52, PAGE_W - 44, 174, fill=C_CARD_A, stroke=C_BORDER, lw=0.8)
    p4.rect(28, 58, PAGE_W - 56, 17, fill=C_NAVY, stroke=C_GOLD, lw=0.6)
    p4.text(34, 63, "FACTION & CAMP", size=7.4, color=C_GOLD, bold=True)
    p4.text(192, 63, "ZONE / SUBZONE", size=7.4, color=C_GOLD, bold=True)
    p4.text(324, 63, "VERIFIED VENDORS & COORDINATES", size=7.4, color=C_GOLD, bold=True)

    camp_rows = [
        ("Horde: Durotar Supply\nand Logistics", "The Barrens\n(West of Crossroads)",
         "Pawani (49.7, 29.1 -- Leatherworking)  |  Aza'bel (49.5, 29.0 -- Cooking)\nApothecary Durelle (49.2, 29.3 -- Alchemy), Gor'mak, Beneris, Fizzlefuse, Jim'bek"),
        ("Horde: Reputation &\nFavor Quartermasters", "The Barrens\n(Durotar Supply Camp)",
         "Gishah & Dokimi -- Neutral through Exalted Merchant's Favor rewards\nLive MERCHANT_SHOW capture reconciles recipes & skill gates automatically"),
        ("Alliance: Azeroth\nCommerce Authority", "Redridge Mountains\n(Three Corners)",
         "Nina Surefire (Alchemy), Stondry Darkhammer (BS), Alynsia (Enchanting),\nFritz Fizzle (Eng), Daniel Stitchsong (LW), Mivin Shadowweave (Tail), Kalsey Sanden"),
        ("World Map & Minimap\nPin Controls (/he pins)", "Default: OFF\n(Opt-In Safety)",
         "Both World Map & Minimap pins default to OFF until enabled by the user.\nTop-right WorldMap WOWEngine button stays strictly clear of map coordinates."),
    ]
    cy = 78
    for idx, (fcol, zcol, vcol) in enumerate(camp_rows):
        p4.rect(28, cy, PAGE_W - 56, 34, fill=C_CARD_B if idx % 2 == 0 else C_CARD_A, stroke=C_BORDER, lw=0.4)
        p4.wrapped_text(34, cy + 5, fcol, max_chars=26, size=7.4, leading=9.6, color=C_GOLD, bold=True, max_lines=3)
        p4.wrapped_text(192, cy + 5, zcol, max_chars=24, size=7.3, leading=9.6, color=C_CYAN, max_lines=3)
        p4.wrapped_text(324, cy + 5, vcol, max_chars=52, size=7.2, leading=9.6, color=C_WHITE, max_lines=3)
        cy += 36

    # Alert Mute Duration Controls Section
    p4.section_header(22, 236, PAGE_W - 44, "07", "UNIFIED ALERT MUTE CONTROLS: FOREVER / SESSION / 30 MINS")
    p4.rect(22, 262, PAGE_W - 44, 152, fill=C_CARD_B, stroke=C_GOLD, lw=0.8)
    p4.wrapped_text(
        32, 270,
        "Click Mute on any Vendor Recipe Alert or Trainer Range Alert to open the compact Mute Duration Picker (dual-themed). "
        "Mute individual NPCs or an entire Zone, and manage or re-enable mutes anytime via /he mutes or Settings -> Muted Vendors & Zones.",
        max_chars=98, size=7.8, leading=10.5, color=C_WHITE, max_lines=3
    )

    mute_w = (PAGE_W - 72) / 3.0
    mutes = [
        ("MUTE FOREVER", C_GOLD, C_CARD_A,
         "Persisted in SavedVariables across /reload and sessions. Ideal for vendors or zones whose recipes you never want prompted again."),
        ("THIS SESSION", C_CYAN, C_CARD_A,
         "Stored strictly in memory (never written to SavedVariables). Automatically resets on /reload or next login."),
        ("30 MINS", C_EMERALD, C_EMERALD_BG,
         "Auto-expiring 1800-second timer persisted across /reload. Live countdown shown in /he mutes; clears automatically upon expiry."),
    ]
    for i, (mlbl, mbdr, mbg, mdesc) in enumerate(mutes):
        mx = 30 + i * (mute_w + 8)
        p4.rect(mx, 308, mute_w, 96, fill=mbg, stroke=mbdr, lw=0.9)
        p4.text(mx + 8, 316, mlbl, size=8.4, color=C_GOLD if i != 2 else C_WHITE, bold=True)
        p4.line(mx + 8, 329, mx + mute_w - 8, 329, stroke=mbdr, lw=0.6)
        p4.wrapped_text(mx + 8, 335, mdesc, max_chars=34, size=7.3, leading=9.8, color=C_WHITE, max_lines=6)

    # Screenshot Placeholder (SHOT-04)
    p4.screenshot_slot(
        22, 424, PAGE_W - 44, 316,
        slot_id="SHOT-04",
        title="Merchant's Favor Camp Map Pins (Durotar Supply / ACA) & Mute Duration Picker",
        caption="Pawani (49.7, 29.1) & Aza'bel (49.5, 29.0) camp pins alongside Mute Forever / This Session / 30 Mins menu.",
        filename_hint="shot_04_favor_camps_mutes",
    )
    p4.footer("Merchant's Favor Camps, Map Pins & Alert Mutes")
    pages.append(p4)

    # ------------------------------------------------------------------
    # PAGE 5: BoP RECIPE BADGES & ALT-MAIL ROUTING RULES
    # ------------------------------------------------------------------
    p5 = ManualPage(5, total, screenshots_dir)
    p5.section_header(22, 24, PAGE_W - 44, "08", "BoP RECIPE BADGES & PURCHASE SAFEGUARDS")
    p5.rect(22, 52, PAGE_W - 44, 108, fill=C_CARD_A, stroke=C_BORDER, lw=0.8)
    bx = p5.badge(32, 60, "[BoP] VISUAL BADGE", fill=hex_rgb("#5B21B6"), stroke=hex_rgb("#A78BFA"))
    bx = p5.badge(bx, 60, "MANUAL CONFIRMATION ONLY")
    p5.badge(bx, 60, "ZERO AUTO-BUY / ZERO AUTO-MAIL")
    p5.wrapped_text(
        32, 82,
        "* Merchant & Matrix [BoP] Badges: Bind-on-Pickup recipes and skill-cap books (Expert/Artisan Cooking, Fishing, First Aid) are tagged visually.\n"
        "* Unlearned BoP Guard: Clicking an unlearned BoP recipe for another profession displays a confirmation prompt before purchase (manual click only).\n"
        "* Hard Mail Protection: BoP/Soulbound recipes, Quest items, Hearthstone, and profession tools are strictly blocked from alt-mail staging.",
        max_chars=98, size=7.7, leading=10.6, color=C_WHITE, max_lines=6
    )

    p5.section_header(22, 168, PAGE_W - 44, "09", "ALT-MAIL ROUTING PRIORITY & STEP 4 CHARACTER CONTROLS")
    p5.rect(22, 194, PAGE_W - 44, 244, fill=C_CARD_B, stroke=C_GOLD, lw=0.8)
    p5.rect(28, 200, PAGE_W - 56, 17, fill=C_NAVY, stroke=C_GOLD, lw=0.6)
    p5.text(34, 205, "PRIORITY", size=7.4, color=C_GOLD, bold=True)
    p5.text(98, 205, "ROUTING RULE / SAFEGUARD", size=7.4, color=C_GOLD, bold=True)
    p5.text(288, 205, "BEHAVIOR (PERSISTED ACROSS /reload)", size=7.4, color=C_GOLD, bold=True)

    mail_rules = [
        ("Guard 0", "Hard Protected & Self-Mail Block", "Never stages locked, soulbound, BoP, quest, or utility items; never self-mails."),
        ("Guard 1", "Per-Char Custom Exclusions (/he exclusions)", "Items added per character in Step 4 are NEVER staged or mailed away from that char."),
        ("Prio 1.0", "Custom Character Additions (/he custom)", "Explicit user keyword/item overrides (Left-Click, Shift-Click, or Drag-Drop)."),
        ("Prio 1.15", "Comprehension Scrolls (/he scrolls)", "Routes WoW: Forever Scroll: ... items to a chosen Mage or Bank Alt (preserves bag/mat guards)."),
        ("Prio 1.20", "Per-Char Rep BoE Routing (/he rep)", "Routes BoE reputation turn-in items per character/faction (Keep, Chosen Alt, or Bank Alt)."),
        ("Prio 1.25", "Smart Recipe Sorter (/he recipes)", "Learnable Now -> Upcoming -> Learn Later crafters; skips alts who already know/own it."),
        ("Prio 1.50", "Bag & Container Router (/he bagmatrix)", "Checks classID/INVTYPE_BAG first so Leather/Cloth bags route to alts needing bag upgrades."),
        ("Prio 2.0", "Skill-Tier & Wave Profession Mats", "Routes Herbs/Ore/Cloth/Leather/Enchanting to next-in-line crafters; honors MC/Auc holds."),
        ("Manual", "1-Click Stage -> Manual Send (/hordeship)", "Stages up to 12 items for one verified recipient; YOU click Blizzard's Send button."),
    ]
    ry = 220
    for idx, (pr, rn, rb) in enumerate(mail_rules):
        is_g = pr.startswith("Guard") or pr == "Manual"
        p5.rect(28, ry, PAGE_W - 56, 22, fill=C_EMERALD_BG if is_g else (C_CARD_A if idx % 2 == 0 else C_CARD_B), stroke=C_BORDER, lw=0.35)
        p5.text(34, ry + 6, pr, size=7.3, color=C_GOLD, bold=True)
        p5.text(98, ry + 6, rn, size=7.3, color=C_WHITE, bold=True)
        p5.text(288, ry + 6, rb, size=7.1, color=C_WHITE if is_g else C_MUTED)
        ry += 23

    # Screenshot Placeholder (SHOT-05)
    p5.screenshot_slot(
        22, 448, PAGE_W - 44, 292,
        slot_id="SHOT-05",
        title="Setup Wizard Step 4 Routing Panel, BoP Recipe Badges & Mailbox Staging Bar",
        caption="Per-character Custom Exclusions, Comprehension Scrolls, Rep BoE Config, and manual Stage Next Batch bar.",
        filename_hint="shot_05_bop_badges_mail_routing",
    )
    p5.footer("BoP Recipe Badges & Alt-Mail Routing Rules")
    pages.append(p5)

    # ------------------------------------------------------------------
    # PAGE 6: QUICK-START, SLEEPING BAG TRACKER & SLASH COMMAND REFERENCE
    # ------------------------------------------------------------------
    p6 = ManualPage(6, total, screenshots_dir)
    p6.section_header(22, 24, PAGE_W - 44, "10", "QUICK-START WORKFLOW & LV 20+ SLEEPING BAG TRACKER")

    p6.step_block(
        22, 52, PAGE_W - 44, 46, 1,
        "Run Step 1 Roster Scan & Step 2 Plan Builder (/he setup)",
        "Collects exact verified character names & professions from live login, Altoholic/DataStore, Guild & Friends. Choose Playstyle, Dual-Spec builds, and Bank Alt preference.",
        fill=C_CARD_A,
    )
    p6.step_block(
        22, 102, PAGE_W - 44, 46, 2,
        "Configure Step 4 Routing, Exclusions, Scrolls & Rep BoEs",
        "Set Bank Alt & Enchanter BoE opt-in, add per-character Custom Exclusions, tag Comprehension scrolls for your Mage or Bank Alt, and set per-character Rep BoE destinations.",
        fill=C_CARD_B,
    )
    p6.step_block(
        22, 152, PAGE_W - 44, 46, 3,
        "Level 20+ Cozy Sleeping Bag Tracker (/he sleep [on|off|pin|status])",
        "Automatically surfaces faction-aware 6-stop navigation (The Barrens 46.1, 74.3 [H] / Westfall 37.1, 50.1 [A]) at Lv 20+, auto-hides the moment you own a Sleeping Bag, and includes a persistent per-character Disable toggle.",
        fill=C_EMERALD_BG,
    )

    # Slash Command Quick Reference Table (2 columns)
    p6.section_header(22, 208, PAGE_W - 44, "11", "SLASH COMMAND QUICK REFERENCE (100% NATIVE BLIZZARD SLASH)")
    p6.rect(22, 234, PAGE_W - 44, 214, fill=C_CARD_A, stroke=C_BORDER, lw=0.8)

    cmds_left = [
        ("/he  /  /he setup", "Open 6-Step Onboarding Wizard"),
        ("/he matrices", "Open Matrices Hub (all matrices)"),
        ("/wowengine theme", "Toggle Default / Standard WoW live"),
        ("/he perf [hud|graph]", "Performance Matrix, HUD & Graphs"),
        ("/he ledger profit", "Wealth Ledger & Total Max Profit"),
        ("/he resale", "BoE Recipe Resale + 3D Preview"),
        ("/he matsprofit", "Reagents & Bank Valuation Matrix"),
        ("/he recipematrix", "Vendor Recipe Matrix (Zone x Char)"),
        ("/he repmatrix", "Reputation & Favor Recipe Matrix"),
    ]
    cmds_right = [
        ("/hordeship [boe]", "Stage up to 12 items (manual Send)"),
        ("/hordebank", "Open Account Wealth Ledger window"),
        ("/he pins", "Map & Minimap Pin Controls (def OFF)"),
        ("/he mutes", "Muted Vendors & Zones Manager"),
        ("/he exclusions", "Per-Char Custom Item Exclusions"),
        ("/he scrolls", "Comprehension Scroll Mage/Bank cfg"),
        ("/he rep", "Per-Char BoE Rep Generator routing"),
        ("/he sleep [on|off]", "Lv20+ Sleeping Bag Tracker & Pin"),
        ("/he guide / /he stats", "Spec Guide Sheet & Stat Caps BiS"),
    ]
    half_w = (PAGE_W - 60) / 2.0
    for col_idx, col_list in enumerate((cmds_left, cmds_right)):
        cx = 28 + col_idx * (half_w + 4)
        p6.rect(cx, 240, half_w, 16, fill=C_NAVY, stroke=C_GOLD, lw=0.5)
        p6.text(cx + 6, 244, "COMMAND", size=7.1, color=C_GOLD, bold=True)
        p6.text(cx + 112, 244, "ACTION", size=7.1, color=C_GOLD, bold=True)
        cy = 258
        for r_idx, (cstr, cdesc) in enumerate(col_list):
            p6.rect(cx, cy, half_w, 19, fill=C_CARD_B if r_idx % 2 == 0 else C_CARD_A, stroke=C_BORDER, lw=0.3)
            p6.text(cx + 5, cy + 5, cstr, size=7.0, color=C_CYAN, mono=True)
            p6.text(cx + 112, cy + 5, cdesc, size=7.0, color=C_WHITE)
            cy += 20

    # Screenshot Placeholder (SHOT-06)
    p6.screenshot_slot(
        22, 458, PAGE_W - 44, 232,
        slot_id="SHOT-06",
        title="BoE Recipe Resale Matrix, 8-Column Header Sorting & 3D Vendor Model Preview",
        caption="Click any BoE Resale row to inspect the 3D vendor model and place a manual Pin Location waypoint.",
        filename_hint="shot_06_boe_resale_3d_preview",
    )

    # Closing Capstone Box
    p6.rect(22, 698, PAGE_W - 44, 48, fill=C_CAP_BG, stroke=C_CAP_FG, lw=1.0)
    p6.text(32, 706, "ILLUSORYBIAS // WOWENGINE FOR WORLD OF WARCRAFT: FOREVER (1.60.1 / INTERFACE 16001)", size=8.4, color=C_CAP_FG, bold=True)
    p6.wrapped_text(
        32, 719,
        "100% Free  *  Visual Guidance & Manual Actions Only  *  Zero /run or /script  *  Zero Protected Hooks  *  Zero Runtime HTTP  *  CurseForge Project #1834847",
        max_chars=104, size=7.4, leading=9.5, color=C_CAP_FG, max_lines=2
    )
    p6.footer("Quick-Start & Slash Command Reference")
    pages.append(p6)

    return pages


def audit_manual_pdf(pdf_bytes: bytes, expected_pages: int = 6):
    """Verify PDF structural integrity, exact portrait page count, palette RGBs, and required content."""
    reader = PdfReader(io.BytesIO(pdf_bytes))
    if len(reader.pages) != expected_pages:
        return False, f"Expected {expected_pages} pages, got {len(reader.pages)}"
    for idx, pg in enumerate(reader.pages, 1):
        mb = pg.mediabox
        w = float(mb.width) if hasattr(mb, "width") else float(mb[2]) - float(mb[0])
        h = float(mb.height) if hasattr(mb, "height") else float(mb[3]) - float(mb[1])
        if not (w < h and abs(w - 612.0) < 1.0 and abs(h - 792.0) < 1.0):
            return False, f"Page {idx} wrong MediaBox {w}x{h}"

    # Verify required WoW: Forever 1.60.1 topics & IllusoryBias palette RGB tokens
    required_tokens = [
        b"0.039 0.098 0.184",  # #0A192F Navy
        b"0.961 0.651 0.137",  # #F5A623 Gold
        b"0.063 0.725 0.506",  # #10B981 Emerald
        b"0.996 0.953 0.780",  # #FEF3C7 Capstone fill
        b"IllusoryBias Default Theme",
        b"Standard WoW In-Game Theme",
        b"XP / HOUR",
        b"GOLD / HOUR",
        b"QUESTS / HOUR",
        b"IDLE %",
        b"Account Wealth Ledger",
        b"Durotar Supply",
        b"Pawani",
        b"49.7, 29.1",
        b"Aza'bel",
        b"49.5, 29.0",
        b"Azeroth",
        b"Commerce Authority",
        b"[BoP]",
        b"CloseOtherMatrices",
        b"MUTE FOREVER",
        b"THIS SESSION",
        b"30 MINS",
        b"SHOT-01",
        b"SHOT-06",
        b"100% Free",
    ]
    missing = [tok.decode("latin-1") for tok in required_tokens if tok not in pdf_bytes]
    if missing:
        return False, f"Missing required manual tokens: {missing}"
    return True, f"OK ({len(reader.pages)} portrait pages 612x792pt, all required topics & palette RGBs verified)"


def main():
    parser = argparse.ArgumentParser(description="Build WOWEngine CurseForge Player Manual PDF (WoW: Forever 1.60.1).")
    parser.add_argument("--repo-root", default=".", help="Path to WOWEngine repository root")
    parser.add_argument("--out", default=None, help="Optional custom output PDF path")
    parser.add_argument("--screenshots-dir", default=None, help="Optional directory containing shot_01..shot_06 PNG/JPG images")
    args = parser.parse_args()

    repo_root = os.path.abspath(args.repo_root)
    out_path = args.out or os.path.join(repo_root, "agent", "dist", "WOWEngine_CurseForge_Manual_v1.60.14.pdf")
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)

    shots_dir = args.screenshots_dir
    if shots_dir and not os.path.isabs(shots_dir):
        shots_dir = os.path.join(repo_root, shots_dir)

    pages = build_manual_pages(screenshots_dir=shots_dir)
    pdf_bytes = assemble_pdf(pages, "WOWEngine v1.60.14 - Official CurseForge Player Manual (WoW: Forever 1.60.1)")

    ok, msg = audit_manual_pdf(pdf_bytes, expected_pages=len(pages))
    if not ok:
        print(f"ERROR: Manual PDF verification failed: {msg}")
        sys.exit(1)

    with open(out_path, "wb") as f:
        f.write(pdf_bytes)

    print("=== WOWEngine CurseForge Player Manual PDF Build ===")
    print(f"[OK] Output PDF: {out_path} ({len(pdf_bytes):,} bytes)")
    print(f"[OK] Verification: {msg}")
    print("[OK] Screenshot Slots: SHOT-01 through SHOT-06 (ready for drop-in PNG/JPG via --screenshots-dir)")
    print("\nRESULT: PASSED")


if __name__ == "__main__":
    main()
