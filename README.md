<img src="docs/assets/logo.svg" width="112" alt="rex-panels logo: a command palette with a highlighted folder row, a file row and a row marked plus and minus">

# rex-panels

A file browser and a git changes list for [Rex](https://www.superlogical.com/rex/docs/what-is-rex), in Rex's command palette. Written in Rex's built-in Lua, so there's nothing to install beyond Rex.

- **Files**: browse the focused pane's folder. Choose a file to copy its name or path, open it in your editor, or open it with its default app.
- **Changes**: list the changed files in the focused pane's git repo, with their status and line counts. Choose one to see its diff.

Both start from the folder of the pane you're in, so they follow you as you `cd` around.

## Requirements

- Rex 1.0.1 or later, on macOS.
- `git`, for Changes.
- Local sessions only. On a session on a remote host, the folder and the commands won't match the remote machine.

## Install

1. Clone the repo into your Rex config folder as `rex-panels`:

   ```sh
   git clone https://github.com/allank/rex-panels ~/.config/rex/rex-panels
   ```

   To keep the clone somewhere else, clone it there and link it instead:

   ```sh
   ln -s ~/path/to/rex-panels ~/.config/rex/rex-panels
   ```

2. Add these lines to `~/.config/rex/init.lua`:

   ```lua
   require("rex-panels")
   rex.bind("ctrl+s>f", "rex_panels_files")
   rex.bind("ctrl+s>g", "rex_panels_changes")
   ```

   `ctrl+s>f` means `ctrl+s`, then `f`. Use any keys you like.

3. Run `rex config reload`.

Both actions are also in the command palette, as **Files: Browse Pane Folder** and **Changes: Git Changes in Pane Repo**.

To update, run `git pull` in the clone, then `rex config reload`.

## Files

Press `ctrl+s` `f`. The palette lists the pane's folder: `..` first, then folders, then files. Hidden files are included. Type to filter.

- Choose a folder to open it, or `..` to go up. Escape closes the palette.
- Choose a file for a second list:
  - **Copy file name**: copies the name only, such as `README.md`.
  - **Copy file path**: copies the full path.
  - **Open in editor**: opens the file in a split to the right, using `$VISUAL`, then `$EDITOR`, then the first of `nvim`, `vim` or `vi` it finds.
  - **Open with default app**: opens the file with the app macOS uses for it.
  - **Back**: returns to the folder.

## Changes

Press `ctrl+s` `g`. The palette's title shows the number of changed files and the total lines added and removed, such as `Changes · 3 files · +18 −2`. Each row shows a file's name, its folder, and its status with line counts:

| Detail | Meaning |
|---|---|
| `A +18` | Added: new and staged, or untracked |
| `M +4 −2` | Modified |
| `D −10` | Deleted |
| `R` | Renamed. The row also shows the old path. |
| `M bin` | A binary file |

Changes are compared with the last commit, `HEAD`, with staged and unstaged changes together. Untracked files are included. In a repo with no commits yet, every file shows as added.

Choose a file to see its coloured diff in a split to the right. Scroll with the usual `less` keys, and press `q` to close it.

Outside a git repo, the palette says so.

## Troubleshooting

- **Nothing happens on the key:** run `rex config check`. It reports errors in `init.lua` and in files it loads. Check that `~/.config/rex/rex-panels/init.lua` exists.
- **The wrong folder:** shells that report their folder to the terminal (fish) are read directly. For zsh, bash and anything else, the folder comes from the pane's running program. If a program has changed its own folder, that's the folder you'll see.
- **More than 2,000 files:** Rex's palette shows at most 2,000 rows, so a larger folder ends with an "N more not shown" row.

## How it works

See [docs/design.md](docs/design.md) for the design, the decisions behind it, and what was learned about Rex along the way.

## Licence

MIT. See [LICENSE](LICENSE).
