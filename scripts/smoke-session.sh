#!/usr/bin/env bash
set -euo pipefail

# Load the shell and verify IPC targets and log cleanliness.
#   scripts/smoke-session.sh            reload the shell in the current session
#   scripts/smoke-session.sh --nested   use a disposable nested Hyprland
#   BUCHHWIN_SMOKE_KEEP=1               keep the nested session running
project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
# Every IpcHandler target shell.qml declares, in its order; only `show` is
# read. tests/python/smoke_targets_test.py keeps this list in sync.
expected_targets=(emoji launcher controlCenter notifications powerMenu settings dashboard popup weather calendar network bluetooth fingerprint updates shortcuts overview gestures colorPicker wallpaperPicker switcher clipboard brightness workspaces power displays notch timer audio media osd dock zoom window passthrough citrix widgets health)
[[ -n ${BUCHHWIN_EXPECTED_TARGETS:-} ]] && read -r -a expected_targets <<<"$BUCHHWIN_EXPECTED_TARGETS"

# Warnings from the environment or Quickshell itself, not from this shell:
# malformed desktop entries, another owner of the notification name (live run
# only), PipeWire nodes without a channel map, KF6XmlGui's empty QSettings key
# (pulled in by the Akonadi import), playerctld without players, Quickshell's
# Wrapper* types, unparsable SVG icons, and two Qt 6.12 text-input focus notes
# (only those two messages, not the category).
known_warnings='quickshell\.desktopentry|Could not register notification server|Registration will be attempted again|channelVolumes and channelMap are not the same size|QSettings::value: Empty key passed|playerctld|qt\.qml\.propertyCache\.append|qt\.svg: |QWaylandTextInputv3::disableSurface.*but 0x0 is focused|QWaylandTextInputv3::(enable|disable)Surface.*Trying to (enable|disable) 0x[0-9a-f]+ but 0x[0-9a-f]+ (has focus|is focused)'
# A nested shell never asks for the notification name, so there those lines
# mean BUCHHWIN_NESTED was lost - a defect, unless the run turned the server on.
if [[ ${1:-} == --nested && ${BUCHHWIN_NESTED_NOTIFICATIONS:-0} != 1 ]]; then
  known_warnings=${known_warnings//'|Could not register notification server|Registration will be attempted again'/}
fi

if [[ ${1:-} == --nested ]]; then
  # The trap first: a start that fails half-way has already written hyprland.pid.
  [[ ${BUCHHWIN_SMOKE_KEEP:-0} == 1 ]] || trap '"$project_dir/scripts/nested-session.sh" stop' EXIT
  env_lines=$("$project_dir/scripts/nested-session.sh" start "${BUCHHWIN_SMOKE_SIZE:-1920x1200}" "${BUCHHWIN_SMOKE_SCALE:-1}")
  base=$(sed -n 's/^NESTED_DIR=//p' <<<"$env_lines")
  HYPRLAND_INSTANCE_SIGNATURE=$(sed -n 's/^HYPRLAND_INSTANCE_SIGNATURE=//p' <<<"$env_lines")
  WAYLAND_DISPLAY=$(sed -n 's/^NESTED_WAYLAND_DISPLAY=//p' <<<"$env_lines")
  export HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY
  export XDG_CONFIG_HOME="$base/config" XDG_STATE_HOME="$base/state" XDG_CACHE_HOME="$base/cache"
  config_path=$project_dir
else
  "$project_dir/scripts/reload-shell.sh"
  config_path="$HOME/.local/share/buchhwin-shell"
  [[ -e $config_path/shell.qml ]] || config_path=$project_dir
fi

# The log is read by instance id once quickshell lists it: `quickshell log
# --path` falls back to a gone instance's log while none runs.
instance=""
running_instance() {
  local listed
  listed=$(quickshell list --path "$config_path" --json 2>/dev/null) || listed=""
  jq -r '.[0].id // empty' <<<"$listed" 2>/dev/null || true
}
instance_log() {
  quickshell log --id "$instance" 2>/dev/null | sed -E 's/\x1b\[[0-9;]*m//g' || true
}
log=""
for _ in {1..100}; do
  [[ -n $instance ]] || instance=$(running_instance)
  if [[ -n $instance ]]; then
    log=$(instance_log)
    grep -q 'Configuration Loaded' <<<"$log" && break
  fi
  sleep 0.1
done
if [[ -z $instance ]]; then
  printf 'Shell did not start: quickshell lists no running instance of %s.\n' "$config_path" >&2
  exit 1
fi
if ! grep -q 'Configuration Loaded' <<<"$log"; then
  printf 'Shell did not finish loading.\n%s\n' "$log" >&2
  exit 1
fi
sleep "${BUCHHWIN_SMOKE_SETTLE:-1}"
log=$(instance_log)

status=0
# A step this machine cannot run is a skip, not a pass: exit 77 when nothing
# failed, and scripts/test.sh names it.
skipped=0
if ! targets=$(quickshell ipc --path "$config_path" show); then
  printf 'The shell did not answer for its IPC targets.\n' >&2
  exit 1
fi
for target in "${expected_targets[@]}"; do
  if grep -q "^target $target\$" <<<"$targets"; then
    printf 'ok       ipc target %s\n' "$target"
  else
    printf 'missing  ipc target %s\n' "$target"
    status=1
  fi
done

# The dashboard opens (nested only); the log check catches errors in its grid.
if [[ ${1:-} == --nested ]]; then
  quickshell ipc --path "$config_path" call dashboard open >/dev/null
  opened=""
  for _ in {1..20}; do
    opened=$(quickshell ipc --path "$config_path" call popup get)
    [[ $opened == dashboard ]] && break
    sleep 0.1
  done
  quickshell ipc --path "$config_path" call dashboard close >/dev/null
  if [[ $opened == dashboard ]]; then
    printf 'ok       the dashboard opens\n'
  else
    printf 'failed   the dashboard did not open (popup get: %s)\n' "$opened"
    status=1
  fi
fi

# Pointer injection (nested only, BUCHHWIN_SMOKE_POINTER=0 skips): the virtual
# pointer lands on BUCHTEST's logical coordinates and a click outside an open
# panel closes it.
# A tool this machine cannot build (exit 3: a compiler or headers missing) is a
# skip named with its reason; one whose source does not compile is a failure.
if [[ ${1:-} == --nested && ${BUCHHWIN_SMOKE_POINTER:-1} == 1 ]]; then
  pointer_status=0
  pointer_why=$("$project_dir/scripts/nested-pointer" --build 2>&1 >/dev/null) || pointer_status=$?
  if (( pointer_status == 3 )); then
    printf 'skip     pointer steps (%s)\n' "${pointer_why##*$'\n'}"
    skipped=1
  elif (( pointer_status != 0 )); then
    printf 'failed   pointer steps: scripts/nested-pointer does not build (%s)\n' "${pointer_why##*$'\n'}"
    status=1
  else
    export BUCHHWIN_NESTED_DIR=$base
    monitor=$(hyprctl -j monitors | jq -c '.[] | select(.name == "BUCHTEST")')
    monitor_x=$(jq '.x' <<<"$monitor") monitor_y=$(jq '.y' <<<"$monitor")
    expected="$(( monitor_x + 200 )),$(( monitor_y + 150 ))"
    bottom=$(jq '.height / .scale | floor - 20' <<<"$monitor")
    # Poll instead of fixed sleeps: under load transitions take longer.
    popup_state() { quickshell ipc --path "$config_path" call popup get; }
    # A panel's layer surface, mapped: its surface comes a round trip after
    # PanelService names it, and a key sent in between goes nowhere.
    layer_mapped() {
      local namespace=$1
      for _ in {1..30}; do
        hyprctl -j layers 2>/dev/null | jq -e --arg ns "$namespace" '[.. | objects | select(.namespace? == $ns)] | length > 0' >/dev/null && { sleep 0.15; return 0; }
        sleep 0.1
      done
      return 1
    }
    popup_closed() {
      local state
      state=$(popup_state)
      for _ in {1..20}; do
        [[ -z $state ]] && break
        sleep 0.1
        state=$(popup_state)
      done
      printf '%s' "$state"
    }
    cursor_now() { hyprctl -j cursorpos 2>/dev/null | jq -r '"\(.x | floor),\(.y | floor)"' 2>/dev/null || true; }

    # The cursor can be warped to an output's centre (the nested shell's workspace
    # moves focus monitors after its start; the host warps into the nested window
    # on focus). So wait for workspaces and monitors to settle, read every move back
    # and retry, and press only on a cursor read where it was sent.
    compositor_settled() {
      local last="" now same=0
      for _ in {1..50}; do
        now=$( { hyprctl -j workspaces | jq -c '[.[] | {id, monitor}] | sort_by(.id)'
                 hyprctl -j monitors | jq -c '[.[] | {name, focused, workspace: .activeWorkspace.id}]'; } 2>/dev/null ) || now=""
        if [[ -n $now && $now == "$last" ]]; then
          same=$(( same + 1 ))
          (( same >= 5 )) && return 0
        else
          same=0 last=$now
        fi
        sleep 0.2
      done
      return 1
    }
    # pointer_at X Y: on BUCHTEST, moved twice a few pixels apart (a surface under a
    # still pointer gets no enter) and read back into $pointer_readings.
    pointer_at() {
      local want="$(( monitor_x + $1 )),$(( monitor_y + $2 ))" got
      pointer_readings=""
      for _ in 1 2 3; do
        "$project_dir/scripts/nested-pointer" move "$(( $1 + 4 ))" "$(( $2 + 4 ))" sleep 40 move "$1" "$2" >/dev/null 2>&1 || true
        sleep 0.05
        got=$(cursor_now)
        pointer_readings+="${pointer_readings:+ }${got:-?}"
        [[ $got == "$want" ]] && return 0
        sleep 0.3
      done
      return 1
    }
    # click_away X Y: a click on BUCHTEST that should close the open panel, pressed
    # only once the cursor reads there; retried only if the cursor was warped. Sets
    # $before_press, $closed and $click_readings.
    click_away() {
      local want="$(( monitor_x + $1 )),$(( monitor_y + $2 ))" after try pressed=0
      click_readings="" before_press="" closed=""
      for try in 1 2; do
        if ! pointer_at "$1" "$2"; then
          click_readings+="${click_readings:+; }try $try: cursor at $pointer_readings, not pressed"
          closed=$(popup_state)
          continue
        fi
        if (( ! pressed )); then before_press=$(popup_state); pressed=1; fi
        "$project_dir/scripts/nested-pointer" click "$1" "$2" >/dev/null 2>&1 || true
        closed=$(popup_closed)
        after=$(cursor_now)
        click_readings+="${click_readings:+; }try $try: cursor at $pointer_readings, after the click ${after:-?}"
        [[ -z $closed ]] && return 0
        [[ $after == "$want" ]] && return 1
      done
      [[ -z $closed ]]
    }

    if ! compositor_settled; then
      printf 'note     the workspaces and monitors were still changing after 10 s; going on\n'
    fi
    if pointer_at 200 150; then
      if [[ $pointer_readings == *' '* ]]; then
        printf 'ok       pointer moves to output coordinates (readings: %s)\n' "$pointer_readings"
      else
        printf 'ok       pointer moves to output coordinates\n'
      fi
    else
      printf 'failed   pointer move: cursor at %s (one reading per try), expected %s\n' "$pointer_readings" "$expected"
      status=1
    fi
    quickshell ipc --path "$config_path" call dashboard open >/dev/null
    active=""
    for _ in {1..20}; do
      active=$(popup_state)
      [[ $active == dashboard ]] && break
      sleep 0.1
    done
    sleep 0.3
    click_away 20 "$bottom" || true
    if [[ $active == dashboard && -z $closed ]]; then
      printf 'ok       pointer click outside closes the dashboard\n'
    else
      printf 'failed   pointer click outside the dashboard (open: %s, after: %s; %s)\n' \
        "${active:-none}" "${closed:-none}" "$click_readings"
      status=1
      [[ -n $closed ]] && quickshell ipc --path "$config_path" call popup close >/dev/null 2>&1 || true
    fi
    # A click on another monitor closes it too. The scrim covers only the panel's
    # screen, so that is HyprlandFocusGrab's doing (ignored for a layer with
    # exclusive keyboard focus). The dashboard opens on the other output and the
    # click lands on BUCHTEST, away from its card and scrim.
    other=$(hyprctl -j monitors | jq -r '[.[] | select(.name != "BUCHTEST") | .name][0] // empty')
    if [[ -z $other ]]; then
      printf 'failed   no second output for the click on another monitor\n'
      status=1
    else
      # Both dialects, as for the keys below; each ignores the other's line.
      hyprctl dispatch focusmonitor "$other" >/dev/null 2>&1 || true
      hyprctl dispatch "hl.dsp.focus({ monitor = \"$other\" })" >/dev/null 2>&1 || true
      for _ in {1..20}; do
        [[ $(hyprctl -j monitors | jq -r '.[] | select(.focused) | .name') == "$other" ]] && break
        sleep 0.1
      done
      quickshell ipc --path "$config_path" call dashboard open >/dev/null
      active=""
      for _ in {1..20}; do
        active=$(popup_state)
        [[ $active == dashboard ]] && break
        sleep 0.1
      done
      # Where it opened: on BUCHTEST the click would hit its own scrim and prove nothing.
      panel_output=$(hyprctl -j layers | jq -r '[to_entries[] | select([.value.levels[][]?.namespace] | index("buchhwin-dashboard")) | .key][0] // empty')
      sleep 0.3
      # focusmonitor warped the cursor; click_away moves it back and reads it first.
      click_away 200 150 || true
      if [[ $active == dashboard && $panel_output == "$other" && $before_press == dashboard && -z $closed ]]; then
        printf 'ok       a click on another monitor closes the dashboard\n'
      else
        printf 'failed   click on another monitor (open: %s on %s, before the click: %s, after: %s; %s)\n' \
          "${active:-none}" "${panel_output:-?}" "${before_press:-none}" "${closed:-none}" "$click_readings"
        status=1
        [[ -n $closed ]] && quickshell ipc --path "$config_path" call dashboard close >/dev/null 2>&1 || true
      fi
    fi
    # Super+D through Hyprland's bind opens the launcher, Escape closes it.
    keys_status=0 keys_built=0
    keys_why=$("$project_dir/scripts/nested-keys" --build 2>&1 >/dev/null) || keys_status=$?
    if (( keys_status == 0 )); then
      keys_built=1
      hyprctl dispatch focusmonitor BUCHTEST >/dev/null 2>&1 || true
      hyprctl dispatch 'hl.dsp.focus({ monitor = "BUCHTEST" })' >/dev/null 2>&1 || true
      "$project_dir/scripts/nested-keys" combo SUPER+D || true
      opened=""
      for _ in {1..20}; do
        opened=$(popup_state)
        [[ $opened == launcher ]] && break
        sleep 0.1
      done
      layer_mapped buchhwin-launcher || true
      "$project_dir/scripts/nested-keys" combo ESCAPE || true
      shut=$(popup_state)
      for _ in {1..20}; do
        [[ -z $shut ]] && break
        sleep 0.1
        shut=$(popup_state)
      done
      if [[ $opened == launcher && -z $shut ]]; then
        printf 'ok       Super+D opens the launcher, Escape closes it\n'
      else
        printf 'failed   Super+D (open: %s, after Escape: %s)\n' "${opened:-none}" "${shut:-none}"
        printf 'DIAG clients: %s\n' "$(hyprctl -j clients | jq -c '[.[] | {class, title, focusHistoryID, floating, workspace: .workspace.name, monitor}]')"
        printf 'DIAG active: %s\n' "$(hyprctl -j activewindow | jq -c '{class, title}')"
        printf 'DIAG layers: %s\n' "$(hyprctl -j layers | jq -c '[.. | objects | select(.namespace?) | .namespace] | unique')"
        printf 'DIAG cursor: %s  monitors: %s\n' "$(hyprctl cursorpos)" "$(hyprctl -j monitors | jq -c '[.[] | {name, focused}]')"
        status=1
      fi
      # Escape on a control center page goes back to its overview and keeps
      # the panel; a second Escape closes it.
      quickshell ipc --path "$config_path" call controlCenter openPage network >/dev/null 2>&1 || true
      paged=""
      for _ in {1..20}; do
        paged=$(popup_state)
        [[ $paged == controlCenter ]] && break
        sleep 0.1
      done
      layer_mapped buchhwin-controlCenter || true
      "$project_dir/scripts/nested-keys" combo ESCAPE || true
      sleep 0.3
      kept=$(popup_state)
      "$project_dir/scripts/nested-keys" combo ESCAPE || true
      shut=$(popup_state)
      for _ in {1..20}; do
        [[ -z $shut ]] && break
        sleep 0.1
        shut=$(popup_state)
      done
      if [[ $paged == controlCenter && $kept == controlCenter && -z $shut ]]; then
        printf 'ok       Escape on a control center page goes back, a second one closes it\n'
      else
        printf 'failed   Escape on a control center page (open: %s, after one Escape: %s, after two: %s)\n' "${paged:-none}" "${kept:-none}" "${shut:-none}"
        status=1
        [[ -n $shut ]] && quickshell ipc --path "$config_path" call controlCenter toggle >/dev/null 2>&1 || true
      fi
    elif (( keys_status == 3 )); then
      printf 'skip     key steps (%s)\n' "${keys_why##*$'\n'}"
      skipped=1
    else
      printf 'failed   key steps: scripts/nested-keys does not build (%s)\n' "${keys_why##*$'\n'}"
      status=1
    fi
    # The notch: a resting pointer opens nothing, a click opens it, a click
    # elsewhere closes it (focus grab). Wait until the notch on the test output is
    # shown: a pointer arriving before the surface hovers nothing.
    for _ in {1..50}; do
      [[ $(quickshell ipc --path "$config_path" call notch get | jq -r '.screens.BUCHTEST.shown') == true ]] && break
      sleep 0.1
    done
    sleep 0.3
    centre=$(jq '.width / .scale / 2 | floor' <<<"$monitor")
    notch_state() { quickshell ipc --path "$config_path" call notch get | jq -r '.screens.BUCHTEST.expanded'; }
    # What it shows, not only that it opened: an empty notch must fail.
    notch_rows() { quickshell ipc --path "$config_path" call notch get | jq -r '.screens.BUCHTEST.rows | length'; }
    notch_get() { quickshell ipc --path "$config_path" call notch get | jq -r "$1"; }
    # poll_for WANT CMD...: CMD's output until it is WANT, at most about 3 s (under
    # load transitions take longer); prints the last reading.
    poll_for() {
      local want=$1 got=""
      shift
      for _ in {1..30}; do
        got=$("$@" 2>/dev/null) || got=""
        [[ $got == "$want" ]] && break
        sleep 0.1
      done
      printf '%s' "$got"
    }
    # focus_buchtest: SUPER+R and `notch expand` act on the focused monitor
    # (PanelService.focusedScreen), and focus can leave BUCHTEST for the nested
    # window's other output when the host's pointer or keyboard enters it
    # (testing.md pitfalls 229, 246). Focus it, put the pointer back on it, and wait
    # until Hyprland says so; DIAG lines if it never does.
    buchtest_focused() { hyprctl -j monitors 2>/dev/null | jq -e '.[] | select(.name == "BUCHTEST") | .focused' >/dev/null; }
    focus_diag() {
      printf 'DIAG focus: %s  cursor: %s  bars: %s\n' "$(hyprctl -j monitors | jq -c '[.[] | {name, focused}]')" \
        "$(hyprctl cursorpos)" "$(notch_get '.bars | keys | join(",")')"
    }
    focus_buchtest() {
      for _ in 1 2 3; do
        hyprctl dispatch 'hl.dsp.focus({ monitor = "BUCHTEST" })' >/dev/null 2>&1 || true
        pointer_at "$centre" "$bottom" || true
        for _ in {1..10}; do buchtest_focused && return 0; sleep 0.1; done
      done
      printf 'note     BUCHTEST did not take the focus (%s)\n' "$1"
      focus_diag
      return 1
    }
    pointer_at "$centre" 12 || true
    hover_readings=$pointer_readings
    sleep 0.6
    rested=$(notch_state)
    "$project_dir/scripts/nested-pointer" click "$centre" 12 >/dev/null 2>&1 || true
    opened=""
    for _ in {1..30}; do
      sleep 0.1
      opened=$(notch_state)
      [[ $opened == true ]] && break
    done
    rows=$(notch_rows)
    if [[ ${rows:-0} -gt 0 ]]; then
      printf 'ok       the expanded notch shows %s rows\n' "$rows"
    else
      printf 'failed   the expanded notch is empty (rows: %s)\n' "$rows"
      status=1
    fi
    "$project_dir/scripts/nested-pointer" click "$centre" "$bottom" >/dev/null 2>&1 || true
    clicked=""
    for _ in {1..30}; do
      sleep 0.1
      clicked=$(notch_state)
      [[ $clicked == false ]] && break
    done
    if [[ $rested == false && $opened == true && $clicked == false ]]; then
      printf 'ok       the notch opens on a click, not under a resting pointer, and closes on a click elsewhere\n'
    else
      printf 'failed   notch click (under the pointer: %s, after a click: %s, after a click elsewhere: %s; cursor at %s)\n' \
        "$rested" "$opened" "$clicked" "$hover_readings"
      status=1
    fi
    # The open notch's pages: it opens on Start, `notch page` shows each listed page
    # (built as shown, so warnings reach the log) and refuses unknown names; reopened
    # it is on Start.
    notch_page() { quickshell ipc --path "$config_path" call notch get | jq -r '.screens.BUCHTEST.page'; }
    focus_buchtest "notch pages" || true
    quickshell ipc --path "$config_path" call notch expand >/dev/null
    poll_for true notch_state >/dev/null
    first_page=$(poll_for start notch_page)
    notch_pages=$(quickshell ipc --path "$config_path" call notch get | jq -r '.screens.BUCHTEST.pages | join(" ")')
    missed=""
    for name in $notch_pages; do
      quickshell ipc --path "$config_path" call notch page "$name" >/dev/null
      [[ $(poll_for "$name" notch_page) == "$name" ]] || missed+=" $name"
    done
    unknown=$(quickshell ipc --path "$config_path" call notch page nowhere)
    quickshell ipc --path "$config_path" call notch collapse >/dev/null
    poll_for false notch_state >/dev/null
    focus_buchtest "notch reopened" || true
    quickshell ipc --path "$config_path" call notch expand >/dev/null
    poll_for true notch_state >/dev/null
    reopened=$(poll_for start notch_page)
    quickshell ipc --path "$config_path" call notch collapse >/dev/null
    poll_for false notch_state >/dev/null
    if [[ $first_page == start && $notch_pages == start* && -z $missed && $unknown == false && $reopened == start ]]; then
      printf 'ok       the open notch shows its pages (%s) and opens on Start again\n' "$notch_pages"
    else
      printf 'failed   notch pages (first: %s, pages: %s, not shown:%s, unknown: %s, reopened on: %s)\n' \
        "$first_page" "$notch_pages" "${missed:- none}" "$unknown" "$reopened"
      status=1
    fi
    # The movable notch: hyprland.lua's ALT+button bind writes "start SCREEN X Y"
    # into the file the shell watches, the overlay follows, "end" lands it at the
    # nearest edge; off home along the top the windows stay below it, dragged back to
    # the middle it is home. The bind's lines are written here: a nested virtual
    # keyboard's modifiers do not reach Hyprland's mouse binds, so only the shell's
    # half is walked.
    if [[ -x "$project_dir/scripts/nested-pointer" ]]; then
      notch_place() { quickshell ipc --path "$config_path" call notch get | jq -c '.places.BUCHTEST.offset // "home"'; }
      top_reserved() { hyprctl -j monitors | jq -r '.[] | select(.name == "BUCHTEST") | .reserved[1]'; }
      drag_signal="${XDG_RUNTIME_DIR:-/tmp}/buchhwin-shell/notch-drag-$HYPRLAND_INSTANCE_SIGNATURE"
      drag_notch() {
        local steps=() step=$(( ($2 - $1) / 40 ))
        for _ in $(seq 1 40); do steps+=(nudge "$step" 0 sleep 8); done
        pointer_at "$1" 12 || true
        printf 'start BUCHTEST %s %s %s\n' "$(( monitor_x + $1 ))" "$(( monitor_y + 12 ))" "$RANDOM" > "$drag_signal"
        sleep 0.3
        "$project_dir/scripts/nested-pointer" "${steps[@]}" sleep 200 >/dev/null 2>&1 || true
        printf 'end %s\n' "$RANDOM" > "$drag_signal"
      }
      # Each landing polled until both the place and the windows' band say so (the
      # band follows the remap a moment later).
      moved_off() { [[ $(notch_place) != '"home"' && $(top_reserved) -gt 0 ]] 2>/dev/null && echo yes; }
      moved_home() { [[ $(notch_place) == '"home"' && $(top_reserved) -gt 0 ]] 2>/dev/null && echo yes; }
      drag_notch "$centre" "$(( centre / 3 ))"
      poll_for yes moved_off >/dev/null
      moved=$(notch_place); moved_reserve=$(top_reserved)
      drag_notch "$(( centre / 3 ))" "$(( centre + 10 ))"
      poll_for yes moved_home >/dev/null
      homed=$(notch_place); homed_reserve=$(top_reserved)
      pointer_at "$centre" "$bottom" || true
      # notch_place is JSON: home reads as the quoted string.
      if [[ $moved != '"home"' && $moved != null && ${moved_reserve:-0} -gt 0 && $homed == '"home"' && ${homed_reserve:-0} -gt 0 ]]; then
        printf 'ok       the notch moves with ALT along the top, keeping its band, and snaps home again\n'
      else
        printf 'failed   notch drag (moved to: %s, band: %s; back: %s, band: %s)\n' "$moved" "$moved_reserve" "$homed" "$homed_reserve"
        status=1
        quickshell ipc --path "$config_path" call notch home BUCHTEST >/dev/null 2>&1 || true
      fi
      # On a side: the top is free, a resting pointer on the tab does not open it, a
      # click does, a click elsewhere closes it.
      quickshell ipc --path "$config_path" call notch place BUCHTEST left 0.5 >/dev/null 2>&1 || true
      # Shown on the left edge and the top free; a pointer arriving before the
      # remapped surface hovers nothing, so a moment more as at the first click.
      side_ready() {
        [[ $(top_reserved) == 0 && $(notch_get '"\(.screens.BUCHTEST.edge) \(.screens.BUCHTEST.shown)"') == "left true" ]] && echo yes
      }
      poll_for yes side_ready >/dev/null
      sleep 0.3
      side_reserve=$(top_reserved)
      side_y=$(( $(jq '.height / .scale | floor' <<<"$monitor") / 2 ))
      pointer_at 6 "$side_y" || true
      sleep 1
      side_hover=$(notch_state)
      "$project_dir/scripts/nested-pointer" click 6 "$side_y" >/dev/null 2>&1 || true
      side_open=""
      for _ in {1..20}; do sleep 0.1; side_open=$(notch_state); [[ $side_open == true ]] && break; done
      "$project_dir/scripts/nested-pointer" click "$centre" "$bottom" >/dev/null 2>&1 || true
      side_shut=""
      for _ in {1..30}; do sleep 0.1; side_shut=$(notch_state); [[ $side_shut == false ]] && break; done
      quickshell ipc --path "$config_path" call notch home BUCHTEST >/dev/null 2>&1 || true
      sleep 1
      if [[ ${side_reserve:-1} == 0 && $side_hover == false && $side_open == true && $side_shut == false ]]; then
        printf 'ok       on a side the notch frees the top and opens on a click only\n'
      else
        printf 'failed   notch on a side (band: %s, on hover: %s, clicked: %s, after a click elsewhere: %s)\n' \
          "$side_reserve" "$side_hover" "$side_open" "$side_shut"
        status=1
      fi
      # SUPER+R goes through the nested keyboard: without it these two are skipped.
      if (( ! keys_built )); then
        printf 'skip     notch bar and busy steps (no scripts/nested-keys)\n'
      else
        # Grown into a bar: SUPER+R on a notch moved along the top brings it home under a
        # band across the top, SUPER+R again gives it back its place.
        bar_layer() { hyprctl -j layers | jq -r '[.BUCHTEST.levels[][] | select(.namespace == "buchhwin-notch-bar")] | length'; }
        home_band=$(top_reserved)
        # Read from the layers, not `notch get`: where the notch is drawn, not stored.
        notch_x() { hyprctl -j layers | jq -r '[.BUCHTEST.levels[][] | select(.namespace == "buchhwin-notch")][0].x'; }
        notch_home() { notch_get '.screens.BUCHTEST.home'; }
        bar_stored() { notch_get '.bars | has("BUCHTEST")'; }
        # The side step ended with the notch sent home: where home is drawn.
        poll_for true notch_home >/dev/null
        home_x=$(notch_x)
        quickshell ipc --path "$config_path" call notch place BUCHTEST top 0.25 >/dev/null 2>&1 || true
        poll_for false notch_home >/dev/null
        focus_buchtest "first SUPER+R" || true
        "$project_dir/scripts/nested-keys" combo SUPER+R >/dev/null 2>&1 || true
        bar_on=$(poll_for 1 bar_layer)
        bar_band=$(poll_for "$home_band" top_reserved)
        bar_stored=$(bar_stored)
        bar_notch_x=$(poll_for "$home_x" notch_x)
        focus_buchtest "second SUPER+R" || true
        "$project_dir/scripts/nested-keys" combo SUPER+R >/dev/null 2>&1 || true
        bar_off=$(poll_for 0 bar_layer)
        # Back off home: the notch reports itself away from home and is drawn elsewhere
        # (the stored place, which the band never writes, would pass either way).
        bar_back=$(poll_for false notch_home)
        drawn_away() { local x; x=$(notch_x); [[ $x =~ ^-?[0-9]+$ && $x != "$home_x" ]] && echo yes; }
        back_x=""
        if [[ $(poll_for yes drawn_away) == yes ]]; then back_x=$(notch_x); fi
        quickshell ipc --path "$config_path" call notch home BUCHTEST >/dev/null 2>&1 || true
        poll_for true notch_home >/dev/null
        if [[ $bar_on == 1 && $bar_stored == true && $bar_band == "$home_band" && $bar_notch_x == "$home_x" && $bar_off == 0 \
              && $bar_back == false && -n $back_x ]]; then
          printf 'ok       SUPER+R grows the notch into a bar at home and gives it back its place\n'
        else
          printf 'failed   notch bar (band: %s, stored: %s, windows band %s vs %s, notch at %s vs home %s, closed: %s, at home after: %s, drawn at %s)\n' \
            "$bar_on" "$bar_stored" "$bar_band" "$home_band" "$bar_notch_x" "$home_x" "$bar_off" "$bar_back" "${back_x:-home}"
          focus_diag
          status=1
        fi
        # At home the notch opens under the band (the band goes in while it is busy), and
        # a band closed there keeps its empty surface for the next SUPER+R.
        notch_busy() { quickshell ipc --path "$config_path" call notch get | jq -r '.screens.BUCHTEST.busy'; }
        # From no band anywhere, whatever the step before left: a band at home keeps its
        # surface when closed, so only `.bars` tells on from off.
        for name in $(notch_get '.bars | keys[]'); do
          quickshell ipc --path "$config_path" call notch setBar "$name" false >/dev/null 2>&1 || true
        done
        poll_for false bar_stored >/dev/null
        focus_buchtest "SUPER+R under the band" || true
        "$project_dir/scripts/nested-keys" combo SUPER+R >/dev/null 2>&1 || true
        busy_band=$(poll_for true bar_stored)
        focus_buchtest "expand under the band" || true
        quickshell ipc --path "$config_path" call notch expand >/dev/null 2>&1 || true
        busy_open=$(poll_for true notch_busy)
        quickshell ipc --path "$config_path" call notch collapse >/dev/null 2>&1 || true
        busy_shut=$(poll_for false notch_busy)
        focus_buchtest "SUPER+R closing the band" || true
        "$project_dir/scripts/nested-keys" combo SUPER+R >/dev/null 2>&1 || true
        kept_stored=$(poll_for false bar_stored)
        # Kept is a surface that does not go: read once it had time to.
        sleep 0.5
        kept=$(bar_layer)
        if [[ $busy_band == true && $busy_open == true && $busy_shut == false && $kept == 1 && $kept_stored == false ]]; then
          printf 'ok       under the band the notch still opens, and a band closed at home keeps its surface\n'
        else
          printf 'failed   notch busy under the band (band: %s, opened: %s, closed: %s, surface kept: %s, still stored: %s)\n' \
            "$busy_band" "$busy_open" "$busy_shut" "$kept" "$kept_stored"
          focus_diag
          status=1
        fi
      fi
    fi
  fi
fi

# The dock (nested only, IPC only): the sandbox has it off and it is not built
# while off, so it is turned on here to get its warnings into the log. After the
# pointer steps, so it never sits under their clicks; off again at the end.
if [[ ${1:-} == --nested ]]; then
  ipc_call() { quickshell ipc --path "$config_path" call "$@" 2>/dev/null || true; }
  # Settings is a window, not the active panel: `popup get` never names it.
  settings_is() {
    local want=$1 state=""
    for _ in {1..30}; do
      state=$(ipc_call settings isOpen)
      [[ $state == "$want" ]] && break
      sleep 0.1
    done
    printf '%s' "$state"
  }
  popup_is() {
    local want=$1 state=""
    for _ in {1..30}; do
      state=$(ipc_call popup get)
      [[ $state == "$want" ]] && break
      sleep 0.1
    done
    printf '%s' "$state"
  }
  dock_ready='.enabled == true and .screens > 0 and .items > 0'
  ipc_call dock setEnabled true >/dev/null
  dock_state=""
  for _ in {1..30}; do
    dock_state=$(ipc_call dock get)
    [[ $(jq -r "$dock_ready" <<<"$dock_state" 2>/dev/null) == true ]] && break
    sleep 0.1
  done
  if [[ $(jq -r "$dock_ready" <<<"$dock_state" 2>/dev/null) == true ]]; then
    printf 'ok       the dock is on (%s)\n' \
      "$(jq -r '"\(.items) items, \(.screens) screens, shown on \(.shown)"' <<<"$dock_state")"
  else
    printf 'failed   the dock (get: %s)\n' "${dock_state:-none}"
    status=1
  fi
  # The dock's menu for its first app, and closed again.
  menu_opened=false
  for _ in {1..30}; do
    [[ $(ipc_call dock menu 0) == true ]] && { menu_opened=true; break; }
    sleep 0.1
  done
  shown_menu=$(popup_is dockMenu)
  ipc_call popup close >/dev/null
  shut=$(popup_is "")
  if [[ $menu_opened == true && $shown_menu == dockMenu && -z $shut ]]; then
    printf 'ok       the dock menu opens and closes\n'
  else
    printf 'failed   the dock menu (menu 0: %s, popup: %s, after close: %s)\n' "$menu_opened" "${shown_menu:-none}" "${shut:-none}"
    status=1
  fi
  ipc_call dock setEnabled false >/dev/null
  for _ in {1..30}; do
    [[ $(ipc_call dock get | jq -r '.enabled' 2>/dev/null) == false ]] && break
    sleep 0.1
  done
  # Everything else built only when it opens (Settings pages, control center
  # pages, popup bodies, panels no step above opens) is opened and closed once so
  # its warnings reach the log. Not Network and Bluetooth: they would scan with the
  # host's NetworkManager and BlueZ. Page ids come from PAGES alone.
  not_opened=()
  walked=0
  pages=$(sed -n '/^const PAGES/,/^]/s/^[[:space:]]*{ id: "\([A-Za-z]*\)".*/\1/p' "$project_dir/services/settings/SettingsNavLogic.js")
  first=1
  for page in $pages; do
    case $page in network | bluetooth) continue ;; esac
    if [[ $(ipc_call settings open "$page") != true ]]; then not_opened+=("settings $page"); continue; fi
    if (( first )); then
      [[ $(settings_is true) == true ]] || not_opened+=("settings")
      first=0
    fi
    walked=$(( walked + 1 ))
    sleep 0.3
  done
  ipc_call settings close >/dev/null
  [[ $(settings_is false) == false ]] || not_opened+=("settings (did not close)")
  (( walked >= 10 )) || not_opened+=("settings pages (only $walked found in SettingsNavLogic.js)")
  first=1
  for page in audio dnd power tray; do
    # A page id the IPC does not know answers false and builds nothing.
    if [[ $(ipc_call controlCenter openPage "$page") != true ]]; then not_opened+=("controlCenter $page"); continue; fi
    if (( first )); then
      [[ $(popup_is controlCenter) == controlCenter ]] || not_opened+=("controlCenter")
      first=0
    fi
    walked=$(( walked + 1 ))
    sleep 0.3
  done
  ipc_call controlCenter close >/dev/null
  [[ -z $(popup_is "") ]] || not_opened+=("controlCenter (did not close)")
  # At a screen x like a pill click: a negative number would read as an option.
  for popup in vpn media volume battery weather events privacy system; do
    if [[ $(ipc_call popup open "$popup" 600) != true || $(popup_is "${popup}Popup") != "${popup}Popup" ]]; then
      not_opened+=("popup $popup")
    fi
    walked=$(( walked + 1 ))
    ipc_call popup close >/dev/null
    [[ -z $(popup_is "") ]] || not_opened+=("popup $popup (did not close)")
  done
  for panel in notifications overview clipboard emoji wallpaperPicker powerMenu; do
    ipc_call "$panel" open >/dev/null
    [[ $(popup_is "$panel") == "$panel" ]] || not_opened+=("$panel")
    walked=$(( walked + 1 ))
    ipc_call "$panel" close >/dev/null
    [[ -z $(popup_is "") ]] || not_opened+=("$panel (did not close)")
  done
  # The lazy panels the walk above misses, compiled on first open: each opens once
  # without sending anything (Wi-Fi dialog, sample pairing).
  for lazy in shortcutSheet wifiPassword pairing; do
    case $lazy in
      shortcutSheet) ipc_call shortcuts openSheet >/dev/null ;;
      wifiPassword) ipc_call network passwordDialog Example >/dev/null ;;
      pairing) ipc_call bluetooth previewPairing confirm >/dev/null ;;
    esac
    [[ $(popup_is "$lazy") == "$lazy" ]] || not_opened+=("$lazy")
    walked=$(( walked + 1 ))
    ipc_call popup close >/dev/null
    [[ -z $(popup_is "") ]] || not_opened+=("$lazy (did not close)")
  done
  # The dashboard's day pane, built on its first use: a day, then the new-event form in a
  # dry run (nothing is sent).
  ipc_call dashboard day "$(date +%F)" >/dev/null
  pane=""
  for _ in {1..30}; do pane=$(ipc_call dashboard get | jq -r '.pane' 2>/dev/null); [[ $pane == list ]] && break; sleep 0.1; done
  [[ $(popup_is dashboard) == dashboard && $pane == list ]] || not_opened+=("dashboard day pane (pane: ${pane:-none})")
  ipc_call calendar editorPreview >/dev/null
  pane=$(ipc_call dashboard get | jq -r '.pane' 2>/dev/null)
  [[ $(popup_is dashboard) == dashboard && $pane == form ]] || not_opened+=("dashboard event form (pane: ${pane:-none})")
  walked=$(( walked + 2 ))
  ipc_call popup close >/dev/null
  [[ -z $(popup_is "") ]] || not_opened+=("dashboard with its day pane (did not close)")
  if (( ${#not_opened[@]} == 0 )); then
    printf 'ok       %d settings pages, control center pages, popups and panels open and close\n' "$walked"
  else
    printf 'failed   of %d surfaces opened one by one, these did not open or close: %s\n' "$walked" "${not_opened[*]}"
    status=1
    ipc_call popup close >/dev/null
    ipc_call settings close >/dev/null
  fi

  # A nested shell never asks for the host's notification name; asking is what a
  # lost BUCHHWIN_NESTED looks like.
  if [[ ${BUCHHWIN_NESTED_NOTIFICATIONS:-0} != 1 ]]; then
    server=$(ipc_call notifications get)
    if [[ $(jq -r '.serverWanted == false and .server == false' <<<"$server" 2>/dev/null) == true ]]; then
      printf 'ok       the nested shell leaves the notification name to the host\n'
    else
      printf 'failed   the nested shell wants the notification name (notifications get: %s)\n' "${server:-none}"
      status=1
    fi
  fi

  # A configuration reload keeps every workspace on its monitor and BUCHTEST where
  # it was (Settings > Shortcuts saves and deploys reload the live session alike).
  placement() {
    { hyprctl -j workspaces | jq -c '[.[] | select(.id > 0) | {id, monitor}] | sort_by(.id)'
      hyprctl -j monitors | jq -c '[.[] | {name, x, y}] | sort_by(.name)'
      ipc_call workspaces get | jq -c '.offsets' ; } 2>/dev/null || true
  }
  placed_before=$(placement)
  placed_after=""
  # Only ever the nested compositor, by the signature nested-session.sh wrote.
  nested_signature=$(cat "$base/instance" 2>/dev/null) || nested_signature=""
  if [[ -z $nested_signature || ${HYPRLAND_INSTANCE_SIGNATURE:-} != "$nested_signature" ]]; then
    printf 'failed   no configuration reload: HYPRLAND_INSTANCE_SIGNATURE is not the nested session'"'"'s\n'
    status=1
  else
    # Hyprland answers "ok" once it read the configuration again; anything else and
    # an unchanged placement proves nothing.
    reloaded=$(hyprctl reload 2>&1) || true
    # The shell re-plans 400 ms after the reload and restores a saved layout at
    # 800 ms: read after both, and once more if it was still moving.
    for _ in 1 2; do
      sleep 1.5
      placed_after=$(placement)
      [[ $placed_after == "$placed_before" ]] && break
    done
    if [[ $reloaded != ok ]]; then
      printf 'failed   hyprctl reload did not reload the configuration: %s\n' "${reloaded:-no answer}"
      status=1
    elif [[ -n $placed_before && $placed_after == "$placed_before" ]]; then
      printf 'ok       a configuration reload keeps the workspaces and BUCHTEST in place\n'
    else
      printf 'failed   a configuration reload moved things:\n         before %s\n         after  %s\n' \
        "$(tr '\n' ' ' <<<"$placed_before")" "$(tr '\n' ' ' <<<"$placed_after")"
      status=1
    fi
  fi
fi

log=$(instance_log)
problems=$(grep -E 'WARN|ERROR|CRIT|TypeError|ReferenceError|is not a type|Cannot assign|Unable to assign' <<<"$log" \
  | grep -vE "$known_warnings" || true)
if [[ -n $problems ]]; then
  printf 'Log problems:\n%s\n' "$problems"
  status=1
else
  printf 'ok       log has no shell warnings\n'
fi

# The way out (nested only, unless kept): warnings while the shell stops are
# otherwise never read. It is stopped over IPC as reload-shell.sh does, and its
# log from then on is checked the same way.
if [[ ${1:-} == --nested && ${BUCHHWIN_SMOKE_KEEP:-0} != 1 ]]; then
  shell_log="$base/state/buchhwin-shell/quickshell.log"
  # A log that is not there would make the check below pass having read nothing.
  log_there=0 logged=0
  if [[ -r $shell_log ]]; then log_there=1; logged=$(wc -l <"$shell_log"); fi
  quickshell kill --path "$config_path" >/dev/null 2>&1 || true
  stopped=0
  for _ in {1..100}; do
    listed=$(quickshell list --path "$config_path" --json 2>/dev/null) || listed=""
    if [[ $listed != *'"id"'* ]]; then stopped=1; break; fi
    sleep 0.1
  done
  # Its last lines can land a moment after the instance is gone.
  sleep 0.3
  goodbye=$(tail -n +"$(( logged + 1 ))" "$shell_log" 2>/dev/null | sed -E 's/\x1b\[[0-9;]*m//g' || true)
  problems=$(grep -E 'WARN|ERROR|CRIT|TypeError|ReferenceError|is not a type|Cannot assign|Unable to assign' <<<"$goodbye" \
    | grep -vE "$known_warnings" || true)
  if (( ! stopped )); then
    printf 'failed   the shell did not stop over IPC within 10 s\n'
    status=1
  elif (( ! log_there )); then
    printf 'failed   no shell log at %s to check its way out\n' "$shell_log"
    status=1
  elif [[ -n $problems ]]; then
    printf 'Log problems while the shell stopped:\n%s\n' "$problems"
    status=1
  else
    printf 'ok       the shell stops without warnings\n'
  fi
  # Its instance directory is no use once the run passed (the sandbox keeps the
  # log); a failed run keeps it for `quickshell log --id`.
  if (( stopped && status == 0 )) && [[ -r "$project_dir/scripts/lib/quickshell-dirs.sh" ]]; then
    # shellcheck source=lib/quickshell-dirs.sh
    source "$project_dir/scripts/lib/quickshell-dirs.sh"
    quickshell_remove_instance "$instance"
  fi
fi
[[ $status -eq 0 && $skipped -eq 1 ]] && exit 77
exit "$status"
