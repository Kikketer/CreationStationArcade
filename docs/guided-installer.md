# Guided Installer

The guided installer is the easiest way to build a Creation Station Arcade. It detects the computer inside your cabinet, asks a few plain questions, recommends the right arcade flavor, and runs the correct branch installer behind the scenes.

You do **not** need to know which branch to use.

## Before you start

The installer does not flash or install the operating system. Start with a machine that already has:

- Raspberry Pi OS Lite, Debian, or Ubuntu installed.
- An internet connection.
- A normal user account with `sudo` access.
- For Raspberry Pi Chromium flavors, a user named `pi` — several older branch installers still assume that account.

Use the operating-system instructions in the flavor guides if you are not sure which OS image to pick.

!!! danger "Dedicated machine required"
    Use this only on an empty machine or fresh OS install that will become a dedicated arcade cabinet. The installer changes boot behavior, autologin, packages, device rules, and startup services. It is not for a machine you use for everyday work or personal files.

## Watch the setup first

![Animated terminal walkthrough of the guided installer and controller calibration](media/guided-installer-walkthrough.webp)

This example follows the recommended x86/Chromium path with two players. The opening installer screens are captured from a real dry run, and the controller prompts are captured from the real calibration helper with virtual cabinet controls; the long package-install wait is shortened so the whole flow fits in one loop.

## Run it

Log in as the arcade user and run:

```bash
curl -fsSL https://raw.githubusercontent.com/Kikketer/CreationStationArcade/main/install.sh | bash
```

Do **not** put `sudo` in front of it. The installer runs as the arcade user and asks for administrator access only when it needs to install packages or change boot settings.

![Guided installer opening terminal screen](media/guided-installer-start.png)

## What it asks

The exact questions depend on the machine. Usually you will see:

1. **Cabinet report** — confirms the detected machine, operating system, architecture, and user.
2. **Engine choice** — Chromium or Native Application where both are possible. The installer recommends Chromium when the machine has about 4 GB of RAM or more, and Native Application below that.
3. **Cabinet style** — a game library or one strict dedicated/cartridge-style game. The Chromium library choice is adaptive: one installed game direct-boots, and adding a second game enables the menu automatically.
4. **Controls** — USB controllers or GPIO-wired arcade buttons on a Raspberry Pi.
5. **Game selection** — for single-game flavors, the installer lists the games included in that branch and lets you pick one.
6. **Build sheet** — a final confirmation before changing the system.

Long operations show a spinner and write details to `~/creation-station-installer.log`.

![Guided installer cabinet build sheet confirmation](media/guided-installer-build-sheet.png)

## Native Application cabinets need game archives first

Native Application flavors do not include game binaries in the repository. Before installing, build your games with the [PNG to Desktop compiler](https://www.makecode.games/compilers/desktop).

The installer accepts:

- one `.tar.gz` file already copied to the arcade machine;
- a folder containing several `.tar.gz` files;
- an `http://` or `https://` URL for one archive.

For a native **menu** cabinet, include the compiled menu project. It must install as `games/Menu/` or the cabinet cannot show the menu.

## What it chooses

| Detected machine | Game-library choice | Strict single-game choice |
| --- | --- | --- |
| x86-64 Debian/Ubuntu PC | Adaptive Chromium or Native Application; Chromium is recommended with about 4 GB+ RAM | Same engine choices |
| Raspberry Pi 5 | Adaptive Chromium or Native Application on a 64-bit OS; Chromium is normally recommended | Same engine choices |
| Raspberry Pi 4, 64-bit OS | Adaptive Chromium or Native Application; recommendation follows the 4 GB memory rule | Same engine choices |
| Raspberry Pi 4/5, 32-bit OS | Chromium only because Native Applications need a 64-bit OS | Chromium only |
| Pi 3 / Zero 2 W, 64-bit OS | Adaptive Chromium or Native Application; Native Application is normally recommended | Same engine choices |
| Pi 3 / Zero / Zero 2 W, 32-bit OS | Not supported by the guided installer | Not supported by the guided installer |

The legacy ELF branches still exist for hand-built, MakeCode-style Pi images, but the guided installer no longer installs ELF flavors. The branches it uses are implementation details: `chromium-kiosk`, `single-game-kiosk`, `single-native-arcade`, or `multi-native-arcade`.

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
- Source checkout: usually `~/CreationStationArcade-src` for Chromium flavors or `~/CreationStationArcade` for Native Application flavors

## USB controller calibration

For Chromium and Native Application USB cabinets, the installer offers a guided calibration step after the system install. It prompts for each player and each control:

![Controller calibration opening prompt](media/guided-installer-calibration-start.png)

- up, down, left, right
- A and B
- reset/exit

Press `Esc` to skip one control or `f` to finish early. This means a one-player cabinet does not have to step through controls for extra players.

![Controller calibration asking for Player 1 buttons](media/guided-installer-calibration-buttons.png)

The wizard writes `/etc/arcade-controller-map.json` and enables the `arcade-input-remap` systemd service. The service reads the configured physical inputs exclusively, hides those dormant physical controllers from games, and creates one Xbox-360-compatible virtual HID gamepad per calibrated player named `Creation Station Player 1`, `Creation Station Player 2`, and so on. Chromium, SDL/Native, and the ELF USB bridge can then use the same gamepad style they already understand, while the service translates each cabinet input into the correct player. The virtual devices use Linux UHID so Chromium sees the players as separate standard Gamepad API devices.

The calibration layer supports up to four players. Reset is engine-specific: Chromium receives the standard gamepad Select/Start exit controls, the legacy ELF USB bridge receives its joystick reset button, and Native receives a small virtual-keyboard `r` press because the Native runtime's gamepad path does not define a reset button.

On later installer runs, a valid saved calibration is kept automatically. The installer repairs missing calibration support if needed, makes sure `arcade-input-remap.service` is active, and does not ask the USB port-locking questions again.

![Controller calibration saved after Player 2 inputs](media/guided-installer-calibration-saved.png)

!!! warning "Calibration grabs and hides the selected input device"
    Do not calibrate using the keyboard you still need to administer the machine. Once the service starts, calibrated devices are grabbed and hidden from games so they do not appear as extra dormant controllers. Use the real cabinet buttons/encoder. Stop `arcade-input-remap.service` if you need the device back; stopping the service restores normal device permissions.

To re-run calibration later, run the helper as root, then restart the service:

```bash
sudo systemctl stop arcade-input-remap.service
sudo python3 /usr/local/lib/creation-station-arcade/controller-calibrate.py 2 /etc/arcade-controller-map.json
sudo systemctl restart arcade-input-remap.service
```

Replace `2` with the number of physical control positions on the cabinet.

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

- Raspberry Pi Chromium installers still expect the `pi` user. The single-game Chromium branch also expects `pi` on x86 because its runtime paths are still hard-coded. The installer stops with a clear message if another user selects one of those flavors.
- The legacy ELF runtime is not installed by this guided installer. Use the manual ELF guides only for the raw Pi-zero-style setup they were designed for.
- The installer cannot flash the OS, physically wire controls, or compile games for you.
- Native support depends on archives built for the correct architecture: `arm64` for 64-bit Pi boards, `x86-64` for PCs.
- USB controller calibration translates cabinet inputs into standard virtual gamepads for up to four players. MakeCode games own their logical button meanings; this is cabinet input alignment, not per-game remapping.
- The virtual-gamepad calibration layer is validated with Linux virtual input devices and Chromium's standard Gamepad API mapping, but it still needs validation on physical cabinet hardware before being treated as production-proven. It requires the Linux `uhid` kernel module, plus `uinput` for Native reset keyboards; the installer loads both automatically where the distribution provides them.
- The Chromium cartridge loader is currently wired for the Raspberry Pi single-game setup. On x86, prefer the adaptive Chromium flavor.
