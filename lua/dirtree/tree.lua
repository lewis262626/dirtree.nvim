--- Expansion state, and turning dir's flat listing into a tree.
---
--- A tree line is a path relative to the listing, with a trailing "/" for
--- directories: "src/", "src/utils/", "src/utils/io.py". dir resolves the
--- line under the cursor by joining it to the buffer name, so its own keys
--- (`a`, `o`, `-`, `R`) keep working on nested entries. Like dir, a newline
--- in a name is stored as NUL.

local api, fs = vim.api, vim.fs

local M = {}

--- Expanded directories, as absolute paths. Session-wide, so expansions
--- survive `-`, `gn` and listings being discarded.
---@type table<string, true>
M.expanded = {}

--- Show entries matching the `hidden` patterns. Set from config by `setup()`.
M.show_hidden = true

--- Bumped on every state change; listings rendered at an older generation are
--- re-rendered when shown again.
M.generation = 0

--- Listing buffers we have rendered, and the generation they were rendered at.
---@type table<integer, integer>
M.attached = {}

---@param s string
---@return string
local function decode(s)
  return (s:gsub('%z', '\n'))
end

---@param s string
---@return string
local function encode(s)
  return (s:gsub('\n', '\0'))
end

--- Splits a listing line into its relative path and whether it is a directory.
---@param line string
---@return string? rel, boolean is_dir
function M.parse(line)
  local is_dir = line:sub(-1) == '/'
  local rel = is_dir and line:sub(1, -2) or line
  if rel == '' then
    return nil, false
  end
  return rel, is_dir
end

--- Absolute path of a relative line path in the listing rooted at `root`.
---@param root string
---@param rel string
---@return string
function M.path(root, rel)
  return fs.joinpath(root, decode(rel))
end

---@param name string Encoded entry name.
---@return boolean
function M.is_hidden(name)
  if M.show_hidden then
    return false
  end
  for _, pattern in ipairs(require('dirtree.config').options.hidden.patterns) do
    if decode(name):find(pattern) then
      return true
    end
  end
  return false
end

--- Lists a directory the way dir does: directories first, then by name.
---@param dir string
---@return { name: string, dir: boolean }[]
local function list(dir)
  -- Two plain string sorts: much faster than one sort with a Lua comparator.
  local dirs, files = {}, {}
  for name, type in fs.dir(dir) do
    local is_dir = type == 'directory'
      or (type == 'link' and vim.fn.isdirectory(fs.joinpath(dir, name)) == 1)
    local list = is_dir and dirs or files
    list[#list + 1] = encode(name)
  end
  table.sort(dirs)
  table.sort(files)
  local entries = {}
  for _, name in ipairs(dirs) do
    entries[#entries + 1] = { name = name, dir = true }
  end
  for _, name in ipairs(files) do
    entries[#entries + 1] = { name = name, dir = false }
  end
  return entries
end

--- Builds the tree lines from dir's top-level lines.
---@param root string Listing directory (the buffer name).
---@param lines string[] dir's lines, possibly already sorted or filtered by other handlers.
---@return string[]
function M.build(root, lines)
  local out = {}
  local function add(rel, name, is_dir)
    if M.is_hidden(name) then
      return
    end
    out[#out + 1] = rel .. (is_dir and '/' or '')
    if is_dir and M.expanded[M.path(root, rel)] then
      for _, entry in ipairs(list(M.path(root, rel))) do
        add(rel .. '/' .. entry.name, entry.name, entry.dir)
      end
    end
  end
  for _, line in ipairs(lines) do
    local rel, is_dir = M.parse(line)
    if rel then
      add(rel, fs.basename(rel), is_dir)
    end
  end
  return out
end

--- Is `buf` a filesystem listing from the dir plugin?
---@param buf integer
---@return boolean
function M.is_listing(buf)
  return vim.b[buf].nvim_dir ~= nil and vim.fn.isdirectory(api.nvim_buf_get_name(buf)) == 1
end

--- `User DirReadPost` handler: expands the current listing into a tree.
---@param buf integer
function M.on_read_post(buf)
  if not M.is_listing(buf) then
    M.attached[buf] = nil
    return
  end
  vim.bo[buf].undolevels = -1 -- re-renders are not edits
  local root = api.nvim_buf_get_name(buf)
  local lines = M.build(root, api.nvim_buf_get_lines(buf, 0, -1, true))
  api.nvim_buf_set_lines(buf, 0, -1, true, lines)
  M.attached[buf] = M.generation
  require('dirtree.render').attach(buf)
  require('dirtree.actions').map(buf)
end

--- Re-renders a listing with dir's own reload (what `R` does).
---@param buf integer
function M.refresh(buf)
  if not api.nvim_buf_is_loaded(buf) or vim.b[buf].nvim_dir == nil then
    return
  end
  local function reload()
    api.nvim_exec_autocmds('BufReadCmd', { buffer = buf, modeline = false })
  end
  local wins = vim.fn.win_findbuf(buf)
  if api.nvim_get_current_buf() == buf or #wins == 0 then
    reload()
  else
    -- In a window showing it, so dir restores that window's view.
    api.nvim_win_call(wins[1], reload)
  end
end

--- Records a state change and re-renders every visible listing. Hidden ones
--- are re-rendered when next shown.
function M.changed()
  M.generation = M.generation + 1
  local current = api.nvim_get_current_buf()
  if M.attached[current] then
    M.refresh(current)
  end
  for buf in pairs(M.attached) do
    if buf ~= current and #vim.fn.win_findbuf(buf) > 0 then
      M.refresh(buf)
    end
  end
end

--- Re-renders `buf` if the state changed since it was last rendered.
---@param buf integer
function M.refresh_if_stale(buf)
  local rendered = M.attached[buf]
  if rendered and rendered < M.generation then
    M.refresh(buf)
  end
end

---@param buf integer
function M.detach(buf)
  M.attached[buf] = nil
end

return M
