#!/usr/bin/env bash
set -e

# The daemon's kbd_current and apply_kbd, installed next to this script
source "${BASH_SOURCE[0]/lighter-kbd/lighter-ambient}"

kbd_help () {
    echo 'Usage: macbook-lighter-kbd <OPTION> [PCT]'
    echo 'Increase or decrease keyboard backlight for MacBook, in percent'
    echo ''
    echo 'Exactly one of the following options should be specified.'
    echo '  -i [PCT], --inc [PCT]   increase backlight by PCT points'
    echo '  -d [PCT], --dec [PCT]   decrease backlight by PCT points'
    echo '  -s [PCT], --set [PCT]   set backlight to PCT'
    echo '  -m, --min               close backlight'
    echo '  -M, --max               set backlight to max'
    echo '  -h, --help              print this message'
    echo ''
    echo 'Examples:'
    echo '  # Increase keyboard backlight by 20 %'
    echo '  macbook-lighter-kbd --inc 20'
    echo ''
    echo '  # Set keyboard backlight to max'
    echo '  macbook-lighter-kbd --max'
}

kbd_set() {
    local pct
    pct=$(clamp "$1" 0 100)

    if (( pct == kbd_level )); then
        echo "already at $pct%"
        return
    fi
    apply_kbd "$pct"
    echo "set to $pct%"
}

need_number() {
    [[ "$1" =~ ^(0|[1-9][0-9]*)$ ]] || { echo "error: a numeric percentage without leading zeros is required"; kbd_help; exit 1; }
}

# Before reading the backlight, so help works without the hardware
if [[ $1 == -h || $1 == --help ]]; then kbd_help; exit; fi

kbd_level=$(kbd_current)

case $1 in
    -i|--inc) need_number "$2"; kbd_set $(( kbd_level + $2 )) ;;
    -d|--dec) need_number "$2"; kbd_set $(( kbd_level - $2 )) ;;
    -s|--set) need_number "$2"; kbd_set "$2" ;;
    -m|--min) kbd_set 0 ;;
    -M|--max) kbd_set 100 ;;
    *)
        echo "invalid options"
        kbd_help
        exit 1
    ;;
esac
