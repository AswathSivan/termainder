# termainder zsh plugin: notify when a long command finishes and you are away.
# Usage: source /path/to/termainder.plugin.zsh   (from ~/.zshrc)

_termainder_root="${${(%):-%x}:A:h:h}"
source "$_termainder_root/lib/decision.zsh"
source "$_termainder_root/lib/focus.zsh"
source "$_termainder_root/lib/notify.zsh"
source "$_termainder_root/lib/config.zsh"
source "$_termainder_root/lib/scan.zsh"
source "$_termainder_root/lib/redact.zsh"
source "$_termainder_root/lib/history.zsh"

zmodload zsh/datetime
zmodload -F zsh/stat b:zstat 2>/dev/null   # for config_refresh: a stat with no extra process
config_load

_termainder_preexec() {
  _termainder_cmd="$1"
  _termainder_start=$EPOCHSECONDS
}

# Must be the first precmd function, or another hook would clobber $?.
_termainder_precmd() {
  local code=$?
  [[ -n "$_termainder_start" ]] || return 0
  config_refresh   # pick up an edited config file
  local cmd="$_termainder_cmd" duration=$(( EPOCHSECONDS - _termainder_start ))
  local event=done finished=$EPOCHSECONDS; [[ "$code" == 0 ]] || event=fail
  unset _termainder_start _termainder_cmd

  # Cheap checks first; asking macOS for focus is slow.
  should_notify "$duration" "$code" "$cmd" 0 || return 0
  {
    history_record "$_termainder_root/lib" "$finished" "$duration" "$code" "$cmd"   # before the focus check: you may be looking at it
    should_notify "$duration" "$code" "$cmd" "$(focus_flag "${TTY:-}")" || exit 0
    send_notification "$(format_title "$code")" "$(format_body "$(display_command "$cmd")" "$duration" "$code")" "$(sound_for "$event")"
  } >/dev/null 2>&1 &!
  _termainder_pid=$!
}

preexec_functions=(${preexec_functions:#_termainder_preexec} _termainder_preexec)
precmd_functions=(_termainder_precmd ${precmd_functions:#_termainder_precmd})
