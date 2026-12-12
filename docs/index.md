# Creation Station Arcade

Creation Station Arcade turns a small computer (usually a Raspberry Pi) into a dedicated arcade cabinet that boots straight into games you make with [MakeCode Arcade](https://makecode.com/arcade).

You build a game in MakeCode Arcade in your browser, export it, and load it onto the arcade — usually with a USB stick or cartridge, often without rebooting. The arcade boots up, hides all the normal computer stuff, and shows only your game on the screen. Plug in a USB gamepad or wire up arcade buttons, and you've got a real arcade machine.

!!! success "Start here: the guided installer"
    The easiest installation path is the [Guided Installer](guided-installer.md). It detects your machine, asks plain questions, recommends a flavor, and handles the branch selection behind the scenes:

    ```bash
    curl -fsSL https://raw.githubusercontent.com/Kikketer/CreationStationArcade/main/install.sh | bash
    ```

!!! success "Our recommended setup: an older x86 PC running Chromium"
    The best, go-forward configuration is an **older x86 desktop or mini PC** running the [adaptive Chromium flavor](chromium-kiosk.md) with **USB controllers**. Even modest machines run MakeCode games in Chromium just fine — our slowest tested box that runs well is an **Intel Core i3-8100 with UHD 630 graphics and 8 GB of RAM**, the kind of office PC you can find used for very little.

    If you insist on **GPIO-wired buttons**, a **Raspberry Pi 5 with Chromium** is a good bet.

    Running on older or weaker hardware (Pi 3, Pi Zero 2 W) is possible, but go with a **Native Application** flavor at that point. The ELF flavors are legacy manual installs, not part of the guided installer.

## Recommendations by hardware

| Your hardware | Use | Controls |
| --- | --- | --- |
| Anything with less than about 4 GB RAM (Pi 3, low-memory Pi 4, Pi Zero 2 W) | [Native Application](multi-native-arcade.md) flavors on a 64-bit OS | GPIO buttons or USB |
| Raspberry Pi 4/5 or x86 PC with about 4 GB RAM or more | [Chromium](chromium-kiosk.md) flavors | GPIO on Pi, or USB |

## What flavor do I build?

There isn't just one arcade. There are **four guided go-forward** flavors, one **beta console** flavor, and two legacy ELF flavors kept for manual Pi-image-style setups. The guided installer uses only the Chromium and Native Application flavors; NES Console is currently a manual beta installation.

!!! tip "Not sure which one?"
    Head to the [Pick Your Arcade](pick-your-arcade.md) guide. It asks a few plain questions and points you at the right page.

The flavors:

| Flavor | Best hardware | Menu? | What runs the game |
| --- | --- | --- | --- |
| [ELF Menu Arcade](elf-menu.md) — legacy/manual | Raspberry Pi 3 | Yes — a menu of games | Raw `.elf` files (the "close to what MakeCode intended" path) |
| [Pi 3 / Pi Zero Single-Game ELF](pi3-elf-kiosk.md) — legacy/manual | Raspberry Pi 3 or Pi Zero | No — one game only | A single raw `.elf` file |
| [Chromium Kiosk (Adaptive Menu)](chromium-kiosk.md) | An older x86 PC (recommended) or a Raspberry Pi 5 | Adaptive — direct boot with one game, menu with two or more | Games in one fullscreen Chromium browser window |
| [Chromium Single-Game](single-game-kiosk.md) | Raspberry Pi 5 for the full cartridge setup | No — one cartridge-style game at a time | One game in a fullscreen Chromium browser |
| [Multi-Native Arcade](multi-native-arcade.md) | 64-bit Raspberry Pi weaker than a Pi 5 (3/4/Zero 2 W) | Adaptive — direct boot with one game, menu with two or more | Native `Game` programs (no browser) |
| [Native Application Single-Game](single-native-arcade.md) | 64-bit Raspberry Pi weaker than a Pi 5 (3/4/Zero 2 W) | No — one game only | A native `Game` program (no browser) |
| [NES Console](nes-console.md) — beta | 64-bit Raspberry Pi or x86 PC | No — physical cartridge style | Native `Game` programs loaded from USB/floppy cartridges |

## How these guides are written

These guides assume you can:

- Use a web browser.
- Copy and paste text into a terminal.
- Plug things into a Raspberry Pi.

You do **not** need to know what "git", "branches", "SSH", or "systemd" mean. Where one of those words would show up, you'll get a single copy-paste command instead, with a one-line plain-language note about what it does. If a word is unavoidable, it's explained right there.

Every installation guide follows the same shape:

1. **What this is / who it's for** — so you know you're on the right page.
2. **What you'll need** — a checklist of hardware and tools before you start.
3. **The walkthrough** — numbered steps from "I just unboxed the parts" to "I'm playing a game."
4. **If something goes wrong** — fixes for the known gotchas.

Ready? Start with [Pick Your Arcade](pick-your-arcade.md).
