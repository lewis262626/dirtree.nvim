-- Used by the test runner and by each child Neovim in the tests.
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.opt.rtp:append(vim.fn.getcwd() .. '/deps/mini.nvim')
vim.o.swapfile = false

if #vim.api.nvim_list_uis() == 0 then
  require('mini.test').setup()
end
