# Edge drawers

Slide-out drawers on the edges of the screen for the Ryoku shell. Drawers on
the same edge share it: each gets its own stretch of the edge, so they never
overlap and their hover zones never fight. Turn each drawer on or off, and
choose its edge and order, in **Ryoku Settings > Add-ons > Edge drawers**.
Everything else is in each drawer's own settings (the gear).

There are two drawers: a todo list and a system monitor.
By default both sit on the right edge, the system drawer above the todo list.

The todo list: Hover the bottom of the right screen edge to
peek, click inside to keep it open, and it slides away when you leave (all of
that is configurable).

## Todo drawer

- Type a task and press Enter to add it. Click the circle to tick it.
- Double-click a task to edit it (empty text deletes it); hover and click the
  cross to delete. "Clear done" removes ticked tasks.
- Everything on a task also works from the keyboard:

  | Key | Does |
  | --- | --- |
  | Up / Down, or Ctrl+K / Ctrl+J | select a task |
  | Enter | add what you typed, or tick the selected task if the field is empty |
  | Ctrl+E | edit the selected task |
  | Ctrl+D | delete the selected task |
  | Ctrl+Shift+D | clear done tasks (asks again if "Confirm before clearing" is on) |
  | Ctrl+Z | undo the last delete or clear (up to 20, until the shell restarts) |
  | F1 or Ctrl+/ | show these keys (also the `?` button) |
  | Ctrl+, | settings: Up/Down or Tab move, Left/Right change, Enter or Space flip |
  | Escape | clear the field, go back from settings or keys, then close the drawer |

- If the task file is ever damaged, it is copied to a dated
  `todos.corrupt-*.json` beside it before anything is written, and the drawer
  says where.
- To keep the task file somewhere else (a synced folder, say), replace
  `todos.json` in the state folder with a symlink to it. The drawer writes
  through the link.

## System drawer

The machine at a glance, in compact rows: CPU and GPU (usage, temperature),
memory and disks (used, total), network (down, up), battery (charge, draw,
time left), and the top three processes by CPU. CPU, GPU and network have small
graphs of the last 60 seconds.

- It reads only while it is open, once a second, and the graphs start empty
  each time it opens. Closed, it costs nothing.
- It never wakes a sleeping NVIDIA GPU: the GPU row then says "asleep".
- Rows with no hardware behind them are hidden (no battery, no GPU that
  reports usage). Intel integrated graphics have no row: reading their usage
  needs root. Each row can be turned off in the drawer's settings.
- CPU figures, the processes' included, are shares of the whole machine.
- Read-only: Escape closes it, Ctrl+, opens its settings.

## Layout

- Each edge has one order (top to bottom), an anchor (top, center or bottom),
  a distance from that end, and the space between drawers. They are in
  Ryoku Settings > Add-ons > Edge drawers. A drawer's own settings only set
  its edge and its position on it ("Position, from the top").
- Drawers on an edge stack at their real height, exactly that space apart.
  When one grows (more tasks), the others shift to make room.
- A drawer's strip or hover zone is exactly as tall as the drawer.
- A settings page taller than the drawer grows away from the anchor, over
  its neighbour, only while it is open; nothing else moves.
- A distance from the end too large for the stack to fit stops it at the far
  end of the screen.
- Optional edge strip: a thin visible handle that marks where a drawer is,
  with or without its name. While it is on, it is the only trigger, and it can
  open on click instead of hover.

## Keyboard

The plugin binds no keys. Bind a key to one drawer's command, for example in
Ryoku Hub > Keybinds:

    qs -c shell ipc call edgeDrawers toggle todo
    qs -c shell ipc call edgeDrawers toggle system

The same target takes `open`, `close`, `settings` and `state`, each with the
drawer's name. `ryoku-shell plugin edge-drawers` opens a centred quick view of
the todo list.

## Why the service draws the drawers

Ryoku's frame-popout host closes an edge popout as soon as the pointer leaves
the edge strip (the popout body is outside the input region until it is
pinned), so a drawer you can click into is drawn by `service/Main.qml` as its
own layer surface. One service instance per shell draws them (`leader.js`).
The plugin's framePopout placement is the centred quick view.

## What it runs, reads and writes

- While the system drawer is open, runs its own `bin/edge-drawers-sysinfo`
  once a second. That script reads `/proc` and `/sys` (CPU, memory, network,
  processes, battery, sensors) with `cat`, `grep`, `head` and `getconf`, runs
  `df` for disk use, and runs `nvidia-smi` (optional; only on NVIDIA machines)
  only when the GPU is already awake. It also runs once when the shell loads,
  to learn which hardware there is, so the drawer's size on the edge is known
  before it first opens.
- Runs `mkdir -p` once for its state folder, `cp` to back up a damaged task
  file, `ryoku-plugins-place edge-drawers settings <json>` to save settings,
  and `ryoku-shell plugin edge-drawers` to close the centred view.
- Reads and writes `$XDG_STATE_HOME/ryoku/plugins/edge-drawers/todos.json`
  (a JSON array of `{ id, text, done, created }`).
- No network access, no privileged commands.

## Tests

`tests/` holds unit tests for the edge layout, the settings logic and the
system readings (with a real snapshot in `tests/fixtures/`). Run them
with `QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests`.
They are left out of `git archive`, so an install from an export skips them.
