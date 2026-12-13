--- Drawing: everything is ephemeral extmarks from one decoration provider
--- (:help dir-decorate), for visible rows only. Each row's depth, name and
--- kind come from its own text, so other DirReadPost handlers that sort or
--- filter the listing can't misalign the decorations.

local api, fn = vim.api, vim.fn
local bit = require('bit')

local tree = require('dirtree.tree')

local M = {}

local ns = api.nvim_create_namespace('dirtree')
local ns_sentinel = api.nvim_create_namespace('dirtree.sentinel')

M.highlights = {
  DirTreeDirectory = 'Directory',
  DirTreeFolderIcon = 'Directory',
  DirTreeHidden = 'Dimmed',
  DirTreeIndent = 'NonText',
  DirTreePath = 'Dimmed',
  DirTreeExecutable = 'Dimmed',
  DirTreeSymlink = 'Dimmed',
}

function M.set_highlights()
  for group, link in pairs(M.highlights) do
    api.nvim_set_hl(0, group, { link = link, default = true })
  end
end

---@class dirtree.Row
---@field rel string Relative path, without the trailing "/".
---@field name string Last component of `rel`.
---@field is_dir boolean
---@field depth integer 0 for top-level entries.
---@field namecol integer Byte column where `name` starts.
---@field name_end integer Byte column where `name` ends.
---@field path? string Absolute path; set when the row is first drawn.
---@field guide string Indent guide, e.g. "│ └ ".
---@field stat? { exe: boolean, link: string? }

---@type table<integer, { tick: integer, root: string, rows: dirtree.Row[] }>
local cache = {}

--- Works out each row's guide from the shape of the tree: a row is the last
--- of its siblings when no later row at the same depth comes before the
--- parent's subtree ends.
---@param buf integer
---@return dirtree.Row[]
local function compute_rows(buf)
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  local rows = {} ---@type dirtree.Row[]
  for i, line in ipairs(lines) do
    local rel, is_dir = tree.parse(line)
    if rel then
      local slash = rel:match('^.*()/') -- position of the last "/"
      local namecol = slash or 0
      local _, depth = rel:gsub('/', '')
      rows[i] = {
        rel = rel,
        name = rel:sub(namecol + 1),
        is_dir = is_dir,
        depth = depth,
        namecol = namecol,
        name_end = #rel,
        guide = '',
      }
    end
  end

  local last = {} ---@type table<integer, boolean>
  local seen = {} ---@type table<integer, true>
  for i = #lines, 1, -1 do
    local row = rows[i]
    if row then
      last[i] = not seen[row.depth]
      seen[row.depth] = true
      for depth in pairs(seen) do
        if depth > row.depth then
          seen[depth] = nil
        end
      end
    end
  end

  local ancestor_last = {} ---@type table<integer, boolean>
  for i = 1, #lines do
    local row = rows[i]
    if row then
      ancestor_last[row.depth] = last[i]
      if row.depth > 0 then
        local parts = {}
        for depth = 1, row.depth - 1 do
          parts[#parts + 1] = ancestor_last[depth] and '  ' or '│ '
        end
        parts[#parts + 1] = last[i] and '└ ' or '│ '
        row.guide = table.concat(parts)
      end
    end
  end
  return rows
end

---@param buf integer
---@return dirtree.Row[]
local function rows_for(buf)
  local tick = api.nvim_buf_get_changedtick(buf)
  local entry = cache[buf]
  if not entry or entry.tick ~= tick then
    entry = { tick = tick, root = api.nvim_buf_get_name(buf), rows = compute_rows(buf) }
    cache[buf] = entry
  end
  return entry.rows
end

--- Executable bit and symlink target, looked up only for rows that are drawn.
---@param row dirtree.Row
local function stat(row)
  if not row.stat then
    local st = vim.uv.fs_lstat(row.path)
    row.stat = {
      exe = st ~= nil and st.type == 'file' and bit.band(st.mode, tonumber('111', 8)) ~= 0,
      link = st ~= nil and st.type == 'link' and (vim.uv.fs_readlink(row.path) or '?') or nil,
    }
  end
  return row.stat
end

---@param buf integer
---@param row_nr integer 0-based
local function draw_row(buf, row_nr)
  local entry = cache[buf]
  local row = entry and entry.rows[row_nr + 1]
  if not row then
    return
  end
  row.path = row.path or tree.path(entry.root, row.rel)
  local opts = require('dirtree.config').options
  local icons_on = opts.icons and require('dirtree.icons').available()

  local function mark(col, extmark)
    extmark.ephemeral = true
    pcall(api.nvim_buf_set_extmark, buf, ns, row_nr, col, extmark)
  end

  local chunks = { { ' ' } }
  if opts.guides and row.guide ~= '' then
    chunks[#chunks + 1] = { row.guide, 'DirTreeIndent' }
  end
  if icons_on then
    local icon, hl =
      require('dirtree.icons').get(row.name, row.is_dir, tree.expanded[row.path] ~= nil)
    chunks[#chunks + 1] = { icon .. ' ', hl }
  end
  if opts.names == 'full' then
    local root = fn.fnamemodify(api.nvim_buf_get_name(buf), ':~')
    if root:sub(-1) ~= '/' then
      root = root .. '/'
    end
    chunks[#chunks + 1] = { root, 'DirTreePath' }
  end
  mark(0, { virt_text = chunks, virt_text_pos = 'inline' })

  if row.namecol > 0 then
    if opts.names == 'basename' then
      mark(0, { end_col = row.namecol, conceal = '' })
    else
      mark(0, { end_col = row.namecol, hl_group = 'DirTreePath' })
    end
  end
  if row.is_dir and icons_on then
    mark(row.name_end, { end_col = row.name_end + 1, conceal = '' })
  end

  local name_hl = (row.name:sub(1, 1) == '.' and 'DirTreeHidden')
    or (row.is_dir and 'DirTreeDirectory')
    or nil
  if name_hl then
    mark(row.namecol, { end_col = row.name_end, hl_group = name_hl })
  end

  local st = stat(row)
  if st.exe then
    mark(row.name_end, { virt_text = { { '*', 'DirTreeExecutable' } }, virt_text_pos = 'inline' })
  end
  if st.link then
    mark(0, { virt_text = { { '-> ' .. st.link, 'DirTreeSymlink' } }, virt_text_pos = 'eol' })
  end
end

function M.setup_provider()
  api.nvim_set_decoration_provider(ns, {
    on_win = function(_, _, buf)
      if not tree.attached[buf] then
        return false
      end
      rows_for(buf)
    end,
    on_range = function(_, _, buf, row)
      draw_row(buf, row)
      -- "skip_row": call again from the next row (:help nvim_set_decoration_provider()).
      ---@diagnostic disable-next-line: return-type-mismatch
      return row + 1
    end,
  })
end

--- Window options for a window showing a listing. `[0]` sets them like
--- `:setlocal`, so they don't carry over to files opened in the window later.
---@param win integer
function M.set_window_options(win)
  local wo = vim.wo[win][0]
  wo.conceallevel = 2
  wo.concealcursor = 'nvic'
  wo.wrap = false
end

--- Keeps the cursor out of the concealed parent path.
---@param buf integer
local function pin_cursor(buf)
  if require('dirtree.config').options.names ~= 'basename' then
    return
  end
  local cursor = api.nvim_win_get_cursor(0)
  local row = rows_for(buf)[cursor[1]]
  if row and cursor[2] < row.namecol then
    api.nvim_win_set_cursor(0, { cursor[1], row.namecol })
  end
end

local cursor_group = api.nvim_create_augroup('dirtree.cursor', { clear = true })

--- Called after each render of a listing.
---@param buf integer
function M.attach(buf)
  -- Neovim 0.13 draws ephemeral *inline* virtual text from a decoration
  -- provider only if the buffer has at least one persistent inline extmark.
  -- This empty mark is that one; harmless if the bug is fixed.
  api.nvim_buf_clear_namespace(buf, ns_sentinel, 0, -1)
  api.nvim_buf_set_extmark(buf, ns_sentinel, 0, 0, {
    virt_text = { { '' } },
    virt_text_pos = 'inline',
  })
  for _, win in ipairs(fn.win_findbuf(buf)) do
    M.set_window_options(win)
  end
  api.nvim_clear_autocmds({ group = cursor_group, buffer = buf })
  api.nvim_create_autocmd('CursorMoved', {
    group = cursor_group,
    buffer = buf,
    desc = 'dirtree: keep the cursor on the name',
    callback = function()
      pin_cursor(buf)
    end,
  })
end

---@param buf integer
function M.detach(buf)
  cache[buf] = nil
  if api.nvim_buf_is_valid(buf) then
    api.nvim_clear_autocmds({ group = cursor_group, buffer = buf })
  end
end

return M
