#!/usr/bin/env bash
# Desk apps: web tools (Slack, Linear, Gmail, ...) as app windows, each with a home workspace and a jump key.
# Browser: Firefox web apps (PWAsForFirefox, `firefoxpwa site launch <id>`), class FFPWA-<id>. Fallback: put "vivaldi" in
#   ~/.config/hypr/custom/desk-browser to go back to `vivaldi --app=URL` windows (class vivaldi-<host>__<path>-<profile>).
#   The Firefox web apps share one firefoxpwa profile (~/.local/share/firefoxpwa/profiles/0000...), with its own logins, not your Firefox's.
#   The id is looked up by URL in firefoxpwa's config.json, so reinstalling an app needs no change here. An app that isn't installed there
#   (or a machine without firefoxpwa) opens in Vivaldi. List them: `firefoxpwa profile list`.
# Why: as tabs they are all one class to Hyprland; app windows get their own class.
#   No window rule pins them, so a second Slack opened next to the code stays there. All app windows share the browser's PID, so exec rules
#   can't place them: a new window is moved once it maps.
# Usage: desk-app.sh <app>       jump: its window on a visible workspace (any monitor), else the one on its home desk, else the most recent.
#                                On it already: the next one, or back to the previous window if there is only one. None: open it at home.
#        desk-app.sh <app> new   open another window of it on the focused workspace.
#        desk-app.sh <app> open URL   open URL (a page of the app) as a new app window next to its most recent window, else at home.
#                                Used by link-router.sh, so a Linear link opened from anywhere lands on Linear's desk.
# Home desk n counts in every monitor's group (hypr-sync-workspaces): with the external, a Slack dragged from 1 to 11 is still at home.
app="${1:?app}" mode="${2:-jump}"
case "$app" in
  slack)    url=https://app.slack.com/client home=1 ;;
  whatsapp) url=https://web.whatsapp.com     home=1 ;;
  gmail)    url=https://mail.google.com/mail/u/0/ home=1 ;;
  calendar) url=https://calendar.notion.so   home=1 ;;   # Notion Calendar
  linear)   url=https://linear.app           home=3 ;;
  notion)   url=https://app.notion.com       home=2 ;;   # www.notion.so before Notion moved; its links leave the window
  *) echo "unknown app: $app" >&2; exit 2 ;;
esac
browser=$(cat ~/.config/hypr/custom/desk-browser 2>/dev/null); browser=${browser:-firefox}
id=$(jq -r --arg u "${url%/}" '[.sites | to_entries[] | select((.value.config.document_url // "" | rtrimstr("/")) == $u) | .key][0] // empty' \
  ~/.local/share/firefoxpwa/config.json 2>/dev/null)
[ -n "$id" ] || browser=vivaldi
host=${url#https://}; host=${host%%/*}
if [ "$browser" = vivaldi ]; then
  prefix="vivaldi-$host"__   # the class without path and profile: Slack's URL path changes once it loads, the class doesn't
else
  prefix="FFPWA-$id"
fi
if [ "$mode" = open ]; then
  url="${3:?url}"
  # exec_cmd runs it through a shell inside single quotes: encode what could break out of them (valid URLs don't need these raw)
  url=${url//\\/%5C}; url=${url//\'/%27}; url=${url//\"/%22}; url=${url// /%20}
  [[ "$url" == "https://$host/"* ]] || { echo "not a $app URL: $url" >&2; exit 2; }
fi

# One run per app at a time: two quick presses while Vivaldi starts would open two windows. Links wait their turn instead of being dropped.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/desk-app.$app.lock"
if [ "$mode" = open ]; then flock -w 30 9 || exit 1; else flock -n 9 || exit 0; fi

wins() { hyprctl clients -j | jq -r --arg p "$prefix" '[.[] | select(.class | startswith($p)) | .address] | sort | join(" ")'; }
focus() { hyprctl dispatch "hl.dsp.focus({ window = \"address:$1\" })" >/dev/null; }

# Opens a window and moves it to workspace $1 once it maps (up to 20 s for a cold Vivaldi start).
open_on() {
  local before new i
  before=$(wins)
  if [ "$browser" = vivaldi ]; then
    hyprctl dispatch "hl.dsp.exec_cmd(\"vivaldi '--app=$url'\")" >/dev/null
  else
    hyprctl dispatch "hl.dsp.exec_cmd(\"firefoxpwa site launch $id '--url=$url'\")" >/dev/null
  fi
  for ((i = 0; i < 100; i++)); do
    sleep 0.2
    new=$(comm -13 <(tr ' ' '\n' <<<"$before") <(wins | tr ' ' '\n') | head -1)
    [ -n "$new" ] && break
  done
  [ -n "$new" ] || exit 1
  hyprctl dispatch "hl.dsp.window.move({ workspace = $1, follow = false, window = \"address:$new\" })" >/dev/null
  focus "$new"
}

if [ "$mode" = new ]; then
  open_on "$(hyprctl monitors -j | jq '.[] | select(.focused) | .activeWorkspace.id')"
  exit
fi
if [ "$mode" = open ]; then
  open_on "$(hyprctl clients -j | jq --arg p "$prefix" --argjson home "$home" '
    [.[] | select((.class | startswith($p)) and .workspace.id > 0)] | sort_by(.focusHistoryID) | (.[0].workspace.id // $home)')"
  exit
fi

target=$(jq -nr --argjson c "$(hyprctl clients -j)" --argjson m "$(hyprctl monitors -j)" --arg p "$prefix" --argjson home "$home" '
  ($c | map(select(.class | startswith($p))) | sort_by(.focusHistoryID)) as $w   # most recently focused first
  | ($m | map(.activeWorkspace.id)) as $vis
  | [$c[] | select(.focusHistoryID == 0)][0] as $f
  | if ($w | length) == 0 then "open"
    elif $f != null and ($f.class | startswith($p)) then
      if ($w | length) > 1 then $w[-1].address                                     # least recent: cycles through all of them
      else ([$c[] | select(.focusHistoryID == 1)][0].address // empty) end         # only one: back to where you were
    else ([$w[] | select(.workspace.id as $i | any($vis[]; . == $i))][0]
          // [$w[] | select(.workspace.id > 0 and (.workspace.id - 1) % 10 + 1 == $home)][0]
          // $w[0]).address
    end')
case "$target" in
  "") ;;
  open) open_on "$home" ;;
  *) focus "$target" ;;
esac
