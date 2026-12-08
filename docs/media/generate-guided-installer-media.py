#!/usr/bin/env python3
"""Generate the guided-installer terminal walkthrough images.

The installer portion is captured from a real `--dry-run` terminal session.
The controller portion is captured from the real calibration helper using
virtual input devices when root/uinput access is available. The two short
"system install continues" frames are illustrative because capturing a real
system install would mutate the machine running the capture.
"""

import copy
import math
import os
import re
import sys
import tempfile
import time
from pathlib import Path

try:
    import pexpect
    import pyte
    from PIL import Image, ImageDraw, ImageFont
except ImportError as exc:
    raise SystemExit(
        f"Missing media generation dependency: {exc}. "
        "Run: python3 -m pip install -r docs/media/requirements.txt"
    )

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "docs" / "media"
COLS = 92
ROWS = 30
FONT_SIZE = 15
LINE_HEIGHT = 20
PAD_X = 18
PAD_Y = 14
TITLE_BAR = 34

MONO_FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"
BOLD_MONO_FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"
UI_FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"

FG_COLORS = {
    "black": "#3f3f46",
    "red": "#ff6b6b",
    "green": "#7bd88f",
    "yellow": "#ffd866",
    "blue": "#82aaff",
    "magenta": "#c792ea",
    "cyan": "#89ddff",
    "white": "#f8f8f2",
    "default": "#d6d6d6",
}
BRIGHTEN = {
    "black": "#71717a",
    "red": "#ff8787",
    "green": "#95e6a8",
    "yellow": "#ffe082",
    "blue": "#a1c0ff",
    "magenta": "#d8b4fe",
    "cyan": "#a5eaff",
    "white": "#ffffff",
    "default": "#f1f1f1",
}


def load_font(path, size):
    try:
        return ImageFont.truetype(path, size)
    except OSError:
        return ImageFont.load_default()


MONO = load_font(MONO_FONT, FONT_SIZE)
MONO_BOLD = load_font(BOLD_MONO_FONT, FONT_SIZE)
UI = load_font(UI_FONT, 13)
CELL_WIDTH = math.ceil(MONO.getlength("M")) + 1
TERM_WIDTH = COLS * CELL_WIDTH
TERM_HEIGHT = ROWS * LINE_HEIGHT
IMAGE_WIDTH = TERM_WIDTH + PAD_X * 2
IMAGE_HEIGHT = TITLE_BAR + TERM_HEIGHT + PAD_Y * 2


def color_for(char):
    fg = char.fg if char.fg in FG_COLORS else "default"
    if char.bold:
        return BRIGHTEN.get(fg, FG_COLORS[fg])
    return FG_COLORS[fg]


def render_screen(screen, title="Creation Station Arcade — terminal"):
    image = Image.new("RGB", (IMAGE_WIDTH, IMAGE_HEIGHT), "#101018")
    draw = ImageDraw.Draw(image)

    draw.rectangle((0, 0, IMAGE_WIDTH, TITLE_BAR), fill="#272733")
    draw.text((14, 9), title, font=UI, fill="#c7c7d1")
    for index, color in enumerate(("#ff5f57", "#febc2e", "#28c840")):
        x = IMAGE_WIDTH - 58 + index * 16
        draw.ellipse((x, 11, x + 9, 20), fill=color)

    body_y = TITLE_BAR + PAD_Y
    for row in range(ROWS):
        for col in range(COLS):
            char = screen.buffer[row][col]
            if char.data == " " and char.bg == "default":
                continue
            x = PAD_X + col * CELL_WIDTH
            y = body_y + row * LINE_HEIGHT
            font = MONO_BOLD if char.bold else MONO
            draw.text((x, y), char.data, font=font, fill=color_for(char))
    return image


def feed(stream, chunk):
    if isinstance(chunk, bytes):
        chunk = chunk.decode("utf-8", "replace")
    stream.feed(chunk)


def capture_pattern(child, stream, screen, pattern):
    child.expect(pattern)
    feed(stream, child.before + child.after)
    return copy.deepcopy(screen)


def capture_installer_frames():
    frames = []
    screen = pyte.Screen(COLS, ROWS)
    stream = pyte.Stream(screen)
    command = ["bash", "install.sh", "--dry-run"]
    if os.geteuid() == 0:
        sudo_user = os.environ.get("SUDO_USER", "")
        if sudo_user and sudo_user != "root":
            command = ["runuser", "-u", sudo_user, "--"] + command
    child = pexpect.spawn(
        command[0],
        command[1:],
        cwd=str(ROOT),
        dimensions=(ROWS, COLS),
        timeout=12,
        env=dict(os.environ, TERM="xterm-256color"),
    )
    child.delaybeforesend = 0.05
    try:
        steps = [
            (
                r"I understand this machine will be dedicated to the arcade \[y/N\]",
                "01-welcome",
                "y\r",
            ),
            (
                r"Does that cabinet report look right \[Y/n\]",
                "02-cabinet-report",
                "\r",
            ),
            (
                r"Choose \[1-2, default chromium\]:",
                "03-engine-choice",
                "\r",
            ),
            (
                r"Choose \[1-2, default menu\]:",
                "04-cabinet-style",
                "\r",
            ),
            (
                r"Ready to build this cabinet \[Y/n\]",
                "05-build-sheet",
                None,
            ),
        ]
        for pattern, name, response in steps:
            snapshot = capture_pattern(child, stream, screen, pattern)
            frames.append((name, render_screen(snapshot), 1800))
            if response is not None:
                child.send(response)
    finally:
        if child.isalive():
            child.close(force=True)
    return frames


def manual_screen(lines):
    screen = pyte.Screen(COLS, ROWS)
    stream = pyte.Stream(screen)
    stream.feed("\r\n".join(lines) + "\r\n")
    return screen


def continuation_frames():
    install_lines = [
        "? Ready to build this cabinet [Y/n] y",
        "",
        "== STAGE 5/6 · DOWNLOADING THE BLUEPRINT",
        "==============================================================",
        "  Downloading the cabinet blueprint",
        "  ✓ Downloading the cabinet blueprint done (8s)",
        "",
        "Final cartridge check",
        "  Flavor : Chromium menu arcade",
        "  Branch : chromium-kiosk",
        "",
        "? Begin system installation now [Y/n] y",
        "",
        "CONTROLLER CHECK",
        "  Plug every USB controller or encoder into the physical USB port where it",
        "  will stay. Calibration uses those physical ports to recognize the controls",
        "  after reboot; during calibration you choose which control panel is Player 1,",
        "  Player 2, and so on.",
        "",
        "? Are the USB controllers plugged into their final ports now [Y/n] y",
    ]
    calibration_start_lines = [
        "== STAGE 6/6 · BUILDING THE CABINET",
        "==============================================================",
        "  Installing the Chromium arcade",
        "  ✓ Installing the Chromium arcade done (182s)",
        "",
        "? Run full step-by-step controller calibration now [Y/n] y",
        "",
        "? How many players have physical cabinet controls?",
        "  1) One player",
        "  2) Two players *",
        "  3) Three players",
        "  4) Four players",
        "  * recommended/default",
        "  Choose [1-4, default 1]: 2",
        "",
        "  Installing controller calibration support",
        "  ✓ Installing controller calibration support done (12s)",
        "",
        "Follow the calibration prompts below.",
    ]
    return [
        ("06-system-install", render_screen(manual_screen(install_lines)), 2200),
        ("07-calibration-start", render_screen(manual_screen(calibration_start_lines)), 2200),
    ]


def press_key(source, key):
    source.emit(key, 1, syn=True)
    time.sleep(0.08)
    source.emit(key, 0, syn=True)


def capture_calibration_frames():
    try:
        import uinput
    except ImportError:
        print("python3-uinput is unavailable; skipping live calibration capture", file=sys.stderr)
        return []
    if os.geteuid() != 0 or not os.access("/dev/uinput", os.W_OK):
        print("run with sudo to capture live calibration frames; skipping", file=sys.stderr)
        return []

    frames = []
    keys = [
        uinput.KEY_UP,
        uinput.KEY_DOWN,
        uinput.KEY_LEFT,
        uinput.KEY_RIGHT,
        uinput.KEY_A,
        uinput.KEY_B,
        uinput.KEY_R,
    ]
    player_one = uinput.Device(keys, name="Player One Arcade Controls")
    player_two = uinput.Device(keys, name="Player Two Arcade Controls")
    time.sleep(0.5)

    output = tempfile.NamedTemporaryFile(delete=False)
    output_path = output.name
    output.close()
    os.unlink(output_path)

    screen = pyte.Screen(COLS, ROWS)
    stream = pyte.Stream(screen)
    child = pexpect.spawn(
        sys.executable,
        [str(ROOT / "install" / "controller-calibrate.py"), "2", output_path],
        cwd=str(ROOT),
        dimensions=(ROWS, COLS),
        timeout=10,
        env=dict(os.environ, TERM="xterm-256color", ARCADE_ENGINE="chromium"),
    )
    child.delaybeforesend = 0.03

    actions = [
        ("UP", uinput.KEY_UP),
        ("DOWN", uinput.KEY_DOWN),
        ("LEFT", uinput.KEY_LEFT),
        ("RIGHT", uinput.KEY_RIGHT),
        ("A", uinput.KEY_A),
        ("B", uinput.KEY_B),
        ("RESET / EXIT", uinput.KEY_R),
    ]

    capture_names = {
        (1, "UP"): "08-player1-up",
        (1, "A"): "09-player1-a",
        (1, "B"): "10-player1-b",
        (2, "A"): "11-player2-a",
        (2, "B"): "12-player2-b",
    }

    try:
        for player, source in ((1, player_one), (2, player_two)):
            for label, key in actions:
                snapshot = capture_pattern(child, stream, screen, rf"Player {player}: press {re.escape(label)}")
                name = capture_names.get((player, label))
                if name:
                    frames.append((name, render_screen(snapshot), 1700))
                press_key(source, key)
                child.expect("captured on")
                feed(stream, child.before + child.after)

        snapshot = capture_pattern(child, stream, screen, r"Saved calibration")
        frames.append(("13-calibration-saved", render_screen(snapshot), 2400))
        child.expect(pexpect.EOF)
    finally:
        if child.isalive():
            child.close(force=True)
        player_one.destroy()
        player_two.destroy()
        try:
            os.unlink(output_path)
        except OSError:
            pass
    return frames


def fallback_calibration_frames():
    lines = [
        "=== Controller calibration ===",
        "Use the actual cabinet controls. For each player, calibration asks for:",
        "up, down, left, right, A, B, then reset/exit.",
        "Escape skips one input; lowercase f finishes early.",
        "",
        "Player 1: press UP",
        "  captured on Player One Arcade Controls (/dev/input/event1)",
        "",
        "Player 1: press A",
        "  captured on Player One Arcade Controls (/dev/input/event1)",
        "",
        "Player 1: press B",
        "  captured on Player One Arcade Controls (/dev/input/event1)",
        "",
        "Player 2: press A",
        "  captured on Player Two Arcade Controls (/dev/input/event3)",
        "",
        "Player 2: press B",
        "  captured on Player Two Arcade Controls (/dev/input/event3)",
        "",
        "Saved calibration: /etc/arcade-controller-map.json",
    ]
    return [("08-calibration-example", render_screen(manual_screen(lines)), 3000)]


def write_outputs(frames):
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    stills = {
        "guided-installer-start.png": "01-welcome",
        "guided-installer-build-sheet.png": "05-build-sheet",
        "guided-installer-calibration-start.png": "08-player1-up",
        "guided-installer-calibration-buttons.png": "10-player1-b",
        "guided-installer-calibration-saved.png": "13-calibration-saved",
    }
    by_name = {name: image for name, image, _duration in frames}
    for filename, frame_name in stills.items():
        image = by_name.get(frame_name)
        if image is not None:
            image.save(OUT_DIR / filename, optimize=True)

    if not frames:
        raise SystemExit("no frames were generated")
    first = frames[0][1]
    first.save(
        OUT_DIR / "guided-installer-walkthrough.webp",
        save_all=True,
        append_images=[image for _name, image, _duration in frames[1:]],
        duration=[duration for _name, _image, duration in frames],
        loop=0,
        method=6,
    )

    print(f"wrote {len(frames)} walkthrough frames to {OUT_DIR}")
    print("media files:")
    for path in sorted(OUT_DIR.glob("guided-installer*")):
        print(f"  {path.relative_to(ROOT)} ({path.stat().st_size // 1024} KiB)")


def main():
    frames = capture_installer_frames()
    frames.extend(continuation_frames())
    calibration_frames = capture_calibration_frames()
    if not calibration_frames:
        calibration_frames = fallback_calibration_frames()
    frames.extend(calibration_frames)
    write_outputs(frames)
    return 0


if __name__ == "__main__":
    sys.exit(main())
