#!/usr/bin/env bash
# Builds Frame Blocks for the Steam Frame and installs it on a headset in Developer Mode, the
# way Valve's SteamOS Devkit Client does. Runs from Git Bash on Windows (or any bash with ssh,
# curl and tar). docs/steam-frame-native.md has the walkthrough.
#
#   frame/frame.sh go                  build, deploy and start: the everyday command
#   frame/frame.sh build               export build/frame/bundle (the game and run.sh)
#   frame/frame.sh pair [host]         once per PC: accept the request on the headset
#   frame/frame.sh deploy              upload the bundle and add the library shortcut
#   frame/frame.sh start               start the game on the headset (put it on first)
#   frame/frame.sh stop                stop the game
#   frame/frame.sh log [--previous]    the run's log (run.sh's and the game's output)
#   frame/frame.sh godot-log           Godot's own log file (user://logs/godot.log)
#   frame/frame.sh check               look for the expected lines in the last log
#   frame/frame.sh probe               run tools/passthrough_probe.tscn on the headset once
#   frame/frame.sh shell [command...]  ssh into the headset
#
# Settings (environment variables):
#   FRAME          the headset's name or IP address. pair remembers it; default frame.local.
#   GODOT          the Godot editor (console build). Default: the 4.7.2 one in ~/tools/godot.
#   FRAME_RUNTIME  the compatibility tool for the shortcut. Default SteamLinuxRuntime_4-arm64.
#   STEAMOS_DEVKIT_UTILS  Valve's devkit-utils folder (see find_utils below).
set -euo pipefail

GAME_ID=frame_blocks                 # Steam accepts only letters, digits, _ and .
BINARY=frame_blocks.arm64
PRESET="Steam Frame Arm64"
RUNTIME=${FRAME_RUNTIME:-SteamLinuxRuntime_4-arm64}
DEVKIT_PORT=32000
MAGIC_PHRASE=900b919520e4cf601998a71eec318fec   # the devkit service only takes keys sent with this
DEVKIT_REPO=https://gitlab.steamos.cloud/devkit/steamos-devkit.git
DEVKIT_REV=a00ceb7d91ea44a0c3e714a91a06417d6e5cdb33   # a known-good revision
CONF="$HOME/.config/frame-blocks"
KEY="$CONF/devkit_rsa"
GODOT=${GODOT:-$HOME/tools/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe}
DATA=.local/share/frame-blocks                       # run.sh's folder on the headset
GODOT_LOG=".local/share/godot/app_userdata/Frame Blocks/logs/godot.log"

repo=$(cd "$(dirname "$0")/.." && pwd)
bundle=$repo/build/frame/bundle

usage() {
	sed -n 's/^#   frame\/frame.sh/frame\/frame.sh/p' "$0" >&2
	exit 2
}

host() {   # the headset: $FRAME, else the one pair remembered, else frame.local
	if [ -n "${FRAME:-}" ]; then echo "$FRAME"
	elif [ -s "$CONF/host" ]; then cat "$CONF/host"
	else echo frame.local; fi
}

build() {
	[ -x "$GODOT" ] || { echo "Godot not found at $GODOT (set GODOT=...)" >&2; exit 1; }
	mkdir -p "$bundle"
	echo "Exporting \"$PRESET\" (Linux arm64)..."
	# --import first so a fresh checkout has its .godot folder before exporting
	"$GODOT" --headless --path "$repo" --import >/dev/null 2>&1 || true
	rm -f "$bundle/$BINARY"
	"$GODOT" --headless --path "$repo" --export-release "$PRESET" "$bundle/$BINARY" >"$repo/build/frame/export.log" 2>&1 || true
	# Godot's exit code is unreliable here: check the new file is an arm64 ELF instead
	if [ ! -s "$bundle/$BINARY" ] ||
		[ "$(od -An -tx1 -j18 -N2 "$bundle/$BINARY" | tr -d ' ')" != b700 ]; then
		echo "export failed: see build/frame/export.log" >&2
		tail -20 "$repo/build/frame/export.log" >&2
		exit 1
	fi
	# run.sh with Unix line endings, whatever git did on checkout
	sed 's/\r$//' "$repo/frame/run.sh" >"$bundle/run.sh"
	chmod 755 "$bundle/run.sh" "$bundle/$BINARY"
	git -C "$repo" rev-parse --short HEAD >"$bundle/version.txt" 2>/dev/null || true
	echo "bundle: $bundle ($(du -sh "$bundle" | cut -f1))"
}

# Valve's devkit-utils: small Python scripts that run on the headset (it has Python) to make
# the upload folder, add the library shortcut and start the game. Looked for in:
#   $STEAMOS_DEVKIT_UTILS, the SteamOS Devkit Client if installed from Steam, build/steamos-devkit
find_utils() {
	local d
	for d in "${STEAMOS_DEVKIT_UTILS:-}" \
		"/c/Program Files (x86)/Steam/steamapps/common/SteamOS Devkit Client"*/devkit-utils \
		"/c/Program Files (x86)/Steam/steamapps/common/SteamOS Devkit Client"*/*/devkit-utils \
		"$repo/build/steamos-devkit/client/devkit-utils"; do
		if [ -n "$d" ] && [ -f "$d/steam-client-create-shortcut" ]; then echo "$d"; return; fi
	done
	return 1
}

get_utils() {   # fetch Valve's steamos-devkit at a pinned revision into build/steamos-devkit
	local dir=$repo/build/steamos-devkit
	if [ ! -d "$dir/.git" ]; then
		git clone --quiet --no-checkout "$DEVKIT_REPO" "$dir"
	fi
	git -C "$dir" -c advice.detachedHead=false checkout --quiet "$DEVKIT_REV"
	echo "devkit-utils: $dir/client/devkit-utils"
}

ensure_key() {
	if [ ! -f "$KEY" ]; then
		mkdir -p "$CONF"
		ssh-keygen -q -t rsa -b 2048 -N "" -C "frame-blocks devkit" -f "$KEY"
		echo "Made a key for this PC: $KEY"
	fi
}

pair() {
	local h=${1:-$(host)}
	ensure_key
	echo "Sending a pairing request to $h. Accept it on the headset now (you have 2 minutes)."
	printf '%s %s\n' "$(cat "$KEY.pub")" "$MAGIC_PHRASE" |
		curl --fail --silent --show-error --max-time 120 \
			--header 'Content-Type: text/plain' --data-binary @- \
			"http://$h:$DEVKIT_PORT/register"
	echo
	echo "$h" >"$CONF/host"
	echo "Paired with $h (remembered in $CONF/host)."
}

connect() {
	local h
	h=$(host)
	[ -f "$KEY" ] || { echo "Not paired yet: run frame/frame.sh pair first." >&2; exit 1; }
	local login
	login=$(curl --fail --silent --show-error --max-time 10 "http://$h:$DEVKIT_PORT/login-name") || {
		echo "Can't reach the headset at $h. Is it on, awake, in Developer Mode and on this network?" >&2
		echo "If the name doesn't work, use its IP address: FRAME=<address> frame/frame.sh ..." >&2
		exit 1
	}
	remote="$login@$h"
	ssh_opts=(-i "$KEY" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10)
}

on_headset() { ssh "${ssh_opts[@]}" "$remote" "$@"; }

deploy() {
	[ -x "$bundle/run.sh" ] && [ -s "$bundle/$BINARY" ] || { echo "No build yet: run frame/frame.sh build" >&2; exit 1; }
	connect
	local utils
	if utils=$(find_utils); then
		echo "Uploading devkit-utils from $utils"
		tar -C "$utils" -cf - . | on_headset 'mkdir -p devkit-utils && tar -xf - -C devkit-utils'
	elif on_headset test -f devkit-utils/steam-client-create-shortcut; then
		# an earlier deploy (any project, or Valve's client) left them on the headset
		echo "Using the devkit-utils already on the headset"
	else
		echo "Valve's devkit-utils are missing. Install \"SteamOS Devkit Client\" from Steam (Library > Tools)," >&2
		echo "or run: frame/frame.sh get-utils   (downloads them from gitlab.steamos.cloud)" >&2
		exit 1
	fi
	local answer directory
	answer=$(on_headset python3 devkit-utils/steamos-prepare-upload --gameid "$GAME_ID")
	directory=$(printf '%s' "$answer" | sed -n 's/.*"directory": *"\([^"]*\)".*/\1/p')
	case "$directory" in
	*/devkit-game/*) ;;
	*) echo "unexpected answer from steamos-prepare-upload: $answer" >&2; exit 1 ;;
	esac
	echo "Uploading the game ($(du -sh "$bundle" | cut -f1)) to $directory"
	# replace the folder's contents (the saves live elsewhere: see run.sh); tar from Windows
	# loses the executable bits, so set them there
	tar -C "$bundle" -cf - . | on_headset "mkdir -p '$directory' && find '$directory' -mindepth 1 -delete && tar -xf - -C '$directory' && chmod 755 '$directory/run.sh' '$directory/$BINARY'"
	local parms result
	parms=$(printf '{"gameid":"%s","directory":"%s","argv":["./run.sh"],"env":{},"settings":{"compat_tool":"%s"},"force_appid":"","lepton_args":""}' \
		"$GAME_ID" "$directory" "$RUNTIME")
	result=$(on_headset python3 devkit-utils/steam-client-create-shortcut --parms "$(printf '%q' "$parms")")
	if printf '%s' "$result" | grep -q '"error"'; then
		echo "Adding the shortcut failed: $result" >&2
		exit 1
	fi
	echo "Installed: Library > Non-Steam > \"Devkit Game: $GAME_ID\" on the headset."
}

stop_game() {
	connect
	on_headset "pkill -TERM -f '[d]evkit-game/$GAME_ID/$BINARY' && echo 'stopped the running game' || true"
}

start() {
	connect
	on_headset python3 devkit-utils/steam-devkit-rpc run-game "gameid=$GAME_ID"
	echo "Started. Put the headset on; frame/frame.sh log shows what happened."
}

# Runs the passthrough probe natively (run.sh reads the one-off arguments) and prints its lines.
probe() {
	connect
	on_headset "mkdir -p $DATA && echo '--verbose -- --probe' > $DATA/args"
	on_headset python3 devkit-utils/steam-devkit-rpc run-game "gameid=$GAME_ID"
	echo "Probe started; it quits by itself after about 10 s. Waiting..."
	local i
	for i in $(seq 1 40); do
		sleep 2
		if on_headset "grep -q 'extra arguments' $DATA/last-run.log && grep -q '== game exit' $DATA/last-run.log" 2>/dev/null; then
			break
		fi
	done
	on_headset cat "$DATA/last-run.log" | grep -iE 'PROBE|extension|XR_|space|game exit' || true
}

check() {
	connect
	local log
	# Godot's own log: always written as it goes (stdout into last-run.log may lag)
	log=$(on_headset cat "'$GODOT_LOG'" 2>/dev/null) || { echo "No log on the headset yet." >&2; exit 1; }
	local want
	for want in "OpenXR initialised" "OpenXR refresh rate" "controller model added" "eye gaze: tracking"; do
		if printf '%s\n' "$log" | grep -q "$want"; then
			echo "yes  $(printf '%s\n' "$log" | grep -m1 "$want")"
		else
			echo "NO   $want"
		fi
	done
	printf '%s\n' "$log" | grep -m5 -E 'ERROR|SCRIPT ERROR|Vulkan|OpenXR: ' || true
}

cmd=${1:-}
[ -n "$cmd" ] || usage
shift
case "$cmd" in
build) build ;;
pair) pair "$@" ;;
deploy) deploy ;;
go) build && stop_game && deploy && start ;;
start | run) start ;;
stop) stop_game ;;
log)
	connect
	if [ "${1:-}" = --previous ]; then on_headset cat "$DATA/previous-run.log"; else on_headset cat "$DATA/last-run.log"; fi
	;;
godot-log) connect; on_headset cat "'$GODOT_LOG'" ;;
check) check ;;
probe) probe ;;
get-utils) get_utils ;;
shell) connect; exec ssh "${ssh_opts[@]}" "$remote" "$@" ;;
*) usage ;;
esac
