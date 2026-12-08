# rex-panels

Lua custom actions for Rex that give a file browser and a git changes list in the command palette. Design and milestones: `docs/design.md`.

## Rules

- **Rex Lua only.** Lua 5.1 with Rex's `rex` API. No external Lua libraries, and no programs beyond what macOS ships (`ls`, `git`, `less`, `sh`). Rex disables `io.popen` and `os.execute`: run commands with `rex.exec`.
- **Check the Rex docs, not memory.** Rex is new and changes. Use `rex api describe <method>`, `rex block types --json`, and the docs at https://www.superlogical.com/rex/docs (append `.md` to a page for Markdown; the reference is `reference/lua.md`).
- **Test against the running Rex.** Reload with `rex config reload`; run an action with `rex do <name>`. Actions that use `rex.ui.*` only work from a key or the palette, so ask the owner to press the key and report what they see.
- **Don't edit the owner's `~/.config/rex/init.lua` beyond loading this module and its bindings.** Back it up before the first change.
- Action names start with `rex_panels_`. Custom action names can't contain dots.
- Commit in small steps. Ask before pushing.
