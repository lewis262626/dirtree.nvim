--- :checkhealth dirtree

local M = {}

function M.check()
  local health = vim.health

  health.start('dirtree')

  if vim.fn.has('nvim-0.13') == 1 then
    health.ok('Neovim ' .. tostring(vim.version()))
  else
    health.error('Neovim 0.13 or later is required')
  end

  if vim.g.loaded_nvim_dir_plugin == true then
    health.ok('built-in dir plugin is enabled')
  else
    health.error('built-in dir plugin is disabled', {
      'remove `vim.g.loaded_nvim_dir_plugin = 1` from your config',
    })
  end

  if not require('dirtree').did_setup then
    health.warn('setup() has not been called, so dirtree is off', {
      "call require('dirtree').setup(), or use `opts = {}` with lazy.nvim",
    })
    return
  end
  health.ok('setup() called')

  local options = require('dirtree.config').options
  health.info(
    ('options: icons = %s, names = %q, guides = %s'):format(
      tostring(options.icons),
      options.names,
      tostring(options.guides)
    )
  )

  if options.icons then
    if pcall(require, 'nvim-web-devicons') then
      health.ok('nvim-web-devicons found')
    else
      health.warn('icons = true, but nvim-web-devicons is not installed; drawing without icons', {
        'install nvim-tree/nvim-web-devicons',
        'or set icons = false',
      })
    end
  end

  for module, name in pairs({
    oil = 'oil.nvim',
    ['neo-tree'] = 'neo-tree.nvim',
    ['nvim-tree'] = 'nvim-tree.lua',
  }) do
    if package.loaded[module] then
      health.warn(name .. ' is loaded and may also take over directory buffers')
    end
  end

  local autocmds = vim.api.nvim_get_autocmds({ event = 'User', pattern = 'DirReadPost' })
  local ours
  for i, autocmd in ipairs(autocmds) do
    if autocmd.group_name == 'dirtree' then
      ours = i
    elseif ours then
      health.warn(
        ('a DirReadPost handler runs after dirtree%s; if it sorts or filters lines, the tree may look wrong'):format(
          autocmd.desc and (' (' .. autocmd.desc .. ')') or ''
        ),
        { 'register it before calling setup()' }
      )
    end
  end
end

return M
