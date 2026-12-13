--- Icons from nvim-web-devicons, looked up on first use.

local M = {}

local FOLDER_CLOSED, FOLDER_OPEN = '\u{e5ff}', '\u{e5fe}'

--- nil: not looked up yet; false: not installed.
---@type table|false|nil
local devicons

---@type table<string, string[]> name -> { icon, highlight group }
local cache = {}

--- Whether icons can be drawn. Warns once if nvim-web-devicons is missing.
---@return boolean
function M.available()
  if devicons == nil then
    local ok, mod = pcall(require, 'nvim-web-devicons')
    devicons = ok and mod or false
    if not devicons then
      vim.notify_once(
        'dirtree: icons need nvim-web-devicons; install it or set icons = false',
        vim.log.levels.WARN
      )
    end
  end
  return devicons ~= false
end

---@param name string Entry name.
---@param is_dir boolean
---@param is_open boolean
---@return string icon, string hl
function M.get(name, is_dir, is_open)
  if is_dir then
    return is_open and FOLDER_OPEN or FOLDER_CLOSED, 'DirTreeFolderIcon'
  end
  local hit = cache[name]
  if not hit then
    if not devicons then
      return '', 'Normal'
    end
    local icon, hl = devicons.get_icon(name, name:match('%.([^.]+)$'), { default = true })
    hit = { icon or '', hl or 'Normal' }
    cache[name] = hit
  end
  return hit[1], hit[2]
end

--- Forget the lookup, e.g. after installing nvim-web-devicons. For tests.
function M._reset()
  devicons, cache = nil, {}
end

return M
