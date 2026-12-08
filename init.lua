-- rex-panels: a file browser and a git changes list in Rex's command palette.
-- Load from ~/.config/rex/init.lua with require("rex-panels").

local TERMINAL = "com.superlogical.terminal"
local MAX_ITEMS = 2000

local function percent_decode(s)
  return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

-- The focused pane's folder. `pwd` is the last folder any program reported
-- (OSC 7). fish reports; zsh and bash on macOS don't. `pwd` goes stale when a
-- non-reporting program runs in front of the one that reported (zsh started
-- from fish), so trust it only when its owner is the foreground process, and
-- otherwise use the foreground process's cwd, then the pane's shell's cwd.
local function pane_folder(block_id)
  local r = rex.block.call(TERMINAL, "pwd", { block_id = block_id })
  local p = rex.block.call(TERMINAL, "process", { block_id = block_id })
  local fg = p and p.foreground
  if r and r.pwd and r.pwd ~= "" then
    local owner = r.owner
    if not fg or (owner and owner.pid == fg.pid and owner.name == fg.name) then
      local path = r.pwd:gsub("^file://[^/]*", "")
      return percent_decode(path), "pwd"
    end
  end
  if fg and fg.cwd then return fg.cwd, "foreground" end
  if p and p.child and p.child.cwd then return p.child.cwd, "child" end
  return nil
end

local function basename(path)
  if path == "/" then return "/" end
  return path:match("([^/]+)/?$") or path
end

local function parent(path)
  if path == "/" then return "/" end
  return path:match("^(.*)/[^/]+/?$") or "/"
end

local function join(dir, name)
  if dir == "/" then return "/" .. name end
  return dir .. "/" .. name
end

-- `path` relative to `base` when it is inside it, else nil.
local function relative(path, base)
  if path == base then return "." end
  local prefix = base == "/" and "/" or (base .. "/")
  if path:sub(1, #prefix) == prefix then return path:sub(#prefix + 1) end
  return nil
end

local function list_folder(dir)
  local r, err = rex.exec({ "ls", "-1Ap" }, { cwd = dir })
  if not r then return nil, err end
  if not r.ok then return nil, (r.stderr ~= "" and r.stderr or ("ls exited " .. r.code)) end
  local folders, files = {}, {}
  for line in r.stdout:gmatch("[^\n]+") do
    if line:sub(-1) == "/" then
      folders[#folders + 1] = line:sub(1, -2)
    else
      files[#files + 1] = line
    end
  end
  return folders, files
end

local function show_message(title, subtitle)
  rex.ui.pick{
    title = title,
    items = { { id = "ok", title = title, subtitle = subtitle } },
  }
end

-- One folder as pick items: `..`, folders, files, then "N more not shown".
local function folder_items(dir, folders, files)
  local items = {}
  if dir ~= "/" then
    items[1] = { id = "..", title = "..", icon = "folder", subtitle = "Up to " .. parent(dir) }
  end
  local room = MAX_ITEMS - #items - 1
  local total = #folders + #files
  for _, name in ipairs(folders) do
    if room == 0 then break end
    items[#items + 1] = { id = "d:" .. name, title = name, icon = "folder" }
    room = room - 1
  end
  for _, name in ipairs(files) do
    if room == 0 then break end
    items[#items + 1] = { id = "f:" .. name, title = name, icon = "document" }
    room = room - 1
  end
  local shown = #items - (dir ~= "/" and 1 or 0)
  if shown < total then
    items[#items + 1] = { id = "more", title = (total - shown) .. " more not shown",
                          subtitle = "Rex's palette shows at most " .. MAX_ITEMS .. " items" }
  end
  return items
end

-- Copies to the clipboard of the machine running this config (the Mac).
local function copy(text, what)
  local r, err = rex.exec({ "pbcopy" }, { stdin = text })
  if not r or not r.ok then
    show_message("Couldn't copy the " .. what, tostring(err or r.stderr))
  end
end

-- $VISUAL, then $EDITOR, then the first of nvim, vim, vi. Runs through the
-- login shell's environment, so PATH and exported variables are the user's.
local EDITOR_SCRIPT = [[
e="${VISUAL:-$EDITOR}"
if [ -z "$e" ]; then
  for c in nvim vim vi; do
    if command -v "$c" >/dev/null 2>&1; then e="$c"; break; fi
  done
fi
exec $e "$1"
]]

local function open_in_editor(ctx, path, dir)
  local _, err = rex.session.new_split{
    anchor_id = ctx.block_id,
    direction = "horizontal",
    side = "after",
    focus = true,
    layout = rex.layout.block{
      flavor = "com.superlogical.terminal.shell",
      options = { command = { "/bin/sh", "-c", EDITOR_SCRIPT, "sh", path }, cwd = dir },
    },
  }
  if err then show_message("Couldn't open a split", tostring(err)) end
end

-- Opens the file with its default app using macOS `open`, on the machine
-- running this config. The Rex app's client.url.open refuses local file://
-- links, and client.perform through rex.call needs Remote Control.
local function open_default(ctx, path)
  local r, err = rex.exec({ "open", path })
  if not r or not r.ok then
    show_message("Couldn't open in the default app", tostring(err or r.stderr))
  end
end

-- Second pick for a chosen file. Returns true when the browse should end.
local function file_actions(ctx, path, dir)
  local choice = rex.ui.pick{
    title = basename(path),
    items = {
      { id = "copy_name", title = "Copy file name", icon = "document", subtitle = basename(path) },
      { id = "copy_path", title = "Copy file path", icon = "link", subtitle = path },
      { id = "edit", title = "Open in editor", icon = "code", subtitle = "In a split beside the pane" },
      { id = "open", title = "Open with default app", icon = "globe" },
      { id = "back", title = "Back to " .. basename(dir), icon = "folder" },
    },
  }
  if choice == "copy_name" then copy(basename(path), "file name")
  elseif choice == "copy_path" then copy(path, "file path")
  elseif choice == "edit" then open_in_editor(ctx, path, dir)
  elseif choice == "open" then open_default(ctx, path)
  elseif choice == "back" then return false
  end
  return true
end

rex.action{
  name = "rex_panels_files",
  title = "Files: Browse Pane Folder",
  description = "Browse the focused pane's folder in the command palette.",
  category = "Rex Panels",
  keywords = "files folder browse ls",
  run = function(ctx)
    if not ctx.block_id then
      return show_message("No focused pane", "Run this from a terminal pane.")
    end
    local start = pane_folder(ctx.block_id)
    if not start then
      return show_message("Can't tell this pane's folder", "The terminal reported no working directory.")
    end

    local dir = start
    while true do
      local folders, files = list_folder(dir)
      if not folders then
        return show_message("Can't list " .. dir, tostring(files))
      end
      local where = relative(dir, start)
      local title = basename(dir) .. "  ·  " .. ((where and where ~= ".") and where or dir)
      local choice = rex.ui.pick{ title = title, items = folder_items(dir, folders, files) }

      if choice == nil then
        return
      elseif choice == ".." then
        dir = parent(dir)
      elseif choice:sub(1, 2) == "d:" then
        dir = join(dir, choice:sub(3))
      elseif choice:sub(1, 2) == "f:" then
        if file_actions(ctx, join(dir, choice:sub(3)), dir) then return end
      end
      -- "more": show the same folder again.
    end
  end,
}
