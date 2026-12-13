local H = {}

--- Creates a sample project and returns its absolute path:
---
---   proj/
---     docs/guide.md
---     src/main.py
---     src/utils/helpers.py
---     src/utils/io.py
---     .gitignore
---     README.md
---     link.md -> README.md
---     run.sh (executable)
---@return string
function H.fixture()
  local base = vim.fs.normalize(vim.fn.resolve(vim.fn.tempname()))
  local root = base .. '/proj'
  for _, dir in ipairs({ 'docs', 'src/utils' }) do
    vim.fn.mkdir(root .. '/' .. dir, 'p')
  end
  for _, file in ipairs({
    'docs/guide.md',
    'src/main.py',
    'src/utils/helpers.py',
    'src/utils/io.py',
    '.gitignore',
    'README.md',
  }) do
    vim.fn.writefile({}, root .. '/' .. file)
  end
  vim.fn.writefile({ '#!/bin/sh' }, root .. '/run.sh')
  vim.uv.fs_chmod(root .. '/run.sh', tonumber('755', 8))
  vim.uv.fs_symlink('README.md', root .. '/link.md')
  return root
end

--- Starts a fresh child Neovim with dirtree on the runtimepath.
---@param child table MiniTest child
---@param opts? { devicons?: boolean, lines?: integer, columns?: integer }
function H.start(child, opts)
  opts = opts or {}
  child.restart({ '-u', 'scripts/minimal_init.lua' })
  child.o.lines = opts.lines or 14
  child.o.columns = opts.columns or 50
  child.o.laststatus = 0
  child.o.ruler = false
  child.o.showmode = false
  if opts.devicons then
    child.lua([[vim.opt.rtp:append(vim.fn.getcwd() .. '/deps/nvim-web-devicons')]])
  end
end

---@param child table
---@param opts? table dirtree options
function H.setup(child, opts)
  child.lua('require("dirtree").setup(...)', { opts or {} })
end

---@param child table
---@return string[]
function H.lines(child)
  return child.api.nvim_buf_get_lines(0, 0, -1, true)
end

--- Puts the cursor on the line that is exactly `text`.
---@param child table
---@param text string
function H.goto_line(child, text)
  for i, line in ipairs(H.lines(child)) do
    if line == text then
      child.api.nvim_win_set_cursor(0, { i, 0 })
      return
    end
  end
  error('no line ' .. text .. ' in ' .. vim.inspect(H.lines(child)))
end

--- Current buffer name, without dir's trailing slash.
---@param child table
---@return string
function H.bufname(child)
  return (child.api.nvim_buf_get_name(0):gsub('(.)/$', '%1'))
end

---@param child table
---@return string
function H.current_line(child)
  return child.api.nvim_get_current_line()
end

return H
