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

-- Runs `script` (a /bin/sh script, with `args` as $1...) in a new split to the
-- right of the pane, in `cwd`. When the command ends, the split closes.
--
-- The palette hands focus back to the pane it was opened from after the
-- action finishes, so focusing the new block from Lua is too early (tested:
-- `focus = true` and session.focus_block both lose). The new pane's own shell
-- focuses its block a moment later instead.
local FOCUS_SELF = [[(sleep 0.3; rex focus "$REX_BLOCK" >/dev/null 2>&1) &
]]

local function open_split(ctx, script, args, cwd)
  local command = { "/bin/sh", "-c", FOCUS_SELF .. script, "sh" }
  for _, a in ipairs(args) do command[#command + 1] = a end
  local _, err = rex.session.new_split{
    anchor_id = ctx.block_id,
    direction = "horizontal",
    side = "after",
    focus = true,
    layout = rex.layout.block{
      flavor = "com.superlogical.terminal.shell",
      options = { command = command, cwd = cwd },
    },
  }
  if err then show_message("Couldn't open a split", tostring(err)) end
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
  open_split(ctx, EDITOR_SCRIPT, { path }, dir)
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

-- Changes ------------------------------------------------------------------

-- The tree an empty repo is compared against: git's well-known empty tree.
local EMPTY_TREE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"
local MINUS = "\226\136\146" -- U+2212, as in the design's "+4 −2"

local function git(root, args)
  local argv = { "git", "-C", root }
  for _, a in ipairs(args) do argv[#argv + 1] = a end
  return rex.exec(argv, { env = { GIT_OPTIONAL_LOCKS = "0" } })
end

local function split_nul(s)
  local out = {}
  for field in s:gmatch("([^%z]*)%z") do out[#out + 1] = field end
  return out
end

-- Lines in an untracked file, or nil for a binary file. Reads in chunks so a
-- big file doesn't land in memory at once.
local function count_lines(path)
  local f = io.open(path, "rb")
  if not f then return 0 end
  local n, last, first = 0, nil, true
  while true do
    local chunk = f:read(65536)
    if not chunk then break end
    if first and chunk:sub(1, 8000):find("%z") then f:close() return nil end
    first = false
    local _, c = chunk:gsub("\n", "")
    n = n + c
    last = chunk:sub(-1)
  end
  f:close()
  if last and last ~= "\n" then n = n + 1 end
  return n
end

-- Every changed file in the repo at `root`, compared with HEAD (or the empty
-- tree before the first commit): staged and unstaged together, plus untracked
-- files. Each entry: { status, path, old (renames only), added, deleted,
-- binary, untracked }.
local function collect_changes(root)
  local base = "HEAD"
  local head = git(root, { "rev-parse", "--verify", "-q", "HEAD" })
  if not head or not head.ok then base = EMPTY_TREE end

  local r, err = git(root, { "diff", base, "--name-status", "-z", "-M" })
  if not r then return nil, err end
  if not r.ok then return nil, r.stderr end
  local changes, by_path = {}, {}
  local f = split_nul(r.stdout)
  local i = 1
  while i <= #f do
    local st = f[i]
    local letter = st:sub(1, 1)
    local c
    if letter == "R" or letter == "C" then
      c = { status = letter, old = f[i + 1], path = f[i + 2] }
      i = i + 3
    else
      c = { status = letter, path = f[i + 1] }
      i = i + 2
    end
    changes[#changes + 1] = c
    by_path[c.path] = c
  end

  local n = git(root, { "diff", base, "--numstat", "-z", "-M" })
  if n and n.ok then
    f = split_nul(n.stdout)
    i = 1
    while i <= #f do
      local a, d, path = f[i]:match("^(%S+)\t(%S+)\t(.*)$")
      if not a then break end
      if path == "" then path = f[i + 2]; i = i + 3 else i = i + 1 end
      local c = by_path[path]
      if c then
        if a == "-" then c.binary = true
        else c.added, c.deleted = tonumber(a), tonumber(d) end
      end
    end
  end

  local u = git(root, { "ls-files", "--others", "--exclude-standard", "-z" })
  if u and u.ok then
    for _, path in ipairs(split_nul(u.stdout)) do
      local lines = count_lines(root .. "/" .. path)
      changes[#changes + 1] = { status = "A", path = path, untracked = true,
                                added = lines or nil, deleted = 0, binary = lines == nil }
    end
  end

  table.sort(changes, function(x, y) return x.path < y.path end)
  return changes, base
end

local function change_detail(c)
  if c.binary then return c.status .. " bin" end
  local parts = { c.status }
  if (c.added or 0) > 0 or c.status == "A" then parts[#parts + 1] = "+" .. (c.added or 0) end
  if (c.deleted or 0) > 0 or c.status == "D" then parts[#parts + 1] = MINUS .. (c.deleted or 0) end
  if #parts == 1 and c.status ~= "R" then parts[2] = "+0" end
  return table.concat(parts, " ")
end

local function change_items(changes)
  local items, added, deleted = {}, 0, 0
  for idx, c in ipairs(changes) do
    added = added + (c.added or 0)
    deleted = deleted + (c.deleted or 0)
    if #items < MAX_ITEMS - 1 then
      local folder = c.path:match("^(.*)/[^/]*$") or "."
      local subtitle = folder
      if c.old then subtitle = folder .. "  ·  from " .. c.old end
      if c.untracked then subtitle = subtitle .. "  ·  untracked" end
      items[#items + 1] = { id = tostring(idx), title = basename(c.path), subtitle = subtitle,
                            icon = "document", detail = change_detail(c) }
    end
  end
  if #items < #changes then
    items[#items + 1] = { id = "more", title = (#changes - #items) .. " more not shown",
                          subtitle = "Rex's palette shows at most " .. MAX_ITEMS .. " items" }
  end
  local title = string.format("Changes  ·  %d file%s  ·  +%d %s%d", #changes,
    #changes == 1 and "" or "s", added, MINUS, deleted)
  return items, title
end

-- `less` gets LESS cleared so a user's -F can't make a short diff close the
-- split at once. q quits less, the command ends, and the split closes.
local DIFF_SCRIPT = [[git --no-pager diff --color=always "$@" | LESS= less -R
]]

local function show_diff(ctx, root, c, base)
  local args
  if c.untracked then
    args = { "--no-index", "--", "/dev/null", c.path }
  elseif c.old then
    args = { "-M", base, "--", c.old, c.path }
  else
    args = { base, "--", c.path }
  end
  open_split(ctx, DIFF_SCRIPT, args, root)
end

rex.action{
  name = "rex_panels_changes",
  title = "Changes: Git Changes in Pane Repo",
  description = "List the changed files in the focused pane's git repo and show a diff.",
  category = "Rex Panels",
  keywords = "git changes diff status modified",
  run = function(ctx)
    if not ctx.block_id then
      return show_message("No focused pane", "Run this from a terminal pane.")
    end
    local dir = pane_folder(ctx.block_id)
    if not dir then
      return show_message("Can't tell this pane's folder", "The terminal reported no working directory.")
    end
    local top = git(dir, { "rev-parse", "--show-toplevel" })
    if not top or not top.ok then
      return show_message("Not in a git repository", dir)
    end
    local root = top.stdout:gsub("%s+$", "")

    local changes, base = collect_changes(root)
    if not changes then
      return show_message("Couldn't read git changes", tostring(base))
    end
    if #changes == 0 then
      return show_message("No changes", basename(root) .. " matches " ..
        (base == "HEAD" and "HEAD" or "an empty repo"))
    end
    local items, title = change_items(changes)
    local choice = rex.ui.pick{ title = title, items = items }
    local c = choice and changes[tonumber(choice)]
    if c then show_diff(ctx, root, c, base) end
  end,
}

-- Exposed for tests run with `rex do`.
return { collect_changes = collect_changes, change_items = change_items }
