# Design

## Why

Rex has no file panel or changes panel. Its built-in Filesystem block is the backend for `rex cp`, not a viewer. Tools like `yazi` and `lazygit` would cover it, but the aim is to need nothing beyond Rex.

| Need | What Rex provides |
|---|---|
| The focused pane's folder | `ctx.block_id` in a custom action, and the terminal's `pwd` method (returns a `file://host/path` URL) |
| A native list with icons and type-to-filter | `rex.ui.pick` in the command palette (up to 2,000 items) |
| Folder listings and git data | `rex.exec` |
| Somewhere to show a diff | `rex.session.new_split` (a split beside the pane) |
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

## Changes: `rex_panels_changes` (built in M2)

1. Repo root: `git -C <dir> rev-parse --show-toplevel` from the pane's folder. Outside a repo, the palette says "Not in a git repository" and stops. With nothing changed, it says "No changes".
2. Compare the working tree with a **base**: `HEAD`, or git's empty tree (`4b825dc…`) before the first commit.
   - `git diff <base> --name-status -z -M`: status and path (old and new path for renames).
   - `git diff <base> --numstat -z -M`: line counts (`-` for binary files).
   - `git ls-files --others --exclude-standard -z`: untracked files. Their lines are counted in Lua, and a NUL byte in the first 8,000 bytes marks them binary.
3. `rex.ui.pick` titled `Changes · 3 files · +18 −0`, rows sorted by path. Title = file name, subtitle = folder (`.` at the root), detail = `A +18`, `M +4 −2`, `D −10`, `R` for a pure rename, `M bin` for a binary file. Same 2,000-item cap and "N more not shown" row as Files.
4. Choosing a file opens its diff **in a split to the right** (see below): `git --no-pager diff --color=always <args> | LESS= less -R`. `q` quits `less` and the split closes.
   - Tracked: `<base> -- <path>`. Renamed: `-M <base> -- <old> <new>`. Untracked: `--no-index -- /dev/null <path>`.
   - `LESS=` is cleared so a user's `LESS=-F` can't close a short diff at once.

### Decisions (M2)

- **Diff against `HEAD`, staged and unstaged together.** One row per file, one diff per file, counts that match what a commit of everything would show. No separate staged/unstaged rows: this is a "what changed?" view, not a staging tool.
- **Renames:** status `R`, the title is the new name, and the subtitle adds `· from <old path>`. Git only sees a rename once the new file is tracked (staged, `git mv`). A plain `mv` without `git add` shows as `D` for the old path plus an untracked `A` for the new one.
- **Repo with no commits:** compare with git's empty tree, so every staged file is `A` with all its lines added, and untracked files show as usual. The "No changes" message says "matches an empty repo".
- **Untracked files** show as `A`, with `· untracked` in the subtitle.
- **Split, not a floating layer** (owner's call): the diff opens the same way as Files' **Open in editor**, in a split to the right, for consistency. The design first said a floating layer, and that worked too (`session.new_layer` with `bounds`).

### Focus after the palette (M2 finding)

The palette hands keyboard focus back to the pane it was opened from **after the action finishes**. So `focus = true` on `new_split`/`new_layer` and an explicit `session.focus_block` both lose: the new pane appears, but keys still go to the old one. The fix: the new pane's own command starts with `(sleep 0.3; rex focus "$REX_BLOCK" >/dev/null 2>&1) &`. A Rex terminal has `rex` on `PATH` and `REX_BLOCK` set, even for a non-interactive command. This applies to both the editor split and the diff split (`open_split` in `init.lua`).

Owner-tested from keys: `ctrl+s>g` in this repo (`Changes · 1 file · +193 −0`, `init.lua · . · M +193`), the diff split takes focus and closes with `q`, and outside a repo it says so. `ctrl+s>f` → **Open in editor** also takes focus now. Renames, deletions, binary files, names with spaces and a repo with no commits were tested with a `rex do` script against scratch repos (`init.lua` returns `collect_changes` and `change_items` for that).

## Limits

- Local sessions only at first. Config Lua runs on the machine of the server that loaded it, so on a remote host the folder and `rex.exec` may not match. Check before claiming remote support.
- No rendered Markdown.
- Each action is a snapshot of the folder when the key is pressed.

## Milestones

| # | Milestone | Done when |
|---|---|---|
| M0 ✅ | Spike | One action shows the focused pane's folder in `rex.ui.pick`; the install layout is settled |
| M1 ✅ | Files | Drill down, go up, copy a name or path, open in editor or default app, from a key |
| M2 ✅ | Changes | List with status and counts; diff opens in a split beside the pane and closes with `q` |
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
