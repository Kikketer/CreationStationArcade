# NES Console (Beta)

!!! warning "Beta flavor"
    The NES Console flavor is experimental. The core boot and game-launch path is shared with the native single-game flavor, but the automatic USB-cartridge unload behavior is new and still needs more real-cabinet testing. Expect rough edges.

## What this is / who it's for

The NES Console flavor turns a small 64-bit computer into a cartridge-style game console. There is no game library menu. The intended experience is:

1. Put a compiled game on a USB stick or floppy disk.
2. Plug in the stick, or insert the disk and press reset.
3. The console loads that game.

A **USB stick acts like a temporary cartridge**: removing the stick unloads the copied game and returns the console to its fallback controller-test game. A **floppy disk acts like a session cartridge**: the game is copied onto the console when you press reset and can keep running after the disk is removed, but only until the console is shut down or restarted.

Choose this flavor if you:

- Want the most console-like physical-media experience.
- Want one game at a time with no menu.
- Are comfortable testing beta behavior.
- Have a **64-bit Raspberry Pi** (Pi 3, Pi 4, Pi 5, or Pi Zero 2 W) **or** a 64-bit x86 Linux PC.
- Are building games with the [PNG to Desktop compiler](https://www.makecode.games/compilers/desktop).

!!! note "Native is not the fastest option"
    NES Console uses native MakeCode `Game` programs. They skip Chromium, but they still run the game in the MakeCode VM interpreter. Compiler testing has found native games can be much slower than the same game in Chromium, especially in math-heavy games. Choose this flavor for the appliance-like cartridge experience and lower memory use, not because “native” automatically means faster.

!!! tip "Want the stable native single-game flavor instead?"
    Use [Native Application Single-Game](single-native-arcade.md) if you mainly want one installed native game and do not need the beta volatile-USB cartridge behavior.

## What you'll need

**Hardware**

- A 64-bit Raspberry Pi or 64-bit x86 PC running a Debian/Ubuntu-like Linux.
- A screen, power supply, keyboard for setup, and internet connection.
- A USB gamepad, USB zero-delay encoder, or GPIO-wired controls.
- A USB stick for the main cartridge workflow.
- Optional: a USB floppy drive and floppy disks for the reset-to-load floppy workflow.
- Optional: a momentary reset button wired to GPIO.

**On your regular computer**

- A browser and the [PNG to Desktop compiler](https://www.makecode.games/compilers/desktop).
- Your game exported from MakeCode Arcade as a `.png`.

## The walkthrough

### Step 1 — Compile a game cartridge

1. Open the [PNG to Desktop compiler](https://www.makecode.games/compilers/desktop).
2. Upload your MakeCode Arcade `.png` export.
3. Pick the right architecture:
    - **arm64** for Raspberry Pi and other ARM64 boards.
    - **x86-64** for ordinary desktop Linux PCs.
4. Download the `.tar.gz` file.

The `.tar.gz` file is already compressed and normally much smaller than a floppy disk. In current testing, representative games were roughly **170–220 KB**, so they fit comfortably on a 1.44 MB floppy.

In Chrome or Edge, the compiler can also write the archive directly to removable media with **Write to a USB cartridge**.

### Step 2 — Flash and boot the operating system

For a Raspberry Pi, install **Raspberry Pi OS Lite (64-bit)** using Raspberry Pi Imager. For a PC, install a 64-bit Debian or Ubuntu system.

Boot the machine, log in, and make sure it is online:

```bash
ping -c 3 google.com
```

### Step 3 — Download the beta branch

```bash
sudo apt update && sudo apt install -y git
git clone -b nes-console https://github.com/Kikketer/CreationStationArcade /home/pi/CreationStationArcade
```

!!! note "What this does"
    Downloads the dedicated `nes-console` branch. This branch is intentionally separate so beta cartridge behavior does not break the other arcade flavors.

### Step 4 — Install the console

```bash
cd /home/pi/CreationStationArcade
sudo bash install/single-native-arcade-setup.sh
sudo reboot
```

If you only have the built-in `ControllerTest` game, no `--game` argument is needed. The installer will use the first valid game it finds.

If you manually installed a game folder first, pass its folder name:

```bash
sudo bash install/single-native-arcade-setup.sh --game=MyGame
sudo reboot
```

The installer:

- installs SDL, Mesa, audio, GPIO, and input libraries;
- enables the Pi graphics overlay when needed;
- configures automatic login and the launcher;
- installs the USB insert/remove rules;
- installs the floppy reset loader;
- boots straight into the active game after reboot.

## Using a USB stick as a cartridge

The USB stick only needs the compiler's `.tar.gz` file at its root. Do not extract it.

```text
MyGame-arm64.tar.gz
```

or, for an x86 console:

```text
MyGame.tar.gz
```

Then:

1. Plug the stick into the console.
2. Wait several seconds.
3. The console copies the game locally and starts it without a reboot.
4. Remove the stick.
5. The running copied game stops, the copied files are deleted, and the console falls back to `ControllerTest`.

That removal behavior is what makes the USB stick feel like a temporary cartridge. The physical stick is the source of truth; the console copy is disposable.

If power is off when the stick is removed, there is no removal event for Linux to see. On the next boot, the launcher checks whether the recorded USB source is still present and deletes the stale copy if it is missing.

!!! warning "Beta behavior to test"
    USB removal depends on the stick reporting a stable serial number to Linux. Most ordinary USB storage devices do, but this still needs testing with your exact sticks and cabinet hardware. If a stick does not unload, check `arcade.log` and `journalctl -u 'arcade-usb-remove@*'`.

## Using a floppy disk as a cartridge

A USB floppy drive works differently because Linux does not reliably know when a disk is inserted or ejected.

1. Put the compiler `.tar.gz` at the root of a normal FAT-formatted floppy.
2. Insert the disk into the USB floppy drive.
3. Press the cabinet reset button.
4. The console shows a short loading message, copies the game, and starts it.

Unlike a USB stick game, a floppy-installed game does not unload immediately when the disk is removed. USB floppy drives usually do not give Linux a dependable disk-eject event, so the copied game is allowed to keep running for the rest of that boot. When the console restarts — or is shut down and started again — the floppy copy is unloaded before the launcher chooses a game. If the disk is still inserted after the reboot, press reset to load it again.

A reset press with no disk, the same disk, or no drive acts like a normal game restart.

## Input and multiplayer

USB gamepads and zero-delay encoder boards are read directly by the native `Game` binary.

For GPIO-wired controls, run the installer with `--gpio`:

```bash
sudo bash install/single-native-arcade-setup.sh --gpio
```

The default `/etc/arcade.cfg` map supports up to four players, with player suffixes such as `BTN_UP2`, `BTN_A3`, and `BTN_LEFT4`. See [Native Application Single-Game](single-native-arcade.md) for the detailed GPIO wiring guide.

!!! note "Multiplayer status"
    Games that use MakeCode multiplayer support compile and boot in current smoke tests, but real cabinet multiplayer still needs hardware validation with your exact GPIO/USB controller setup.

## Changing or repairing a game

### Update a game

Build a newer `.tar.gz`, put it on the same stick or disk, and load it again. The console compares source identity and modification time so simply reinserting the exact same media does not cause needless reinstall loops.

### Wrong architecture

A stick containing an x86-64 game will be refused on an ARM64 Pi, and an ARM64 game will be refused on an x86-64 PC. Rebuild the cartridge with the correct compiler architecture.

### Broken or missing game

If no valid game exists, the console falls back to `ControllerTest` when available. Check:

```bash
cat /home/pi/CreationStationArcade/.active-game
ls /home/pi/CreationStationArcade/games
tail -100 /home/pi/arcade.log
```

Useful service logs:

```bash
journalctl -u 'arcade-usb-update@*' --no-pager
journalctl -u 'arcade-usb-remove@*' --no-pager
```

## Building the physical console

The software side is ready for a console-style build, but the physical design is still in progress. Planned additions include printable STL files and build videos.

For now, the practical design direction is:

- expose one USB port as the cartridge slot;
- optionally expose a USB floppy drive as the second cartridge slot;
- wire a small reset button;
- use USB controllers for the simplest build, or GPIO wiring for an integrated control panel;
- use a powered USB hub on weaker Pi models if a floppy drive struggles to spin up.

## Current beta limitations

- Native games can be slower or less stable than the Chromium flavors.
- Startup smoke tests do not prove deep gameplay compatibility.
- USB auto-unload needs testing with real sticks and real cabinet power cycles.
- Floppy games persist only for the current boot because disk ejection is not reliably visible; they are unloaded on the next boot.
- There is no menu and no multi-game library.
- System-update cartridges are a planned idea, not implemented yet.
- The boot process is still Linux underneath; it is minimized and hidden, not truly instant-on bare metal.
