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

  # The session is in one of three states: "waiting" when it needs an answer from the user,
  # "working" while a turn or anything in the background runs, and "idle" otherwise.
  #
  # A message asks the user when it ends with a question, marks one with ❓, or has a
  # progress line that is "waiting on your …". Text that ends in stop_reason "tool_use" is
  # a note between two steps, not the end of the turn. An interrupt, a local command such
  # as /rename and the summary of a compaction are written as user entries, yet none of
  # them starts any work. The turn_duration entry closes a turn and counts the background
  # agents and workflows that will resume the session when they finish.
  read -r state agents < <(tail -n 200 "$transcript" \
    | jq -nRr '
        def asks: [splits("\n") | select(test("\\S"))]
          | any(.[]; test("^\\s*❓")
                or test("^[\\s*`]*[0-9]{1,3}% done.*waiting (on|for) [^.]*\\byour?\\b"; "i"))
            or (.[-1] // "" | test("\\?[\\s*_`\")]*$"));
        reduce (inputs | fromjson?) as $row ({state: "stopped", rest: "stopped", agents: 0};
          if $row.subtype == "turn_duration" then
            .agents = ($row.pendingBackgroundAgentCount // 0) + ($row.pendingWorkflowCount // 0)
            | .rest = (if .state == "waiting" then "waiting" else "stopped" end)
            | .state = .rest
          elif $row.isCompactSummary then .
          elif $row.type == "assistant" or $row.type == "user" then
            ($row.message.content
              | if type == "array" then last // {} else {type: "text", text: .} end) as $last
            | ($last.text // "") as $text
            | if $row.type == "assistant" then
                .agents = 0
                | if $last.name == "AskUserQuestion" then .state = "waiting"
                  elif $last.type == "text" and $row.message.stop_reason != "tool_use" then
                    .rest = (if $text | asks then "waiting" else "stopped" end) | .state = .rest
                  else .state = "working" end
              elif $text | test("^\\[Request interrupted") then .rest = "stopped" | .state = .rest
              elif $text | test("^\\s*<local-command-stdout>") then .state = .rest
              else .state = "working" end
          else . end)
        | "\(.state) \(.agents)"' 2>/dev/null)

  # The transcript does not record an open permission prompt; claude-tmux-status flags it
  # with the time it opened. No hook reports the user's answer, so the flag outlives it by
  # as long as the approved call runs: the prompt is over once a call that started since
  # then is running, or has ended with no call left unstarted. An unstarted call next to a
  # running one is only queued behind it.
  opened=""
  [ -n "$TMUX_PANE" ] && opened=$(tmux show -pqv -t "$TMUX_PANE" @claude_prompt 2>/dev/null)
  if [ "$state" = working ] && [ -n "$opened" ]; then
    state=$(tail -n 200 "$transcript" \
      | jq -nRr --argjson opened "$opened" '[inputs | fromjson?] as $rows
          | [$rows[] | select(.type == "call-started")] as $started
          | [$rows[] | .message?.content? | arrays | .[]] as $parts
          | [$parts[] | .tool_use_id? // empty] as $ended
          | ([$parts[] | select(.type == "tool_use") | .id]
              - [$started[].toolUseId] - $ended) as $unstarted
          | if any($started[];
              (.timestamp | sub("\\.[0-9]+"; "") | fromdate) >= $opened
              and ($unstarted == [] or [.toolUseId] - $ended != []))
            then "working" else "waiting" end' 2>/dev/null)
    state=${state:-waiting}
  fi

  running=""
  if [ "$state" = stopped ]; then
    # turn_duration has no count for background shells and listeners (Monitor), so match each
    # launch to its finish notification or TaskStop result. A listener also ends by itself
    # at its timeout. An agent that waits on its own background work is reported as
    # completed and left out of the count of turn_duration, yet it goes on by itself.
    read -r shells listeners parked < <(grep -E '"backgroundTaskId":"|"timeoutMs":|<task-notification>|"task_type":"' "$transcript" \
      | jq -nRr '[inputs | fromjson?
            | (.toolUseResult | objects | {shell: .backgroundTaskId}, {ended: .task_id}),
              (select((.toolUseResult | objects | .timeoutMs) and (.toolUseResult.persistent
                  or (.timestamp | sub("\\.[0-9]+"; "") | fromdate) + .toolUseResult.timeoutMs / 1000 > now))
                | {listener: .toolUseResult.taskId}),
              (select(.type == "queue-operation" and .operation == "enqueue")
                | .content | strings | select(contains("<status>"))
                | {ended: scan("<task-id>([^<]+)</task-id>")[0],
                   parked: contains("is waiting on its own background work</summary>")})]
          | map(select(.ended)) as $ends
          | (reduce $ends[] as $end ({}; .[$end.ended] = $end.parked) | map(select(.)) | length) as $parked
          | [map(.shell // empty), map(.listener // empty)]
          | map(. - ($ends | map(.ended)) | length) + [$parked] | join(" ")' 2>/dev/null)
    ((${agents:-0} == 0)) && agents=$parked
    # A dev server never finishes, so at 100% shells are ignored.
    [ "${percent:-0}" -eq 100 ] && shells=0
    for kind in agents shells listeners; do
      ((${(P)kind:-0} > 0)) && running+=" · $kind ${(P)kind}"
    done
    if [ -n "$opened" ] && ((${agents:-0} > 0)); then
      # The end of a turn clears the flag, so this prompt is a background agent's.
      state=waiting
    elif [ -n "$running" ]; then
      state=working
    else
      state=idle
    fi
  fi

  # Claude Code dims text that has no color of its own, so each state is a bold badge:
  # black on orange for waiting, white on blue for working, black on green for idle. The
  # black is 232, because the Catppuccin terminal theme redefines 16 as peach.
  case "$state" in
    idle) label="✓ idle" color="38;5;232;48;5;76" ;;
    waiting) label="✋ waiting for you" color="38;5;232;48;5;214" ;;
    working) label="⏳ working$running" color="38;5;231;48;5;26" ;;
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
