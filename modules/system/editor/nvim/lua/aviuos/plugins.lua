-- aviuos's changes on top of LazyVim.

return {
  -- Mason downloads prebuilt servers into ~/.local/share/nvim, which mostly
  -- don't run on NixOS. The servers come from Nix instead and are already on
  -- PATH, and without mason-lspconfig LazyVim enables every server it knows
  -- about straight from PATH.
  { "mason-org/mason.nvim", enabled = false },
  { "mason-org/mason-lspconfig.nvim", enabled = false },

  -- devenv and direnv: when a project has an .envrc, load it into Neovim
  -- too, so the project's own toolchain and servers (from its devenv.nix)
  -- are used ahead of the system-wide ones.
  {
    "direnv/direnv.vim",
    lazy = false,
    init = function()
      vim.g.direnv_silent_load = 1
    end,
  },

  -- ctrl+h/j/k/l moves between Neovim splits and tmux panes alike (the
  -- tmux half is in modules/system/tmux).
  {
    "christoomey/vim-tmux-navigator",
    cmd = { "TmuxNavigateLeft", "TmuxNavigateDown", "TmuxNavigateUp", "TmuxNavigateRight", "TmuxNavigatePrevious" },
    keys = {
      { "<c-h>", "<cmd>TmuxNavigateLeft<cr>", desc = "Go to left window or tmux pane" },
      { "<c-j>", "<cmd>TmuxNavigateDown<cr>", desc = "Go to lower window or tmux pane" },
      { "<c-k>", "<cmd>TmuxNavigateUp<cr>", desc = "Go to upper window or tmux pane" },
      { "<c-l>", "<cmd>TmuxNavigateRight<cr>", desc = "Go to right window or tmux pane" },
    },
  },

  -- Languages without a LazyVim extra.
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        bashls = {},
      },
    },
  },
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        sh = { "shfmt" },
        bash = { "shfmt" },
      },
    },
  },
  {
    "nvim-treesitter/nvim-treesitter",
    opts = { ensure_installed = { "bash" } },
  },
}
