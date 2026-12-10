return {
  "echasnovski/mini.files",
  version = false,

  keys = {
    {
      "<leader>e",
      function()
        local MiniFiles = require("mini.files")
        if not MiniFiles.close() then
          local buf_name = vim.api.nvim_buf_get_name(0)
          local path = (buf_name ~= "" and vim.uv.fs_stat(buf_name)) and buf_name or nil
          MiniFiles.open(path)
        end
      end,
      desc = "Toggle file explorer",
    },
    {
      "<leader>E",
      function()
        local MiniFiles = require("mini.files")
        if not MiniFiles.close() then
          MiniFiles.open()
        end
      end,
      desc = "Toggle file explorer (cwd)",
    },
  },

  opts = {
    content = {
      filter = function(fs_entry)
        return fs_entry.name ~= ".git" and fs_entry.name ~= ".DS_Store"
      end,
    },
    mappings = {
      close = "q",
      go_in = "l",
      go_in_plus = "L",
      go_out = "h",
      go_out_plus = "H",
      mark_goto = "'",
      mark_set = "m",
      reset = "<BS>",
      reveal_cwd = "@",
      show_help = "g?",
      synchronize = "=",
      trim_left = "<",
      trim_right = ">",
    },
    options = {
      permanent_delete = false,
      use_as_default_explorer = true,
    },
    windows = {
      preview = true,
      width_focus = 45,
      width_nofocus = 45,
      width_preview = 45,
    },
  },

  config = function(_, opts)
    local MiniFiles = require("mini.files")
    MiniFiles.setup(opts)

    local function map_split(buf_id, lhs, direction)
      vim.keymap.set("n", lhs, function()
        local fs_entry = MiniFiles.get_fs_entry()
        if not fs_entry or fs_entry.fs_type ~= "file" then
          return
        end
        local state = MiniFiles.get_explorer_state()
        if not state or not vim.api.nvim_win_is_valid(state.target_window) then
          return
        end
        local new_target = vim.api.nvim_win_call(state.target_window, function()
          vim.cmd("belowright " .. direction .. " split")
          return vim.api.nvim_get_current_win()
        end)
        MiniFiles.set_target_window(new_target)
        MiniFiles.go_in({ close_on_file = true })
      end, { buffer = buf_id, desc = "Open in " .. direction .. " split" })
    end

    vim.api.nvim_create_autocmd("User", {
      group = vim.api.nvim_create_augroup("jhou-mini-files", { clear = true }),
      pattern = "MiniFilesBufferCreate",
      callback = function(args)
        map_split(args.data.buf_id, "<C-s>", "horizontal")
        map_split(args.data.buf_id, "<C-v>", "vertical")
      end,
    })
  end,
}
