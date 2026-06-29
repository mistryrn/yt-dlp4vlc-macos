--[[ youtube.lua: VLC playlist script (macOS) to play YouTube URLs via yt-dlp

  Paste a YouTube URL into VLC's "Open Network…" dialog and have it resolved
  and played through yt-dlp.

  Adapted for macOS from FalloNero/yt-dlp4vlc (which targets Windows).

  Requires yt-dlp. Install it however you like, e.g.:
      brew install yt-dlp
  or grab the standalone binary from github.com/yt-dlp/yt-dlp/releases, which
  also runs on older, unsupported macOS. Update it any time with `yt-dlp -U`.

  Use the official VLC from videolan.org. The Mac App Store build is sandboxed
  and may block VLC from launching external programs like yt-dlp.

  Install: copy this file to
      ~/Library/Application Support/org.videolan.vlc/lua/playlist/youtube.lua
  (create the folders if they don't exist), then restart VLC.

  Project:  https://github.com/mistryrn/yt-dlp4vlc-macos
  Based on: https://github.com/FalloNero/yt-dlp4vlc
]]--

------------------------------------------------------------------------
-- Configuration
------------------------------------------------------------------------

-- VLC.app does NOT inherit your Terminal's PATH, so the bare name "yt-dlp"
-- usually won't be found. We use an absolute path: the first one of these
-- that exists is used. If yours isn't listed, run `which yt-dlp` in Terminal
-- and add that path to the top of this list.
local yt_dlp_candidates = {
    "/opt/homebrew/bin/yt-dlp",  -- Homebrew on Apple Silicon
    "/usr/local/bin/yt-dlp",     -- Homebrew on Intel, or a manual install
    "/opt/local/bin/yt-dlp",     -- MacPorts
}

-- Default format selector.
-- "bestvideo+bestaudio" grabs the highest-quality separate video and audio
-- streams (VLC plays them together via input-slave); the trailing "/best"
-- falls back to a single pre-merged stream if separate ones aren't available.
local default_format = "bestvideo+bestaudio/best"

-- If you get a black screen or codec errors (e.g. AV1/VP9 your build can't
-- decode), comment out the line above and use this H.264/AAC selector for
-- maximum compatibility (tops out around 1080p on YouTube):
-- local default_format =
--     "bestvideo[vcodec^=avc1]+bestaudio[acodec^=mp4a]/best[vcodec^=avc1]/best"

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

local function file_exists(path)
    local f = io.open(path, "r")
    if f then f:close(); return true end
    return false
end

local function find_yt_dlp()
    for _, p in ipairs(yt_dlp_candidates) do
        if file_exists(p) then return p end
    end
    return nil
end

-- Wrap a string in single quotes for safe use in a POSIX (/bin/sh) command.
local function shellquote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function trim(s)
    return (s and s:gsub("^%s+", ""):gsub("%s+$", "")) or ""
end

------------------------------------------------------------------------
-- VLC playlist interface
------------------------------------------------------------------------

-- Return true for the URLs this script should handle. YouTube only by design;
-- yt-dlp supports many sites, so widen this match if you want broader coverage.
function probe()
    return (vlc.access == "http" or vlc.access == "https")
        and (vlc.path:match("youtube%.com") or vlc.path:match("youtu%.be"))
end

-- Resolve the URL with yt-dlp and return the playlist item(s).
function parse()
    local youtube_url = vlc.access .. "://" .. vlc.path

    -- Optional custom "quality=" parameter caps the max video height, e.g.
    --   https://www.youtube.com/watch?v=XXXX&quality=1080   (or ?quality=720p)
    -- It's stripped here so it isn't passed on to yt-dlp. The substitution
    -- keeps the surrounding query string intact wherever "quality=" appears.
    local quality = youtube_url:match("[&?]quality=(%d+)[pP]?")
    youtube_url = youtube_url
        :gsub("([&?])quality=%d+[pP]?", "%1")  -- drop the value, keep its separator
        :gsub("%?&", "?")                       -- tidy "?&" -> "?" (quality was first)
        :gsub("[&?]$", "")                      -- drop a now-trailing "?" or "&"

    local format_string = default_format
    if quality then
        format_string = string.format(
            "bestvideo[height<=%s]+bestaudio/best[height<=%s]",
            quality, quality)
        vlc.msg.info("[yt-dlp] Requested max quality: " .. quality .. "p")
    end

    local yt_dlp = find_yt_dlp()
    if not yt_dlp then
        vlc.msg.err("[yt-dlp] yt-dlp not found in any known location. Install "
            .. "it (e.g. `brew install yt-dlp`, or the standalone binary), and "
            .. "if needed add its path to yt_dlp_candidates in youtube.lua.")
        return {}
    end

    -- Build:  /path/to/yt-dlp --no-warnings -f 'FORMAT' -g 'URL'
    -- stderr is left alone so yt-dlp's own errors show up in VLC's log,
    -- while stdout (captured below) stays clean and contains only the URLs.
    local cmd = table.concat({
        shellquote(yt_dlp),
        "--no-warnings",
        "-f", shellquote(format_string),
        "-g", shellquote(youtube_url),
    }, " ")

    vlc.msg.info("[yt-dlp] Resolving: " .. youtube_url)
    vlc.msg.dbg("[yt-dlp] Command: " .. cmd)

    -- This call blocks until yt-dlp returns. The standalone yt-dlp binary can
    -- take a second or two to start up, so a brief pause here is expected.
    local handle = io.popen(cmd)
    if not handle then
        vlc.msg.err("[yt-dlp] Failed to launch yt-dlp.")
        return {}
    end


    -- "bestvideo+bestaudio" prints two URLs (video first, then audio);
    -- a single pre-merged stream prints just one.
    local video_url = trim(handle:read("*l"))
    local audio_url = trim(handle:read("*l"))
    handle:close()

    if video_url == "" then
        vlc.msg.err("[yt-dlp] No stream URL returned. The video may be "
            .. "unavailable or age-restricted, or yt-dlp may be out of date "
            .. "(`brew upgrade yt-dlp`).")
        return {}
    end

    vlc.msg.info("[yt-dlp] Video URL: " .. video_url)
    if audio_url ~= "" then
        vlc.msg.info("[yt-dlp] Audio URL: " .. audio_url)
        return {
            {
                path = video_url,
                name = youtube_url,
                options = { ":input-slave=" .. audio_url },
            },
        }
    else
        return {
            {
                path = video_url,
                name = youtube_url,
            },
        }
    end
end
