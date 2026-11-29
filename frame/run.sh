#!/bin/sh
# Starts Frame Blocks on the Steam Frame. This is the shortcut's command (./run.sh); it sits
# next to the game (frame_blocks.arm64) in ~/devkit-game/frame_blocks on the headset.
#
# It keeps the game's whole output (including the OpenXR loader's and Vulkan's lines, which
# come before Godot's own log starts) in a folder that deploys never touch:
#   ~/.local/share/frame-blocks/last-run.log       this run
#   ~/.local/share/frame-blocks/previous-run.log   the run before
# Godot's own log and the game's saves are in its user:// folder:
#   ~/.local/share/godot/app_userdata/Frame Blocks/  (settings.cfg, progress.cfg, *_log.csv, logs/)
here=$(cd "$(dirname "$0")" && pwd)
data="${XDG_DATA_HOME:-$HOME/.local/share}/frame-blocks"
mkdir -p "$data"
[ -f "$data/last-run.log" ] && mv "$data/last-run.log" "$data/previous-run.log"
exec >"$data/last-run.log" 2>&1

echo "== run.sh $(date -u '+%Y-%m-%d %H:%M:%S UTC'), build $(cat "$here/version.txt" 2>/dev/null)"
echo "folder: $here"
echo "uname: $(uname -a)"
[ -r /etc/os-release ] && echo "os: $(. /etc/os-release && echo "$PRETTY_NAME")"
echo "glibc: $(getconf GNU_LIBC_VERSION 2>/dev/null)"
env | grep -E '^(DISPLAY|WAYLAND_DISPLAY|XDG_SESSION_TYPE|XDG_RUNTIME_DIR|XR_|STEAM_COMPAT_TOOL|SteamAppId|SteamGameId|PRESSURE_VESSEL|GAMESCOPE|FB_)' | sort
for f in /etc/xdg/openxr/1/active_runtime.json "${XDG_CONFIG_HOME:-$HOME/.config}/openxr/1/active_runtime.json"; do
	[ -e "$f" ] && echo "openxr runtime file: $f -> $(readlink -f "$f")"
done

# One-off arguments (frame/frame.sh probe): read once from $data/args, then removed.
if [ -s "$data/args" ]; then
	extra=$(cat "$data/args")
	rm -f "$data/args"
	echo "extra arguments: $extra"
	# shellcheck disable=SC2086
	set -- $extra "$@"
fi

echo "== game"
"$here/frame_blocks.arm64" "$@"
status=$?
echo "== game exit $status"
exit $status
