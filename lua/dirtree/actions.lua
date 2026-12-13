--- Actions for keys in a listing, and the buffer-local mappings for them.

local api = vim.api

local tree = require('dirtree.tree')

local M = {}

---@class dirtree.Entry
---@field buf integer
---@field root string
---@field rel string
---@field is_dir boolean
---@field path string

---@return dirtree.Entry?
local function current_entry()
  local buf = api.nvim_get_current_buf()
  if not tree.attached[buf] then
    return nil
  end
  local rel, is_dir = tree.parse(api.nvim_get_current_line())
  if not rel then
    return nil
  end
  local root = api.nvim_buf_get_name(buf)
  return { buf = buf, root = root, rel = rel, is_dir = is_dir, path = tree.path(root, rel) }
end

--- Opens a path in the current window, keeping the alternate file the way dir
--- does when you leave a listing.
---@param path string
local function edit(path)
  api.nvim_cmd({
    cmd = 'edit',
    args = { path },
    mods = { keepalt = true },
    magic = { file = false, bar = false },
  }, {})
end

--- Moves the cursor to the line for `rel`, if it is in the listing.
---@param rel string
---@param is_dir boolean
local function goto_line(rel, is_dir)
  local target = rel .. (is_dir and '/' or '')
  for i, line in ipairs(api.nvim_buf_get_lines(0, 0, -1, false)) do
    if line == target then
      api.nvim_win_set_cursor(0, { i, 0 })
      return
    end
  end
end

---@param entry dirtree.Entry
---@param open boolean
local function set_expanded(entry, open)
  tree.expanded[entry.path] = open or nil
  tree.changed()
end

--- `<CR>`: open a file, or expand / collapse a directory.
function M.toggle()
  local entry = current_entry()
  if not entry then
    return
  end
  if entry.is_dir then
    set_expanded(entry, not tree.expanded[entry.path])
  else
    edit(entry.path)
  end
end

--- `l`: expand a directory (or move into it if already expanded), open a file.
function M.expand()
  local entry = current_entry()
  if not entry then
    return
  end
  if not entry.is_dir then
    edit(entry.path)
  elseif not tree.expanded[entry.path] then
    set_expanded(entry, true)
  else
    local lnum = api.nvim_win_get_cursor(0)[1]
    local next_line = api.nvim_buf_get_lines(0, lnum, lnum + 1, false)[1]
    if next_line and vim.startswith(next_line, entry.rel .. '/') then
      vim.cmd.normal({ 'j', bang = true })
    end
  end
end

--- `h`: collapse an open directory, else collapse the parent and move to it.
function M.collapse()
  local entry = current_entry()
  if not entry then
    return
  end
  if entry.is_dir and tree.expanded[entry.path] then
    set_expanded(entry, false)
    return
  end
  local parent = entry.rel:match('^(.*)/[^/]*$')
  if not parent then
    return
  end
  tree.expanded[tree.path(entry.root, parent)] = nil
  tree.changed()
  goto_line(parent, true)
end

--- `gn`: make the directory under the cursor the root of the listing.
function M.set_root()
  local entry = current_entry()
  if entry and entry.is_dir then
    edit(entry.path)
  end
end

--- `W`: collapse every directory under the current root.
function M.collapse_all()
  local buf = api.nvim_get_current_buf()
  if not tree.attached[buf] then
    return
  end
  local prefix = api.nvim_buf_get_name(buf):gsub('/$', '') .. '/'
  for path in pairs(tree.expanded) do
    if vim.startswith(path, prefix) then
      tree.expanded[path] = nil
    end
  end
  local entry = current_entry()
  tree.changed()
  -- Keep the cursor on the top-level entry it was under.
  if entry then
    local top = entry.rel:match('^[^/]+')
    goto_line(top, top ~= entry.rel or entry.is_dir)
  end
end

--- `g.`: show or hide entries matching the `hidden` patterns.
function M.toggle_hidden()
  tree.show_hidden = not tree.show_hidden
  tree.changed()
end

--- dir maps these keys itself, to its own `<Plug>`s, and maps them again each
--- time it opens a listing. Overriding the `<Plug>` buffer-locally is what
--- keeps our action on the key.
local dir_plugs = {
  ['<CR>'] = '<Plug>(nvim-dir-open)',
  ['-'] = '<Plug>(nvim-dir-up)',
  ['R'] = '<Plug>(nvim-dir-reload)',
}

--- Keys mapped in each buffer, so a new `setup()` can take removed ones away.
---@type table<integer, string[]>
local mapped = {}

--- Buffer-local mappings for the configured keys.
---@param buf integer
function M.map(buf)
  for _, lhs in ipairs(mapped[buf] or {}) do
    pcall(vim.keymap.del, 'n', lhs, { buffer = buf })
  end
  mapped[buf] = {}
  for lhs, action in pairs(require('dirtree.config').options.keymaps) do
    if action then
      local key = vim.fn.keytrans(vim.keycode(lhs))
      local target = dir_plugs[key] or lhs
      vim.keymap.set('n', target, M[action], {
        buffer = buf,
        desc = 'dirtree: ' .. action:gsub('_', ' '),
      })
      table.insert(mapped[buf], target)
    end
  end
end

---@param buf integer
function M.unmap(buf)
  mapped[buf] = nil
end

return M
