# dirtree.nvim

[![CI](https://github.com/lewis262626/dirtree.nvim/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/lewis262626/dirtree.nvim/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/tag/lewis262626/dirtree.nvim?sort=semver&label=release)](https://github.com/lewis262626/dirtree.nvim/tags)
[![Neovim 0.13+](https://img.shields.io/badge/Neovim-0.13%2B-57A143?logo=neovim&logoColor=white)](https://neovim.io)
[![Lua](https://img.shields.io/badge/Made%20with-Lua-2C2D72?logo=lua&logoColor=white)](https://www.lua.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A tree view for Neovim's built-in directory browser.

Neovim 0.13 lists a directory when you `:edit` it (`:help dir`), one level at a
time. dirtree.nvim turns that listing into a tree: folders expand and collapse
in place, with indent guides and file icons. It uses dir's own buffers and keys,
so `-`, `R`, `a` and `o` keep working as before.

<p align="center">
  <img src="assets/tree.png" alt="dirtree showing this repository as a tree, with icons and indent guides" width="560">
</p>

## Requirements

- Neovim >= 0.13
- For icons (on by default):
  [nvim-web-devicons](https://github.com/nvim-tree/nvim-web-devicons) and a
  [Nerd Font](https://www.nerdfonts.com/). Without nvim-web-devicons, dirtree
  shows a one-time warning and draws the tree without icons; set
  `icons = false` to turn them off and silence it.

## Install

[lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  'lewis262626/dirtree.nvim',
  dependencies = { 'nvim-tree/nvim-web-devicons' },
  opts = {},
}
```

Built-in `vim.pack`:

```lua
vim.pack.add({
  'https://github.com/nvim-tree/nvim-web-devicons',
  'https://github.com/lewis262626/dirtree.nvim',
})
require('dirtree').setup()
```

dirtree does nothing until `setup()` is called. lazy.nvim calls it for you
when the spec has `opts`. It can be called late: listings that are already
open get the tree as soon as it runs.

### Using mini.icons instead

If you use [mini.icons](https://github.com/echasnovski/mini.icons), let it stand
in for nvim-web-devicons:

```lua
require('mini.icons').setup()
MiniIcons.mock_nvim_web_devicons()
```

## Usage

Open any directory: `:e .`, `nvim .`, or `-` from a file.

| Key | Action |
|---|---|
| `<CR>` | Open a file, or expand / collapse a directory |
| `l` | Expand a directory |
| `h` | Collapse a directory, or the parent of a file |
| `gn` | Make the directory under the cursor the root |
| `W` | Collapse everything under the root |
| `g.` | Show / hide dotfiles |
| `-` | Up one level (built-in; expansions are kept) |
| `R` | Reload (built-in) |
| `a` / `o` | Open in a vertical / horizontal split (built-in) |

dirtree sets no global keys. Suggested:

```lua
vim.keymap.set('n', '-', '<Plug>(nvim-dir-up)') -- parent dir from any buffer
```

## Configuration

Defaults, with `setup()` or `opts`:

```lua
require('dirtree').setup({
  icons = true,           -- needs nvim-web-devicons
  names = 'basename',     -- 'basename' | 'relative' | 'full'
  guides = true,          -- indent guides
  hidden = {
    show = true,          -- toggle with g.
    patterns = { '^%.' }, -- Lua patterns matched against names
  },
  keymaps = {             -- set a key to false to remove it
    ['<CR>'] = 'toggle',
    l = 'expand',
    h = 'collapse',
    gn = 'set_root',
    W = 'collapse_all',
    ['g.'] = 'toggle_hidden',
  },
})
```

`names` shows each entry as its name (`io.py`), its path from the root
(`src/utils/io.py`), or its full path (`~/proj/src/utils/io.py`).

<table>
  <tr>
    <th><code>names = 'relative'</code></th>
    <th><code>icons = false</code></th>
  </tr>
  <tr>
    <td><img src="assets/names-relative.png" alt="Entries shown as paths relative to the root" width="400"></td>
    <td><img src="assets/no-icons.png" alt="The tree without icons; directories end in a slash" width="400"></td>
  </tr>
</table>

Check your setup with `:checkhealth dirtree`. Full docs: `:help dirtree`.

## Coming from netrw

| netrw | dirtree |
|---|---|
| `<CR>` in tree style | `<CR>` |
| `<S-CR>` | `h` |
| `-` | `-` |
| `gn` | `gn` |
| `gh` | `g.` |
| `<C-l>` | `R` |
| `v`, `o` (focus moves) | `a`, `o` (focus stays in the listing) |
| `R` (rename), `d`, `D`, `%` | not supported: dir is read-only |

Neovim 0.13 still loads netrw's commands (`:Explore`, `:Lexplore`, ...)
alongside dir. To remove them, add `vim.g.loaded_netrwPlugin = 1` to your
config.

## Roadmap

- **v0.2**: a sidebar like netrw's `:Lexplore` (`:DirTree toggle`, reveal the
  current file, close when it's the last window).
- Later, if people ask: a netrw keymap preset, sort modes, collapsing
  single-child directory chains.

## Highlights

`DirTreeDirectory`, `DirTreeFolderIcon`, `DirTreeHidden`, `DirTreeIndent`,
`DirTreePath`, `DirTreeExecutable`, `DirTreeSymlink`. Each links to a core
group by default, so colourschemes can override them. Details in
`:help dirtree-highlights`.

## Development

```sh
make test   # clones pinned test dependencies into deps/, runs mini.test
```

Rendering is tested with screenshots in `tests/screenshots/`. To update one
after an intended change, delete it and rerun `make test`.

The README images in `assets/` come from `scripts/screenshots.sh` (needs
tmux, ImageMagick and a monospaced Nerd Font).

## License

[MIT](LICENSE)
