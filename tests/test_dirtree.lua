local H = dofile('tests/helpers.lua')
local new_set, eq, expect = MiniTest.new_set, MiniTest.expect.equality, MiniTest.expect

local child = MiniTest.new_child_neovim()
local root

local T = new_set({
  hooks = {
    pre_case = function()
      H.start(child)
      root = H.fixture()
    end,
    post_once = child.stop,
  },
})

local function open_root()
  child.cmd('edit ' .. root)
end

local TOP = { 'docs/', 'src/', '.gitignore', 'README.md', 'link.md', 'run.sh' }

-- Activation ----------------------------------------------------------------

T['setup'] = new_set()

T['setup']['does nothing until setup() is called'] = function()
  open_root()
  H.goto_line(child, 'src/')
  child.type_keys('<CR>')
  -- dir's own <CR>: navigates into src
  eq(H.bufname(child), root .. '/src')
end

T['setup']['renders listings opened before setup()'] = function()
  open_root()
  H.setup(child)
  eq(H.lines(child), TOP)
  H.goto_line(child, 'src/')
  child.type_keys('<CR>')
  eq(H.bufname(child), root)
  eq(H.lines(child)[3], 'src/utils/')
end

T['setup']['works for `nvim <dir>` when setup() runs at startup'] = function()
  child.restart({ '-u', 'scripts/minimal_init.lua', '-c', 'lua require("dirtree").setup()', root })
  H.goto_line(child, 'src/')
  child.type_keys('<CR>')
  eq(H.lines(child)[3], 'src/utils/')
end

T['setup']['rejects bad options with the key name'] = function()
  local function err(opts)
    return child.lua('local ok, e = pcall(require("dirtree").setup, ...); return e', { opts })
  end
  expect.no_equality(err({ icons = 'yes' }):find('dirtree.icons', 1, true), nil)
  expect.no_equality(err({ names = 'long' }):find('dirtree.names', 1, true), nil)
  expect.no_equality(err({ colour = true }):find('unknown option "colour"', 1, true), nil)
  expect.no_equality(err({ hidden = { show = 1 } }):find('dirtree.hidden.show', 1, true), nil)
  expect.no_equality(err({ keymaps = { x = 'explode' } }):find('dirtree.keymaps', 1, true), nil)
end

T['setup']['hidden.patterns replaces the default list'] = function()
  H.setup(child, { hidden = { show = false, patterns = { '%.sh$' } } })
  open_root()
  eq(H.lines(child), { 'docs/', 'src/', '.gitignore', 'README.md', 'link.md' })
end

-- Tree keys -----------------------------------------------------------------

T['keys'] = new_set({
  hooks = {
    pre_case = function()
      H.setup(child)
      open_root()
    end,
  },
})

T['keys']['<CR> expands and collapses a directory in place'] = function()
  H.goto_line(child, 'src/')
  child.type_keys('<CR>')
  eq(
    H.lines(child),
    { 'docs/', 'src/', 'src/utils/', 'src/main.py', '.gitignore', 'README.md', 'link.md', 'run.sh' }
  )
  eq(H.current_line(child), 'src/')
  child.type_keys('<CR>')
  eq(H.lines(child), TOP)
end

T['keys']['<CR> opens a nested file and keeps the alternate file'] = function()
  child.cmd('edit ' .. root .. '/README.md')
  open_root()
  H.goto_line(child, 'src/')
  child.type_keys('<CR>')
  H.goto_line(child, 'src/main.py')
  child.type_keys('<CR>')
  eq(H.bufname(child), root .. '/src/main.py')
  eq(child.fn.expand('#:p'), root .. '/README.md')
end

T['keys']['l expands, then moves to the first child'] = function()
  H.goto_line(child, 'src/')
  child.type_keys('l')
  eq(H.lines(child)[3], 'src/utils/')
  eq(H.current_line(child), 'src/')
  child.type_keys('l')
  eq(H.current_line(child), 'src/utils/')
end

T['keys']['h collapses the parent and moves to it'] = function()
  H.goto_line(child, 'src/')
  child.type_keys('<CR>')
  H.goto_line(child, 'src/main.py')
  child.type_keys('h')
  eq(H.lines(child), TOP)
  eq(H.current_line(child), 'src/')
end

T['keys']['h on an open directory collapses it'] = function()
  H.goto_line(child, 'src/')
  child.type_keys('<CR>')
  H.goto_line(child, 'src/utils/')
  child.type_keys('<CR>')
  child.type_keys('h')
  eq(H.lines(child)[4], 'src/main.py')
  eq(H.current_line(child), 'src/utils/')
end

T['keys']['gn makes a directory the root; - goes back with the tree kept'] = function()
  H.goto_line(child, 'src/')
  child.type_keys('<CR>')
  H.goto_line(child, 'src/utils/')
  child.type_keys('<CR>')
  H.goto_line(child, 'src/')
  child.type_keys('gn')
  eq(H.bufname(child), root .. '/src')
  eq(H.lines(child), { 'utils/', 'utils/helpers.py', 'utils/io.py', 'main.py' })
  child.type_keys('-')
  eq(H.bufname(child), root)
  eq(H.lines(child)[3], 'src/utils/')
  eq(H.current_line(child), 'src/')
end

T['keys']['W collapses everything under the root'] = function()
  H.goto_line(child, 'src/')
  child.type_keys('<CR>')
  H.goto_line(child, 'src/utils/')
  child.type_keys('<CR>')
  H.goto_line(child, 'docs/')
  child.type_keys('<CR>')
  H.goto_line(child, 'src/utils/io.py')
  child.type_keys('W')
  eq(H.lines(child), TOP)
  eq(H.current_line(child), 'src/')
end

T['keys']['g. hides and shows dotfiles'] = function()
  child.type_keys('g.')
  eq(H.lines(child), { 'docs/', 'src/', 'README.md', 'link.md', 'run.sh' })
  child.type_keys('g.')
  eq(H.lines(child), TOP)
end

T['keys']['R reloads and keeps the tree'] = function()
  H.goto_line(child, 'src/')
  child.type_keys('<CR>')
  vim.fn.writefile({}, root .. '/src/new.py')
  child.type_keys('R')
  eq(H.lines(child)[5], 'src/new.py')
end

T['keys']['a opens a nested file in a split (dir resolves relative lines)'] = function()
  H.goto_line(child, 'src/')
  child.type_keys('<CR>')
  H.goto_line(child, 'src/main.py')
  child.type_keys('a')
  eq(#child.api.nvim_list_wins(), 2)
  eq(H.bufname(child), root) -- focus stays in the listing
  local names = child.lua_get(
    'vim.tbl_map(function(w) return vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(w)) end, vim.api.nvim_list_wins())'
  )
  expect.no_equality(vim.tbl_contains(names, root .. '/src/main.py'), false)
end

T['keys']['expansions show in every visible listing'] = function()
  H.goto_line(child, 'src/')
  child.type_keys('<CR>') -- root listing: expand src/
  child.cmd('vsplit')
  child.cmd('edit ' .. root .. '/src') -- left window: listing of src
  H.goto_line(child, 'utils/')
  child.type_keys('<CR>') -- expand utils/ there
  child.cmd('wincmd l') -- the root listing shows it too
  eq(H.lines(child)[4], 'src/utils/helpers.py')
end

T['keys']['keymaps can be removed or rebound'] = function()
  H.setup(child, { keymaps = { ['<CR>'] = false, x = 'toggle' } })
  open_root()
  H.goto_line(child, 'src/')
  child.type_keys('x')
  eq(H.lines(child)[3], 'src/utils/')
  child.type_keys('<CR>') -- dir's own: navigates
  eq(H.bufname(child), root .. '/src')
end

-- Buffers and windows -------------------------------------------------------

T['buffers'] = new_set({
  hooks = {
    pre_case = function()
      H.setup(child)
      open_root()
    end,
  },
})

T['buffers']['listing window options do not leak into files'] = function()
  eq(child.wo.conceallevel, 2)
  H.goto_line(child, 'README.md')
  child.type_keys('<CR>')
  eq(child.wo.conceallevel, 0)
  eq(child.wo.concealcursor, '')
  eq(child.wo.wrap, true)
end

T['buffers']['re-renders do not create undo states'] = function()
  local before = child.fn.undotree().seq_last
  H.goto_line(child, 'src/')
  child.type_keys('<CR>', '<CR>', '<CR>')
  eq(child.fn.undotree().seq_last, before)
end

T['buffers']['the cursor stays on the name, not the hidden path'] = function()
  H.goto_line(child, 'src/')
  child.type_keys('<CR>', 'j')
  eq(child.api.nvim_win_get_cursor(0), { 3, 4 })
end

T['buffers']['sort handlers registered before setup() are kept'] = function()
  H.start(child)
  child.lua([[vim.api.nvim_create_autocmd('User', {
    pattern = 'DirReadPost',
    command = 'silent keeppatterns g/^docs\\/$/d _',
  })]])
  H.setup(child)
  open_root()
  eq(H.lines(child), { 'src/', '.gitignore', 'README.md', 'link.md', 'run.sh' })
end

-- Drawing (screenshots) -----------------------------------------------------

T['draw'] = new_set()

local function expand_src_and_utils()
  H.goto_line(child, 'src/')
  child.type_keys('<CR>')
  H.goto_line(child, 'src/utils/')
  child.type_keys('<CR>')
  H.goto_line(child, 'docs/')
end

T['draw']['icons and guides'] = function()
  H.start(child, { devicons = true })
  H.setup(child)
  open_root()
  expand_src_and_utils()
  expect.reference_screenshot(child.get_screenshot())
end

T['draw']['icons = false'] = function()
  H.setup(child, { icons = false })
  open_root()
  expand_src_and_utils()
  expect.reference_screenshot(child.get_screenshot())
end

T['draw']['names = relative'] = function()
  H.setup(child, { icons = false, names = 'relative' })
  open_root()
  expand_src_and_utils()
  expect.reference_screenshot(child.get_screenshot())
end

T['draw']['names = full'] = function()
  H.setup(child, { icons = false, names = 'full' })
  child.lua('vim.env.HOME = ...', { vim.fs.dirname(root) })
  open_root()
  expand_src_and_utils()
  expect.reference_screenshot(child.get_screenshot())
end

T['draw']['missing nvim-web-devicons: one warning, no icons'] = function()
  H.setup(child)
  open_root()
  child.cmd('redraw')
  child.cmd('edit ' .. root .. '/src')
  child.cmd('redraw')
  local messages = child.cmd_capture('messages')
  local _, count = messages:gsub('icons need nvim%-web%-devicons', '')
  eq(count, 1)
  child.cmd('echo ""')
  expect.reference_screenshot(child.get_screenshot())
end

-- Health --------------------------------------------------------------------

T['health'] = new_set()

T['health']['warns before setup()'] = function()
  child.cmd('checkhealth dirtree')
  local text = table.concat(H.lines(child), '\n')
  expect.no_equality(text:find('setup() has not been called', 1, true), nil)
end

T['health']['reports a missing nvim-web-devicons'] = function()
  H.setup(child)
  child.cmd('checkhealth dirtree')
  local text = table.concat(H.lines(child), '\n')
  expect.no_equality(text:find('setup() called', 1, true), nil)
  expect.no_equality(text:find('nvim-web-devicons is not installed', 1, true), nil)
end

return T
