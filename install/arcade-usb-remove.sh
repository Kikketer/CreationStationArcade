#!/bin/bash
# arcade-usb-remove.sh — unload a volatile USB-cartridge game when its stick is removed.
# Triggered by arcade-usb-remove@.service from udev. Runs as root.
#
# Only games installed by arcade-usb-update.sh with .usb-source-kind=usb are
# volatile at media-removal time. Floppy installs remain after eject for the
# current boot because USB floppy drives do not reliably report disk ejection;
# launcher.sh expires them at the next boot. Manually installed games are untouched.

set -u

DEV="${1:-}"
KEY_OVERRIDE=""
if [ "$DEV" = "--key" ]; then
    KEY_OVERRIDE="${2:-}"
    DEV=""
fi
CONF="${ARCADE_USB_CONF:-/etc/arcade-usb-update.conf}"
RUN_DIR=""
ARCADE_USER="pi"
ARCADE_USER_HOME=""
[ -f "$CONF" ] && . "$CONF"
ARCADE_USER_HOME="$(getent passwd "$ARCADE_USER" 2>/dev/null | cut -d: -f6)"
[ -n "$ARCADE_USER_HOME" ] || ARCADE_USER_HOME="/home/$ARCADE_USER"
LOG_FILE="${ARCADE_LOG:-$ARCADE_USER_HOME/arcade.log}"
PIDFILE="${ARCADE_GAME_PIDFILE:-/tmp/creationstation_current_game.pid}"

log() {
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] usb-remove: $*"
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] usb-remove: $*" >> "$LOG_FILE" 2>/dev/null || true
}

if [ -z "$DEV" ] && [ -z "$KEY_OVERRIDE" ]; then
    echo "Usage: $0 <block-device|directory>|--key <source-key>" >&2
    exit 2
fi

[ -n "$RUN_DIR" ] && [ -d "$RUN_DIR/games" ] || exit 0
GAMES_DIR="$RUN_DIR/games"
ACTIVE_FILE="$RUN_DIR/.active-game"
ACTIVE_GAME=""
[ -f "$ACTIVE_FILE" ] && ACTIVE_GAME="$(head -n1 "$ACTIVE_FILE" | tr -cd 'A-Za-z0-9._-')"

source_device_key() {
    if [ -b "$DEV" ]; then
        local props serial fsuuid
        props="$(udevadm info --query=property --name="$DEV" 2>/dev/null || true)"
        serial="$(printf '%s\n' "$props" | sed -n 's/^ID_SERIAL=//p' | head -n1)"
        fsuuid="$(printf '%s\n' "$props" | sed -n 's/^ID_FS_UUID=//p' | head -n1)"
        if [ -n "$serial" ]; then
            echo "usb-serial:$serial"
        elif [ -n "$fsuuid" ]; then
            echo "fs-uuid:$fsuuid"
        else
            echo "dev:$DEV"
        fi
    else
        echo "dir:$(stat -c '%d:%i' "$DEV" 2>/dev/null || echo "$DEV")"
    fi
}

if [ -n "$KEY_OVERRIDE" ]; then
    KEY="$KEY_OVERRIDE"
else
    KEY="$(source_device_key)"
fi
MATCHED_ACTIVE=0
MATCHED_ANY=0
for dir in "$GAMES_DIR"/*; do
    [ -d "$dir" ] || continue
    [ "$(cat "$dir/.usb-source-kind" 2>/dev/null)" = "usb" ] || continue
    [ -n "$(cat "$dir/.usb-source-device-key" 2>/dev/null)" ] || continue
    [ "$KEY" = "$(cat "$dir/.usb-source-device-key" 2>/dev/null)" ] || continue
    MATCHED_ANY=1
    [ "$(basename "$dir")" = "$ACTIVE_GAME" ] && MATCHED_ACTIVE=1
done

if [ "$MATCHED_ANY" != "1" ]; then
    log "$DEV does not match an installed USB game; leaving games installed"
    exit 0
fi

if [ "$MATCHED_ACTIVE" = "1" ]; then
    log "USB cartridge for active game '$ACTIVE_GAME' was removed; unloading game"
    GAME_PID=""
    [ -f "$PIDFILE" ] && GAME_PID="$(cat "$PIDFILE" 2>/dev/null || true)"
    if [ -n "$GAME_PID" ] && kill -0 "$GAME_PID" 2>/dev/null; then
        kill "$GAME_PID" 2>/dev/null || true
    fi
else
    log "USB cartridge for inactive game(s) was removed; unloading copied files"
fi

for dir in "$GAMES_DIR"/*; do
    [ -d "$dir" ] || continue
    [ "$(cat "$dir/.usb-source-kind" 2>/dev/null)" = "usb" ] || continue
    [ "$KEY" = "$(cat "$dir/.usb-source-device-key" 2>/dev/null)" ] || continue
    rm -rf "$dir"
done

if [ "$MATCHED_ACTIVE" = "1" ]; then
    if [ -x "$GAMES_DIR/ControllerTest/Game" ] && [ -f "$GAMES_DIR/ControllerTest/libpxt.so" ]; then
        echo "ControllerTest" > "$ACTIVE_FILE"
    else
        : > "$ACTIVE_FILE"
    fi
    chown "$ARCADE_USER:$ARCADE_USER" "$ACTIVE_FILE" 2>/dev/null || true
fi

log "done"
exit 0
