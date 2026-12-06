# Guided Installer

The guided installer is the easiest way to build a Creation Station Arcade. It detects the computer inside your cabinet, asks a few plain questions, recommends the right arcade flavor, and runs the correct branch installer behind the scenes.

You do **not** need to know which branch to use.

## Before you start

The installer does not flash or install the operating system. Start with a machine that already has:

- Raspberry Pi OS Lite, Debian, or Ubuntu installed.
- An internet connection.
- A normal user account with `sudo` access.
- For Raspberry Pi ELF/Chromium flavors, a user named `pi` — several older branch installers still assume that account.

Use the operating-system instructions in the flavor guides if you are not sure which OS image to pick.

## Run it

Log in as the arcade user and run:

```bash
curl -fsSL https://raw.githubusercontent.com/Kikketer/CreationStationArcade/main/install.sh | bash
```

Do **not** put `sudo` in front of it. The installer runs as the arcade user and asks for administrator access only when it needs to install packages or change boot settings.

## What it asks

The exact questions depend on the machine. Usually you will see:

1. **Cabinet report** — confirms the detected machine, operating system, architecture, and user.
2. **Engine choice** — Chromium or Native where both are possible. ELF is chosen automatically on the Pi models that support it.
3. **Cabinet style** — a game library or one strict dedicated/cartridge-style game. The Chromium library choice is adaptive: one installed game direct-boots, and adding a second game enables the menu automatically.
4. **Controls** — USB controllers or GPIO-wired arcade buttons on a Raspberry Pi.
5. **Game selection** — for single-game flavors, the installer lists the games included in that branch and lets you pick one.
6. **Build sheet** — a final confirmation before changing the system.

Long operations show a spinner and write details to `~/creation-station-installer.log`.

## Native cabinets need game archives first

Native flavors do not include game binaries in the repository. Before installing, build your games with the [PNG to Desktop compiler](https://www.makecode.games/compilers/desktop).

The installer accepts:

- one `.tar.gz` file already copied to the arcade machine;
- a folder containing several `.tar.gz` files;
- an `http://` or `https://` URL for one archive.

For a native **menu** cabinet, include the compiled menu project. It must install as `games/Menu/` or the cabinet cannot show the menu.

## What it chooses

| Detected machine | Game-library choice | Strict single-game choice |
| --- | --- | --- |
| Pi 3, 32-bit OS | ELF menu | Single-game ELF |
| Pi Zero / Zero 2 W, 32-bit OS | — | Single-game ELF |
| Pi 5, 64-bit OS | Adaptive Chromium (recommended) or Native | Chromium cartridge console (recommended) or Native |
| Pi 3/4/Zero 2 W, 64-bit OS | Adaptive Native menu | Native single-game |
| x86-64 Debian/Ubuntu PC | Adaptive Chromium (recommended) or Native | Chromium single-game (limited) or Native |

The branches still exist, but they are implementation details. The installer uses `main`, `pi3-elf-kiosk`, `chromium-kiosk`, `single-game-kiosk`, `single-native-arcade`, or `multi-native-arcade` as needed.

## Preview without changing anything

```bash
curl -fsSL https://raw.githubusercontent.com/Kikketer/CreationStationArcade/main/install.sh -o /tmp/arcade-install.sh
bash /tmp/arcade-install.sh --dry-run
```

The dry run stops after the build sheet, before cloning or changing system configuration. You can also inspect the downloaded file first with `less /tmp/arcade-install.sh`.

## After installation

The installer asks whether to reboot. If you answer no, reboot later with:

```bash
sudo reboot
```

Useful files after installation:

- Installer log: `~/creation-station-installer.log`
- Branch installer log: usually `~/arcade-setup.log` or `~/arcade.log`
- Source checkout: usually `~/CreationStationArcade-src` for ELF/Chromium flavors or `~/CreationStationArcade` for Native flavors

## Loading games after installation

USB loading depends on the flavor:

| Flavor | Media format | How it loads |
| --- | --- | --- |
| Adaptive Chromium | `.js` plus optional `.png`/`.gif`/`.json`, loose or in `arcade-games/` | Plug in a FAT32 USB stick; files install within seconds with no reboot. One playable game direct-boots; two or more use the menu. |
| Chromium cartridge console | `.js` or `.js.gz` at the media root or in `arcade-games/` | On Raspberry Pi, insert the USB floppy/disk and press reset. The cabinet shows `READING DISK`, installs the newest game, and keeps it active across reboots. |
| Native menu/single-game | `.tar.gz` from the PNG to Desktop compiler | Plug in the USB stick; the archive is validated, extracted, and started without rebooting. |
| ELF flavors | `.elf` files in the git checkout | Updates are pulled and copied during boot; this path is reboot-based, not live USB loading. |

The detailed media layouts and troubleshooting steps are in each flavor guide.

## Current limits

- Raspberry Pi ELF and Chromium installers still expect the `pi` user. The single-game Chromium branch also expects `pi` on x86 because its runtime paths are still hard-coded. The installer stops with a clear message if another user selects one of those flavors.
- ELF games require the legacy `Hardware` line in `/proc/cpuinfo`. The installer checks it and warns before continuing.
- The installer cannot flash the OS, physically wire controls, or compile games for you.
- Native support depends on archives built for the correct architecture: `arm64` for 64-bit Pi boards, `x86-64` for PCs.
- USB controller setup maps physical USB ports to stable player numbers. The installer can guide a button-press check and run the Chromium port-mapping step when controllers are plugged in. MakeCode games own their logical button meanings; this step is about stable player/device ordering, not per-game remapping.
- The Chromium cartridge loader is currently wired for the Raspberry Pi single-game setup. On x86, prefer the adaptive Chromium flavor.
