# rex-panels

File browser and git changes for [Rex](https://www.superlogical.com/rex/docs/what-is-rex), written in Rex's built-in Lua. Nothing to install beyond Rex.

- **Files**: browse the focused pane's folder in Rex's command palette. Choose a file to insert its path into the pane, open it in your editor, or open it with its default app.
- **Changes**: list the changed files in the focused pane's git repo with their status and line counts. Choose one to see its diff in a floating panel.

> [!note]
> Early work. Nothing is usable yet; see [docs/design.md](docs/design.md) for the plan.

## Install

Planned: put the module beside your Rex `init.lua` (`~/.config/rex/`), then load it and bind keys:

```lua
require("rex-panels")
rex.bind("ctrl+s>f", "rex_panels_files")
rex.bind("ctrl+s>g", "rex_panels_changes")
```

Run `rex config reload` afterwards.

## Licence

MIT
