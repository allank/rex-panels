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

## Files: `rex_panels_files` (built in M1)

1. Find the focused pane's folder (see "Working folder and shells" below).
2. List it: `rex.exec({ "ls", "-1Ap" }, { cwd = dir })`. Entries ending in `/` are folders.
3. `rex.ui.pick`: `..` first (left out at `/`), then folders (`icon = "folder"`), then files (`icon = "document"`). Title is `<folder name> · <path>`, the path relative to where browsing started, or absolute outside it.
4. Choosing a folder lists it; `..` goes up; Escape ends.
5. Choosing a file opens a second pick:
   - **Copy file name**: the name alone, through `pbcopy`.
   - **Copy file path**: the absolute path, through `pbcopy`.
   - **Open in editor**: a split to the right of the pane, focused, in the file's folder. Runs `$VISUAL`, then `$EDITOR`, then the first of `nvim`, `vim`, `vi`. The command goes through the login shell's environment, so it gets the user's `PATH`.
   - **Open with default app**: macOS `open <path>`.
   - **Back to <folder>**: returns to the listing.

Hidden files show by default. Past 2,000 entries, the list ends with an "N more not shown" item.

**What choosing a file does by default (settled in M1):** it opens the second pick, with the first row highlighted, so Enter twice copies the file name. There's no single default action. The owner asked for copying over inserting: the first plan's **Insert path** (a paste into the pane) worked, but it was replaced by the two copy rows.

### M1 findings

- **Rex 1.0.1 is behind its docs.** `rex.client.perform` is `nil` in Lua (calling it raises "attempt to call a nil value"), and the terminal has no `input` method. Use `rex.call("client.perform", { client_id = ... })` and `block.event` instead. Check `rex api list` and `type(...)` before trusting a documented function.
- **Opening a local file in its default app:** the app's `client.url.open` refuses `file://` links ("Rex opens a file link only from a terminal on another computer, by downloading the file"), and `client.perform` through `rex.call` is refused unless Remote Control is on. `rex.exec({ "open", path })` works without either, because the config runs on the Mac. For remote sessions this would need `rex open` run on the remote host instead (out of scope; see Limits).
- **The app has no "copy this text" action**, so copying uses `pbcopy`. It's local-only, like the rest.
- `session.new_split` requires `side` (`"after"` puts the new block right of or below the anchor).
- Neither fish nor zsh sets `$EDITOR` for the owner, hence the `nvim`/`vim`/`vi` fallback.
- `rex.ui.pick` returning `nil` (Escape) ends the browse. "N more not shown" shows the same folder again.
- Owner-tested from `ctrl+s>f`: drill down and up, the file pick, Copy file name and Copy file path (pasted correctly), Open in editor (nvim split), and Open with default app (opened `README.md` in Obsidian).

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
| M1 ✅ | Files | Drill down, go up, copy a name or path, open in editor or default app, from a key |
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
