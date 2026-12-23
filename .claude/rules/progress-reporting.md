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
- Write 100% only when nothing is left. Waiting on a person, a CI run, a review or a merge is
  not done: write e.g. `90% done, waiting on review`.
- When a different main task starts, start again from its own percentage.
