# Creation Station Arcade — NES Console

This branch (`nes-console`) is a **minimal, cartridge-style launcher** for self-contained native MakeCode Arcade `Game` binaries produced by the [PNG to Desktop compiler](https://www.makecode.games/compilers/desktop). Each game carries its own runtime, so a game does not depend on a MakeCode runtime installed on the console.

Do **not** merge this branch into `main` or any other kiosk branch. Each kiosk flavor is standalone.

The `Game` binary is a plain SDL2 executable. It does **not** choose a display backend or renderer for you, so you must configure the runtime environment for your target. The two common setups are below.

## Pick your environment

<details>
<summary>Desktop Linux (x86-64, Debian/Ubuntu with a desktop)</summary>

For testing or playing on a regular PC:

1. In the [PNG to Desktop compiler](https://www.makecode.games/compilers/desktop), upload your MakeCode Arcade PNG export and choose **x86-64**.
2. Download the tar.gz and extract:

   ```bash
   mkdir -p ~/Games/MyGame
   tar xzf MyGame.tar.gz -C ~/Games/MyGame
   chmod +x ~/Games/MyGame/Game
   ```

3. Install SDL2 and Mesa:

   ```bash
   sudo apt update
   sudo apt install -y libsdl2-2.0-0 libgl1-mesa-dri
   ```

4. Run:

   ```bash
   cd ~/Games/MyGame
   ./Game
   ```

   Use `./Game -f` for fullscreen. SDL will use X11 or Wayland automatically with the default OpenGL renderer.

</details>

<details>
<summary>Standalone arcade cabinet (ARM64, e.g., Raspberry Pi, no desktop)</summary>

For a Pi or similar ARM board that boots straight into the game:

- Supported Pi models: Pi 3, Pi 4, Pi 5, and Pi Zero 2 W (all with a 64-bit OS). Original Pi Zero / Pi 1 are not supported because the `Game` binary is `aarch64`.

1. In the [PNG to Desktop compiler](https://www.makecode.games/compilers/desktop), upload your MakeCode Arcade PNG export and choose **arm64**.
2. On the target machine:

   ```bash
   sudo apt update && sudo apt install -y git
   git clone -b nes-console https://github.com/Kikketer/CreationStationArcade /home/pi/CreationStationArcade
   cd /home/pi/CreationStationArcade
   sudo bash install/single-native-arcade-setup.sh --game=YourGame
   sudo reboot
   ```

   The installer handles:
   - Packages: `libsdl2-2.0-0`, `libdrm2`, `libgbm1`, `libudev1`, `libasound2`, `libgl1-mesa-dri`, `libegl1`, `libgles2`, `python3-rpi.gpio`
   - User groups: `video`, `input`, `audio`, `gpio`
   - Pi `vc4-kms-v3d,cma-128` overlay (when a Raspberry Pi is detected)
   - `getty@tty1` autologin and the auto-launch block in `~/.bash_profile`/`~/.profile`
   - Runtime environment: `SDL_VIDEODRIVER=kmsdrm` and `SDL_RENDER_DRIVER=opengles2`

3. After reboot, the cabinet boots straight into `./Game -f` in `games/<YourGame>/`.

If `--game` is omitted, the installer picks the first valid `games/<Name>/` folder.

#### GPIO reset button

A dedicated cabinet reset button is supported out of the box. It triggers the native `Game`'s soft reset (`control.reset`) by injecting the `r` key through a uinput virtual keyboard, so the `Game` process never exits.

Default wiring:

- Connect one side of a momentary normally-open switch to **GPIO 14** (physical pin **8**).
- Connect the other side to **GND** (physical pin **6**, right next to pin 8).

Pin layout for a 2-pin connector:

```
Pin 8   GPIO 14  -> one switch wire
Pin 6   GND      -> other switch wire
```

GPIO 14 is the only header pin left unassigned by the default `/etc/arcade.cfg` button map, so it can never conflict with a player button. It doubles as UART TX, so the serial console must be disabled (the Raspberry Pi OS default).

The same button also reads a USB floppy drive if one is plugged in — see [Floppy disks](#floppy-disks-insert-disk-press-reset).

Because the switch pulls the pin to ground, `launcher.sh` runs `gpio-reset-keyboard.py` with `--active-low`. To use a different ground-adjacent GPIO, set `GPIO_RESET_PIN` in the launcher or before reboot. To use an active-high (3.3 V) button instead, set `GPIO_RESET_ACTIVE_HIGH=1`.

To disable autolaunch for debugging, see `notes.md` or run `./toggle-arcade.sh disable`.

</details>

## Hardware requirements

- 64-bit Raspberry Pi or PC running a 64-bit Debian-based Linux (`arm64` or `x86-64`).
  - For Raspberry Pi, the installer enables the `vc4-kms-v3d` overlay in `/boot/firmware/config.txt` (or `/boot/config.txt`) so KMSDRM has a DRM device.
- SDL2 / GL runtime libraries installed by the installer (`libsdl2-2.0-0`, `libdrm2`, `libgbm1`, `libudev1`, `libasound2`, `libgl1-mesa-dri`, `libegl1`, `libgles2`).
- The arcade user must belong to the `video` group for KMSDRM.

## How it works

- `install/single-native-arcade-setup.sh` installs packages, adds the user to required groups, enables `getty@tty1` autologin, and writes the auto-launch block into `~/.bash_profile` and `~/.profile`.
- On boot, the autologin shell runs `launcher.sh` from the checkout directory (`/home/pi/CreationStationArcade`).
- `launcher.sh` picks `SINGLE_GAME_NAME`, sets `SDL_VIDEODRIVER=kmsdrm`, `SDL_AUDIODRIVER=alsa`, and `SDL_RENDER_DRIVER=opengles2` on `aarch64`, then calls `single-native-launch.sh` in a restart loop.
- `single-native-launch.sh` writes the running `Game` PID to `/tmp/creationstation_current_game.pid` and runs `./Game -f` inside `games/<Name>/`.
- The native `Game` has its own reset path (press `r` / `R` for the menu/reset). We are intentionally **not** running an external GPIO kill script for this first pass.

## Add a game from the PNG to Desktop compiler

1. In the [PNG to Desktop compiler](https://www.makecode.games/compilers/desktop), upload your MakeCode Arcade PNG export and choose the target architecture:
   - `arm64` for Raspberry Pi / ARM arcade cabinets
   - `x86-64` for desktop Linux PCs
2. Download the `SafeName{-arm64}.tar.gz` archive.
3. Extract into `games/<Name>/`:

   ```bash
   cd /home/pi/CreationStationArcade
   mkdir -p games/SafeName
   tar xzf SafeName-arm64.tar.gz -C games/SafeName
   chmod +x games/SafeName/Game
   ```

   The archive contains `Game` and `libpxt.so`; both must stay in `games/SafeName/`.

4. Commit and push the `nes-console` branch (optional, but keeps the source of truth in git).
5. For an arcade cabinet, re-run the installer and reboot:

   ```bash
   cd /home/pi/CreationStationArcade
   sudo bash install/single-native-arcade-setup.sh --game=SafeName
   sudo reboot
   ```

   On a desktop, just run the extracted `Game` binary directly.

## Change the active game

This branch has no menu. There are two ways to switch games:

**USB stick (volatile cartridge):** the installer sets up udev rules so inserting a USB drive containing a game copies it onto the console and starts it. Removing that same USB stick unloads the game again: the running copy is stopped and the copied files are removed. Two ways to get a game on the stick:

- **Just drop the `.tar.gz` on it** — the exact file the [PNG to Desktop compiler](https://www.makecode.games/compilers/desktop) downloads (e.g. `MyGame-arm64.tar.gz`) at the drive root. In Chrome/Edge you can even check "Write to a USB cartridge" on the compiler page and it writes the file straight to the stick for you.
- **Or an extracted `arcade-game/` folder** at the drive root:

  ```
  arcade-game/
    Game         # required — native binary built for the box's architecture
    libpxt.so    # required
    name.txt     # optional — one line, becomes games/<Name>
    arcade.cfg   # optional — copied to /etc/arcade.cfg (GPIO buttons)
  ```

The box extracts the archive, checks for `Game` + `libpxt.so`, names the game from the filename (a `name.txt` inside overrides it), copies it into `games/`, and switches to it without a reboot. Any drive without a game is ignored, and a binary built for the wrong architecture is refused, so a bad stick can't break the box. USB-stick copies are volatile: removing the stick unloads them, and the launcher also drops a stale USB copy at boot if the stick was removed while the console was off. Floppy-disk copies are session-scoped: they may remain after the disk is ejected during the current boot, but they are always unloaded when the console restarts. Manually installed games stay installed. Progress is logged to `arcade.log` and the journal (`journalctl -u 'arcade-usb-update@*'` / `journalctl -u 'arcade-usb-remove@*'`).

**Floppy disk:** see [Floppy disks](#floppy-disks-insert-disk-press-reset) — insert the disk, press reset.

**Manual:** add a new `games/<Name>/` folder and re-run the installer with the new `--game` value, then reboot.

## Floppy disks (insert disk, press reset)

A USB floppy drive works like a cartridge slot: put a disk in and press the cabinet reset button. Unlike USB-stick games, floppy-installed games do not unload immediately when the disk is ejected because floppy drives do not reliably report ejection. Instead, the copied game lasts for the rest of the current boot and is unloaded when the console restarts or shuts down and boots again.

- **New game on the disk:** the screen goes black with `READING DISK...` while the drive reads, then the new game starts.
- **Same game, no disk, or no drive:** a normal soft reset of the current game.

The disk uses the same layout as a USB stick: the compiler's `.tar.gz` at the root of a regular 1.44 MB FAT disk (or an `arcade-game/` folder). A compiled game is usually far smaller than the disk (ControllerTest is ~144 KB). The "Write to a USB cartridge" option on the compiler page works for a floppy too: just pick the floppy drive.

USB floppy drives don't tell the system when a disk is inserted, so a disk is only read when you press reset. On each press, the reset helper runs `/usr/local/sbin/arcade-disk-load.sh` (as root through a `sudoers.d` rule the installer writes). The script finds the drive (udev `ID_TYPE=floppy`), reads only the disk's file list to see whether the game changed, and if so installs it with `arcade-usb-update.sh`, with the same checks as a USB stick. With a drive plugged in, a reset takes about a second longer while the drive spins up.

- To use a specific drive instead of auto-detecting, set `FLOPPY_DEV="/dev/sda"` in `/etc/arcade-usb-update.conf`.
- To turn floppy loading off, set `ARCADE_DISK_LOADER=""` for the launcher.
- USB sticks still load as soon as they're plugged in, and unload when removed. Floppy copies unload at the next boot instead.
- USB floppy drives pull a lot of current when the disk spins up. A Pi 4/5 is fine; on a Pi 3 or Zero 2 W, use a powered USB hub if the drive won't spin.

## Kill or restart the game

- **In-game reset**: the native `Game` handles reset via the `r` / `R` key. Your USB controller's reset mapping depends on its button-to-key configuration.
- **SSH recovery**: log in as an admin user and run:

  ```bash
  sudo pkill -9 -f "games/[^/]+/Game"
  sudo pkill -9 -f launcher.sh
  ```

  Then see `notes.md` for restoring the launcher shell.

## Input strategy

USB gamepads and zero-delay encoders that appear as `/dev/input/js*` or `/dev/input/event*` are handled directly by the native `Game` binary. No Python input bridge is required.

**GPIO buttons:** the `Game` binary also reads `/etc/arcade.cfg` at startup (Linux only). When present, GPIO pins listed there become player buttons — edge-triggered via `/dev/gpiochip*`, so there's no polling overhead. Run the installer with `--gpio` to install the default pin map (`install/arcade.cfg`, same BCM layout as the ELF flavor's `arcade.cfg`), or write your own `/etc/arcade.cfg`:

```bash
sudo bash install/single-native-arcade-setup.sh --game=YourGame --gpio
```

The default pin map supports up to 4 players plus cabinet MENU/RESET/EXIT buttons. Each button is a momentary normally-open switch wired between its pin and any GND pin (all 8 GND header pins are equivalent — pick the closest one):

![Raspberry Pi GPIO pinout — arcade button wiring](gpio-pinout.svg)

On a machine with no config file (or no `/dev/gpiochip*`), GPIO input is simply off — the same `Game` binary runs on a regular computer with keyboard/joystick unchanged. Point `ARCADE_GPIO_CFG` at a different file to override the location.

## Branch safety

- Do **not** merge `nes-console` into `main`.
- Do **not** add a second game menu here. Multi-game selection belongs in a separate branch.
- Keep this branch minimal: only the files required to clone, install, and boot one game.
