-- * Dedicated, read-only git blame side panel powered by vim-fugitive.
--
-- * Usage: <leader>gb toggles a blame panel scroll-bound to the current file.
--   Each line shows the commit, author and date of the last change.
--   Inside the panel:
--     <CR>  show only this file's changes in the commit under the cursor (split)
--     o     open the whole commit in a split
--     -     re-blame the file at the commit under the cursor (drill down)
--     P     re-blame at the parent of that commit (skip past it)
--     ~     re-blame at the [count]th first-grandparent
--     q/gq  close the panel
--     ?     show this panel's keys in the which-key popup
--     g?    show fugitive's full help
--   Inside a commit/diff split opened from the panel:
--     q     close the split and return to the panel

-- * Configuration
local BLAME_TOGGLE_KEY = '<leader>gb'
local FUGITIVE_VERSION = 'v3.7'

vim.pack.add { { src = 'https://github.com/tpope/vim-fugitive', version = FUGITIVE_VERSION } }

-- * Returns the window id of a fugitive blame panel in the current tab, or nil.
local function find_blame_window()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == 'fugitiveblame' then return win end
  end
  return nil
end

local function toggle_blame()
  local blame_win = find_blame_window()
  if blame_win then
    vim.api.nvim_win_close(blame_win, true)
    return
  end
  vim.cmd 'Git blame'
end

vim.keymap.set('n', BLAME_TOGGLE_KEY, toggle_blame, { desc = '[G]it [B]lame panel (toggle)' })

-- * Names the <leader>g group in the which-key popup.
local has_which_key, which_key = pcall(require, 'which-key')
if has_which_key then which_key.add { { '<leader>g', group = '[G]it' } } end

-- * Returns the repo-relative path of the file the blame panel is attached to.
-- * The source window is the other scroll-bound window in the tab; it holds either
-- * the working-tree file or a fugitive:// revision of it (after drilling down).
local function blamed_file_path()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.wo[win].scrollbind and vim.bo[buf].filetype ~= 'fugitiveblame' then
      local path = vim.fn.FugitivePath(vim.api.nvim_buf_get_name(buf), '')
      if path ~= '' then return path end
    end
  end
  return nil
end

-- * Opens, in a split, only the blamed file's part of the commit under the cursor.
local function show_file_in_commit()
  local sha = vim.api.nvim_get_current_line():match '^%^?(%x+)'
  if not sha then
    vim.notify('git blame: no commit on this line', vim.log.levels.WARN)
    return
  end
  if sha:match '^0+$' then
    vim.notify('git blame: line is not committed yet', vim.log.levels.INFO)
    return
  end
  local path = blamed_file_path()
  if not path then
    vim.notify('git blame: could not determine the blamed file', vim.log.levels.ERROR)
    return
  end
  vim.cmd(('Git --paginate show %s -- %s'):format(sha, vim.fn.fnameescape(path)))
end

local group = vim.api.nvim_create_augroup('custom-git-blame', { clear = true })

-- * Hardens the blame buffer (fugitive already marks it nomodifiable; this also
-- * makes it explicitly read-only and unlisted) and adds the panel keymaps.
vim.api.nvim_create_autocmd('FileType', {
  group = group,
  pattern = 'fugitiveblame',
  callback = function(event)
    vim.bo[event.buf].modifiable = false
    vim.bo[event.buf].readonly = true
    vim.bo[event.buf].buflisted = false
    local opts = { buffer = event.buf, nowait = true }
    vim.keymap.set('n', '<CR>', show_file_in_commit, vim.tbl_extend('force', opts, { desc = 'Show file diff in this commit' }))
    vim.keymap.set('n', 'q', '<cmd>close<CR>', vim.tbl_extend('force', opts, { desc = 'Close blame panel' }))
    if has_which_key then
      vim.keymap.set('n', '?', function() which_key.show { global = false } end, vim.tbl_extend('force', opts, { desc = 'Show blame panel keys' }))
      -- * Labels fugitive's own panel maps, which have no descriptions.
      which_key.add {
        { 'o', desc = 'Open whole commit in split', buffer = event.buf },
        { '-', desc = 'Re-blame at this commit (drill down)', buffer = event.buf },
        { 'P', desc = "Re-blame at commit's parent", buffer = event.buf },
        { '~', desc = 'Re-blame at [count]th first-grandparent', buffer = event.buf },
        { 'gq', desc = 'Close blame panel', buffer = event.buf },
        { 'g?', desc = 'Fugitive help', buffer = event.buf },
      }
    end
  end,
})

-- * Lets `q` close commit/diff splits opened from the panel (fugitive uses `gq`).
vim.api.nvim_create_autocmd('FileType', {
  group = group,
  pattern = 'git',
  callback = function(event)
    if #vim.api.nvim_tabpage_list_wins(0) > 1 then
      vim.keymap.set('n', 'q', '<cmd>close<CR>', { buffer = event.buf, nowait = true, desc = 'Close git split' })
    end
  end,
})

