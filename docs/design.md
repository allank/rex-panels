# Design

## Why

Rex has no file panel or changes panel. Its built-in Filesystem block is the backend for `rex cp`, not a viewer. Tools like `yazi` and `lazygit` would cover it, but the aim is to need nothing beyond Rex.

| Need | What Rex provides |
|---|---|
| The focused pane's folder | `ctx.block_id` in a custom action, and the terminal's `pwd` method (returns a `file://host/path` URL) |
| A native list with icons and type-to-filter | `rex.ui.pick` in the command palette (up to 2,000 items) |
| Folder listings and git data | `rex.exec` |
| Somewhere to show a diff | `rex.session.new_layer` (a floating panel) or `new_split` |
| A key to open it | `rex.action` + `rex.bind` in `init.lua` |

## Approach

Command palette first: cheap, native-looking, and covers "what's here?" and "what changed?". A persistent pane drawn in Lua (a `rex do` script can read keys through `stty raw` on `/dev/tty`) comes later, only if the palette isn't enough.

## Files: `rex_panels_files`

1. Read the focused pane's folder: `rex.block.call("com.superlogical.terminal", "pwd", { block_id = ctx.block_id })`, strip `file://<host>` and percent-decode.
2. List it: `rex.exec({ "ls", "-1Ap" }, { cwd = dir })`. Entries ending in `/` are folders.
3. `rex.ui.pick`: `..` first, then folders (`icon = "folder"`), then files (`icon = "document"`). Title is the folder name; subtitle is the path relative to where browsing started.
4. Choosing a folder lists it; `..` goes up; Escape ends.
5. Choosing a file opens a second pick: **Insert path** into the focused pane (terminal `write`), **Open in editor** in a split using `$EDITOR`, **Open with default app** (`rex open`, needs Remote Control).

Hidden files show by default. Past 2,000 entries, the list ends with an "N more not shown" item.

## Changes: `rex_panels_changes`

1. Repo root: `git -C <dir> rev-parse --show-toplevel`. Outside a repo, say so and stop.
2. `git status --porcelain=v1 -z -uall` for files and status; `git diff --numstat HEAD` for line counts. Untracked files count as all added.
3. `rex.ui.pick` titled `Changes · 3 files · +18 −0`. Item title = file name, subtitle = folder, detail = `A +18`, `M +4 −2`, `D −10`.
4. Choosing a file opens its diff in a floating layer: `git --no-pager diff --color=always HEAD -- <path> | less -R`, or `git diff --no-index /dev/null <path>` for untracked files. `q` closes it.

## Limits

- Local sessions only at first. Config Lua runs on the machine of the server that loaded it, so on a remote host the folder and `rex.exec` may not match. Check before claiming remote support.
- No rendered Markdown.
- Each action is a snapshot of the folder when the key is pressed.

## Milestones

| # | Milestone | Done when |
|---|---|---|
| M0 | Spike | One action shows the focused pane's folder in `rex.ui.pick`; the install layout is settled |
| M1 | Files | Drill down, go up, insert a path, open in editor, from a key |
| M2 | Changes | List with status and counts; diff opens in a floating layer and closes with `q` |
| M3 | Release | README install steps tested on a clean Rex config |

## Open questions for M0

- Does `require` in `init.lua` find `rex-panels/init.lua` inside a folder, or only `rex-panels.lua`? This decides the install layout.
- Shells must report their working folder to the terminal (OSC 7) for `pwd` to work. fish does; check zsh and bash, and say what happens when `pwd` is empty.
