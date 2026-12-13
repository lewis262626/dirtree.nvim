--- dirtree.nvim: a tree view for Neovim's built-in directory browser.
---
--- Nothing happens until `setup()` is called.

local api = vim.api

local M = {}

M.did_setup = false

--- Turns dirtree on, or applies new options. Safe to call more than once,
--- and after directories are already open.
---@param opts? dirtree.Config
function M.setup(opts)
  if vim.fn.has('nvim-0.13') == 0 then
    vim.notify('dirtree: requires Neovim 0.13 or later', vim.log.levels.ERROR)
    return
  end

  local config = require('dirtree.config')
  config.setup(opts)

  local tree = require('dirtree.tree')
  local render = require('dirtree.render')
  local actions = require('dirtree.actions')
  tree.show_hidden = config.options.hidden.show

  local group = api.nvim_create_augroup('dirtree', { clear = true })
  api.nvim_create_autocmd('User', {
    group = group,
    pattern = 'DirReadPost',
    desc = 'dirtree: expand the listing into a tree',
    callback = function()
      tree.on_read_post(api.nvim_get_current_buf())
    end,
  })
  api.nvim_create_autocmd('BufWinEnter', {
    group = group,
    desc = 'dirtree: listing window options',
    callback = function(ev)
      if tree.attached[ev.buf] then
        render.set_window_options(api.nvim_get_current_win())
        tree.refresh_if_stale(ev.buf)
      end
    end,
  })
  api.nvim_create_autocmd({ 'BufWipeout', 'BufUnload' }, {
    group = group,
    desc = 'dirtree: forget a listing',
    callback = function(ev)
      tree.detach(ev.buf)
      render.detach(ev.buf)
      actions.unmap(ev.buf)
    end,
  })
  api.nvim_create_autocmd('ColorScheme', {
    group = group,
    desc = 'dirtree: highlights',
    callback = render.set_highlights,
  })

  render.set_highlights()
  render.setup_provider()

  for _, action in ipairs(config.actions) do
    vim.keymap.set('n', ('<Plug>(dirtree-%s)'):format(action:gsub('_', '-')), actions[action], {
      desc = 'dirtree: ' .. action:gsub('_', ' '),
    })
  end

  M.did_setup = true

  -- Listings opened before setup(), or rendered with the old options.
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) and tree.is_listing(buf) then
      tree.refresh(buf)
    end
  end
end

return M
