#!/usr/bin/env python3
"""Record a real terminal command and render its output as an animated GIF.

The command is executed in a pseudo-terminal so the tool keeps its colours.
Every character in the GIF comes from that run; nothing is typed by hand.

Usage:
    python3 tools/termgif.py assets/01-invariant-pass.gif -- \
        forge test --match-path test/Vault.invariant.t.sol

Options:
    --cols N        terminal width in characters (default 100)
    --head N        keep the first N lines (default 14)
    --tail N        keep the last N lines (default 8)
    --title TEXT    line shown above the output (the command, by default)
"""

from __future__ import annotations

import argparse
import os
import pty
import re
import select
import shlex
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

# --- palette (GitHub dark) ---------------------------------------------------
BG = (13, 17, 23)
FG_DEFAULT = (201, 209, 217)
COLORS = {
    30: (110, 118, 129), 31: (248, 81, 73), 32: (63, 185, 80), 33: (210, 153, 34),
    34: (88, 166, 255), 35: (188, 140, 255), 36: (57, 197, 187), 37: (201, 209, 217),
    90: (110, 118, 129), 91: (248, 81, 73), 92: (63, 185, 80), 93: (210, 153, 34),
    94: (88, 166, 255), 95: (188, 140, 255), 96: (57, 197, 187), 97: (255, 255, 255),
}
BOLD_DEFAULT = (240, 246, 252)
DIM = (110, 118, 129)
FONT_PATH = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"
FONT_BOLD_PATH = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"

CSI = re.compile(r"\x1b\[[0-9;?]*[a-zA-Z]")
OSC = re.compile(r"\x1b\][^\x07]*\x07")


def run_in_pty(argv: list[str], cols: int) -> str:
    env = dict(os.environ)
    env.update({
        "TERM": "xterm-256color",
        "COLUMNS": str(cols),
        "LINES": "40",
        "FORCE_COLOR": "1",
        "CLICOLOR_FORCE": "1",
    })
    master, slave = pty.openpty()
    proc = subprocess.Popen(
        argv, stdout=slave, stderr=slave, stdin=slave, env=env,
        cwd=os.getcwd(), close_fds=True,
    )
    os.close(slave)
    chunks: list[bytes] = []
    while True:
        r, _, _ = select.select([master], [], [], 1)
        if not r:
            if proc.poll() is not None:
                break
            continue
        try:
            data = os.read(master, 65536)
        except OSError:
            break
        if not data:
            break
        chunks.append(data)
    proc.wait()
    os.close(master)
    raw = b"".join(chunks).decode("utf-8", "replace")
    raw = OSC.sub("", raw)
    raw = CSI.sub(lambda m: m.group(0) if m.group(0).endswith("m") else "", raw)
    # progress spinners print as "[\x1b[32m⠋\x1b[0m] Compiling..."; drop the spinner cell entirely
    raw = re.sub(r"\[(?:\x1b\[[0-9;]*m)*[\u2800-\u28ff](?:\x1b\[[0-9;]*m)*\]\s?", "", raw)
    # tabs render as boxes in the bitmap font; expand them before layout
    raw = raw.replace("\t", "    ")
    # normalise CRLF only; lone CRs are handled by parse_ansi as in-place rewrites
    return raw.replace("\r\n", "\n")


# --- ANSI -> styled spans ----------------------------------------------------
def parse_ansi(text: str) -> list[list[tuple[str, tuple[int, int, int], bool]]]:
    """Return lines of (text, colour, bold) spans."""
    lines: list[list[tuple[str, tuple[int, int, int], bool]]] = [[]]
    fg = FG_DEFAULT
    bold = False
    dim = False
    i = 0
    while i < len(text):
        ch = text[i]
        if ch == "\x1b" and i + 1 < len(text) and text[i + 1] == "[":
            j = i + 2
            while j < len(text) and not text[j].isalpha():
                j += 1
            params = text[i + 2:j]
            for p in params.split(";"):
                if p in ("", "0"):
                    fg, bold, dim = FG_DEFAULT, False, False
                elif p == "1":
                    bold = True
                elif p == "2":
                    dim = True
                elif p == "22":
                    bold, dim = False, False
                elif p.isdigit() and int(p) in COLORS:
                    fg = COLORS[int(p)]
            i = j + 1
            continue
        if ch == "\n":
            lines.append([])
        elif ch == "\r":
            # carriage return: the terminal rewrites the current line in place
            lines[-1] = []
        elif ch == "\b":
            if lines[-1]:
                lines[-1].pop()
        elif "\u2800" <= ch <= "\u28ff":
            # braille spinner frames are not meaningful when the transcript is replayed
            pass
        else:
            colour = (232, 232, 232) if bold else fg
            if dim:
                colour = DIM
            lines[-1].append((ch, colour, bold))
        i += 1
    return lines


def trim(lines: list, head: int, tail: int) -> list:
    if len(lines) <= head + tail + 1:
        return lines
    omitted = len(lines) - head - tail
    marker = [(f"… {omitted} lines omitted …", DIM, False)]
    return lines[:head] + [marker] + lines[-tail:]


def render(
    argv: list[str], out_path: str, cols: int = 100, head: int = 14, tail: int = 8,
    title: str | None = None, font_size: int = 15,
) -> None:
    raw = run_in_pty(argv, cols)
    parsed = parse_ansi(raw)
    # collapse trailing blank lines
    while parsed and not parsed[-1]:
        parsed.pop()
    parsed = trim(parsed, head, tail)
    if title is None:
        title = "$ " + " ".join(shlex.quote(a) for a in argv)
    parsed.insert(0, [(title, (63, 185, 80), True)])
    parsed.insert(1, [])

    # wrap long lines at `cols`
    wrapped: list[list[tuple[str, tuple[int, int, int], bool]]] = []
    for line in parsed:
        if not line:
            wrapped.append([])
            continue
        buf: list[tuple[str, tuple[int, int, int], bool]] = []
        width = 0
        for ch_text, colour, is_bold in line:
            for c in ch_text:
                if width >= cols:
                    wrapped.append(buf)
                    buf, width = [], 0
                buf.append((c, colour, is_bold))
                width += 1
        wrapped.append(buf)

    font = ImageFont.truetype(FONT_PATH, font_size)
    font_bold = ImageFont.truetype(FONT_BOLD_PATH, font_size)
    char_w = font.getlength("M")
    line_h = font_size + 6
    pad = 16
    width_px = int(pad * 2 + char_w * cols)
    height_px = pad * 2 + line_h * max(len(wrapped), 6)

    frames: list[Image.Image] = []
    durations: list[int] = []

    # reveal 2 lines per frame
    step = 2
    shown = 0
    while shown < len(wrapped):
        shown = min(shown + step, len(wrapped))
        img = Image.new("RGB", (width_px, height_px), BG)
        draw = ImageDraw.Draw(img)
        for row, line in enumerate(wrapped[:shown]):
            x = pad
            y = pad + row * line_h
            # group consecutive chars with the same styling
            run, run_colour, run_bold = "", None, False
            for ch_text, colour, is_bold in line:
                if colour != run_colour or is_bold != run_bold:
                    if run:
                        draw.text((x, y), run, font=font_bold if run_bold else font, fill=run_colour)
                        x += char_w * len(run)
                    run, run_colour, run_bold = ch_text, colour, is_bold
                else:
                    run += ch_text
            if run:
                draw.text((x, y), run, font=font_bold if run_bold else font, fill=run_colour)
        frames.append(img)
        durations.append(70)
    durations[-1] = 2600

    os.makedirs(os.path.dirname(out_path) or ".", exist_ok=True)
    frames[0].save(
        out_path, save_all=True, append_images=frames[1:], duration=durations,
        loop=0, optimize=True,
    )
    print(f"{out_path}: {len(frames)} frames, {os.path.getsize(out_path) / 1024:.0f} KB, "
          f"{len(wrapped)} terminal rows")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--cols", type=int, default=100)
    ap.add_argument("--head", type=int, default=14)
    ap.add_argument("--tail", type=int, default=8)
    ap.add_argument("--font-size", type=int, default=15)
    ap.add_argument("command", nargs=argparse.REMAINDER)
    args = ap.parse_args()
    argv = args.command
    if argv and argv[0] == "--":
        argv = argv[1:]
    if not argv:
        sys.exit("no command given")
    render(argv, args.out, args.cols, args.head, args.tail, font_size=args.font_size)


if __name__ == "__main__":
    main()
