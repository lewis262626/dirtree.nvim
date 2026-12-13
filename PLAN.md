# dirtree.nvim — plan

Status: **v0.1 implemented** (§1–§6 except the sidebar, §3.7). Revised after a
critical review (§8); decisions in §7. The original prototype is
`~/.config/nvim/lua/lewis/dir.lua`.

## 1. What it is

Neovim 0.13 ships a built-in, read-only directory browser, the **dir** plugin
(`:help dir`), which handles `:edit <dir>` and lists one directory per buffer,
flat. dirtree.nvim adds, on top of it:

- **Tree view**: expand and collapse folders in place, with indent guides.
- **Decoration**: icons from nvim-web-devicons (on/off), highlight groups,
  symlink targets, executables.
- **Name display**: basename (default), path relative to the root, or full path.
- **Sidebar** (v0.2): an optional netrw-`:Lexplore`-style tree on the side.

Requires Neovim >= 0.13. Icons need
[nvim-web-devicons](https://github.com/nvim-tree/nvim-web-devicons) and a
Nerd Font; everything else works without them.

### Non-goals

- File operations (create, rename, delete, copy, move). dir is read-only by
  design; oil.nvim and mini.files do this well.
- Git status, diagnostics, bookmarks, history, preview floats.
- A buffer or provider of our own. We stay on dir's documented extension points
  (§3.1); reimplementing `:edit <dir>` takeover, `:bcd`, alternate-file and
  reload handling is what we're avoiding.
- netrw's commands (`:Lexplore` etc.). In 0.13 netrw is a package, but
  `runtime/plugin/netrwPlugin.vim` still runs `packadd netrw`, so its commands
  exist by default; dir only clears netrw's directory autocmds. We leave netrw
  alone and document `vim.g.loaded_netrwPlugin = 1` for users who want it gone.

## 2. Comparison with netrw

### 2.1 Keys

Keys are buffer-local to directory listings. dirtree sets **no global keys**;
the README suggests `<leader>e` → `<Plug>(dirtree-toggle)` etc.

| Action | netrw | dir (built-in) | dirtree v0.1 |
|---|---|---|---|
| Open file / enter dir | `<CR>` (tree style: toggle) | `<CR>` navigates into dir | `<CR>`: open file, **toggle dir** |
| Expand dir | `<CR>` | — | `l` (or `<CR>`) |
| Collapse | `<S-CR>` collapses parent | — | `h`: collapse an open dir, else collapse the parent and move to it |
| Up a level | `-` (keeps tree) | `-`, `{count}-`, `1-` = cwd | dir's `-` (keeps expansions, cursor on old root) |
| Make root | `gn` | — | `gn` |
| Collapse all | — | — | `W` (under current root) |
| Toggle dotfiles | `gh` | — | `g.` |
| Reload | `<C-l>` | `R` | dir's `R` |
| Vertical split | `v` (focus moves) | `a` (focus stays) | dir's `a` |
| Horizontal split | `o` (focus moves) | `o` (focus stays) | dir's `o` |
| Tab | `t` | — | later |
| Open in previous window | `P` | — | sidebar `<CR>` (v0.2) |
| Tree / flat | `i` | flat only | later |
| Hide patterns | `a`, `<C-h>`, `g:netrw_list_hide` | — | `hidden` option (v0.1), cycle key later |
| `:cd` to dir | `cd` | buffer-local `:bcd` | later |
| System open | `x` | — (`gx` partly) | later |
| Sort | `s`, `r` | dirs first, by name | dirs first, by name |
| Bookmarks / history | `mb` `gb` `u` `U` | — | no |
| File operations | `%` `d` `D` `R` `m*` | — | no |

Differences a netrw user will notice:

- **`a` and `o` keep focus in the listing** (dir behaviour), where netrw's `v`
  and `o` move it. We can't change this: dir redefines its split `<Plug>`s
  after every hook we have. A `v`/`t` with netrw semantics comes later, as our
  own action.
- **`R` reloads** (dir), where netrw renames.
- **`gn`** makes root, as in netrw. (The prototype used `C`, which is netrw's
  "choose target window".)
- A netrw keymap preset is deferred until users ask; every action is a
  `<Plug>(dirtree-…)` so building one is a few lines of config.

### 2.2 Options

| netrw | dirtree |
|---|---|
| `g:netrw_liststyle = 3` | always a tree (flat = don't expand anything) |
| `g:netrw_list_hide`, `g:netrw_hide` | `hidden = { show = true, patterns = { '^%.' } }` |
| `g:netrw_winsize`, `:Lexplore` | `sidebar.width`, `:DirTree` (v0.2) |
| `g:netrw_browse_split = 4` | sidebar always opens files in the previous window (v0.2) |
| `g:netrw_banner` | none; sidebar winbar shows the root (v0.2) |
| `g:netrw_altfile` | not needed: dir uses `keepalt` |
| `g:netrw_altv`, `alto` | dir uses `'splitright'` / `'splitbelow'` |
| `g:netrw_keepdir` | cwd never changes; `:bcd` per listing (dir) |

## 3. Design

### 3.1 The tree: relative-path lines

dir lets a `User DirReadPost` handler rewrite the listing while it is writable
(`:help dir-render`). dir resolves the line under the cursor by joining it to
the buffer name (`lua/nvim/dir.lua` `current_entry`, `lua/nvim/dir/fs.lua`
`open`), so a line can be a **relative path** like `src/utils/io.py`.
Verified to work with `<CR>`, `a`, `o`, `R`, `gf` (via `:bcd`), and `-`
(which reselects `src/` in the parent).

1. dir lists the root and fires `DirReadPost`.
2. Our handler (only for buffers where `isdirectory(bufname)`: zip and other
   providers fire it too) keeps the top-level lines and inserts the children of
   each expanded directory as relative paths: depth first, directories first,
   then by name, filtered by `hidden`. Entry types come from `vim.fs.dir`; no
   `lstat` here.
3. Nothing else is stored per line. **The line text describes itself**: depth
   = number of `/` before the name, name column = position after the last `/`,
   kind = trailing `/`. So a user's own `DirReadPost` sort or filter can't
   misalign decorations. If one reorders lines after ours, guides may look
   wrong; the docs say to register sort/filter handlers before dirtree loads,
   and `:checkhealth` lists `DirReadPost` handlers registered after ours.

**Precondition for v0.1:** the docs say "each remaining line must still be an
entry name". Send a doc PR upstream saying lines may be paths relative to the
listing, and get it merged or acknowledged. Contract tests (§5) fail loudly if
upstream changes the resolution.

Known limit, same as dir: `gf` fails on names with spaces (`'isfname'`).

### 3.2 Expansion state

A session-wide set of absolute directory paths, normalised the way dir does
(`vim.fs.normalize(vim.fs.abspath(p))`, not `realpath`). Global, so expansions
survive `-`, `gn`, `bufhidden=delete` and closing a sidebar, like netrw.
Collapsing a dir keeps its descendants' state. `W` clears state under the
current root only. Toggling re-renders every visible listing containing the
toggled path.

Toggling re-runs dir's own reload (`BufReadCmd` for the buffer, which is what
`R` does), not `:edit`, which would also re-fire `FileType`, `BufEnter` and
`BufWinEnter`. Listing buffers get `undolevels=-1` so re-renders don't create
undo states.

### 3.3 Drawing

**One model: everything in a decoration provider** (`:help dir-decorate`),
ephemeral marks for the visible rows only:

- Conceal the parent-path prefix (`names = 'basename'`) and a directory's
  trailing `/` (when icons are on).
- Inline virtual text: indent guides and icon.
- Name highlights, executable marker, `-> target` for symlinks. The `lstat`
  and `readlink` for these run lazily for visible rows and are cached per
  render.
- Guide shape (`│ ` vs `└ `) needs "is this the last sibling", computed from
  the lines once per `b:changedtick` in `on_win` and cached.

**Neovim bug workaround:** ephemeral *inline* virtual text from a provider is
not drawn unless the buffer already has at least one persistent inline
extmark. (Found while prototyping, narrowed down in review via a real terminal
session.) We keep one empty persistent inline mark per listing buffer as a
sentinel, and report the bug upstream. If the bug is fixed, the sentinel is
harmless. Fallback if the sentinel stops working: persistent extmarks for
everything.

`on_win` is a table lookup on the buffer number, not `vim.bo[buf].filetype`.

**Window options** are set with `vim.wo[win][0]` (`:setlocal`). `vim.wo[win]`
acts like `:set`, and leaked `conceallevel=2 concealcursor=nvic` into files
later opened in that window (reproduced). Tested.

**Cursor:** with the parent path concealed, `j` can land the cursor inside the
hidden prefix. On `CursorMoved` in listings, pin the cursor to the name column
(as oil does). Documented: `/` searches also match the hidden parent paths.

### 3.4 Name display

`names = 'basename' | 'relative' | 'full'` (all three in v0.1):

- `basename` (default): `io.py` under its guides.
- `relative`: `src/utils/io.py`. The line already is this; just don't conceal.
- `full`: `~/proj/src/utils/io.py`. Root prefix (`:~`) added as inline virtual
  text in front of the relative path.

Guides are drawn in all modes; `guides = false` turns them off (useful with
`relative`/`full` for a flat list of open paths).

### 3.5 Icons

`icons = true | false` (default `true`).

- `true`: file icons and colours from
  [nvim-web-devicons](https://github.com/nvim-tree/nvim-web-devicons), and
  Nerd Font folder glyphs (open/closed). Loaded with
  `pcall(require, 'nvim-web-devicons')` on first render, never at startup.
- If nvim-web-devicons isn't installed: one `vim.notify_once` warning
  (`dirtree: icons need nvim-web-devicons; install it or set icons = false`),
  then the tree renders without icons. `:checkhealth dirtree` reports it too.
- `false`: no icons, no warning. Directories keep their trailing `/`, like dir.
- mini.icons users get icons by calling `MiniIcons.mock_nvim_web_devicons()`
  (documented in the README); no separate code path.

nvim-web-devicons is listed as a dependency in the README's install snippets;
it stays optional in the code.

### 3.6 Keymaps

Only `<CR>` needs an override, and it has a clean one: dir maps `<CR>` to
`<Plug>(nvim-dir-open)` with remap, so a **buffer-local
`<Plug>(nvim-dir-open)`** set in `DirReadPost` wins after first render,
navigation and reload (verified). Everything else (`-`, `R`, `a`, `o`) stays
dir's and works with relative-path lines. Our keys (`l`, `h`, `gn`, `W`, `g.`)
are plain buffer-local maps.

`keymaps = { ['<CR>'] = 'toggle', l = 'expand', h = 'collapse', gn = 'set_root', W = 'collapse_all', ['g.'] = 'toggle_hidden' }`;
set a key to `false` to remove it, or map any key to `<Plug>(dirtree-<action>)`.

### 3.7 Sidebar (v0.2)

- `:DirTree [toggle|open|close|focus|reveal] [dir]`, with completion, and
  `<Plug>(dirtree-toggle)`, `<Plug>(dirtree-reveal)`.
- One per tabpage, identified by a window variable.
- `reveal` expands the parents of the current file and puts the cursor on it
  (dir's `-` only finds top-level lines, so this is ours).
- `<CR>` on a file opens it in the previous window, else the first normal
  window, else a new split.
- If a non-directory buffer ends up in the sidebar window (`:e file`, a picker),
  move it to the main window and put the listing back.
- **Close when last**: on `WinClosed`, schedule a check; if only sidebars are
  left among the tab's non-floating windows, `:quit` them, so Vim's own E37
  and E162 behaviour applies. (`QuitPre`, as in the prototype, closed the
  sidebar before `:q` failed on a modified buffer, and never fires for
  `:close` or `<C-w>c`.)
- Options: `width = 30`, `side = 'left'`, `winbar = true`,
  `auto_open = false`, `close_when_last = true`. `auto_open = true` opens the
  sidebar only when started with no arguments or a single directory, so git,
  jj, `$EDITOR` temp files, `-S`, `-q`, `+Man!` and `nvim -d` are never
  affected.

### 3.8 Highlights

Defined with `default = true` on first render and on `ColorScheme`:

| Group | Links to |
|---|---|
| `DirTreeDirectory` | `Directory` |
| `DirTreeFolderIcon` | `Directory` |
| `DirTreeHidden` | `Dimmed` |
| `DirTreeIndent` | `NonText` |
| `DirTreeExecutable` | `Dimmed` |
| `DirTreeSymlink` | `Dimmed` |
| `DirTreePath` | `Dimmed` |
| `DirTreeRoot` (v0.2, sidebar winbar) | `Title` |

## 4. Structure and idioms

```
lua/dirtree/init.lua      setup(): activation, autocmds, <Plug> maps
lua/dirtree/config.lua    defaults, merge, vim.validate with key paths, LuaCATS types
lua/dirtree/tree.lua      expansion state, building lines, refresh
lua/dirtree/render.lua    decoration provider, sentinel, highlights, window options
lua/dirtree/icons.lua     nvim-web-devicons lookup, folder glyphs
lua/dirtree/actions.lua   actions and buffer-local keys
lua/dirtree/health.lua    :checkhealth dirtree
doc/dirtree.txt           vimdoc
tests/                    mini.test: behaviour + screenshot tests
Makefile                  `make test`, with pinned test dependencies
.luarc.json .stylua.toml
.github/workflows/ci.yml  tests on stable + nightly, stylua, lua-language-server
```

- **Name: `dirtree.nvim`**, module `dirtree`.
- **Activation by `setup()`** (decision, §7). There is no `plugin/` file:
  nothing is registered until `require('dirtree').setup(opts)` runs, which is
  what lazy.nvim's `opts = {}` and the usual `setup()` idiom do. Loading costs
  nothing until then. `setup()` can be called again to change options.
  `vim.validate` errors name the key: `dirtree.icons: expected boolean, got
  string`. Unknown keys are errors.
- **Lazy-safe.** If `setup()` runs after listings are open (late plugin load),
  it re-renders them. `nvim <dir>` works when `setup()` runs during startup.
- **Health**: Neovim version; dir enabled; `setup()` called; nvim-web-devicons
  found when `icons = true`; other plugins taking over directories (oil,
  neo-tree, nvim-tree loaded); `DirReadPost` handlers registered after ours.
- **Performance**: expanding a directory of 5,000 files takes 10–15 ms
  including redraw once warm (measured in a real terminal on the author's
  machine); the first expand in a session is ~45 ms because it loads
  nvim-web-devicons. Collapsing: ~1–2 ms. Per-row paths, `lstat` and icon
  lookups happen only for drawn rows.
- **Releases**: SemVer tags `vX.Y.Z` (vim.pack resolves them). Release
  automation and luarocks after v0.1.

## 5. Tests

- **Screen tests** for rendering, in a real attached UI (mini.test child
  process screenshots): icons, guides, conceal, each `names` mode, no Nerd
  Font. Asserting on extmarks alone would have missed the inline-text bug.
- **Contract tests** on dir, so an upstream change fails loudly: a
  relative-path line opens the right file via `<CR>`, `a`, `o`; `R` fires
  `DirReadPost`; a buffer-local `<Plug>(nvim-dir-open)` beats dir's `<CR>`
  after navigation; the sentinel workaround still draws inline text.
- **Logic** (busted): tree build, hidden filter, sort, symlinked dirs and
  cycles (`reveal` must not follow link loops), state normalisation, `W` scope.
- **Regression**: window options don't leak into files opened from a listing
  (`vim.wo[win][0]`); config validation and `false` keys.
- CI on Neovim stable (0.13) and nightly (nightly allowed to fail).

## 6. Milestones

1. **v0.1 tree** (done): everything in §3.1–3.6 and §3.8, health, docs,
   tests, CI. Still to do before tagging: upstream doc PR on relative-path
   lines, bug report for ephemeral inline virtual text, a license.
2. **v0.2 sidebar**: §3.7.
3. **Later, on request**: netrw preset, `v`/`t` with focus moving, `i`
   flat/tree, `cd`, `x`, sort modes, `group_empty` (collapse `a/b/c` chains),
   `follow_current_file`, hide-pattern cycling.

## 7. Decisions

1. **Name**: `dirtree.nvim`, module `dirtree`, command `:DirTree`.
2. **`h`**: on an open directory, collapse it; otherwise collapse the parent
   and move the cursor to it (nvim-tree / neo-tree behaviour).
3. **`names = 'full'`** ships in v0.1, with `basename` and `relative`.
4. **Icons** are a yes/no option backed by nvim-web-devicons (§3.5). This
   replaces the provider option (`'auto' | 'mini' | 'glyphs' | function`).
5. **Activation**: dirtree is off until `setup()` is called, rather than
   active on install (§4). This overrides the review's "no mandatory setup()".

## 8. Review notes

A critical review (senior plugin-author lens; it re-ran experiments against
0.13.0) changed this draft. Adopted:

- Single drawing model in the provider, with the sentinel workaround (draft 1
  had split provider/persistent marks on a misdiagnosis).
- Line text as the only per-line data (draft 1 keyed metadata by line number,
  which a later `DirReadPost` sort scrambled; reproduced with dir's own
  documented sort example).
- `vim.wo[win][0]` for window options (draft 1's approach leaked options).
- Override only `<Plug>(nvim-dir-open)`; leave `-`, `R`, `a`, `o` to dir
  (dir's split `<Plug>`s can't be overridden anyway).
- Reload via `BufReadCmd`, not `:edit`; `undolevels=-1`.
- `lstat` only for visible rows; performance budget.
- Cursor pinned to the name column.
- `WinClosed` instead of `QuitPre` for close-when-last; auto-open only for no
  arguments or a directory; `open_on_dir_arg` dropped.
- Config stored in the module, not round-tripped through `vim.g`.
- Not `lazy = false`; screen tests; name without a hyphen.
- Not adopted: "no mandatory `setup()`" (decision 5, §7).

Not adopted, because they were asked for:

- The review would cut `names = 'relative' | 'full'` from v0.1. They stay:
  they're cheap in this design. (Its other cut, icon provider strings, is
  moot now that icons are yes/no.)
- The netrw comparison stays in the docs; only the netrw keymap *preset* is
  deferred, as the review suggested.
