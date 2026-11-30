#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATE_DIR="$ROOT_DIR/.build/minecraft-content-log"
BUNDLE_ID="com.mojang.minecraftpe"
LOG_DIR="Documents/games/com.mojang/logs"
OPTIONS="Documents/games/com.mojang/minecraftpe/options.txt"

usage() {
    cat <<USAGE
Usage: scripts/minecraft-content-log.sh <command> [file]

Reads Minecraft Bedrock's Content Log from the connected iPhone over USB
(afcclient / House Arrest). Requires Settings > Creator > "Enable Content
Log File" to be on in Minecraft; the game only flushes that setting to disk
when it is backgrounded or restarted.

Commands:
  status        Is file logging enabled, which log files exist, how big
  list          List log file names (oldest to newest)
  show [file]   Print a log file (default: newest)
  errors [file] Print only [warn]/[error] lines (format: HH:MM:SS[Category][level]-text)
  mark          Remember the newest file's current size as a baseline
  since         Print what was appended after the last 'mark' (new file => all)

Set CONTENT_LOG_QUIET=1 to drop [verbose] and blank lines from show/since.
Minecraft writes the file in chunks (32 KB seen), so very recent lines may lag.

CI use (after a failed device run):
  CONTENT_LOG_FAIL_SOFT=1  A missing setting, an empty log directory or a
                           disconnected device prints one line and exits 0, so
                           capturing the log never fails or masks the job.
  CONTENT_LOG_SAVE_DIR=D   Copy each log it reads into D and print the path, so
                           the workflow can upload it as an artifact.

The script reads, it never writes or deletes on the device. afcclient targets
whichever single iPhone is attached, exactly as minecraft-cleanup.sh does; the
workflow's DEVICE_ID is an Xcode UDID and is not passed as afcclient's --udid.
USAGE
}

afc() { afcclient --documents "$BUNDLE_ID" -- "$@"; }

# CI captures this log after a failed scenario, where an absent setting or an
# empty log directory is normal. With CONTENT_LOG_FAIL_SOFT=1 those paths print
# one line and exit 0, so the step cannot fail the job or hide the real failure.
soft_fail() {
    if [[ "${CONTENT_LOG_FAIL_SOFT:-0}" == 1 ]]; then
        echo "content log unavailable: $1"
        exit 0
    fi
    echo "error: $1" >&2
    exit 1
}

# Keeps the fetched log for an artifact upload when CONTENT_LOG_SAVE_DIR is set.
save_copy() {
    local src="$1" name="$2"
    [[ -n "${CONTENT_LOG_SAVE_DIR:-}" ]] || return 0
    mkdir -p "$CONTENT_LOG_SAVE_DIR"
    cp "$src" "$CONTENT_LOG_SAVE_DIR/$name"
    echo "saved: $CONTENT_LOG_SAVE_DIR/$name"
}

# Log names sort chronologically because they embed a timestamp.
# Fails (nonzero, with afcclient's message) if the listing itself fails, so a
# disconnected device is distinguishable from an empty log directory.
log_names() {
    local listing
    listing="$(afc ls "$LOG_DIR")" || return 1
    printf '%s\n' "$listing" | grep '^ContentLog.*\.txt$' | sort || true
}

newest() {
    local n
    n="$(log_names)" || exit 1
    n="$(printf '%s\n' "$n" | tail -1)"
    [[ -n "$n" ]] || { echo "error: no ContentLog files on device (see 'status')" >&2; exit 1; }
    echo "$n"
}

# Downloads a log to a temp file and prints the local path.
fetch() {
    local tmp
    tmp="$(mktemp -d)/log.txt"
    # afcclient exits 0 for a missing remote file, so also require the local file.
    if ! afc get "$LOG_DIR/$1" "$tmp" >/dev/null || [[ ! -f "$tmp" ]]; then
        rm -rf "$(dirname "$tmp")"
        echo "error: failed to download $1" >&2
        return 1
    fi
    echo "$tmp"
}

# Optionally strips the high-volume [verbose] lines (mostly [Sound]) and blanks.
filter() { if [[ "${CONTENT_LOG_QUIET:-0}" == 1 ]]; then grep -v -e '\]\[verbose\]' -e '^$' || true; else cat; fi; }

size_of() { wc -c <"$1" | tr -d ' '; }

cmd="${1:-}"; shift || true
command -v afcclient >/dev/null || soft_fail "afcclient not on PATH (brew install libimobiledevice)"

case "$cmd" in
    status)
        tmp="$(mktemp -d)/options.txt"
        if afc get "$OPTIONS" "$tmp" >/dev/null 2>&1; then
            grep -E '^content_log' "$tmp" || true
            grep -q '^content_log_file:1' "$tmp" || echo "WARNING: content_log_file is not 1. Enable it in Minecraft, then background/restart the app."
        else
            echo "error: cannot read options.txt (device locked/disconnected, or Minecraft not installed?)" >&2
        fi
        rm -f "$tmp"
        echo "log files:"; log_names | sed 's/^/  /'
        ;;
    list) log_names ;;
    show)
        f="${1:-$(newest)}"; tmp="$(fetch "$f")" || exit 1; filter <"$tmp"; rm -f "$tmp" ;;
    errors)
        names="$(log_names)" || soft_fail "cannot list $LOG_DIR (device locked, disconnected, or Minecraft not installed)"
        f="${1:-$(printf '%s\n' "$names" | tail -1)}"
        [[ -n "$f" ]] || soft_fail "no ContentLog files on device (enable Settings > Creator > Enable Content Log File, then restart Minecraft)"
        tmp="$(fetch "$f")" || soft_fail "failed to download $f"
        echo "== content log: $f, device ${DEVICE_ID:-unspecified} =="
        save_copy "$tmp" "$f"
        grep -iE '\]\[(warn|warning|error)\]' "$tmp" || echo "(no [warn]/[error] lines in $f)"
        rm -f "$tmp"
        ;;
    mark)
        f="$(newest)"; tmp="$(fetch "$f")" || exit 1; mkdir -p "$STATE_DIR"
        printf '%s %s\n' "$f" "$(size_of "$tmp")" >"$STATE_DIR/mark"
        echo "marked $f at $(size_of "$tmp") bytes"; rm -f "$tmp" ;;
    since)
        f="$(newest)"; tmp="$(fetch "$f")" || exit 1; off=0
        if [[ -f "$STATE_DIR/mark" ]]; then
            read -r mf moff <"$STATE_DIR/mark"
            [[ "$mf" == "$f" ]] && off="$moff"
        fi
        tail -c +"$((off + 1))" "$tmp" | filter; rm -f "$tmp" ;;
    -h|--help|help|"") usage ;;
    *) usage >&2; exit 2 ;;
esac
