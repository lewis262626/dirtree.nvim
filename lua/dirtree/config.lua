---@alias dirtree.Action 'toggle'|'expand'|'collapse'|'set_root'|'collapse_all'|'toggle_hidden'
---@alias dirtree.Names 'basename'|'relative'|'full'

---@class dirtree.HiddenConfig
---@field show? boolean Show entries matching `patterns`. Toggled with `g.`.
---@field patterns? string[] Lua patterns matched against each entry's name.

---@class dirtree.Config
---@field icons? boolean File and folder icons; needs nvim-web-devicons.
---@field names? dirtree.Names How entries are named: `io.py`, `src/io.py` or `~/proj/src/io.py`.
---@field guides? boolean Draw indent guides.
---@field hidden? dirtree.HiddenConfig
---@field keymaps? table<string, dirtree.Action|false> Keys in directory listings; `false` removes one.

local M = {}

---@type dirtree.Action[]
M.actions = { 'toggle', 'expand', 'collapse', 'set_root', 'collapse_all', 'toggle_hidden' }

---@type dirtree.Config
M.defaults = {
  icons = true,
  names = 'basename',
  guides = true,
  hidden = {
    show = true,
    patterns = { '^%.' },
  },
  keymaps = {
    ['<CR>'] = 'toggle',
    l = 'expand',
    h = 'collapse',
    gn = 'set_root',
    W = 'collapse_all',
    ['g.'] = 'toggle_hidden',
  },
}

--- The active options: the defaults merged with what was passed to `setup()`.
---@type dirtree.Config
M.options = vim.deepcopy(M.defaults)

local known = { icons = true, names = true, guides = true, hidden = true, keymaps = true }
local known_hidden = { show = true, patterns = true }
local names = { basename = true, relative = true, full = true }

--- Validates user options; raises an error naming the offending key.
---@param opts dirtree.Config
local function validate(opts)
  local function check(name, value, validator, message)
    local ok, err = pcall(vim.validate, 'dirtree.' .. name, value, validator, true, message)
    if not ok then
      error(err, 0)
    end
  end

  check('opts', opts, 'table')
  for key in pairs(opts) do
    if not known[key] then
      error(('dirtree: unknown option %q'):format(tostring(key)), 0)
    end
  end
  check('icons', opts.icons, 'boolean')
  check('names', opts.names, function(v)
    return names[v] ~= nil
  end, "'basename', 'relative' or 'full'")
  check('guides', opts.guides, 'boolean')
  check('hidden', opts.hidden, 'table')
  if opts.hidden then
    for key in pairs(opts.hidden) do
      if not known_hidden[key] then
        error(('dirtree: unknown option %q'):format('hidden.' .. tostring(key)), 0)
      end
    end
    check('hidden.show', opts.hidden.show, 'boolean')
    check('hidden.patterns', opts.hidden.patterns, function(v)
      if not vim.islist(v) then
        return false
      end
      for _, p in ipairs(v) do
        if type(p) ~= 'string' then
          return false
        end
      end
      return true
    end, 'list of Lua patterns')
  end
  check('keymaps', opts.keymaps, 'table')
  for lhs, action in pairs(opts.keymaps or {}) do
    check('keymaps[' .. vim.inspect(lhs) .. ']', action, function(v)
      return v == false or vim.list_contains(M.actions, v)
    end, 'false or one of: ' .. table.concat(M.actions, ', '))
  end
end

---@param opts? dirtree.Config
function M.setup(opts)
  opts = opts or {}
  validate(opts)
  local merged = vim.tbl_deep_extend('force', vim.deepcopy(M.defaults), opts)
  -- A list replaces the default list rather than being merged into it.
  if opts.hidden and opts.hidden.patterns then
    merged.hidden.patterns = vim.deepcopy(opts.hidden.patterns)
  end
  M.options = merged
end

return M
