#!/usr/bin/env python3
"""Render a `tmux capture-pane -e -p` capture (ANSI colours) to a PNG.

Usage: ansi2png.py CAPTURE.txt OUT.png FONT.ttf [BACKGROUND]

Needs ImageMagick (`magick`). Use a monospaced Nerd Font for icons.
Handles the SGR codes tmux emits: 24-bit and 256 colours, bold, reset.
"""

import os
import re
import subprocess
import sys
import tempfile

CELL_W, CELL_H, POINT_SIZE, BASELINE = 17, 36, 28, 27
PAD = 28

# Box-drawing character -> (up, down, right) arms.
BOX = {'│': (1, 1, 0), '└': (1, 0, 1), '├': (1, 1, 1), '─': (0, 0, 1)}

SGR = re.compile(r'\x1b\[([0-9;]*)m')
OTHER_ESC = re.compile(r'\x1b\[[0-9;?]*[A-Za-z]')


def xterm256(n):
    base = [
        (0, 0, 0), (205, 0, 0), (0, 205, 0), (205, 205, 0), (0, 0, 238), (205, 0, 205),
        (0, 205, 205), (229, 229, 229), (127, 127, 127), (255, 0, 0), (0, 255, 0),
        (255, 255, 0), (92, 92, 255), (255, 0, 255), (0, 255, 255), (255, 255, 255),
    ]
    if n < 16:
        return base[n]
    if n < 232:
        n -= 16
        steps = [0, 95, 135, 175, 215, 255]
        return steps[n // 36], steps[(n // 6) % 6], steps[n % 6]
    v = 8 + (n - 232) * 10
    return v, v, v


def hexc(rgb):
    return '#%02x%02x%02x' % rgb


def parse(text, default_fg, default_bg):
    """Returns rows of cells: (char, fg, bg, bold)."""
    rows = []
    fg, bg, bold = default_fg, default_bg, False
    for line in text.split('\n'):
        cells = []
        pos = 0
        for m in SGR.finditer(line):
            for ch in OTHER_ESC.sub('', line[pos:m.start()]):
                cells.append((ch, fg, bg, bold))
            pos = m.end()
            params = [int(p) if p else 0 for p in m.group(1).split(';')] if m.group(1) else [0]
            i = 0
            while i < len(params):
                p = params[i]
                if p == 0:
                    fg, bg, bold = default_fg, default_bg, False
                elif p == 1:
                    bold = True
                elif p == 22:
                    bold = False
                elif p == 39:
                    fg = default_fg
                elif p == 49:
                    bg = default_bg
                elif p in (38, 48) and i + 1 < len(params):
                    if params[i + 1] == 2 and i + 4 < len(params):
                        rgb = hexc(tuple(params[i + 2:i + 5]))
                        i += 4
                    elif params[i + 1] == 5 and i + 2 < len(params):
                        rgb = hexc(xterm256(params[i + 2]))
                        i += 2
                    else:
                        rgb = None
                    if rgb:
                        if p == 38:
                            fg = rgb
                        else:
                            bg = rgb
                elif 30 <= p <= 37:
                    fg = hexc(xterm256(p - 30))
                elif 90 <= p <= 97:
                    fg = hexc(xterm256(p - 90 + 8))
                elif 40 <= p <= 47:
                    bg = hexc(xterm256(p - 40))
                i += 1
        for ch in OTHER_ESC.sub('', line[pos:]):
            cells.append((ch, fg, bg, bold))
        rows.append(cells)
    while rows and not rows[-1]:
        rows.pop()
    return rows


def mvg_escape(ch):
    return ch.replace('\\', '\\\\').replace('"', '\\"')


def main():
    capture, out, font = sys.argv[1:4]
    default_bg = sys.argv[4] if len(sys.argv) > 4 else '#14161b'
    default_fg = '#e0e2ea'
    with open(capture, encoding='utf-8') as f:
        rows = parse(f.read(), default_fg, default_bg)
    cols = max(len(r) for r in rows)
    width, height = cols * CELL_W + 2 * PAD, len(rows) * CELL_H + 2 * PAD

    draw = [f'viewbox 0 0 {width} {height}', f'fill "{default_bg}"',
            f'rectangle 0,0 {width},{height}', f'font "{font}"', f'font-size {POINT_SIZE}']
    for y, row in enumerate(rows):
        for x, (_, _, bg, _) in enumerate(row):
            if bg != default_bg:
                x0, y0 = PAD + x * CELL_W, PAD + y * CELL_H
                draw.append(f'fill "{bg}"')
                draw.append(f'rectangle {x0},{y0} {x0 + CELL_W},{y0 + CELL_H}')
    # Box-drawing characters: drawn as lines, edge to edge, like a terminal does.
    for y, row in enumerate(rows):
        for x, (ch, fg, _, _) in enumerate(row):
            if ch not in BOX:
                continue
            x0, y0 = PAD + x * CELL_W, PAD + y * CELL_H
            cx, cy = x0 + CELL_W // 2, y0 + CELL_H // 2
            up, down, right = BOX[ch]
            draw.append(f'stroke "{fg}"')
            draw.append('stroke-width 2')
            if up:
                draw.append(f'line {cx},{y0} {cx},{cy}')
            if down:
                draw.append(f'line {cx},{cy} {cx},{y0 + CELL_H}')
            if right:
                draw.append(f'line {cx},{cy} {x0 + CELL_W},{cy}')
    draw.append('stroke "none"')
    for y, row in enumerate(rows):
        for x, (ch, fg, _, bold) in enumerate(row):
            if ch.strip() and ch not in BOX:
                draw.append(f'fill "{fg}"')
                draw.append(f'font-weight {"bold" if bold else "normal"}')
                draw.append(f'text {PAD + x * CELL_W},{PAD + y * CELL_H + BASELINE} "{mvg_escape(ch)}"')

    with tempfile.NamedTemporaryFile('w', suffix='.mvg', delete=False, encoding='utf-8') as f:
        f.write('\n'.join(draw) + '\n')
        mvg = f.name
    try:
        # Rounded corners on a transparent background.
        subprocess.run([
            'magick', '-size', f'{width}x{height}', 'xc:none', '-draw', f'@{mvg}',
            '(', '-size', f'{width}x{height}', 'xc:none', '-fill', 'white',
            '-draw', f'roundrectangle 0,0 {width - 1},{height - 1} 14,14', ')',
            '-compose', 'DstIn', '-composite', out,
        ], check=True)
    finally:
        os.unlink(mvg)


if __name__ == '__main__':
    main()
