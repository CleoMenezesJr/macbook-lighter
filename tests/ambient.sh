#!/usr/bin/env bash
# Runs the daemon's logic against a fake keyboard; never touches the hardware.
tmp=$(mktemp -d)
trap 'rm -r "$tmp"' EXIT
export XDG_RUNTIME_DIR=$tmp
source "$(dirname "$0")/../src/macbook-lighter-ambient.sh"

ML_KBD_BRIGHT=50 ML_KBD_TIMEOUT=30 ML_INTERVAL=5 ML_AUTO_SCREEN=false ML_AUTO_KBD=true
ML_SCREEN_MIN=2 ML_SCREEN_MAX=100 ML_BRIGHT_ENOUGH=8 ML_HYSTERESIS=5 ML_DIM_CONFIRMS=1
ML_EWMA_ALPHA=1 ML_SENSOR_SAMPLES=1 ML_DEBUG=false
kbd_dir=$tmp lid_file=$tmp/none light_file=$tmp/light power_file=$tmp/none

# GNOME's keyboard brightness is a file, so writes from subshells are kept
function gdbus {
    case "$*" in
        *Properties.Get*Keyboard*) [ -e "$tmp/not-ready" ] && return 1; echo "(<$(< "$tmp/kbd")>,)" ;;
        *Properties.Set*Keyboard*) [ -e "$tmp/not-ready" ] && return 0; local v=${*: -1}; v=${v#<int32 }; echo "${v%>}" > "$tmp/kbd" ;;
        *GetIdletime*) echo "(uint64 $(( fake_idle * 1000 )),)" ;;
        *) return 1 ;;
    esac
}
function light { echo "($1,0)" > "$light_file"; }
function slider { echo "$1" > "$tmp/kbd"; }
function check {
    local got=$1 want=$2
    [ "$got" = "$want" ] || { echo "FAIL: $3: got $got, want $want"; exit 1; }
}
function poll { update; check "$(< "$tmp/kbd")" "$1" "$2"; }

fake_idle=0; slider 0; light 0
poll 50 "dark: the GNOME slider follows the daemon"
light 8; poll 0 "bright: off"
light 0; poll 50 "dark again"

slider 0;  poll 0 "switched off by the user stays off"
light 8; poll 0 "still off in the light"
light 0; poll 0 "still off back in the dark"
check "$(< "$kbd_bias_file")" -100 "off survives a daemon restart"

slider 30; poll 30 "user level is kept"
light 2; update; check "$kbd_bias" -20 "bias is an offset from the ambient level"
light 0; poll 30 "same light, same level"

fake_idle=40; poll 0 "idle turns it off"
fake_idle=0;  poll 30 "activity restores the user level"

fake_idle=40; update; light 8; slider 30; fake_idle=0   # GNOME restores its own pre-idle level
poll 0 "GNOME's idle restore is not a user change"
check "$kbd_bias" -20 "bias untouched by GNOME's idle restore"

light 0; update; fake_idle=20; slider 0; update     # GNOME blanks the lock screen
check "$kbd_bias" -20 "GNOME's idle blanking is not a user change"

ML_KBD_TIMEOUT=0; kbd_bias=0; fake_idle=0; slider "$kbd_level"; update
fake_idle=240; slider 30; light 2; update; slider 50; fake_idle=0   # GNOME dims, then restores
update; check "$kbd_bias" 0 "GNOME's undim after a light change is not a user change"
ML_KBD_TIMEOUT=30

# GNOME accepts Set but ignores it until it has found the keyboard
echo 255 > "$tmp/max_brightness"; echo 0 > "$tmp/brightness"; touch "$tmp/not-ready"
kbd_level=0; apply_kbd 50
check "$(< "$tmp/brightness")" 127 "falls back when GNOME ignores the level"

# Nothing accepts the level (a directory, so the write fails for root too)
rm "$tmp/brightness"; mkdir "$tmp/brightness"
kbd_level=0; apply_kbd 50 2>/dev/null
check "$kbd_level" 0 "a failed write is not remembered as applied"
rmdir "$tmp/brightness"; rm "$tmp/not-ready"

echo 128 > "$tmp/brightness"; slider -1
check "$(kbd_current)" 50 "falls back to sysfs when GNOME reports no keyboard"

# The CLI shares the daemon's keyboard code
export tmp; export -f gdbus
function kbd_cli { bash "$(dirname "$0")/../src/macbook-lighter-kbd.sh" "$@" >/dev/null 2>&1; }
slider 40; kbd_cli --inc 20; check "$(< "$tmp/kbd")" 60 "cli: increase"
kbd_cli --dec 90; check "$(< "$tmp/kbd")" 0 "cli: never below 0"
kbd_cli --set 010; check "$?,$(< "$tmp/kbd")" 1,0 "cli: leading zeros are rejected, not read as octal"

function commit { commit_ambient "$1"; check "$ambient" "$2" "$3"; }
ML_DIM_CONFIRMS=3 ML_BRIGHTEN_CONFIRMS=1 ambient=50 brighten_count=0 dim_count=0
commit 53 50 "small change is ignored"
commit 60 60 "brightening is immediate"
commit 40 60 "dimming waits (1/3)"
commit 40 60 "dimming waits (2/3)"
commit 58 60 "a steady poll restarts the wait"
commit 40 60 "dimming waits again (1/3)"
commit 40 60 "dimming waits again (2/3)"
commit 40 40 "dimming after 3 polls"
ambient=98; commit 100 100 "full light is always reached"
ambient=2; commit 0 2 "darkness waits (1/3)"; commit 0 2 "darkness waits (2/3)"
commit 0 0 "darkness is always reached"

ML_DIM_CONFIRMS=1; light 8; update; check "$ambient" 100 "full light"
rm "$light_file"; update 2>/dev/null; check "$ambient" 100 "a failed sensor read is not darkness"
ambient=-1 smoothed="" kbd_level=0; slider 0
update 2>/dev/null; check "$ambient,$(< "$tmp/kbd")" -1,0 "nothing is set before the first reading"

ambient=0;   check "$(screen_level)" 2 "screen floor"
ambient=50;  check "$(screen_level)" 51 "screen middle"
ambient=100; check "$(screen_level)" 100 "screen ceiling"
echo "ok"
