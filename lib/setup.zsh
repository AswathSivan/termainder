# termainder setup: the parts that change your files. Written to run under both zsh and bash.

# hooks_merge <settings.json text> <hook path>: the text with termainder's three Claude Code
# hooks added (or updated in place). Prints nothing and fails if the text cannot be used safely.
hooks_merge() {
  osascript -l JavaScript "${TERMAINDER_LIB:-${BASH_SOURCE[0]%/*}}/setup_hooks.js" merge "$1" "$2"
}

# hooks_unmerge <settings.json text>: the text with termainder's hooks removed and nothing else touched.
hooks_unmerge() {
  osascript -l JavaScript "${TERMAINDER_LIB:-${BASH_SOURCE[0]%/*}}/setup_hooks.js" unmerge "$1"
}

# The line setup puts in .zshrc. It runs `termainder init zsh` each time a shell starts, so it keeps
# working after the install folder changes (a Homebrew upgrade moves it).
# shellcheck disable=SC2016  # the $(...) must reach .zshrc unexpanded
_ZSHRC_LINE='eval "$(termainder init zsh)"'

# zshrc_remove <.zshrc text>: the text without our marker comment, our line, the source line an
# older install.sh wrote, and the blank line setup put in front of the marker.
zshrc_remove() {
  printf '%s\n' "$1" | awk -v line="$_ZSHRC_LINE" '
    function ours(s) { return s == "# termainder" || s == line || s ~ /^source ".*\/plugin\/termainder\.plugin\.zsh"$/ }
    { buf[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) {
        if (ours(buf[i])) continue
        if (buf[i] == "" && i < NR && buf[i + 1] == "# termainder") continue
        out[++n] = buf[i]
      }
      for (i = 1; i <= n; i++) print out[i]
    }'
}

# zshrc_add <.zshrc text>: the text with our marked line at the end, once. An older install.sh
# source line is replaced.
zshrc_add() {
  local base; base="$(zshrc_remove "$1")"
  if [[ -n "$base" ]]; then printf '%s\n\n# termainder\n%s\n' "$base" "$_ZSHRC_LINE"; else printf '# termainder\n%s\n' "$_ZSHRC_LINE"; fi
}

# backup_make <backups folder> <timestamp> <file>...: copy the files that exist into a new private
# folder named for the timestamp, and print its path. Prints nothing when none of them exist.
# Backups can hold secrets (settings.json), so the folders are 0700 and the copies 0600.
backup_make() {
  local root="$1" stamp="$2" dir f any=0 n=0
  shift 2
  for f in "$@"; do [[ -f "$f" ]] && any=1; done
  (( any )) || return 0
  ( umask 077; mkdir -p "$root" ) && chmod 700 "$root" || return 1
  dir="$root/$stamp"
  while ! mkdir -m 700 "$dir" 2>/dev/null; do
    n=$((n + 1)); (( n < 100 )) || return 1
    dir="$root/$stamp.$n"
  done
  for f in "$@"; do
    [[ -f "$f" ]] || continue
    cp "$f" "$dir/${f##*/}" && chmod 600 "$dir/${f##*/}" || return 1
  done
  printf '%s\n' "$dir"
}

# backup_prune <backups folder> <how many to keep>: remove all but the newest backups. Only folders
# named like a backup (YYYYMMDD-HHMMSS, optionally .N) are ever removed.
backup_prune() {
  local root="$1" keep="$2" name
  [[ "$keep" =~ ^[0-9]+$ ]] || { echo "termainder: backups to keep must be a number" >&2; return 1; }
  [[ -d "$root" ]] || return 0
  find "$root" -mindepth 1 -maxdepth 1 -type d | sed 's|.*/||' | grep -E '^[0-9]{8}-[0-9]{6}(\.[0-9]+)?$' | sort \
    | awk -v keep="$keep" '{ l[NR] = $0 } END { for (i = 1; i <= NR - keep; i++) print l[i] }' \
    | while IFS= read -r name; do [[ -d "$root/$name" ]] && rm -rf "${root:?}/$name"; done
  return 0
}

# hooks_normalize <settings.json text>: the same content, re-indented. Fails like hooks_merge on bad
# text. Setup compares against this to tell "already set up" from "needs a change" regardless of formatting.
hooks_normalize() {
  osascript -l JavaScript "${TERMAINDER_LIB:-${BASH_SOURCE[0]%/*}}/setup_hooks.js" normalize "$1"
}

# _xml_escape <text>: the text safe to put inside a plist <string>.
# (sed, not ${var//&/..}: newer bash treats & in a replacement as "the matched text".)
_xml_escape() {
  printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

# watch_plist <termainder program> <log file>: the LaunchAgent that runs `termainder watch` at login.
# Restarted only if it fails (a clean stop, or another watcher already running, is not retried in a hurry).
watch_plist() {
  local prog log
  prog="$(_xml_escape "$1")"; log="$(_xml_escape "$2")"
  cat <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.termainder.watch</string>
  <key>ProgramArguments</key>
  <array>
    <string>$prog</string>
    <string>watch</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <dict>
    <key>SuccessfulExit</key>
    <false/>
  </dict>
  <key>ThrottleInterval</key>
  <integer>60</integer>
  <key>ProcessType</key>
  <string>Background</string>
  <key>StandardErrorPath</key>
  <string>$log</string>
  <key>StandardOutPath</key>
  <string>$log</string>
</dict>
</plist>
PLIST
}

# hooks_list <settings.json text>: our hooks as "event<TAB>command" lines, nothing for other tools' hooks.
hooks_list() {
  osascript -l JavaScript "${TERMAINDER_LIB:-${BASH_SOURCE[0]%/*}}/setup_hooks.js" list "$1"
}

# stable_root <install folder>: the folder to write into config files. A Homebrew install lives in a
# versioned Cellar folder that an upgrade replaces, so use the permanent opt link beside it instead,
# keeping any folder inside the keg (libexec).
stable_root() {
  local rest
  if [[ "$1" == */Cellar/termainder/* ]]; then
    rest="${1#*/Cellar/termainder/}"
    if [[ "$rest" == */* ]]; then rest="/${rest#*/}"; else rest=""; fi
    printf '%s/opt/termainder%s\n' "${1%%/Cellar/*}" "$rest"
  else
    printf '%s\n' "$1"
  fi
}

# _setup_diff <label> <old text> <new text>: show a change as a unified diff.
_setup_diff() {
  local old new
  if [[ -n "$2" ]]; then old="$(printf '%s\n' "$2")"; else old=""; fi
  new="$(printf '%s\n' "$3")"
  diff -u -L "$1 (now)" -L "$1 (after setup)" <(printf '%s' "${old:+$old$'\n'}") <(printf '%s\n' "$new") || true
}

# setup_run <install folder> <yes: 0|1> <dry run: 0|1> <undo: 0|1> <watch at login: 0|1>: show what setup (or its undo) would
# change, ask, back up, apply. Needs history.zsh and notify.zsh.
setup_run() {
  local root="$1" yes="$2" dry="$3" undo="$4" watch="${5:-0}"
  local plist="$HOME/Library/LaunchAgents/com.termainder.watch.plist" pold="" pnew="" pchange=0 domain
  domain="gui/$(id -u)"
  local zshrc="${ZDOTDIR:-$HOME}/.zshrc" settings="$HOME/.claude/settings.json"
  local sounds="${TERMAINDER_SOUND_DIR:-$HOME/Library/Sounds}"
  local hook zold="" sold="" znew snew sbase f answer backup_dir verb=setup
  local -a sound_todo=() to_backup=()
  hook="$(stable_root "$root")/integrations/claude-code/termainder-hook"
  (( undo )) && verb="setup --undo"

  [[ -f "$zshrc" ]] && zold="$(cat "$zshrc")"
  [[ -f "$settings" ]] && sold="$(cat "$settings")"
  if (( undo )); then znew="$(zshrc_remove "$zold")"; else znew="$(zshrc_add "$zold")"; fi
  if ! sbase="$(hooks_normalize "$sold" 2>&1)"; then
    echo "termainder: $settings cannot be read as settings JSON, so nothing was changed." >&2
    echo "  $sbase" >&2
    echo "  Fix or move that file, then run 'termainder $verb' again." >&2
    return 1
  fi
  [[ -n "$sold" ]] || sbase=""
  if [[ -z "$sold" ]] && (( undo )); then
    snew=""
  elif (( undo )); then
    snew="$(hooks_unmerge "$sold")"
  elif ! snew="$(hooks_merge "$sold" "$hook" 2>&1)"; then
    echo "termainder: $settings cannot be used as it is, so nothing was changed." >&2
    echo "  $snew" >&2
    echo "  Fix or move that file, then run 'termainder setup' again." >&2
    return 1
  fi
  for f in "$root"/assets/sounds/termainder-*.aiff; do
    if (( undo )); then [[ -e "$sounds/${f##*/}" ]] && sound_todo+=("$sounds/${f##*/}")
    else cmp -s "$f" "$sounds/${f##*/}" 2>/dev/null || sound_todo+=("$f"); fi
  done

  [[ -f "$plist" ]] && pold="$(<"$plist")"
  if (( undo )); then pnew=""; elif (( watch )); then pnew="$(watch_plist "$(stable_root "$root")/bin/termainder" "$(history_dir)/watch.log")"; else pnew="$pold"; fi
  local zchange=0 schange=0
  [[ "$znew" != "$zold" ]] && zchange=1
  [[ "$snew" != "$sbase" ]] && schange=1
  [[ "$pnew" != "$pold" ]] && pchange=1
  if (( ! zchange && ! schange && ! pchange && ${#sound_todo[@]} == 0 )); then
    if (( undo )); then echo "termainder: nothing to undo."; else echo "termainder: already set up. Nothing to change."; fi
    return 0
  fi

  echo "termainder $verb will make these changes:"
  if (( zchange )); then
    echo; if (( undo )); then echo "1. Stop loading termainder in new terminals ($zshrc)"; else echo "1. Load termainder in new terminals ($zshrc)"; fi
    _setup_diff "$zshrc" "$zold" "$znew"; to_backup+=("$zshrc")
  fi
  if (( schange )); then
    echo; if (( undo )); then echo "2. Remove termainder's Claude Code hooks ($settings)"; else echo "2. Claude Code hooks ($settings)"; fi
    _setup_diff "$settings" "$sbase" "$snew"; to_backup+=("$settings")
  fi
  if (( ${#sound_todo[@]} )); then
    echo; if (( undo )); then echo "3. Remove ${#sound_todo[@]} termainder sound file(s) from $sounds"; else echo "3. Copy ${#sound_todo[@]} sound file(s) to $sounds"; fi
  fi
  if (( ! undo )) && ! command -v termainder > /dev/null 2>&1; then
    echo "Warning: 'termainder' is not on your PATH. The line added to .zshrc runs 'termainder init zsh',"
    echo "so new terminals will not find it until the folder that holds the command is on your PATH."
  fi
  if (( pchange )); then
    echo; if (( undo )); then echo "4. Stop 'termainder watch' at login and remove its LaunchAgent ($plist)"; else echo "4. Start 'termainder watch' at login (LaunchAgent $plist)"; fi
    _setup_diff "$plist" "$pold" "$pnew"; [[ -z "$pold" ]] || to_backup+=("$plist")
  fi
  echo

  if (( dry )); then echo "Dry run. Nothing was changed."; return 0; fi
  if [[ "$yes" != 1 ]]; then
    if [[ ! -t 0 ]]; then
      echo "termainder: nobody to ask. Run it from a terminal, or add --yes to confirm in advance." >&2; return 1
    fi
    printf 'Make these changes? [y/N] ' >&2
    read -r answer || answer=n
    [[ "$answer" == y || "$answer" == Y || "$answer" == yes ]] || { echo "Nothing was changed."; return 0; }
  fi

  if (( ${#to_backup[@]} )); then
    backup_dir="$(backup_make "$(history_dir)/backups" "$(date +%Y%m%d-%H%M%S)" "${to_backup[@]}")" || { echo "termainder: could not make a backup, so nothing was changed." >&2; return 1; }
    [[ -z "$backup_dir" ]] || echo "Backed up the originals to $backup_dir"
  fi
  # Written through the path, not replaced, so a symlinked file stays a symlink.
  if (( zchange )); then mkdir -p "${zshrc%/*}" && printf '%s\n' "$znew" > "$zshrc"; fi
  if (( schange )); then mkdir -p "${settings%/*}" && printf '%s\n' "$snew" > "$settings"; fi
  if (( ${#sound_todo[@]} )); then
    if (( undo )); then rm -f "${sound_todo[@]}"; else mkdir -p "$sounds" && cp "${sound_todo[@]}" "$sounds/"; fi
  fi
  if (( pchange )); then
    if (( undo )); then
      if command -v launchctl > /dev/null 2>&1; then launchctl bootout "$domain/com.termainder.watch" > /dev/null 2>&1 || true; fi
      rm -f "$plist"
    else
      # launchd opens the log before it starts the job, so the private folder must exist first.
      ( umask 077; mkdir -p "$(history_dir)" ) && mkdir -p "${plist%/*}" && printf '%s\n' "$pnew" > "$plist"
      if command -v launchctl > /dev/null 2>&1; then
        launchctl bootout "$domain/com.termainder.watch" > /dev/null 2>&1 || true
        launchctl bootstrap "$domain" "$plist" > /dev/null 2>&1 \
          || echo "termainder: could not start watch now. It is installed and starts at your next login."
      fi
    fi
  fi
  backup_prune "$(history_dir)/backups" 5

  if (( undo )); then
    echo "Done. termainder's setup is removed. Open a new terminal tab for it to take effect."
    echo "The termainder command itself is still installed: remove it with 'brew uninstall termainder' or by deleting its folder."
    return 0
  fi
  echo "Done. Open a new terminal tab to load it."
  if (( ! watch )) && [[ ! -f "$plist" ]]; then
    echo "Tip: run 'termainder setup --watch' to also start 'termainder watch' at login, so commands in bash, fish and editor terminals are covered too."
  fi
  # macOS does not say whether a banner was shown, so success only means osascript did not fail.
  if send_notification "✅ termainder" "Setup complete. Notifications are working." "$(sound_for "done")" > /dev/null 2>&1; then
    echo "A test banner was sent. If you did not see it, open System Settings > Notifications > Script Editor,"
    echo "turn on Allow Notifications, set the alert style to Persistent, and check that no Focus mode is on."
  else
    echo "termainder: could not send the test banner. macOS may be blocking it."
    echo "Open System Settings > Notifications > Script Editor and allow notifications (the entry appears after"
    echo "the first banner), then run 'termainder test'. If macOS asks to let osascript control Terminal or"
    echo "iTerm2, allow it."
  fi
}

# setup_health: doctor's checks of what setup puts in place, one line each: "ok", "-" (not set up, and
# that is allowed) or "warning" with the fix. Reads only; never exits non-zero. Shell built-ins only
# (plus osascript for the JSON), because doctor must still work when the PATH is missing tools.
setup_health() {
  local zshrc="${ZDOTDIR:-$HOME}/.zshrc" settings="$HOME/.claude/settings.json"
  local sounds="${TERMAINDER_SOUND_DIR:-$HOME/Library/Sounds}"
  local text="" p ev cmd listing missing="" stale="" n=0 e line has_new=0 has_old=0
  p="$(command -v termainder 2>/dev/null)" || p=""
  if [[ -n "$p" ]]; then echo "ok       command  $p"
  else echo "warning  command  termainder is not on your PATH, so the line in .zshrc cannot find it. Fix: run ./install.sh from your clone, or add the folder that holds it to PATH."; fi

  [[ -f "$zshrc" ]] && text="$(<"$zshrc")"
  while IFS= read -r line; do
    [[ "$line" == "$_ZSHRC_LINE" ]] && has_new=1
    [[ "$line" =~ ^source\ \".*/plugin/termainder\.plugin\.zsh\"$ ]] && has_old=1
  done <<< "$text"
  if (( has_new )); then echo "ok       zsh      loaded from $zshrc"
  elif (( has_old )); then
    echo "warning  zsh      $zshrc has an older termainder line that breaks when the install folder moves. Fix: run 'termainder setup' to replace it."
  else echo "warning  zsh      termainder is not loaded in new terminals ($zshrc). Fix: run 'termainder setup'."; fi

  if [[ ! -f "$settings" ]]; then
    echo "-        Claude Code hooks are not set up (optional). Fix: run 'termainder setup'."
  elif ! command -v osascript > /dev/null 2>&1; then
    echo "-        Claude Code hooks not checked (osascript is missing)"
  elif ! listing="$(hooks_list "$(<"$settings")" 2> /dev/null)"; then
    echo "warning  Claude Code hooks  $settings is not valid JSON, or its hooks have an unexpected shape. Fix it by hand; setup will not change it until it is valid."
  elif [[ -z "$listing" ]]; then
    echo "-        Claude Code hooks are not set up (optional). Fix: run 'termainder setup'."
  else
    for ev in UserPromptSubmit Stop Notification; do
      [[ $'\n'"$listing" == *$'\n'"$ev"$'\t'* ]] || missing="$missing${missing:+, }$ev"
    done
    while IFS=$'\t' read -r ev cmd; do
      [[ -x "$cmd" ]] || stale="$stale${stale:+, }$cmd"
    done <<< "$listing"
    if [[ -n "$missing" ]]; then echo "warning  Claude Code hooks  missing for: $missing. Fix: run 'termainder setup'."
    elif [[ -n "$stale" ]]; then echo "warning  Claude Code hooks  point at a file that is not there: $stale. Fix: run 'termainder setup' to update them."
    else echo "ok       Claude Code hooks  all three events call the hook"; fi
  fi

  local plist="$HOME/Library/LaunchAgents/com.termainder.watch.plist" prog
  if [[ ! -f "$plist" ]]; then
    echo "-        watch at login is off (optional). Fix: run 'termainder setup --watch'."
  else
    prog="$(plutil -extract ProgramArguments.0 raw -o - "$plist" 2>/dev/null)" || prog=""
    if [[ ! -x "$prog" ]]; then
      echo "warning  watch   the LaunchAgent points at a file that is not there: ${prog:-unknown}. Fix: run 'termainder setup --watch' to update it."
    elif command -v launchctl > /dev/null 2>&1 && ! launchctl print "gui/$(id -u)/com.termainder.watch" > /dev/null 2>&1; then
      echo "warning  watch   the LaunchAgent is installed but not running. Fix: run 'termainder setup --watch' to load it."
    else
      echo "ok       watch    starts at login"
    fi
  fi

  for e in "done" fail attention; do [[ -f "$sounds/termainder-$e.aiff" ]] && n=$((n + 1)); done
  if (( n == 3 )); then echo "ok       sounds   $sounds"
  elif (( n == 0 )); then echo "-        sounds   our own sounds are not installed, so system sounds are used. Fix: run 'termainder setup'."
  else echo "warning  sounds   only $n of 3 termainder sounds are in $sounds. Fix: run 'termainder setup'."; fi
  return 0
}
