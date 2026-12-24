# Edge drawers

Slide-out drawers on the edges of the screen for the Ryoku shell. Put any
drawer on any of the four edges, in any order, or turn it off, in the
**Arrange view**: open it from a drawer's gear ("Arrange drawers…") or with
`qs -c shell ipc call edgeDrawers arrange`. What all drawers share, their
strips and how they open and close, is in **Ryoku Hub > Add-ons > Edge
drawers**. The rest is in each drawer's own settings (the gear).

There are five drawers: a todo list, a system monitor, a calendar, notes and the
system tray. By default the system drawer and the todo list sit on the right edge
and the others are off.

They all work the same way. Hover a drawer's stretch of the screen edge to
peek, and it slides away when you leave. Click inside and it stays until you
click somewhere else; the pin keeps it until you say so. `?` lists the drawer's
keys and mouse actions, and the gear its own settings.

| Key | Does, in every drawer |
| --- | --- |
| F1 or Ctrl+/ | show the drawer's keys |
| Ctrl+, | settings: Up/Down or Tab move, Left/Right change, Enter or Space flip or type |
| Escape | go back from settings or keys, then close the drawer |

## Categories

The todo and the notes drawer can each be divided into categories, shown as a row
of tabs. The label button at the top makes the first one; until then there is no row.

- **All** shows everything. A task or note made there has no category; one made
  in a category belongs to it.
- Right click a task or a note, or press Ctrl+M, to move it to a category or to a
  new one.
- Double-click a category to rename it, drag it to change the order, and click its
  cross twice to delete it. That deletes no task or note: they are still under All.

  | Key | Does |
  | --- | --- |
  | Ctrl+PgUp / Ctrl+PgDn | the category before, or the next |
  | Ctrl+1 to Ctrl+9 | a category by its place; 1 is All |
  | Ctrl+M | move the selected task, or the note |

- In the todo drawer, "open" and "clear done" are about the category shown.
- A category of notes is a folder in the notes folder, and every folder there is a
  category, except hidden ones and those inside others. Moving a note moves its
  file; if the name is taken there, it gets a number. A folder that holds other
  things than notes stays when its category is deleted.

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
  | Escape | clear the field, then close the drawer |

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
- Read-only.

## Calendar drawer

A month, the events of the chosen day, and a field to add one. Its strip shows
the date and the time: on one line, or on a side edge also stacked upright. It can
also show a text instead.

- The arrows choose a day, Page Up/Down or the wheel change the month, Home goes
  back to today.
- Type `14:00 dentist`, `14:00-15:00 dentist`, or just `dentist` for all day, and
  press Enter. Ctrl+J / Ctrl+K select an event, Ctrl+D deletes it and Ctrl+Z
  brings it back.
- The events are this drawer's own; they are not shared with any other calendar.

## Notes drawer

Notes in tabs, each a `.md` or `.txt` file of its own.

- Only Ctrl+S writes a note's file. What you type
  goes to a draft within two seconds, so neither closing the drawer nor a crash
  loses it. A dot on the tab means unsaved.
- Double-click a note's tab, or press F2, to name it. That renames its file. One
  you never named goes by its first line until you save it.
- New notes go to the plugin's own folder, or to the one you choose in the gear.
  Ctrl+Shift+S keeps one somewhere else, and Ctrl+O opens any `.md` or `.txt` file.
- Ctrl+L lists every note. Deleting moves a note to the trash, and Ctrl+Z
  brings it back.
- A file another program changed is never written over: yours is saved beside
  it as "(mine)".
- Ctrl+R shows the note as Markdown.
- Vim keys are off until you turn them on with "Vim" or in the gear. They are an
  imitation of the everyday ones, not vim itself.

## Tray drawer

The apps in the system tray, for a desktop without a bar.

- Click an app to open it, right click for its menu, middle click for its second
  action, and turn the wheel over its icon to scroll on it. Menus open inside the
  drawer.
- With the keyboard, type a name to select an app; Enter opens it and Right shows
  its menu.
- The drawer closes once you have opened an app or chosen from a menu, unless it is
  pinned.
- Ctrl+H, or the eye on a row, hides an app. "Hidden" at the bottom lists the hidden
  ones, to bring them back.
- The strip shows the apps' icons, or the drawer's name if you prefer that.
- It works beside a bar's own tray. One thing to know: if Ryoku's background program
  (`ryoku-shell`) ever crashes while this drawer is on, tray icons may be missing
  everywhere until `systemctl --user restart ryoku-shell`.

## Layout

- What has a place on an edge is a drawer's strip. The drawer itself is as
  large as you like: it opens at the middle of its strip, moved only as far as it
  must to stay on the screen.
- Each strip can have a text of your own, up to 16 characters, in its drawer's gear.
- Drag either end of a strip in the Arrange view (or press + and -, or use its
  gear) to make it longer or shorter, from what is written on it up to the next
  strip. One that is alone can take the whole edge. The strip is also what you
  hover, so a shorter one is harder to hit; that goes for the invisible zone too,
  with strips off. Every strip is as thick as the Hub says.
- Open drawers may overlap. The one opened last lies on top. One you only
  hovered closes when it is covered; one you clicked in or pinned is greyed out
  until it is free again, or until you click it.
- Each edge holds its drawers in order with a separator before, between and
  after them. Its anchor (start, center or end) picks the separator that
  stretches to fill what is left; you set the others. A strip that grows
  (one more tray icon) pushes only the strips beyond it, away from the anchor.
- Too long for the screen: the separators you set shrink first, then the
  strips. So a strip can go all the way to either end of its edge, and
  stays on the screen when another one grows. Pushed all the way to an end, it
  is held there: it stays when the other strips get longer or shorter, until
  you move it off again or change the edge's anchor.
- A drawer's width and height are in its gear. On "Auto" the height follows the
  content; otherwise the list inside fills the drawer, or scrolls.
- A settings page taller than the drawer grows from where the drawer is, only
  while it is open.
- Drawers keep out of the space Ryoku's bar and dock reserve, and leave a hidden
  bar the pixel it is hovered by. The border Ryoku draws around the screen does
  belong to the drawer, so pushing the pointer against the very edge opens it
  (Hyprland only; elsewhere the last few pixels don't react).
- A bar or dock that hides itself in the other bar styles (QS Bar, Orpheus,
  Python) reserves nothing, so a drawer on the same edge covers part of the
  strip that reveals it. Keep them on different edges.
- New drawers that arrive with an update start off.

## Style, edge strips and opening

These are in Ryoku Hub > Add-ons > Edge drawers and apply to every drawer.

- One style for the drawers and their strips. The colours are always Ryoku's.

  | Style | Drawer | Strip |
  | --- | --- | --- |
  | Tab | rounded | solid and rounded, with the drawer's name |
  | Cyber | two corners cut off, a thin circuit line alongside, code font | hard diagonal ends, slashes, a circuit line |
  | Line | a thin box, underlines, light text | a faint line just off the edge that brightens on hover, with a faint name beside it |
  | Bracket | corner marks and no border, code font | only two corner marks and the name |

- An edge strip is a visible handle that marks where a drawer is. While strips
  are on, they are the only trigger, and they can open on click instead of
  hover. Turned off, a drawer has an invisible hover zone instead.
- Also there: names on or off, thickness, opacity until hovered, the open and
  close delays, and whether a click inside keeps a drawer open until a click
  elsewhere.
- The switch under "Arrange drawers" opens the Arrange view, and turns itself off
  again.
- The Hub also shows a placement map for this plugin. Ryoku shows it for every
  popout plugin and the plugin can't hide it. Here it could only move the
  centred quick view, so the plugin puts that back in the centre (the map may show the old
  place until you reopen the page).

## Keyboard

The plugin binds no keys. Bind a key to one drawer's command, for example in
Ryoku Hub > Keybinds:

    qs -c shell ipc call edgeDrawers toggle todo
    qs -c shell ipc call edgeDrawers toggle system
    qs -c shell ipc call edgeDrawers toggle calendar
    qs -c shell ipc call edgeDrawers toggle notes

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
separator, or either end of a drawer, to resize it. `ryoku-shell plugin edge-drawers` opens a centred quick view of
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
- Runs `mkdir -p` once for its state folder, `cp` to back up a damaged file of
  its own, `ryoku-plugins-place edge-drawers settings <json>` to save settings,
  `ryoku-shell plugin edge-drawers` to close the centred view, and
  `ryoku-shell hub open addons` when you ask for the shared settings.
- Runs Ryoku's own `quickshell/plugins/discover.sh` (read-only) at start, when its
  settings change, and once a second while Ryoku Hub's window is in front, to read
  its settings and where the quick view is placed, and
  `ryoku-plugins-place edge-drawers framePopout center center` if it was moved.
- Reads and writes, in `$XDG_STATE_HOME/ryoku/plugins/edge-drawers/`: `todos.json`
  (an array of `{ id, text, done, created, category }`), `todo-categories.json`, `events.json` (an array of `{ id, date,
  time, endTime, text }`), `notes.json`
  (the open tabs, and the order of the categories), `drafts/`, `notes/`, and `tray.json` (the hidden tray apps).
- Outside that folder it writes only notes, only where you put them: in the
  folder chosen in the gear and its categories' folders, with Ctrl+Shift+S, or by
  saving or renaming a file you opened.
- While the notes drawer is on an edge, runs `mkdir -p` for its folders, `find` to
  list notes and folders, `rm` on its own drafts, `mv -n` to rename or
  move a note or a category, `rmdir` on an empty category, and `gio trash` when you delete or
  move a note.
- While the tray drawer is on an edge, talks to the tray apps over the session bus and
  runs `ryoku-shell icons <name>` to find icons they give by name.
- No network access, no privileged commands.

## Adding a drawer

Its content is a `DrawerBody` (`service/DrawerBody.qml`): the drawer's own page,
its settings and its keys as data. `service/Main.qml` gets a `DrawerCtl` for it and
its defaults. The header, settings, help, strip, window, layout and saving are
shared and need nothing more.

## Tests

`tests/run` runs everything offscreen, or only the files named:
`tests/run tst_drawer.qml`. Quickshell's types are stand-ins (`tests/stubs`).
`tests/run-disk` checks the notes on a real disk: a full one, being killed while
typing, the trash, moving notes between categories. `tests/run-vim` compares the vim keys with vim itself. They are
left out of `git archive`, so an install from an export skips them.
