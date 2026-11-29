#!/bin/bash
# ScoobyJellyViewer session window: starts the scrcpy windows, shows live phone status and the shortcuts.
# The launcher writes session.env, then opens this in Terminal. Closing this window (or q) ends the session.
d="$HOME/Library/Application Support/ScoobyJellyViewer"
. "$d/session.env"
export PATH=/opt/homebrew/bin:/usr/local/bin:$PATH
printf '\e]0;ScoobyJellyViewer\a\e[8;33;64t\e[?25l'  # title, 33×64 window, hide cursor
a= b= bri= mode= t0=$(date +%s)

phone() { adb -s "$SERIAL" shell "$@" 2>/dev/null | tr -d '\r'; }
# The phone's backlight stays lit when scrcpy turns its screen off, so dimming is the real battery saver.
dim_on()  { bri=$(phone settings get system screen_brightness) mode=$(phone settings get system screen_brightness_mode)
            phone settings put system screen_brightness_mode 0; phone settings put system screen_brightness 0; }
dim_off() { [ -n "$bri" ] && { phone settings put system screen_brightness_mode "$mode"; phone settings put system screen_brightness "$bri"; }; bri=; }
cleanup() { kill $a $b 2>/dev/null; dim_off; rm -f "$d/pids"; printf '\e[?25h'; }
trap 'cleanup; exit 0' TERM INT HUP

[ "$DIM" = 1 ] && dim_on
scrcpy $A >"$d/a.log" 2>&1 & a=$!
if [ -n "$B" ]; then sleep 2; scrcpy $B >"$d/b.log" 2>&1 & b=$!; fi  # two starting at once race on the adb tunnel
echo "$$ $a $b" >"$d/pids"

G=$'\e[32m' Y=$'\e[33m' R=$'\e[31m' D=$'\e[2m' B1=$'\e[1m' N=$'\e[0m'
LINE="${D}──────────────────────────────────────────────────────────────${N}"
alive() { [ -n "$1" ] && kill -0 "$1" 2>/dev/null; }

draw() {
  local info lvl temp st pm bri_now wifi up e
  info=$(phone 'dumpsys battery | grep -E "^  (level|temperature|status):"; echo "bri: $(settings get system screen_brightness)"
    dumpsys SurfaceFlinger | grep -m1 -A8 -E "^Display [0-9]+$" | grep -m1 -oE "powerMode=[A-Za-z]+"'"$([ "$CONN" = Wi-Fi ] && echo '; dumpsys wifi | grep -m1 -oE "RSSI: -?[0-9]+|Link speed: [0-9]+Mbps" | tr "\n" " "')")
  lvl=$(echo "$info" | awk -F': ' '/level/{print $2}'); temp=$(echo "$info" | awk -F': ' '/temperature/{printf "%.1f", $2/10}')
  st=$(echo "$info" | awk -F': ' '/status/{print $2}'); bri_now=$(echo "$info" | awk -F': ' '/^bri/{print $2}')
  pm=$(echo "$info" | grep -oE "powerMode=[A-Za-z]+" | cut -d= -f2); wifi=$(echo "$info" | grep -oE "RSSI: -?[0-9]+.*" | sed 's/RSSI: //; s/Link speed: //')
  e=$(( $(date +%s) - t0 )); up=$(printf '%02d:%02d:%02d' $((e/3600)) $((e%3600/60)) $((e%60)))
  {
    printf ' %sSCOOBYJELLYVIEWER%s%*s%s● running%s %s\n' "$B1" "$N" 27 '' "$G" "$N" "$up"
    printf ' %s%s · %s%s\n' "$D" "$CONN" "$SPEED" "$N"
    echo "$LINE"
    if [ -z "$lvl" ]; then printf ' %sPhone      not responding (unplugged? Wi-Fi dropped?)%s\n' "$R" "$N"
    else
      local c=$G; [ "${lvl:-0}" -lt 20 ] && c=$R; local tc=$N; [ "${temp%.*}" -ge 40 ] 2>/dev/null && tc=$R
      printf ' Phone      %s%s%%%s %s · %s%s°C%s\n' "$c" "$lvl" "$N" "$([ "$st" = 2 ] && echo '⚡ charging' || { [ "$st" = 5 ] && echo 'full' || echo 'on battery'; })" "$tc" "$temp" "$N"
      printf ' Screen     %s · %s\n' "$([ "$pm" = Off ] && echo "${Y}off${N} ${D}(⌘⇧O shows it)${N}" || echo on)" \
        "$([ -n "$bri" ] && echo "${Y}dimmed${N} (brightness $bri_now)" || echo "brightness $bri_now")"
    fi
    [ -n "$MIRROR" ] && printf ' Mirror     %s %s\n' "$(alive $a && echo "${G}●${N}" || echo "${R}●${N}")" "$MIRROR"
    [ -n "$SECOND" ] && printf ' Desktop    %s %s\n' "$(alive ${b:-$a} && echo "${G}●${N}" || echo "${R}●${N}")" "$SECOND"
    [ -n "$wifi" ] && printf ' Wi-Fi      %s\n' "$wifi"
    echo "$LINE"
    printf ' %sHERE%s   %sd%s dim on/off     %sl%s open launcher     %sq%s stop session\n' "$B1" "$N" "$B1" "$N" "$B1" "$N" "$B1" "$N"
    echo "$LINE"
    printf ' %sIN A JELLY WINDOW%s  %s(⌘ = left ⌘ or left ⌥)%s\n' "$B1" "$N" "$D" "$N"
    cat <<'EOF'
 ⌘O / ⌘⇧O  phone screen off / on        ⌘P  power
 ⌘H Home   ⌘B Back   ⌘S Apps   ⌘N / ⌘⇧N  notifications
 ⌘↑ / ⌘↓  volume      ⌘R  rotate phone      ⌘Q  quit
 ⌘C / ⌘X  copy / cut on phone     ⌘V  paste Mac → phone
 ⌘⇧V  type Mac clipboard (for fields that block paste)
 ⌘G  pixel-perfect     ⌘Z / ⌘⇧Z  pause / resume video
 ⌘K  phone keyboard layout (keyboard mode)
 Right-click Back · Middle-click Home · Ctrl-drag zoom
 Drop an .apk on a window to install it
EOF
  } | sed $'s/$/\e[K/' | { printf '\e[H'; cat; printf '\e[J'; }  # redraw in place, no flicker
}

printf '\e[2J'
while alive $a && { [ -z "$b" ] || alive $b; }; do
  draw
  if read -rsn1 -t 3 k; then
    case $k in
      d|D) if [ -n "$bri" ]; then dim_off; else dim_on; fi ;;
      l|L) open -a "ScoobyJellyViewer" ;;
      q|Q) break ;;
    esac
  fi
done
cleanup
printf '\n %sSession ended.%s Windows closed, brightness restored. You can close this window.\n' "$B1" "$N"
