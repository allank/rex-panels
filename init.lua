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
  return path:match("([^/]+)/?$") or path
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

rex.action{
  name = "rex_panels_files",
  title = "Files: Browse Pane Folder",
  description = "List the focused pane's folder in the command palette.",
  category = "Rex Panels",
  keywords = "files folder browse ls",
  run = function(ctx)
    if not ctx.block_id then
      return show_message("No focused pane", "Run this from a terminal pane.")
    end
    local dir = pane_folder(ctx.block_id)
    if not dir then
      return show_message("Can't tell this pane's folder", "The terminal reported no working directory.")
    end

    local folders, files = list_folder(dir)
    if not folders then
      return show_message("Can't list " .. dir, tostring(files))
    end

    local items = { { id = "..", title = "..", icon = "folder", subtitle = "Up one folder" } }
    local total = #folders + #files
    for _, name in ipairs(folders) do
      if #items >= MAX_ITEMS - 1 then break end
      items[#items + 1] = { id = "d:" .. name, title = name, icon = "folder" }
    end
    for _, name in ipairs(files) do
      if #items >= MAX_ITEMS - 1 then break end
      items[#items + 1] = { id = "f:" .. name, title = name, icon = "document" }
    end
    local shown = #items - 1
    if shown < total then
      items[#items + 1] = { id = "more", title = (total - shown) .. " more not shown" }
    end

    return rex.ui.pick{ title = basename(dir) .. "  ·  " .. dir, items = items }
  end,
}
