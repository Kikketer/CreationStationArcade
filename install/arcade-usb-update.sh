#!/bin/bash
# arcade-usb-update.sh — install a game from a USB stick and switch to it.
# Triggered by the arcade-usb-update@.service systemd unit via udev when a
# USB filesystem is inserted. Runs as root; no user interaction.
#
# No reboot is needed: the new game is written to games/<Name>/, the active
# game marker ($RUN_DIR/.active-game) is updated immediately, and the currently
# running Game (if any) is killed — launcher.sh restarts with the new game.
# launcher.sh decides at the next boot whether each cartridge copy may remain.
#
# Also used by arcade-disk-load.sh for USB floppy disks (read on reset):
#   arcade-usb-update.sh --check <dev>   only reads the drive's file list and
#                                        exits 0 if it holds a game that isn't
#                                        the one running, 1 otherwise
# <dev> may also be an already-mounted directory (handy for testing).
#
# Source kind: regular USB sticks are volatile cartridge copies (removed again
# when the stick is removed); floppy installs may remain after disk eject during
# the current boot because eject is not reliably visible, but launcher.sh removes
# them at the next boot. arcade-disk-load.sh sets ARCADE_SOURCE_KIND=floppy.
#
# USB format — either of these at the drive root:
#   *.tar.gz        — the archive straight from the PNG to Desktop compiler
#                     (must contain Game + libpxt.so at any depth; an optional
#                     name.txt inside sets the games/<Name>, otherwise the
#                     name comes from the filename)
#   arcade-game/    — an already-extracted folder with Game + libpxt.so
#                     (optional name.txt, arcade.cfg for GPIO buttons)
#
# /etc/arcade-usb-update.conf (written by the installer) provides:
#   RUN_DIR      — checkout directory containing games/
#   ARCADE_USER  — user that owns the games and runs the launcher
#   ARCADE_USER_HOME — optional, defaults to /home/$ARCADE_USER
#
# Freshness: each installed game gets a .usb-source-mtime stamp recording the
# newest mtime seen on the stick, and a .usb-source-id with the source's
# name:size:mtime. If the same game is already installed AND is the active
# game AND the stick isn't newer, the stick is ignored — that also stops the
# boot-loop where a stick left inserted kept triggering reinstalls and reboots.

set -u

CHECK_ONLY=0
if [ "${1:-}" = "--check" ]; then
    CHECK_ONLY=1
    shift
fi
DEV="${1:-}"
CONF="${ARCADE_USB_CONF:-/etc/arcade-usb-update.conf}"
RUN_DIR=""
ARCADE_USER="pi"
ARCADE_USER_HOME=""
[ -f "$CONF" ] && . "$CONF"
ARCADE_USER_HOME="${ARCADE_USER_HOME:-/home/$ARCADE_USER}"

ARCADE_USER_HOME="$(getent passwd "$ARCADE_USER" 2>/dev/null | cut -d: -f6)"
[ -n "$ARCADE_USER_HOME" ] || ARCADE_USER_HOME="/home/$ARCADE_USER"

LOG_FILE="${ARCADE_LOG:-$ARCADE_USER_HOME/arcade.log}"
SOURCE_KIND="${ARCADE_SOURCE_KIND:-usb}"
case "$SOURCE_KIND" in
    usb|floppy) ;;
    *) SOURCE_KIND=usb ;;
esac
MNT=/mnt/arcade-usb
MOUNT_TRIES="${ARCADE_MOUNT_TRIES:-5}"
LOCK_FILE="${ARCADE_LOCK_FILE:-/run/arcade-game-update.lock}"
PIDFILE="${ARCADE_GAME_PIDFILE:-/tmp/creationstation_current_game.pid}"
STAGE="$(mktemp -d)"

log() {
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] usb-update: $*"
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] usb-update: $*" >> "$LOG_FILE" 2>/dev/null || true
}

fail() {
    log "ERROR: $*"
    exit 1
}

if [ -z "$DEV" ]; then
    echo "Usage: $0 [--check] <block-device|directory>" >&2
    exit 2
fi

[ -n "$RUN_DIR" ] && [ -d "$RUN_DIR/games" ] || fail "RUN_DIR not configured (missing $CONF); re-run the installer"
GAMES_DIR="$RUN_DIR/games"

# One update at a time: a USB stick plug-in and a floppy reset press share
# the mount point and the games/ directory.
if touch "$LOCK_FILE" 2>/dev/null; then
    exec 9>>"$LOCK_FILE"
    flock -w 300 9 || log "WARNING: timed out waiting for $LOCK_FILE; continuing"
fi

# In --check mode "nothing to do" exits 1; a normal run just ignores it.
nothing_to_do() {
    log "$*"
    [ "$CHECK_ONLY" = "1" ] && exit 1
    exit 0
}

log "checking $DEV for an arcade game"

MOUNTED=0
if [ -d "$DEV" ]; then
    MNT="$DEV"
else
    mkdir -p "$MNT"
    # The filesystem may need a moment to settle after the udev add event.
    for _ in $(seq "$MOUNT_TRIES"); do
        if mount -o ro "$DEV" "$MNT" 2>/dev/null; then
            MOUNTED=1
            break
        fi
        sleep 1
    done
fi

cleanup() {
    [ "$MOUNTED" = "1" ] && umount "$MNT" 2>/dev/null
    rm -rf "$STAGE"
}
trap cleanup EXIT

if [ "$MOUNTED" != "1" ] && [ ! -d "$DEV" ]; then
    nothing_to_do "could not mount $DEV; ignoring"
fi

ACTIVE_FILE="$RUN_DIR/.active-game"
CURRENT_ACTIVE=""
[ -f "$ACTIVE_FILE" ] && CURRENT_ACTIVE="$(head -n1 "$ACTIVE_FILE" | tr -cd 'A-Za-z0-9._-')"
# Machines installed before .active-game existed carry the name in the profile.
if [ -z "$CURRENT_ACTIVE" ]; then
    CURRENT_ACTIVE="$(grep -oE 'SINGLE_GAME_NAME="[^"]*"' "$ARCADE_USER_HOME/.bash_profile" "$ARCADE_USER_HOME/.profile" 2>/dev/null | head -n1 | cut -d'"' -f2)"
fi

# Identifies the physical/media source well enough to match a later remove
# event. Prefer the USB device serial; fall back to filesystem UUID, the device
# node, or the test directory identity. The exact value only matters as a
# stable pair between install and removal.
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

# Identifies a source on the stick without reading its contents, so a slow
# floppy only has to read its directory to tell whether the game changed.
source_id() {
    if [ -d "$1" ]; then
        echo "arcade-game/:$DIR_MTIME"
    else
        echo "$(basename "$1"):$(stat -c %s "$1"):$(stat -c %Y "$1")"
    fi
}

# Name from the filename: strip .tar.gz and any -arch suffix.
tarball_game_name() {
    basename "$1" .tar.gz | sed -E 's/-(arm64|x86-64|win64|amd64)$//' | tr -cd 'A-Za-z0-9._-'
}

# game_is_current <source-id> <game-name> <source-mtime>: true when the
# active game was installed from this exact source, or has the same name and
# the source isn't newer.
game_is_current() {
    local active_dir="$GAMES_DIR/$CURRENT_ACTIVE"
    [ -n "$CURRENT_ACTIVE" ] && [ -d "$active_dir" ] || return 1
    [ "$(cat "$active_dir/.usb-source-id" 2>/dev/null)" = "$1" ] && return 0
    local installed=0
    [ -f "$active_dir/.usb-source-mtime" ] && installed="$(cat "$active_dir/.usb-source-mtime" 2>/dev/null || echo 0)"
    [ "$CURRENT_ACTIVE" = "$2" ] && [ "$3" -le "${installed:-0}" ]
}

# --- Stage the game from the stick ---
# Newest candidate wins: compare the newest file inside arcade-game/ with the
# mtimes of the .tar.gz files at the drive root and pick the freshest.
GAME_NAME=""
SRC=""
SRC_MTIME=0

DIR_MTIME=0
if [ -d "$MNT/arcade-game" ]; then
    DIR_MTIME="$(find "$MNT/arcade-game" -type f -printf '%T@\n' 2>/dev/null | sort -nr | head -n1 | cut -d. -f1)"
    DIR_MTIME="${DIR_MTIME:-0}"
fi

TARBALL=""
TAR_MTIME=0
NEWEST_TAR="$(find "$MNT" -mindepth 1 -maxdepth 1 -type f -name '*.tar.gz' ! -name '.*' -printf '%T@ %p\n' 2>/dev/null | sort -nr | head -n1)"
if [ -n "$NEWEST_TAR" ]; then
    TAR_MTIME="${NEWEST_TAR%% *}"
    TAR_MTIME="${TAR_MTIME%%.*}"
    TARBALL="${NEWEST_TAR#* }"
fi

if [ "$CHECK_ONLY" = "1" ]; then
    if [ -d "$MNT/arcade-game" ] && [ "$DIR_MTIME" -ge "$TAR_MTIME" ]; then
        CAND="$MNT/arcade-game"
        CAND_MTIME="$DIR_MTIME"
        CAND_NAME=""
        [ -f "$CAND/name.txt" ] && CAND_NAME="$(head -n1 "$CAND/name.txt" | tr -cd 'A-Za-z0-9._-')"
    elif [ -n "$TARBALL" ]; then
        CAND="$TARBALL"
        CAND_MTIME="$TAR_MTIME"
        CAND_NAME="$(tarball_game_name "$TARBALL")"
    else
        nothing_to_do "no arcade-game/ folder or .tar.gz on $DEV"
    fi
    if game_is_current "$(source_id "$CAND")" "${CAND_NAME:-USBGame}" "$CAND_MTIME"; then
        nothing_to_do "$(basename "$CAND") on $DEV is already the active game '$CURRENT_ACTIVE'"
    fi
    log "$DEV has a new game: $(basename "$CAND")"
    exit 0
fi

if [ -d "$MNT/arcade-game" ] && [ "$DIR_MTIME" -ge "$TAR_MTIME" ]; then
    mkdir -p "$STAGE/game"
    cp -a "$MNT/arcade-game/." "$STAGE/game/"
    SRC="$STAGE/game"
    SRC_LABEL="arcade-game/"
    SRC_MTIME="$DIR_MTIME"
    SRC_ID="$(source_id "$MNT/arcade-game")"
elif [ -n "$TARBALL" ]; then
    # Try tarballs newest-first; a bad one falls through to the next.
    while IFS= read -r cand && [ -z "$SRC" ]; do
        [ -n "$cand" ] || continue
        SRC_MTIME="${cand%% *}"
        SRC_MTIME="${SRC_MTIME%%.*}"
        TARBALL="${cand#* }"
        SRC_LABEL="$(basename "$TARBALL")"
        # Validate BEFORE extracting: the archive must list Game and libpxt.so
        # somewhere inside, and must not contain absolute paths or ../
        # traversal entries. A random tarball fails here without touching disk.
        LISTING="$(tar tzf "$TARBALL" 2>/dev/null || true)"
        if [ -z "$LISTING" ]; then
            log "found $SRC_LABEL but it is not a readable tar.gz; trying next"
            continue
        fi
        if echo "$LISTING" | grep -qE '^(/|\.\./)|/\.\./'; then
            log "found $SRC_LABEL but it contains unsafe paths (absolute or ../); trying next"
            continue
        fi
        if ! echo "$LISTING" | grep -qE '(^|/)Game$' || ! echo "$LISTING" | grep -qE '(^|/)libpxt\.so$'; then
            log "found $SRC_LABEL but it has no Game + libpxt.so inside; trying next"
            continue
        fi
        mkdir -p "$STAGE/tar"
        if ! tar xzf "$TARBALL" -C "$STAGE/tar" 2>/dev/null; then
            log "found $SRC_LABEL but could not extract it; trying next"
            rm -rf "$STAGE/tar"
            continue
        fi
        # Locate the dir holding Game + libpxt.so (archive may nest them).
        SRC="$(dirname "$(find "$STAGE/tar" -name Game -type f | head -n1)" 2>/dev/null)"
        [ -f "$SRC/Game" ] && [ -f "$SRC/libpxt.so" ] || SRC=""
        GAME_NAME="$(tarball_game_name "$TARBALL")"
        SRC_ID="$(source_id "$TARBALL")"
    done < <(find "$MNT" -mindepth 1 -maxdepth 1 -type f -name '*.tar.gz' ! -name '.*' -printf '%T@ %p\n' 2>/dev/null | sort -nr)
fi

if [ -z "$SRC" ]; then
    nothing_to_do "no arcade-game/ folder or .tar.gz with Game + libpxt.so on $DEV; ignoring"
fi

log "found game source: $SRC_LABEL"

# Sanity: Game and libpxt.so must be real ELF binaries, not just files that
# happen to have the right names.
is_elf() {
    [ "$(head -c4 "$1" 2>/dev/null | od -An -tx1 | tr -d ' ')" = "7f454c46" ]
}
if ! is_elf "$SRC/Game" || ! is_elf "$SRC/libpxt.so"; then
    log "Game or libpxt.so is not an ELF binary; ignoring"
    exit 0
fi

# name.txt inside the game folder overrides the filename-derived name.
if [ -f "$SRC/name.txt" ]; then
    OVERRIDE="$(head -n1 "$SRC/name.txt" | tr -cd 'A-Za-z0-9._-')"
    [ -n "$OVERRIDE" ] && GAME_NAME="$OVERRIDE"
fi
[ -n "$GAME_NAME" ] || GAME_NAME="USBGame"

# Architecture check: refuse a binary that can't run here.
if command -v file >/dev/null 2>&1; then
    MACHINE="$(uname -m)"
    DESC="$(file -b "$SRC/Game" 2>/dev/null || true)"
    case "$MACHINE" in
        aarch64|arm64) PAT="aarch64|ARM aarch64|ARM64" ;;
        x86_64|amd64)  PAT="x86-64" ;;
        *)             PAT="" ;;
    esac
    if [ -n "$PAT" ] && ! echo "$DESC" | grep -qiE "$PAT"; then
        fail "Game binary is not built for $MACHINE ($DESC); keeping current game"
    fi
fi

SRC_MTIME="${SRC_MTIME:-0}"
DEST="$GAMES_DIR/$GAME_NAME"

# Skip when the stick carries the same game we already installed, it isn't
# newer than what we have, and it's the game currently running. Stops the
# reboot-loop when a stick is left inserted.
if game_is_current "$SRC_ID" "$GAME_NAME" "$SRC_MTIME"; then
    log "'$GAME_NAME' from $SRC_LABEL is already installed and active; ignoring"
    exit 0
fi

log "installing '$GAME_NAME' from $DEV into $GAMES_DIR"

# Stage the new game dir, then swap it into place so a running Game never
# sees a half-copied folder.
FINAL="$STAGE/final"
mkdir -p "$FINAL"
cp -a "$SRC/Game" "$SRC/libpxt.so" "$FINAL/"
chmod +x "$FINAL/Game"
# Copy any extra assets the game ships (data files, etc.) alongside the binary.
find "$SRC" -mindepth 1 -maxdepth 1 ! -name Game ! -name libpxt.so ! -name name.txt ! -name arcade.cfg \
    ! -name '.*' -exec cp -a {} "$FINAL/" \; 2>/dev/null || true
echo "$SRC_MTIME" > "$FINAL/.usb-source-mtime"
echo "$SRC_ID" > "$FINAL/.usb-source-id"
echo "$SOURCE_KIND" > "$FINAL/.usb-source-kind"
source_device_key > "$FINAL/.usb-source-device-key"

rm -rf "$DEST.old"
[ -d "$DEST" ] && mv "$DEST" "$DEST.old"
mv "$FINAL" "$DEST"
rm -rf "$DEST.old"

# Drop any other installed games so a stale folder can't become the
# fallback pick. ControllerTest stays — it's the "does this thing work"
# sanity game.
find "$GAMES_DIR" -mindepth 1 -maxdepth 1 -type d ! -name "$GAME_NAME" ! -name ControllerTest -exec rm -rf {} +

chown -R "$ARCADE_USER:$ARCADE_USER" "$DEST" 2>/dev/null || true

# Optional GPIO button config on the stick.
if [ -f "$SRC/arcade.cfg" ]; then
    if [ -f /etc/arcade.cfg ] && ! cmp -s "$SRC/arcade.cfg" /etc/arcade.cfg; then
        cp /etc/arcade.cfg "/etc/arcade.cfg.bak.$(date +%s)"
    fi
    cp "$SRC/arcade.cfg" /etc/arcade.cfg
    chmod 644 /etc/arcade.cfg
    log "installed arcade.cfg from USB"
fi

# Point the launcher at the new game: rewrite SINGLE_GAME_NAME in the existing
# launcher block, or append the block if the profile was never set up.
set_game_name() {
    local file="$1"
    if [ ! -f "$file" ]; then
        touch "$file"
        chown "$ARCADE_USER:$ARCADE_USER" "$file" 2>/dev/null || true
    fi
    if grep -q "single-native-arcade launcher" "$file" 2>/dev/null; then
        local tmp
        tmp="$(mktemp)"
        while IFS= read -r line || [ -n "$line" ]; do
            if [[ "$line" =~ ^([[:space:]]*#?[[:space:]]*export[[:space:]]+)SINGLE_GAME_NAME=\"[^\"]*\"[[:space:]]*$ ]]; then
                echo "${BASH_REMATCH[1]}SINGLE_GAME_NAME=\"$GAME_NAME\""
            else
                echo "$line"
            fi
        done < "$file" > "$tmp"
        cat "$tmp" > "$file"
        rm -f "$tmp"
    else
        {
            echo ""
            echo "# single-native-arcade launcher"
            echo "if [ \"\$(tty)\" = \"/dev/tty1\" ]; then"
            echo "  export SINGLE_GAME_NAME=\"$GAME_NAME\""
            echo "  cd \"$RUN_DIR\" || exit 1"
            echo "  exec bash \"$RUN_DIR/launcher.sh\""
            echo "fi"
        } >> "$file"
    fi
}

set_game_name "$ARCADE_USER_HOME/.bash_profile"
set_game_name "$ARCADE_USER_HOME/.profile"

# Point the live launcher at the new game too. launcher.sh re-reads
# .active-game each loop, so killing the running Game swaps us over
# without a reboot (and the profiles above keep it across real reboots).
echo "$GAME_NAME" > "$ACTIVE_FILE"
chown "$ARCADE_USER:$ARCADE_USER" "$ACTIVE_FILE" 2>/dev/null || true

sync

GAME_PID=""
[ -f "$PIDFILE" ] && GAME_PID="$(cat "$PIDFILE" 2>/dev/null || true)"
if [ -n "$GAME_PID" ] && kill -0 "$GAME_PID" 2>/dev/null; then
    log "switching live: killing running Game (pid $GAME_PID); launcher will restart '$GAME_NAME'"
    kill "$GAME_PID" 2>/dev/null || true
else
    log "no running Game found; '$GAME_NAME' starts on next launch"
fi
log "done; active game is now '$GAME_NAME'"
