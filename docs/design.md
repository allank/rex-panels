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
| M0 ✅ | Spike | One action shows the focused pane's folder in `rex.ui.pick`; the install layout is settled |
| M1 | Files | Drill down, go up, insert a path, open in editor, from a key |
| M2 | Changes | List with status and counts; diff opens in a floating layer and closes with `q` |
| M3 | Release | README install steps tested on a clean Rex config |

## Install layout (settled in M0)

The repo is the module. `init.lua` sits at the repo root, and the repo is linked into the Rex config folder:

```sh
ln -s ~/Dev/rex-panels ~/.config/rex/rex-panels
```

```lua
-- ~/.config/rex/init.lua
require("rex-panels")
rex.bind("ctrl+s>f", "rex_panels_files")
```

Rex sets `package.path` to `<config dir>/?.lua;<config dir>/?/init.lua`, so `require("rex-panels")` finds `rex-panels/init.lua` in a folder, through a symlink, and with a hyphen in the name. Submodules load as `require("rex-panels.lib.x")` → `rex-panels/lib/x.lua`. A single `rex-panels.lua` also works but isn't needed. Checked with `rex config check <path>` on probe configs, then live.

## Working folder and shells (settled in M0)

Tested in Rex panes, after `cd /usr/share`:

| Shell | `pwd` method (OSC 7) | `process` → `foreground.cwd` |
|---|---|---|
| fish | `file://<host>/usr/share` | `/usr/share` |
| zsh (`-f` and `-l` with `~/.zshrc`) | `{}` (empty) | `/usr/share` |
| bash (`--norc` and `-l`) | `{}` (empty) | `/usr/share` |

macOS zsh and bash send OSC 7 only inside Apple Terminal, so in Rex `pwd` is empty for them.

`pwd` is the last folder *any* program in the pane reported, so it goes stale. Example: fish reports `/usr`, then `zsh` runs in front of it and `cd`s to `/usr/share`. `pwd` still says `/usr` (owner `fish`), while `process` → `foreground` is `zsh` in `/usr/share`.

`rex_panels_files` therefore tries, in order:

1. `pwd`, only when its `owner` (pid and name) is the foreground process: strip `file://<host>`, percent-decode.
2. `process` → `foreground.cwd`: the folder of whatever runs in the pane (the shell at a prompt, or a program such as `vim`).
3. `process` → `child.cwd`: the pane's shell.
4. None of them: the palette shows "Can't tell this pane's folder".

No shell setup is needed. The fallback can differ from OSC 7 when a foreground program has changed its own folder, and over `ssh` it gives the local `ssh` process's folder (see Limits).

## M0 notes

- `rex.ui.pick` has no `info` icon. Valid names: `document`, `folder`, `branch`, `terminal`, `code`, `server`, `database`, `package`, `globe`, `link`, `person`, `tag`, `clock`, `star`, `gear`, `plus`.
- `rex config check PATH` loads any file and reports errors without touching the running config. Useful for testing.
- Owner-tested from `ctrl+s>f` in a fish pane: title `rex-panels · /Users/allank/Dev/rex-panels`, `..` first, then folders, then files, with icons. Also owner-tested: `zsh` started from fish, `cd` around, and the title follows.
