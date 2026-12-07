"""Records the README demos (docs/media/*.gif) from openvim running in Ocelot Desktop.

Ocelot must run the fork with the control port (127.0.0.1:7791) and have a tier 3 computer
whose drive is DRIVE. The script copies tools/demo-files/ to /home/demo on that drive, types
each demo's keys through the control port and reads the real screen (text and colours) after
each step. Frames are drawn with OpenComputers' own font (font.hex from the Ocelot jar) and
encoded with ffmpeg.

    python3 tools/demo.py DRIVE [demo ...]      (make demos DRIVE=... does the install first)
"""

import json
import os
import shutil
import socket
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
JAR = os.environ.get("OCELOT_JAR", os.path.expanduser("~/.local/share/ocelot-dev/ocelot-desktop.jar"))
W, H = 80, 25  # screen cells: the size the README shows
CW, CH = 8, 16  # cell pixels in font.hex
FPS = 10  # frame steps of 100 ms

# A demo: the file it opens and its steps. ("keys", s): each key one frame, 300 ms;
# ("text", s): typed one character a frame, 100 ms; ("cmd", s): a command line typed
# quickly then run; ("wait", ms).
DEMOS = {
    "editing": ("inventory.lua", [
        ("wait", 800), ("cmd", "/chest<CR>"), ("wait", 600),
        ("keys", "ciw"), ("text", "box"), ("keys", "<Esc>"), ("wait", 500),
        ("keys", "n.n.n.n."), ("wait", 800), ("cmd", ":noh<CR>"),
        ("keys", "8G0<C-v>3j"), ("keys", "I"), ("text", "-- "), ("keys", "<Esc>"), ("wait", 1200),
        ("keys", "u"), ("wait", 1500),
    ]),
    "help": ("inventory.lua", [
        ("wait", 600), ("keys", "d"), ("wait", 1500), ("keys", "<Esc>g"), ("wait", 1500),
        ("keys", "<Esc>"), ("cmd", ":help<CR>"), ("wait", 1200), ("keys", "<C-d>"), ("wait", 1200),
        ("keys", "<C-d>"), ("wait", 1500), ("keys", "q"), ("wait", 800),
    ]),
    "json": ("reactor.json", [
        ("wait", 800), ("cmd", ":JsonFormat<CR>"), ("wait", 1500),
        ("keys", "5G$x"), ("wait", 400), ("cmd", ":JsonCheck<CR>"), ("wait", 1800),
        ("keys", "u"), ("cmd", ":JsonCheck<CR>"), ("wait", 1500),
    ]),
    "csv": ("ores.csv", [
        ("wait", 800), ("cmd", ":CsvAlign<CR>"), ("wait", 1200),
        ("cmd", ":CsvSort! 4<CR>"), ("wait", 1200),
        ("keys", "3G<Tab><Tab>"), ("cmd", ":CsvColumn<CR>"), ("wait", 1500),
    ]),
    "markdown": ("notes.md", [
        ("wait", 800), ("keys", "GA"), ("keys", "<CR>"), ("text", "log the power use"),
        ("keys", "<CR>"), ("text", "[ ] test the backup"), ("keys", "<CR><CR><Esc>"), ("wait", 800),
        ("cmd", ":MdPreview<CR>"), ("wait", 2500), ("keys", "q"),
        ("cmd", ":MdOutline<CR>"), ("wait", 1500), ("keys", "j<CR>"), ("wait", 1200),
    ]),
    "settings": ("inventory.lua", [
        ("wait", 800), ("cmd", ":set nornu<CR>"), ("wait", 600),
        ("cmd", ":set stl=%M\\ %f%m%=%l/%L\\ %p%%<CR>"), ("wait", 1000),
        ("cmd", ":colorscheme tier2<CR>"), ("wait", 1500), ("keys", "jjjjw"), ("wait", 800),
        ("cmd", ":set<CR>"), ("wait", 2000), ("keys", "q"), ("wait", 600),
    ]),
}


def ctl(cmd):
    """One request to the Ocelot control port: a JSON line in, a JSON line out."""
    with socket.create_connection(("127.0.0.1", 7791), timeout=60) as c:
        c.sendall((json.dumps(cmd) + "\n").encode())
        buf = b""
        while not buf.endswith(b"\n"):
            part = c.recv(65536)
            if not part:
                break
            buf += part
    reply = json.loads(buf)
    if not reply.get("ok"):
        sys.exit(f"ocelot: {reply}")
    return reply["result"]


def keys(s):
    """Splits key notation into keys: <...> names and single characters."""
    out, i = [], 0
    while i < len(s):
        j = s.find(">", i) if s[i] == "<" else -1
        out.append(s[i:j + 1] if j > i else s[i])
        i = j + 1 if j > i else i + 1
    return out


def typed(k):
    return "<lt>" if k == "<" else k


def load_font():
    with zipfile.ZipFile(JAR) as z:
        text = z.read("assets/opencomputers/font.hex").decode()
    font = {}
    for line in text.splitlines():
        code, bits = line.split(":")
        if len(bits) == 32:  # 8x16 glyphs only: the demos have no wide characters
            font[chr(int(code, 16))] = [int(bits[r * 2:r * 2 + 2], 16) for r in range(CH)]
    return font


class Painter:
    """Draws screens to RGB frames; a cell's pixel rows are kept per (char, fg, bg)."""

    def __init__(self, font):
        self.font, self.cells = font, {}

    def cell(self, ch, fg, bg):
        key = (ch, fg, bg)
        rows = self.cells.get(key)
        if rows is None:
            glyph = self.font.get(ch, self.font["?"])
            rows = [b"".join(fg if bits & (0x80 >> x) else bg for x in range(CW)) for bits in glyph]
            self.cells[key] = rows
        return rows

    def frame(self, screen):
        out = []
        for y in range(H):
            line = screen["lines"][y].ljust(W)[:W]
            runs = screen["colors"][y]
            colors, r = [], 0
            for x in range(W):
                while r + 1 < len(runs) and runs[r + 1][0] <= x:
                    r += 1
                colors.append((bytes.fromhex(runs[r][1][1:]), bytes.fromhex(runs[r][2][1:])))
            cells = [self.cell(line[x], *colors[x]) for x in range(W)]
            for row in range(CH):
                out.append(b"".join(c[row] for c in cells))
        return b"".join(out)


def record(name, painter):
    path, steps = DEMOS[name]
    frames = []

    def snap(ms):
        frames.append((painter.frame(ctl({"cmd": "screen", "colors": True})), max(1, ms * FPS // 1000)))

    ctl({"cmd": "type", "keys": "clear\n"})
    ctl({"cmd": "type", "keys": f"openvim /home/demo/{path}\n", "timeout": 30})
    snap(300)
    for kind, arg in steps:
        if kind == "wait":
            frames[-1] = (frames[-1][0], frames[-1][1] + arg * FPS // 1000)
        elif kind == "cmd":
            for k in keys(arg[:-4]):  # the line without <CR>, then <CR>
                ctl({"cmd": "type", "keys": typed(k)})
            snap(300)
            ctl({"cmd": "type", "keys": "<CR>"})
            snap(300)
        else:
            for k in keys(arg):
                ctl({"cmd": "type", "keys": typed(k)})
                snap(100 if kind == "text" else 300)
    ctl({"cmd": "type", "keys": "<Esc><Esc>:q!<CR>"})

    out = os.path.join(ROOT, "docs", "media", name + ".gif")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    ff = subprocess.Popen([
        "ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24",
        "-s", f"{W * CW}x{H * CH}", "-r", str(FPS), "-i", "-",
        "-vf", "split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=none",
        out,
    ], stdin=subprocess.PIPE)
    for pixels, count in frames:
        for _ in range(count):
            ff.stdin.write(pixels)
    ff.stdin.close()
    if ff.wait() != 0:
        sys.exit(f"ffmpeg failed for {name}")
    print(f"{out}: {len(frames)} frames, {sum(c for _, c in frames) / FPS:.1f} s")


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    drive, names = sys.argv[1], sys.argv[2:] or list(DEMOS)
    shutil.copytree(os.path.join(ROOT, "tools", "demo-files"), os.path.join(drive, "home", "demo"),
                    dirs_exist_ok=True)
    painter = Painter(load_font())
    ctl({"cmd": "type", "keys": f"resolution {W} {H}\n"})
    for name in names:
        record(name, painter)


if __name__ == "__main__":
    main()
