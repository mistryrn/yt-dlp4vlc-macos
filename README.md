# yt-dlp4vlc-macos

Watch YouTube videos in VLC on macOS by pasting a link into **Open Network**. This is a small VLC Lua *playlist script* that hands the URL to [yt-dlp](https://github.com/yt-dlp/yt-dlp), which resolves the real stream so VLC can play it. No browser, no downloading, no separate app.

It is a macOS adaptation of [FalloNero/yt-dlp4vlc](https://github.com/FalloNero/yt-dlp4vlc), which implements the same idea for Windows. See [Acknowledgements](#acknowledgements).

> Note: yt-dlp supports [hundreds of sites](https://github.com/yt-dlp/yt-dlp/blob/master/supportedsites.md), but this script only activates for YouTube by default. Widening that is a one-line change (see [How it works](#how-it-works)).

## Requirements

- **VLC**, the official build from [videolan.org](https://www.videolan.org/). Do not use the Mac App Store version: it runs sandboxed and is blocked from launching external programs like yt-dlp.
- **yt-dlp**, installed via Homebrew or as a standalone binary (see below). The standalone binary also works on older, unsupported macOS where Homebrew no longer does.
- **ffmpeg is not required.** This script only asks yt-dlp for stream URLs; VLC handles playback and combines the separate audio and video streams itself. (ffmpeg is only needed if you also want yt-dlp to download and merge files, which is outside what this script does.)

## Installation

### 1. Install yt-dlp

**Option A: Homebrew** (simplest, if Homebrew works on your version of macOS):

```bash
brew install yt-dlp
```

**Option B: Standalone binary** (no Homebrew, and works on older/unsupported macOS):

```bash
sudo mkdir -p /usr/local/bin
sudo curl -L https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos -o /usr/local/bin/yt-dlp
sudo chmod a+rx /usr/local/bin/yt-dlp
```

`yt-dlp_macos` is a universal (Intel and Apple Silicon) binary that runs on macOS 10.15 and later. Downloading with `curl` rather than a browser avoids the macOS Gatekeeper quarantine flag, so the binary runs without being blocked. Confirm it works:

```bash
/usr/local/bin/yt-dlp --version
```

> If macOS still blocks it ("cannot be opened", or the process is killed), clear the quarantine attribute and, on Apple Silicon, ad-hoc sign it:
> ```bash
> sudo xattr -dr com.apple.quarantine /usr/local/bin/yt-dlp
> sudo codesign -s - /usr/local/bin/yt-dlp
> ```

The script searches for yt-dlp at `/opt/homebrew/bin`, `/usr/local/bin`, and `/opt/local/bin`. Both options above land in one of those, so no editing is needed. If you install it elsewhere, run `which yt-dlp` and add that path to the top of `yt_dlp_candidates` in `youtube.lua`. The absolute path matters because VLC does not inherit your Terminal's `PATH`.

### 2. Install the script

Copy `youtube.lua` into VLC's per-user Lua playlist folder, creating it if it does not exist:

```bash
mkdir -p ~/Library/Application\ Support/org.videolan.vlc/lua/playlist
cp youtube.lua ~/Library/Application\ Support/org.videolan.vlc/lua/playlist/
```

Then **restart VLC**.

VLC ships with its own `youtube.lua`. The per-user copy above normally takes precedence, so try it first. If the built-in one still intercepts and fails, replace the bundled copy as well (back it up first, and note that it is overwritten on VLC updates):

```bash
cp /Applications/VLC.app/Contents/MacOS/share/lua/playlist/youtube.lua ~/youtube.lua.bak
cp ~/Library/Application\ Support/org.videolan.vlc/lua/playlist/youtube.lua \
   /Applications/VLC.app/Contents/MacOS/share/lua/playlist/youtube.lua
```

## Usage

1. Open VLC.
2. Go to **File → Open Network…**.
3. Paste a YouTube URL and click **Open**.

VLC calls yt-dlp, resolves the stream, and starts playback. Because the standalone yt-dlp binary takes a moment to start up, expect a brief pause before playback begins.

Standard videos, `youtu.be` short links, Shorts, and live URLs all work, for example:

```
https://www.youtube.com/watch?v=dQw4w9WgXcQ
https://youtu.be/dQw4w9WgXcQ
```

### Forcing a maximum quality

Append a `quality=` parameter to cap the resolution. The value is treated as a maximum height:

```
https://www.youtube.com/watch?v=dQw4w9WgXcQ&quality=1080
https://youtu.be/dQw4w9WgXcQ?quality=720
```

This is a custom parameter handled by the script and is stripped before the URL reaches yt-dlp. Without it, the script requests the best available quality.

## Configuration

Two settings near the top of `youtube.lua`:

- **`yt_dlp_candidates`**: the list of paths searched for yt-dlp. Add your own at the top if `which yt-dlp` reports a location not already listed.
- **`default_format`**: the yt-dlp format selector. The default requests the best separate video and audio streams. If you hit a black screen or codec errors (some VLC builds cannot decode AV1 or VP9), comment out the default and uncomment the H.264/AAC line just below it for maximum compatibility. That alternative tops out around 1080p on YouTube.

## Updating yt-dlp

YouTube changes often, and an out-of-date yt-dlp is the most common cause of breakage. Update it with:

```bash
sudo yt-dlp -U        # standalone binary (sudo because it lives in a root-owned folder)
# or
brew upgrade yt-dlp   # Homebrew install
```

The self-update (`yt-dlp -U`) is especially useful on older macOS, where Homebrew can no longer upgrade packages.

## Troubleshooting

To see what is happening, launch VLC from Terminal so its log, including the script's `[yt-dlp]` messages, prints to the console:

```bash
/Applications/VLC.app/Contents/MacOS/VLC --verbose 2
```

Common issues:

- **Nothing happens, or VLC plays nothing.** Make sure yt-dlp is installed and on one of the searched paths (`yt-dlp --version`). Check the log for `[yt-dlp] yt-dlp not found`.
- **"No stream URL returned."** The video may be private, age-restricted, or region-locked, or yt-dlp may be out of date. Update it (`yt-dlp -U`) and try again.
- **Black screen or no video.** Usually a codec your VLC build cannot decode (often AV1 or VP9). Switch `default_format` to the H.264/AAC selector (see [Configuration](#configuration)).
- **The built-in handler keeps taking over.** Replace the bundled `youtube.lua` as shown in [Installation step 3](#3-install-the-script).
- **macOS blocks yt-dlp.** Clear quarantine and ad-hoc sign it (see [Installation step 1](#1-install-yt-dlp)).
- **You are using the Mac App Store VLC.** Switch to the build from videolan.org; the sandboxed App Store version cannot launch yt-dlp.

## How it works

A VLC playlist script implements two functions. `probe()` returns true for the URLs the script should handle: here, `http` and `https` links whose host matches `youtube.com` or `youtu.be`. `parse()` then runs `yt-dlp -g` to resolve the direct stream URL(s) and returns them to VLC as a playlist item.

When the selected format has separate video and audio streams (the default, for best quality), yt-dlp prints two URLs; the script plays the video URL and attaches the audio using VLC's `:input-slave` option. When a single pre-merged stream is used instead, there is just one URL.

To support more than YouTube, broaden the host match in `probe()`. yt-dlp itself handles hundreds of sites, so anything it supports can be made to work.

## Limitations

- Combining separate audio and video via `:input-slave` works well but can occasionally show sync or seeking quirks on some streams. Switching `default_format` to a single pre-merged format avoids this at the cost of maximum resolution.
- YouTube and yt-dlp change frequently. When playback breaks, update yt-dlp first.
- Provided as-is, primarily as a convenience and a macOS reference. Tested on macOS Ventura with VLC 3.

## Acknowledgements

This is a macOS port of **[FalloNero/yt-dlp4vlc](https://github.com/FalloNero/yt-dlp4vlc)**, which implements the same idea for Windows. The probe/parse structure, the `quality=` parameter, and the overall approach come from that project. The macOS version drops the Windows-specific console-hiding logic, adds yt-dlp path auto-detection, and adjusts the command handling for a POSIX shell. Thanks to FalloNero for the original.

## License

[Unlicense license](LICENSE).
