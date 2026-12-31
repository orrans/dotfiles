#!/usr/bin/env zsh
# Claude Code status line: session name | task progress | ETA | state | model + dir + vcs
#
#   CRS │ task ████░░░░░░ 40% │ ETA 16:30 │ ⏳ working │ Opus ~/dev master
#
# The last part mirrors the p10k lean prompt. The progress part reads the
# "NN% done · ETA HH:MM" lines that rules/progress-reporting.md has Claude write.
input=$(cat)

cwd=$(printf '%s' "$input" | jq -r '.workspace.current_dir // empty')
model=$(printf '%s' "$input" | jq -r '.model.display_name // empty')
transcript=$(printf '%s' "$input" | jq -r '.transcript_path // empty')

# Load hash -d named-directory mappings (dirs.zsh + _local.zsh)
export DOTFILES="${DOTFILES:-$HOME/.dotfiles}"
[[ -f "$DOTFILES/dirs.zsh" ]] && source "$DOTFILES/dirs.zsh"
[[ -f "$DOTFILES/_local.zsh" ]] && source "$DOTFILES/_local.zsh"

# Substitute ~ and any hash -d aliases
display_cwd="${(D)cwd}"

# Git info
git_info=""
if [ -n "$cwd" ] && git -C "$cwd" rev-parse --git-dir &>/dev/null; then
  branch=$(git -C "$cwd" --no-optional-locks rev-parse --abbrev-ref HEAD 2>/dev/null)
  git_status=$(git -C "$cwd" --no-optional-locks status --porcelain 2>/dev/null)
  if [ -n "$git_status" ]; then
    # dirty — yellow
    git_info=" $(printf '\033[38;5;220m')${branch}*$(printf '\033[0m')"
  else
    # clean — green
    git_info=" $(printf '\033[38;5;76m')${branch}$(printf '\033[0m')"
  fi
fi

progress=""
label=""
if [ -n "$transcript" ] && [ -f "$transcript" ]; then
  # The name given with /rename, in magenta
  name=$(grep '^{"type":"custom-title"' "$transcript" | tail -n 1 | jq -r '.customTitle // empty' 2>/dev/null)
  [ -n "$name" ] && progress="$(printf '\033[38;5;170m')${name}$(printf '\033[0m') │ "

  report=$(tail -n 2000 "$transcript" \
    | jq -rR 'fromjson? | select(.type == "assistant") | .message.content[]?
              | select(.type == "text") | .text' 2>/dev/null \
    | grep -E '^[[:space:]*`]*[0-9]{1,3}% done' | tail -n 1)
  if [ -n "$report" ]; then
    percent=$(printf '%s' "$report" | grep -oE '[0-9]+' | head -n 1)
    percent=$((10#$percent))
    ((percent > 100)) && percent=100
    bar=""
    for ((i = 0; i < 10; i++)); do
      ((i < percent / 10)) && bar+="█" || bar+="░"
    done
    progress+="task $bar $percent% │ "
    eta=$(printf '%s' "$report" | grep -oE 'ETA ~?[0-9]{1,2}:[0-9]{2}' | head -n 1)
    [ -n "$eta" ] && ((percent < 100)) && progress+="$eta │ "
  fi

  # Text that ends in stop_reason "tool_use" is a note between two steps, not the
  # end of the turn. An interrupt and a local command such as /rename are written
  # as user entries, yet neither starts any work. The turn_duration entry closes a turn
  # and counts the background agents that will resume the session when they finish.
  state=$(tail -n 200 "$transcript" \
    | jq -rR 'fromjson?
        | if .subtype == "turn_duration" then
            (.pendingBackgroundAgentCount // 0 | if . > 0 then "agents \(.)" else "ended" end)
          else select(.type == "user" or .type == "assistant")
        | (.message.content | if type == "array" then (last // {}) else {type: "text", text: .} end) as $last
        | if .type == "assistant" then
            if $last.name == "AskUserQuestion" then "waiting"
            elif $last.type == "text" and .message.stop_reason != "tool_use" then "stopped"
            else "working" end
          elif ($last.text // "" | test("^\\[Request interrupted")) then "waiting"
          elif ($last.text // "" | test("^\\s*<local-command-stdout>")) then "stopped"
          else "working" end end' 2>/dev/null \
    | tail -n 1)
  # turn_duration has no count for background shells, so match each launch to its finish
  # notification or TaskStop result. A dev server never finishes, so at 100% shells are
  # ignored and the session counts as idle.
  if [ "$state" = ended ]; then
    state=stopped
    if [ "${percent:-0}" -lt 100 ]; then
      shells=$(grep -E '"backgroundTaskId":"|<task-notification>|"task_type":"local_bash"' "$transcript" \
        | jq -nR '[inputs | fromjson?
              | (.toolUseResult | objects | {started: .backgroundTaskId}, {ended: .task_id}),
                (select(.type == "queue-operation") | .content | strings | select(contains("<status>"))
                  | {ended: scan("<task-id>([^<]+)</task-id>")[0]})]
            | map(.started // empty) - map(.ended // empty) | length' 2>/dev/null)
      ((${shells:-0} > 0)) && state="shells $shells"
    fi
  fi
  # The transcript does not record an open permission prompt; claude-tmux-status flags it
  # with the time it opened. No hook reports the user's answer, so the flag outlives it by
  # as long as the approved call runs: the prompt is over once a call has started since
  # then and no call is left unstarted.
  if [ "$state" = working ] && [ -n "$TMUX_PANE" ]; then
    opened=$(tmux show -pqv -t "$TMUX_PANE" @claude_prompt 2>/dev/null)
    if [ -n "$opened" ]; then
      state=$(tail -n 200 "$transcript" \
        | jq -nRr --argjson opened "$opened" '[inputs | fromjson?] as $rows
            | [$rows[] | select(.type == "call-started")] as $started
            | [$rows[] | .message?.content? | arrays | .[]] as $parts
            | ([$parts[] | select(.type == "tool_use") | .id]
                - [$started[].toolUseId] - [$parts[] | .tool_use_id? // empty]) as $unstarted
            | if $unstarted == [] and any($started[];
                (.timestamp | sub("\\.[0-9]+"; "") | fromdate) >= $opened)
              then "working" else "waiting" end' 2>/dev/null)
      state=${state:-waiting}
    fi
  fi
  # A stopped session needs nothing from the user when its progress line says that the rest
  # waits on a pull request's reviewers or checks: "95% done, waiting on review". A line
  # with "you" or "your" in its reason asks the user for something as well.
  if [ "$state" = stopped ]; then
    state=waiting
    reason=$(printf '%s' "$report" | grep -oiE 'waiting (on|for) .*')
    if ! printf '%s' "$reason" | grep -qiwE 'you|your'; then
      held=$(printf '%s' "$reason" | grep -oiwE 'review|CI|checks|Bugbot|merge' | head -n 1)
      [ -n "$held" ] && state="held $held"
    fi
  fi
  # Neither does one whose task is at 100%.
  [ "$state" = waiting ] && [ "${percent:-0}" -eq 100 ] && state=idle
  # Claude Code dims text that has no color of its own, so each state is a bold badge:
  # black on orange for waiting on the user, white on blue for working or for running
  # agents and shells, black on green when nothing is needed from the user. The black is
  # 232, because the Catppuccin terminal theme redefines 16 as peach.
  case "$state" in
    idle) label="✓ idle" color="38;5;232;48;5;76" ;;
    held*) label="✓ waiting on ${state#held }" color="38;5;232;48;5;76" ;;
    waiting) label="✋ waiting for you" color="38;5;232;48;5;214" ;;
    working) label="⏳ working" color="38;5;231;48;5;26" ;;
    agents*) label="⏳ agents running: ${state#agents }" color="38;5;231;48;5;26" ;;
    shells*) label="⏳ shells running: ${state#shells }" color="38;5;231;48;5;26" ;;
  esac
  [ -n "$label" ] && progress+=$'\033[1;'"${color}m ${(U)label} "$'\033[0m │ '
fi
# The tmux pane border shows this same label (see .config/tmux/theme.tmux).
if [ -n "$TMUX_PANE" ]; then
  if [ -n "$label" ]; then
    tmux set -p -t "$TMUX_PANE" @claude_status "$label" &>/dev/null
  else
    tmux set -p -u -t "$TMUX_PANE" @claude_status &>/dev/null
  fi
fi
printf '%s' "$progress"

# Model in blue, cwd in cyan, git branch in green/yellow
printf "$(printf '\033[38;5;39m')%s$(printf '\033[0m') $(printf '\033[38;5;45m')%s$(printf '\033[0m')%s" \
  "$model" "$display_cwd" "$git_info"
