return {
  {
    'rcarriga/nvim-notify',
    config = function()
      vim.notify = require 'notify'
      require('notify').setup {
        render = 'compact',
      }
    end,
  },
  {
    -- Theme inspired by Atom
    'navarasu/onedark.nvim',
    priority = 1000,
    config = function()
      vim.cmd.colorscheme 'onedark'
    end,
  },
  -- Git related plugins
  {
    -- Adds git related signs to the gutter, as well as utilities for managing changes
    'lewis6991/gitsigns.nvim',
    opts = {
      -- See `:help gitsigns.txt`
      signs = {
        add = { text = '+' },
        change = { text = '~' },
        delete = { text = '_' },
        topdelete = { text = '‾' },
        changedelete = { text = '~' },
      },
      on_attach = function(bufnr)
        local keybinds = require 'keybinds'
        keybinds.gitsigns_keybinds(bufnr)
      end,
    },
  },
  -- Adds command to open file on github
  {
    'almo7aya/openingh.nvim',
  },
  {
    'iamcco/markdown-preview.nvim',
    cmd = { 'MarkdownPreviewToggle', 'MarkdownPreview', 'MarkdownPreviewStop' },
    ft = { 'markdown' },
    build = function()
      vim.fn['mkdp#util#install']()
    end,
  },
  {
    'hat0uma/csvview.nvim',
    ft = { 'csv', 'tsv' },
    cmd = { 'CsvViewEnable', 'CsvViewDisable', 'CsvViewToggle', 'CsvViewInfo' },
    opts = {
      view = {
        display_mode = 'border',
      },
      keymaps = {
        jump_next_field_end = { '<Tab>', mode = { 'n', 'v' } },
        jump_prev_field_end = { '<S-Tab>', mode = { 'n', 'v' } },
        jump_next_row = { '<Enter>', mode = { 'n', 'v' } },
        jump_prev_row = { '<S-Enter>', mode = { 'n', 'v' } },
      },
    },
    config = function(_, opts)
      require('csvview').setup(opts)

      vim.api.nvim_create_autocmd('FileType', {
        pattern = { 'csv', 'tsv' },
        callback = function()
          vim.cmd.CsvViewEnable()
        end,
      })

      vim.cmd.CsvViewEnable()
    end,
  },
  -- Detect tabstop and shiftwidth automatically
  {
    'tpope/vim-sleuth',
  },
  -- Useful plugin to show you pending keybinds.
  {
    'folke/which-key.nvim',
    event = 'VeryLazy',
    config = function()
      -- document existing key chains
      local wk = require 'which-key'
      wk.setup {
        icons = {
          mappings = false,
        },
        plugins = {
          marks = false,
          presets = {
            g = false,
          },
        },
      }
      wk.add {
        { '<leader>c', group = '[C]ode' },
        { '<leader>d', group = '[D]iagnostics' },
        { '<leader>g', group = '[G]it' },
        { '<leader>r', desc = 'Search [R]ecent Files' },
        { '<leader>s', group = '[S]earch' },
        { '<leader>t', group = '[T]oggle' },
        { '<leader>w', group = '[W]orkspace' },
      }
    end,
  },
  -- Set lualine as statusline
  {
    'nvim-lualine/lualine.nvim',
    -- See `:help lualine.txt`
    opts = {
      options = {
        icons_enabled = false,
        theme = 'onedark',
        component_separators = '|',
        section_separators = '',
      },
      sections = {
        lualine_a = { 'mode' },
        lualine_b = { 'branch', 'diagnostics' },
        lualine_c = { 'filename' },
        lualine_x = { 'filetype' },
        lualine_y = { 'progress' },
        lualine_z = { 'location' },
      },
    },
  },
  -- Tmux / herdr integration
  {
    'christoomey/vim-tmux-navigator',
    cmd = {
      'TmuxNavigateLeft',
      'TmuxNavigateDown',
      'TmuxNavigateUp',
      'TmuxNavigateRight',
      'TmuxNavigatePrevious',
    },
    keys = (function()
      -- Under herdr (and not tmux), move between nvim windows and fall through
      -- to herdr's pane focus at the edge. Herdr's own ctrl+hjkl bindings are
      -- removed so these keys reach nvim.
      local function navigate(dir, wincmd, tmux_cmd)
        return function()
          if vim.env.TMUX or not vim.env.HERDR_ENV then
            vim.cmd(tmux_cmd)
            return
          end
          local win = vim.api.nvim_get_current_win()
          vim.cmd('wincmd ' .. wincmd)
          if vim.api.nvim_get_current_win() == win then
            vim.system { 'herdr', 'pane', 'focus', '--current', '--direction', dir }
          end
        end
      end
      return {
        { '<c-h>', navigate('left', 'h', 'TmuxNavigateLeft') },
        { '<c-j>', navigate('down', 'j', 'TmuxNavigateDown') },
        { '<c-k>', navigate('up', 'k', 'TmuxNavigateUp') },
        { '<c-l>', navigate('right', 'l', 'TmuxNavigateRight') },
        { '<c-\\>', '<cmd><C-U>TmuxNavigatePrevious<cr>' },
      }
    end)(),
  },
}
