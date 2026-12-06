# Chromium Single-Game (Cartridge Console)

## What this is / who it's for

This is the **dedicated one-game Chromium** flavor. It boots straight into one MakeCode Arcade game, never shows a menu, and the cabinet reset button restarts that game.

Its special trick is **cartridge loading** on a Raspberry Pi: put a compiled game on a USB floppy disk (or a specially configured USB stick), press reset, and the cabinet loads that game as the new active cartridge. The loaded game stays active across reboots.

It's the best choice if you:

- Have a **Raspberry Pi 5** and want a console-like, one-cartridge-at-a-time cabinet.
- Want full MakeCode Arcade simulator capability, including extensions.
- Want players to swap whole games with physical media instead of using a menu.

!!! tip "Just want one game today, but maybe more later?"
    Use the [Chromium Kiosk (Adaptive Menu)](chromium-kiosk.md) flavor instead. It now direct-boots automatically when exactly one game is installed and turns into a menu when a second game is added. This single-game flavor is for the stricter cartridge-console experience.

## What you'll need

- A **Raspberry Pi 5** for the full cartridge-loading setup.
- Raspberry Pi OS Lite, Debian, or Ubuntu already installed.
- A user named **`pi`** — this branch still has hard-coded Pi paths.
- A USB gamepad, USB zero-delay encoder, or GPIO-wired controls.
- A reset button wired between **GPIO 4** and ground for cartridge loading and instant restart.
- A USB floppy drive and floppy disks for the intended cartridge setup.
- An internet connection during setup.

A regular x86 PC can run the basic single-game launcher, but the reset-triggered cartridge loader is currently a Raspberry Pi setup. For x86 cabinets, prefer the adaptive Chromium flavor.

## Install it

The easiest path is the guided installer. Log in as `pi` and run:

```bash
curl -fsSL https://raw.githubusercontent.com/Kikketer/CreationStationArcade/main/install.sh | bash
```

Do **not** put `sudo` before it. Choose:

1. **Chromium** when asked for the engine.
2. **One dedicated game** when asked for the cabinet style.
3. Your control type.
4. The initial game.

Reboot when the installer finishes. The cabinet should boot straight into the selected game.

??? note "Manual Raspberry Pi installation"
    The guided installer is the supported path. If you need to inspect or run the branch installer yourself:

    ```bash
    sudo apt update && sudo apt install -y git
    git clone -b single-game-kiosk https://github.com/Kikketer/CreationStationArcade ~/CreationStationArcade-src
    bash ~/CreationStationArcade-src/install/kiosk-setup.sh --single-game --game=AndyPaddleTheRiver
    ```

    Add `--gpio-controllers` if player controls are wired to GPIO. Replace `AndyPaddleTheRiver` with one of the `.js` game names in the branch's `games/` folder.

## Load a game from USB media

### Step 1 — Compile the game

1. Export your game from the MakeCode Arcade editor as a `.png`.
2. Upload that PNG to the [PNG to JavaScript compiler](https://www.makecode.games/compilers).
3. Download the compiled `.js` file.

For floppy disks, gzip the file first so more games fit:

```bash
gzip -k MyGame.js
```

That creates `MyGame.js.gz`. A 1.44 MB floppy can usually hold a compressed MakeCode game of roughly 3 MB.

### Step 2 — Put it on the disk

Either of these layouts works:

```text
MyGame.js              or             arcade-games/
MyGame.png  (optional)                    MyGame.js
MyGame.gif  (optional)                    MyGame.png
MyGame.json (optional)                    MyGame.json
```

The `.png`/`.gif` cover and `.json` metadata are optional sidecars with the same base filename. If several games are present, the newest `.js` or `.js.gz` file wins.

### Step 3 — Insert it and press reset

USB floppy drives do **not** tell Linux when a disk was inserted, so the cabinet does not continuously scan the drive. Instead:

1. Insert the disk.
2. Press the cabinet reset button.
3. The screen shows **READING DISK** while the game is copied.
4. The new game launches.

Behind the scenes, the loader:

- checks whether the disk contains a different or newer game;
- validates that the file really looks like a compiled MakeCode game;
- copies it into `~/arcade-games` on the cabinet;
- records it in `~/arcade-games/.active-game`;
- launches it instead of the previous game.

The active cartridge persists across reboots. Pressing reset with no disk, an unreadable disk, or the same game is just a normal game restart.

### Updating the same game

Build the game again, replace the file on the disk, insert it, and press reset. The loader compares file identity and modification time so re-inserting the exact same disk does not reinstall it, but a newer build does.

### Using a regular USB stick instead of a floppy

USB floppy drives are auto-detected as cartridge drives. Ordinary USB sticks are not, because the loader cannot reliably tell which removable device is meant to be the cartridge drive.

Advanced setups can pin one physical stick in `/etc/arcade-usb-update.conf`:

```bash
FLOPPY_DEV="/dev/disk/by-id/usb-your-stick-id"
```

Use the stable partition name from `ls -l /dev/disk/by-id/` — usually the entry ending in `-part1` when the stick is partitioned. After that, the stick is read the same way as a floppy: insert it, then press reset. This is optional; the normal supported cartridge path is a USB floppy drive.

## Reset button behavior

On the Raspberry Pi cartridge setup, wire the reset button between **GPIO 4** and ground. Pressing it:

1. Checks for a new cartridge.
2. Restarts controller support.
3. Syncs any branch updates in the background.
4. Loads the new cartridge, or restarts the current game if no new cartridge is present.

## If something goes wrong

### The disk is ignored

Check the arcade log:

```bash
tail -50 ~/arcade.log
```

Look for `disk-load:` and `usb-update:` lines. Common causes are:

- no `.js` or `.js.gz` file at the disk root or inside `arcade-games/`;
- the file is too small or is not really a compiled MakeCode game;
- the same game is already active;
- a regular USB stick is being used without the `FLOPPY_DEV` pin;
- the reset button is not wired to GPIO 4 or the monitor service is not running.

Check the reset monitor with:

```bash
sudo systemctl status gpio-monitor-single-game
```

### The game does not boot

Confirm which cartridge is active:

```bash
cat ~/arcade-games/.active-game
ls ~/arcade-games
```

The active name should have a matching `.js` file. A keyboard and second virtual terminal (`Ctrl+Alt+F2`) are useful for this kind of repair.

### I want a menu instead

Use the [Chromium Kiosk (Adaptive Menu)](chromium-kiosk.md) flavor. You do not need to decide how many games it will eventually hold: one game direct-boots, and adding a second game enables the menu automatically.
