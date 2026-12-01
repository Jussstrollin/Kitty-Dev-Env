#!/bin/bash
set -u

LogPath=$1

if ! command -v bat &> /dev/null; then
    echo "This script uses bat, Install it first | or edit it to make whatever u want."
    exit 1
fi

if [[ -z "$LogPath" ]]; then
    echo "Usage : ./Watch_Log.sh <Path/To/Log/File>"
    exit 2
fi

# Resolve relative path to absolute
[[ "$LogPath" == /* ]] || LogPath="$PWD/$LogPath"
LogPath=$(realpath -m -- "$LogPath")

# The log file does not need to exist yet : wait for it to appear
while [[ ! -f "$LogPath" ]]; do
    echo "Waiting for $LogPath to appear..."
    sleep 2
done

# Temp file keeps the original extension so bat can highlight correctly
ext="${LogPath##*.}"
tmp=$(mktemp --suffix=".$ext") || exit 1
trap 'rm -f "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

# Fingerprint = file size + sha256 of the last 1MiB (bounded cost on huge logs)
fingerprint() {
   local size
   size=$(stat -c %s "$LogPath" 2>/dev/null) || return 1
   printf '%s ' "$size"
   tail -c 1048576 "$LogPath" 2>/dev/null | sha256sum | cut -d' ' -f1
}

file_size() {
   stat -c %s "$LogPath" 2>/dev/null || echo 0
}

CHUNK=262144  # bytes of history to show on startup (256 KiB)

echo "Watching $LogPath.."

# Show the tail of the file once, then stream only new bytes
tail -c "$CHUNK" "$LogPath" > "$tmp" 2>/dev/null
[[ -s "$tmp" ]] && bat --pager=none "$tmp"
offset=$(file_size)

previous_fp=$(fingerprint)
current_interval=1
max_interval=3

while true; do
    sleep "$current_interval"

    [[ -f "$LogPath" ]] || continue

    current_fp=$(fingerprint) || continue

    if [ "$current_fp" != "$previous_fp" ]; then
        size="${current_fp%% *}"

        if (( size < offset )); then
            printf '\n\033[33m--- log truncated or rotated, restarting stream ---\033[0m\n'
            offset=0
        fi

        if (( size > offset )); then
            tail -c "+$((offset + 1))" "$LogPath" > "$tmp" 2>/dev/null
            [[ -s "$tmp" ]] && bat --pager=none "$tmp"
        fi

        offset=$size
        previous_fp=$current_fp
        current_interval=1  # Poll fast after activity
    else
        # No change, back off a little (max 3s for logs)
        if [ "$current_interval" -lt "$max_interval" ]; then
            current_interval=$((current_interval + 1))
        fi
    fi
done
