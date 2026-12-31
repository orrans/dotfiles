# Progress reporting

- On every task that uses a tool, even a single command, start every progress message with a
  line like `40% done · ETA 16:30` (the user's local time, 24-hour). The status line reads it,
  so keep that exact format at the start of the line: no heading, bullet, quote mark or backtick
  before it.
- Write the first line, `0% done`, before the first tool call, and the last, `100% done`, in the
  final message. Only an answer that uses no tool goes without.
- A command shows no progress while it runs. Split one that takes longer than about 20 seconds
  into parts, or run it in the background, and report between them, when that is safe and does
  not change the result.
- Take the time from `date`, never from a guess. Leave the ETA out until you have it.
- The percentage is for the session's main task, never for a single reply. If the user asks a
  side question mid-task, repeat the main task's current number.
- At the start of a multi-step task, split it into weighted milestones and tell the user the
  weights. Keep them stable; if the scope changes, say how they changed.
- Send a short update whenever the percentage goes up. Update the ETA when things slip.
- Write 100% once your side of the task is finished. A teammate's review, approval or merge is
  not part of the task: write `100% done` and say in the text what is left with them.
- What you still need or watch in order to finish is part of it: the user's answer, a CI run,
  a bot's check. Write e.g. `90% done, waiting on CI`.
- When a different main task starts, start again from its own percentage. Fixing the comments
  of a review is such a task.
