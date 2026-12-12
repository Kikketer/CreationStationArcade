# Pick Your Arcade

Not sure which flavor of Creation Station Arcade to build? You usually do not need to decide manually: the [Guided Installer](guided-installer.md) detects the machine, offers Chromium or Native Application where both are possible, and recommends Chromium at about 4 GB of RAM or more. Use this page if you want to understand the tradeoffs or need a manual installation.

!!! warning "ELF is legacy"
    The ELF flavors remain documented for hand-built, MakeCode-style Pi images, but they are no longer installed by the guided installer. New guided installs should choose Chromium or Native Application.

## The short version

!!! question "Do you want a game library, or a strict one-cartridge console?"

    - **A game library** → use one of the menu flavors below. The Chromium and multi-native menu flavors are adaptive: exactly one playable game direct-boots, and adding a second game turns the menu on automatically.
    - **A strict dedicated/console experience** (never show a menu, restart or swap one cartridge-style game) → use one of the single-game flavors below.
    - **The most physical-console-like beta experience** (USB stick unloads when removed, floppy loads on reset and lasts until restart) → use [NES Console](nes-console.md).

    In practice, most new Chromium cabinets should use the adaptive menu flavor even if they currently have only one game.

!!! question "Which computer are you using?"

    - **Anything with less than about 4 GB RAM** (Pi 3, low-memory Pi 4, Pi Zero 2 W) → use a **Native Application** flavor on a 64-bit OS.
    - **A Raspberry Pi 4/5 or x86 PC with about 4 GB RAM or more** → use a **Chromium** flavor. GPIO buttons are possible and useful on Pi; USB controllers are normal on x86.

!!! success "Our recommendation"
    An **older x86 PC running Chromium** with USB controllers is the best, go-forward configuration. Even an i3-8100 with built-in UHD 630 graphics runs MakeCode games in Chromium just fine. If you insist on GPIO buttons, a **Raspberry Pi 5 with Chromium** is a good bet. On older hardware, use Native Application.

!!! note "Native is not the fastest"
    Native `Game` programs skip the browser, but they run your game in an interpreter. Our compiler testing found they can be **10–40x slower** than the same game in Chromium. Choose Native for weak hardware, not for speed.

## Decision tree

```
Start here
   │
   ├── Got a Raspberry Pi 3 and want a MENU of games?
   │      → ELF Menu Arcade  ............ [elf-menu.md]
   │
   ├── Got a Raspberry Pi 3 or Pi Zero and want ONE game?
   │      → Pi 3 / Pi Zero Single-Game ELF  ... [pi3-elf-kiosk.md]
   │
   ├── Got a Raspberry Pi 5 or an x86 PC and want a game library
   │   running the full MakeCode simulator? (recommended; direct-boots
   │   automatically when only one game is installed)
   │      → Chromium Kiosk (Adaptive Menu)  [chromium-kiosk.md]
   │
   ├── Got a 64-bit Pi weaker than a Pi 5 and want a game library
   │   without a browser? (also adaptive one-game/menu)
   │      → Multi-Native Arcade  .......... [multi-native-arcade.md]
   │
   ├── Got a Raspberry Pi 5 and want a strict cartridge console
   │   with no menu, running the game in Chromium?
   │      → Chromium Single-Game  ......... [single-game-kiosk.md]
   │
   ├── Want the experimental physical-console experience where
   │   a USB stick unloads its game when removed?
   │      → NES Console (beta)  ............ [nes-console.md]
   │
   └── Got a 64-bit Pi weaker than a Pi 5 (3/4/Zero 2 W)
       and want ONE installed game without a browser?
              → Native Application Single-Game  ... [single-native-arcade.md]
```

## The gotcha that picks the flavor for you

The two **ELF** flavors (the menu and the single-game ELF) only work on a **Raspberry Pi 3 or Pi Zero**. They depend on a line called `Hardware` that the Pi reports about itself, and newer Pi 5 software removed that line. You can't fix it by changing settings — it's a software-version thing.

So:

- If you have a **Pi 5**, cross both ELF options off your list. Use Chromium or Native.
- If you have a **Pi 3 or Pi Zero**, the ELF options are the lightest ones and a great default.

!!! warning "Don't update the Pi 3's software after you set it up"
    If you run the normal "update everything" command on a Pi 3, it can pull down the newer kernel that removes the `Hardware` line, and your ELF arcade will stop booting. The ELF setup guides tell you exactly which commands are safe. The short version: **don't run `sudo apt upgrade`** on an ELF arcade. See the [ELF Menu guide](elf-menu.md) for the full explanation.

## A note on GPIO buttons

"GPIO" means the row of metal pins on top of a Raspberry Pi that you can wire real arcade buttons to.

- On a **Pi 3 / Pi Zero**, you can wire real buttons to the GPIO pins for player controls and a reset button.
- On a **Pi 5**, the old way of talking to those pins (`wiringPi`) is gone, so the ELF flavors can't use GPIO buttons. The **Chromium** flavors support GPIO on the Pi 5 (`--gpio-controllers`), and that's the pairing we recommend if you want wired buttons.
- On an **x86 PC** there are no GPIO pins — use USB gamepads or a USB zero-delay encoder.

## Still stuck?

If you just want the simplest possible first arcade:

- You have a **Pi 3 or Pi Zero** and specifically want the legacy raw-ELF path → [ELF Menu Arcade](elf-menu.md) or the manual single-game ELF guide.
- You have a **Pi 5** → [Chromium Kiosk (Adaptive Menu)](chromium-kiosk.md). It uses the full MakeCode simulator in the browser, direct-boots one game, and grows into a menu when you add more.
- You have (or can find) an **older x86 PC** → [Chromium Kiosk (Adaptive Menu)](chromium-kiosk.md) with USB controllers. This is our recommended setup.
- You specifically want to test the physical cartridge-console direction → [NES Console (Beta)](nes-console.md).
