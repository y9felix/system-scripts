# system-scripts

A collection of lightweight, minimalist shell utilities for Linux desktops.

## Utilities

### `cstyle`
An automated C99 mechanical style and layout linter enforcing strict suckless/K&R formatting standards:
- 8-space tabs for indentation, spaces for mid-line alignment
- No trailing whitespace, single newline EOF
- Variable declarations ordered reverse-pyramid / types grouped
- Proper placement of braces, control statements, pointer asterisks, and operators
- Enforces minimal scope and clean modern C conventions

### `mpv-now`
Prints the path of the track mpv is currently playing and copies the file itself to the Wayland clipboard (`text/uri-list`), so it can be pasted into file managers and chat clients.

### `playlist-sort`
An interactive folder-based music playlist generator:
- Scans music collections and folders
- Interactively or randomly selects tracks
- Leverages `m3u8gen` to generate clean extended `#EXTM3U` playlists

### `ytloop.sh`
A robust batch audio downloader queue for `yt-dlp`:
- Queue-based background downloading from a list of links
- Rate-limit aware with jittered backoff to prevent throttling
- Resilient checkpointing tracking completed and failed URLs

## Requirements

- `bash`
- `python3` and `wl-copy` (for `mpv-now`)
- `gawk` (for `cstyle`)
- `yt-dlp` (for `ytloop.sh`)
- `m3u8gen` (optional, for `playlist-sort`)

## Installation

```sh
make install
```

By default, scripts install to `~/.local/bin`. Override with `PREFIX=/usr/local` if installing system-wide.

## License

MIT License.
