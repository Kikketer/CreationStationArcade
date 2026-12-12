#!/bin/bash
# launcher.sh — single native MakeCode Arcade kiosk
# Run from the checkout directory. Each game lives in games/<Name>/ with Game + libpxt.so.

set -o pipefail

LOG_FILE="${ARCADE_LOG:-/home/pi/arcade.log}"
export ARCADE_LOG="$LOG_FILE"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RUN_DIR="$SCRIPT_DIR"
GAMES_DIR="$RUN_DIR/games"

_log() {
    local msg="[$(date +'%Y-%m-%d %H:%M:%S')] $*"
    echo "$msg" >> "$LOG_FILE"
    echo "$msg"
}

_log "Launcher starting (RUN_DIR=$RUN_DIR)"

# Determine the active game. Priority: $RUN_DIR/.active-game (written by the
# USB updater for live switches), then SINGLE_GAME_NAME, then ControllerTest
# (the "does this thing work" sanity game), then the first valid directory
# in games/. Re-resolved each loop so a USB swap takes effect on the next
# launch without a reboot.
ACTIVE_FILE="$RUN_DIR/.active-game"
# Written by arcade-disk-load.sh (as root) while a floppy is being read.
LOADING_FILE="${ARCADE_LOADING_FILE:-/tmp/creationstation_disk_loading}"

resolve_game() {
    local name=""
    if [ -f "$ACTIVE_FILE" ]; then
        name="$(head -n1 "$ACTIVE_FILE" | tr -cd 'A-Za-z0-9._-')"
    fi
    [ -n "$name" ] || name="${SINGLE_GAME_NAME:-}"
    if [ -z "$name" ] || [ ! -x "$GAMES_DIR/$name/Game" ] || [ ! -f "$GAMES_DIR/$name/libpxt.so" ]; then
        name="ControllerTest"
    fi
    if [ ! -x "$GAMES_DIR/$name/Game" ] || [ ! -f "$GAMES_DIR/$name/libpxt.so" ]; then
        name=""
        while IFS= read -r -d '' d; do
            if [ -x "$d/Game" ] && [ -f "$d/libpxt.so" ]; then
                name="$(basename "$d")"
                break
            fi
        done < <(find "$GAMES_DIR" -mindepth 1 -maxdepth 1 -type d -print0 2>/dev/null | sort -z)
    fi
    echo "$name"
}

usb_source_present() {
    local key prop value
    key="$(cat "$1" 2>/dev/null)"
    case "$key" in
        usb-serial:*) prop="ID_SERIAL"; value="${key#usb-serial:}" ;;
        fs-uuid:*) prop="ID_FS_UUID"; value="${key#fs-uuid:}" ;;
        *) return 0 ;;  # test/dev fallback keys cannot be verified; leave the game alone
    esac
    [ -n "$value" ] || return 0
    if udevadm info --export-db 2>/dev/null | grep -Fxq "E: $prop=$value"; then
        return 0
    fi
    # USB enumeration can still be settling early in boot. Only pay this delay
    # when the cartridge initially looks absent.
    udevadm settle --timeout=3 >/dev/null 2>&1 || true
    udevadm info --export-db 2>/dev/null | grep -Fxq "E: $prop=$value"
}

# Boot ends every floppy-cartridge session. USB copies are also volatile, but
# they may remain across reboot while the same stick is still inserted; a USB
# copy is dropped here only when the stick was removed while the console was
# off and therefore left no udev remove event. Manual games are never touched.
cleanup_boot_cartridges() {
    local active dir name kind remove_game active_removed=0
    active=""
    [ -f "$ACTIVE_FILE" ] && active="$(head -n1 "$ACTIVE_FILE" | tr -cd 'A-Za-z0-9._-')"
    for dir in "$GAMES_DIR"/*; do
        [ -d "$dir" ] || continue
        kind="$(cat "$dir/.usb-source-kind" 2>/dev/null)"
        remove_game=0
        if [ "$kind" = "floppy" ]; then
            remove_game=1
        elif [ "$kind" = "usb" ] && ! usb_source_present "$dir/.usb-source-device-key"; then
            remove_game=1
        fi
        if [ "$remove_game" = "1" ]; then
            name="$(basename "$dir")"
            _log "$kind cartridge for '$name' is expired at boot; unloading copy"
            rm -rf "$dir"
            [ "$name" = "$active" ] && active_removed=1
        fi
    done
    if [ "$active_removed" = "1" ]; then
        if [ -x "$GAMES_DIR/ControllerTest/Game" ] && [ -f "$GAMES_DIR/ControllerTest/libpxt.so" ]; then
            echo "ControllerTest" > "$ACTIVE_FILE"
        else
            : > "$ACTIVE_FILE"
        fi
    fi
}

cleanup_boot_cartridges

GAME_NAME="$(resolve_game)"
GAME_DIR="$GAMES_DIR/$GAME_NAME"
if [ -z "$GAME_NAME" ] || [ ! -x "$GAME_DIR/Game" ] || [ ! -f "$GAME_DIR/libpxt.so" ]; then
    _log "ERROR: no native game found in $GAMES_DIR/<Name>/Game + libpxt.so"
    _log "Extract a game from the PNG to Desktop compiler into $GAMES_DIR/<Name>/ and re-run the installer."
    sleep 5
    exit 1
fi

export SINGLE_GAME_NAME="$GAME_NAME"
export SDL_VIDEODRIVER=kmsdrm
export SDL_AUDIODRIVER=alsa

# The bundled SDL renderers on ARM KMSDRM boards (vc4/lima/panfrost) work
# best with the OpenGL ES 2.0 driver.  Allow users to override if needed.
if [ -z "${SDL_RENDER_DRIVER:-}" ] && [ "$(uname -m)" = "aarch64" ]; then
    export SDL_RENDER_DRIVER=opengles2
fi

_log "Active game: $GAME_NAME"
_log "SDL_VIDEODRIVER=$SDL_VIDEODRIVER SDL_AUDIODRIVER=$SDL_AUDIODRIVER SDL_RENDER_DRIVER=${SDL_RENDER_DRIVER:-<default>}"

# GPIO reset helper: cabinet button on a ground-adjacent pin -> uinput 'r' key.
# Use the RPi.GPIO helper on Pi, the gpiod helper on boards like La Frite,
# or skip it entirely if neither GPIO library is installed.
if python3 -c "import RPi.GPIO" >/dev/null 2>&1; then
    GPIO_RESET_HELPER="$RUN_DIR/gpio-reset-keyboard.py"
elif python3 -c "import gpiod" >/dev/null 2>&1; then
    GPIO_RESET_HELPER="$RUN_DIR/gpio-reset-keyboard-gpiod.py"
else
    GPIO_RESET_HELPER=""
fi

if [ -n "$GPIO_RESET_HELPER" ]; then
    GPIO_RESET_ARGS=()
    if [ -n "${GPIO_RESET_CHIP:-}" ]; then
        GPIO_RESET_ARGS+=(--chip "$GPIO_RESET_CHIP")
    fi
    if [ -n "${GPIO_RESET_PIN:-}" ]; then
        GPIO_RESET_ARGS+=(--pin "$GPIO_RESET_PIN")
    fi
    if [ "${GPIO_RESET_ACTIVE_HIGH:-0}" != "1" ]; then
        GPIO_RESET_ARGS+=(--active-low)
    fi
    pkill -f "gpio-reset-keyboard" 2>/dev/null || true
    python3 "$GPIO_RESET_HELPER" "${GPIO_RESET_ARGS[@]}" &
    RESET_PID=$!
    trap 'kill "$RESET_PID" 2>/dev/null || true' EXIT
    _log "GPIO reset helper started ($GPIO_RESET_HELPER pin=${GPIO_RESET_PIN:-<default>} args=${GPIO_RESET_ARGS[*]})"
else
    _log "GPIO reset helper skipped (no GPIO library installed)"
fi

# While a floppy is being read, hold off restarting the old game and show a
# loading screen on the console instead.
wait_for_disk_load() {
    [ -f "$LOADING_FILE" ] || return 0
    local pid
    pid="$(head -n1 "$LOADING_FILE" 2>/dev/null | tr -cd '0-9')"
    _log "Reading disk..."
    [ -t 1 ] && printf '\033[2J\033[H\n\n\n    READING DISK'
    while [ -f "$LOADING_FILE" ] && [ -n "$pid" ] && [ -d "/proc/$pid" ]; do
        [ -t 1 ] && printf '.'
        sleep 1
    done
    [ -t 1 ] && printf '\n'
    RETRY=0
}

# Main loop: keep the native game running. The game name is re-resolved
# every iteration so a USB install can switch the active game by updating
# .active-game and killing the running Game — no reboot needed.
MAX_RETRIES="${ARCADE_MAX_RETRIES:-5}"
RETRY=0
LAST_GAME=""
while [ "$RETRY" -lt "$MAX_RETRIES" ]; do
    wait_for_disk_load
    GAME_NAME="$(resolve_game)"
    GAME_DIR="$GAMES_DIR/$GAME_NAME"
    if [ "$GAME_NAME" != "$LAST_GAME" ]; then
        RETRY=0
        LAST_GAME="$GAME_NAME"
    fi
    if [ -z "$GAME_NAME" ] || [ ! -x "$GAME_DIR/Game" ] || [ ! -f "$GAME_DIR/libpxt.so" ]; then
        _log "ERROR: no runnable game found; retrying in 5s"
        sleep 5
        continue
    fi
    # Keep .active-game in sync with what actually resolved, so a deleted
    # game's stale name doesn't linger (e.g. fail-over to ControllerTest).
    if [ "$(head -n1 "$ACTIVE_FILE" 2>/dev/null)" != "$GAME_NAME" ]; then
        echo "$GAME_NAME" > "$ACTIVE_FILE"
    fi
    export SINGLE_GAME_NAME="$GAME_NAME"
    export LD_LIBRARY_PATH="$GAME_DIR"
    _log "Launching $GAME_NAME (native Game)"
    "$RUN_DIR/single-native-launch.sh" "$GAME_DIR" >> "$LOG_FILE" 2>&1
    STATUS=$?
    RETRY=$((RETRY + 1))
    if [ -f "$LOADING_FILE" ]; then
        continue
    fi
    if [ "$RETRY" -lt "$MAX_RETRIES" ]; then
        _log "single-native-launch.sh exited with status $STATUS; restarting in 2s (attempt $RETRY/$MAX_RETRIES)"
        sleep 2
    fi
done
_log "ERROR: $GAME_NAME failed $MAX_RETRIES times; giving up"
exit 1
