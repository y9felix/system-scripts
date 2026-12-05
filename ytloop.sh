#!/usr/bin/env bash

DIR="$HOME/.local/share/ytloop"
OUT="$HOME/music"
LINKS="$DIR/links.txt"
FINISHED="$DIR/finished.txt"
FAILED="$DIR/failed.txt"
STATE="$DIR/.state"
ARCHIVE="$DIR/archive.txt"
FIFO=$(mktemp -u)

mkdir -p "$DIR" "$OUT"
mkfifo "$FIFO"

pid=""
trap '[[ -n "$pid" ]] && kill "$pid" 2>/dev/null; rm -f "$FIFO"; exit 130' INT TERM
trap 'rm -f "$FIFO"' EXIT

while grep -q '[^[:space:]]' "$LINKS" 2>/dev/null; do
    url=""
    item=1
    if [[ -s "$STATE" ]]; then
        read -r item url < "$STATE"
        if ! grep -Fxq "$url" "$LINKS"; then
            url=""
            item=1
        fi
    fi

    if [[ -z "$url" ]]; then
        url=$(grep '[^[:space:]]' "$LINKS" | shuf -n 1)
        item=1
        printf '%s %s\n' "$item" "$url" > "$STATE"
    fi

    retries=0
    while true; do
        rate_limited=0
        PYTHONUNBUFFERED=1 yt-dlp --newline \
            --download-archive "$ARCHIVE" \
            --sleep-requests 1 \
            --extractor-retries 5 \
            -x --audio-format mp3 --audio-quality 0 \
            --embed-metadata --embed-thumbnail \
            --playlist-start "$item" \
            -o "$OUT/%(uploader)s/%(title)s.%(ext)s" \
            "$url" >"$FIFO" 2>&1 &
        pid=$!

        while IFS= read -r line; do
            printf '%s\n' "$line"
            if [[ $line =~ \[download\]\ Downloading\ item\ ([0-9]+)\ of ]]; then
                if [[ ${BASH_REMATCH[1]} -ne $item ]]; then
                    item=${BASH_REMATCH[1]}
                    retries=0
                    printf '%s %s\n' "$item" "$url" > "$STATE"
                fi
            fi
            if [[ $line =~ HTTP\ Error\ 403|403\ Forbidden ]]; then
                rate_limited=1
                kill "$pid" 2>/dev/null
                break
            fi
        done <"$FIFO"

        wait "$pid" 2>/dev/null
        status=$?
        pid=""

        if [[ $rate_limited -eq 1 ]]; then
            sleep 1800
            continue
        fi

        if [[ $status -eq 0 ]]; then
            printf '%s\n' "$url" >> "$FINISHED"
            break
        fi

        if [[ $retries -ge 5 ]]; then
            printf '%s\n' "$url" >> "$FAILED"
            break
        fi

        ((retries++))
        sleep 60
    done

    grep -Fxv "$url" "$LINKS" > "$LINKS.tmp" || true
    mv "$LINKS.tmp" "$LINKS"
    rm -f "$STATE"
done
