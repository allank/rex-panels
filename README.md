# rex-panels

File browser and git changes for [Rex](https://www.superlogical.com/rex/docs/what-is-rex), written in Rex's built-in Lua. Nothing to install beyond Rex.

- **Files** (`ctrl+s` `f`): browse the focused pane's folder in Rex's command palette. Choose a file to copy its name or path, open it in your editor in a split, or open it with its default app.
- **Changes** (`ctrl+s` `g`): list the changed files in the focused pane's git repo with their status and line counts. Choose one to see its diff in a split; `q` closes it.

> [!note]
> Early work: local sessions on macOS only. See [docs/design.md](docs/design.md) for how it works and what's next.

## Install

Clone the repo and link it into your Rex config folder as `rex-panels`:

```sh
git clone https://github.com/allank/rex-panels ~/Dev/rex-panels
ln -s ~/Dev/rex-panels ~/.config/rex/rex-panels
```

Then load it and bind keys in `~/.config/rex/init.lua`:

```lua
require("rex-panels")
rex.bind("ctrl+s>f", "rex_panels_files")
rex.bind("ctrl+s>g", "rex_panels_changes")
```

Run `rex config reload` afterwards.

## Licence

MIT
