# Edge drawers

Slide-out drawers on the edges of the screen for the Ryoku shell. Put any
drawer on any of the four edges, in any order, or turn it off, in the
**Arrange view**: open it from a drawer's gear ("Arrange drawers…") or with
`qs -c shell ipc call edgeDrawers arrange`. What all drawers share, their
strips and how they open and close, is in **Ryoku Hub > Add-ons > Edge
drawers**. The rest is in each drawer's own settings (the gear).

There are two drawers: a todo list and a system monitor.
By default both sit on the right edge, the system drawer above the todo list.

The todo list: hover its stretch of the screen edge to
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

- On the left and right edges drawers stack; on the top and bottom they sit
  side by side and drop down or up.
- Each edge holds its drawers in order with a separator before, between and
  after them. Its anchor (start, center or end) picks the separator that
  stretches to fill what is left; you set the others. A drawer that grows
  (more tasks) pushes only the drawers beyond it, away from the anchor.
- Too long for the screen: the separators you set shrink first, then the
  drawers. So a drawer can go all the way to either end of its edge, and
  stays on the screen when another one grows. Pushed all the way to an end, it
  is held there: it stays when the other drawers get longer or shorter, until
  you move it off again or change the edge's anchor.
- A drawer's strip or hover zone is as long as the drawer, unless its gear says
  otherwise.
- A settings page taller than the drawer grows away from the anchor, over
  its neighbour, only while it is open; nothing else moves.
- Drawers keep out of the space Ryoku's bar and dock reserve, and leave a hidden
  bar the pixel it is hovered by. The border Ryoku draws around the screen does
  belong to the drawer, so pushing the pointer against the very edge opens it
  (Hyprland only; elsewhere the last few pixels don't react).
- A bar or dock that hides itself in the other bar styles (QS Bar, Orpheus,
  Python) reserves nothing, so a drawer on the same edge covers part of the
  strip that reveals it. Keep them on different edges.
- New drawers that arrive with an update start off.

## Edge strips and opening

These are in Ryoku Hub > Add-ons > Edge drawers and apply to every drawer.

- An edge strip is a visible handle that marks where a drawer is. While strips
  are on, they are the only trigger, and they can open on click instead of
  hover. Turned off, a drawer has an invisible hover zone instead.
- Styles:

  | Style | Look |
  | --- | --- |
  | Tab | solid and rounded, with the drawer's name |
  | Cyber | hard diagonal ends, slashes, a thin circuit line alongside |
  | Line | a faint line just off the edge that brightens on hover; no name |
  | Bracket | only two corner marks and the name |

- Also there: names on or off, thickness, opacity until hovered, the open and
  close delays, and whether a click inside keeps a drawer open.
- "Open", under "Arrange drawers", opens the Arrange view. It may stay lit
  until you reopen the page; it works all the same.
- The Hub also shows a placement map for this plugin. Ryoku shows it for every
  popout plugin and the plugin can't hide it. Here it could only move the
  centred quick view, so the plugin puts that back in the centre (the map may show the old
  place until you reopen the page).

## Keyboard

The plugin binds no keys. Bind a key to one drawer's command, for example in
Ryoku Hub > Keybinds:

    qs -c shell ipc call edgeDrawers toggle todo
    qs -c shell ipc call edgeDrawers toggle system

The same target takes `open`, `close`, `settings` and `state`, each with the
drawer's name, and `arrange`.

In the Arrange view: Tab moves between drawers and separators; an arrow along
the edge moves a drawer (its two separators trade) or resizes a separator
(Ctrl: 1 px); Shift+arrow swaps a drawer with its neighbour; Alt+arrow sends it
to that edge; A cycles the edge's anchor; X or Delete turns a drawer off;
Enter or Escape saves and leaves. With the mouse, drag a drawer
along its edge: its neighbours step aside as it passes. Pull it away from the
edge and it is in your hand; bring it to another edge and it clicks on there, or
let go anywhere and it goes to the closest edge, where the outline is. Dropped on
the card in the middle it is turned off. The right button takes it off its edge
at once, and Escape puts it back. Drag a
separator to resize it. `ryoku-shell plugin edge-drawers` opens a centred quick view of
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
  processes, battery, sensors) with `cat`, `grep`, `head`, `tail` and `getconf`, runs
  `df` for disk use, and runs `nvidia-smi` (optional; only on NVIDIA machines)
  only when the GPU is already awake. It also runs once when the shell loads,
  to learn which hardware there is, so the drawer's size on the edge is known
  before it first opens.
- Runs `mkdir -p` once for its state folder, `cp` to back up a damaged task
  file, `ryoku-plugins-place edge-drawers settings <json>` to save settings,
  `ryoku-shell plugin edge-drawers` to close the centred view, and
  `ryoku-shell hub open addons` when you ask for the shared settings.
- Runs Ryoku's own `quickshell/plugins/discover.sh` (read-only) at start and when
  its settings change, to see where the quick view is placed, and
  `ryoku-plugins-place edge-drawers framePopout center center` if it was moved.
- Reads and writes `$XDG_STATE_HOME/ryoku/plugins/edge-drawers/todos.json`
  (a JSON array of `{ id, text, done, created }`).
- No network access, no privileged commands.

## Tests

`tests/` holds tests for the edge layout, the settings logic, the system
readings (with a real snapshot in `tests/fixtures/`), and what opens and
closes a drawer. Run them all with `tests/run`, or name files:
`tests/run tst_drawer.qml`. Quickshell's types are stand-ins (`tests/stubs`).
They are left out of `git archive`, so an install from an export skips them.
