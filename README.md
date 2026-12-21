# Todo drawer

A slide-out todo list for the Ryoku shell. Hover the bottom of the right screen
edge to peek, click inside to keep it open, and it slides away when you leave
(all of that is configurable).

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
  | Ctrl+Z | undo the last delete or clear (up to 20, until the shell restarts) |
  | Escape | clear the field, then close the drawer |

- If the task file is ever damaged, it is copied to a dated
  `todos.corrupt-*.json` beside it before anything is written, and the drawer
  says where.
- Optional edge strip: a thin visible handle that marks where the drawer is,
  with or without the word TODO. While it is on, it is the only trigger, and it
  can open on click instead of hover. With the label it is at least 18 px thick.
- The gear opens the settings: edge, position, size, roundness, opacity, text
  size, hover zone, delays, order and date format. The same settings are in
  Ryoku Settings > Add-ons > Todo drawer.

Keyboard: bind `qs -c shell ipc call todoDrawer toggle` to a key for the edge
drawer, or `ryoku-shell plugin todo-drawer` (Settings > Keybinds) for a centred
quick view of the same list.

## Why the service draws the drawer

Ryoku's frame-popout host closes an edge popout as soon as the pointer leaves
the edge strip (the popout body is outside the input region until it is
pinned), so a drawer you can click into is drawn by `service/Main.qml` as its
own layer surface. One service instance per shell draws it (`leader.js`). The
plugin's framePopout placement is the centred quick view.

## What it runs, reads and writes

- Runs `mkdir -p` once for its state folder, `cp` to back up a damaged task
  file, `ryoku-plugins-place todo-drawer
  settings <json>` to save a setting, and `ryoku-shell plugin todo-drawer` to
  close the centred view.
- Reads and writes `$XDG_STATE_HOME/ryoku/plugins/todo-drawer/todos.json`
  (a JSON array of `{ id, text, done, created }`).
- No network access, no privileged commands.
