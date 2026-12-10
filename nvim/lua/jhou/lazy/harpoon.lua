return {
  "ThePrimeagen/harpoon",
  branch = "harpoon2",
  dependencies = {
    "nvim-lua/plenary.nvim",
  },

  keys = {
    {
      "<leader>ha",
      function()
        require("harpoon"):list():add()
      end,
      desc = "Harpoon add file",
    },
    {
      "<leader>hl",
      function()
        local harpoon = require("harpoon")
        harpoon.ui:toggle_quick_menu(harpoon:list())
      end,
      desc = "Harpoon quick menu",
    },
    {
      "<leader>hr",
      function()
        local harpoon = require("harpoon")
        local recency = require("jhou.recency")
        local recency_list = harpoon:list("recency")

        recency_list:clear()
        for _, entry in ipairs(recency.get_sorted()) do
          recency_list:add({ value = entry.value, context = { row = 1, col = 0 } })
        end

        harpoon.ui:toggle_quick_menu(recency_list)
      end,
      desc = "Harpoon recency list",
    },
    {
      "<C-p>",
      function()
        require("harpoon"):list():prev()
      end,
      desc = "Harpoon prev",
    },
    {
      "<C-n>",
      function()
        require("harpoon"):list():next()
      end,
      desc = "Harpoon next",
    },
  },

  config = function()
    require("harpoon"):setup({
      recency = {
        select = function(list_item)
          if not list_item or not list_item.value then
            return
          end
          -- Already in that file: `:edit` on the current file means "re-read",
          -- which fails with E37 when it has unsaved changes.
          if vim.fn.expand("%:p") == list_item.value then
            return
          end
          vim.cmd.edit(vim.fn.fnameescape(list_item.value))
        end,
      },
    })
  end,
}
