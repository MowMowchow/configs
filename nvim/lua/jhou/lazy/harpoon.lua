return {
    "ThePrimeagen/harpoon",
    branch = "harpoon2",
    dependencies = {
        "nvim-lua/plenary.nvim"
    },

    -- Deferred until a harpoon key is pressed. Every mapping harpoon's config
    -- sets is listed here; miss one and it would silently stop working, so
    -- this list must stay in sync with the vim.keymap.set calls below.
    keys = {
        { "<leader>ha", desc = "Harpoon add file" },
        { "<leader>hl", desc = "Harpoon quick menu" },
        { "<leader>hr", desc = "Harpoon recency list" },
        { "<C-p>", desc = "Harpoon prev" },
        { "<C-n>", desc = "Harpoon next" },
    },

    config = function()
        local harpoon = require("harpoon")

        -- Setup with custom recency list
        harpoon:setup({
            recency = {
                select = function(list_item)
                    if not list_item then
                        return
                    end
                    -- Already in that file: nothing to do. `:edit` of the
                    -- current file means "re-read it", which refuses with
                    -- E37 whenever it has unsaved changes -- and the current
                    -- file is the top entry, with the menu cursor on it, so a
                    -- bare <CR> hit exactly that. (Values are expand('%:p')
                    -- paths, recorded in extra.lua.)
                    if vim.fn.expand("%:p") == list_item.value then
                        return
                    end
                    -- Escaped: a raw path breaks on spaces (E172) and expands
                    -- `%` / `#` to the current / alternate file.
                    vim.cmd.edit(vim.fn.fnameescape(list_item.value))
                end,
            },
        })

        -- Main harpoon keymaps
        vim.keymap.set("n", "<leader>ha", function() harpoon:list():add() end)
        vim.keymap.set("n", "<leader>hl", function() harpoon.ui:toggle_quick_menu(harpoon:list()) end)

        -- vim.keymap.set("n", "<C-h>", function() harpoon:list():select(1) end)
        -- vim.keymap.set("n", "<C-t>", function() harpoon:list():select(2) end)
        -- vim.keymap.set("n", "<C-n>", function() harpoon:list():select(3) end)
        -- vim.keymap.set("n", "<C-s>", function() harpoon:list():select(4) end)

        -- Toggle previous & next buffers stored within Harpoon list
        vim.keymap.set("n", "<C-p>", function() harpoon:list():prev() end)
        vim.keymap.set("n", "<C-n>", function() harpoon:list():next() end)

        -- Recency list: shows recently visited files
        vim.keymap.set("n", "<leader>hr", function()
            local recency = require("jhou.recency")
            local recency_list = harpoon:list("recency")

            -- Clear and rebuild from tracked visits
            recency_list._length = 0
            recency_list.items = {}

            for _, entry in ipairs(recency.get_sorted()) do
                recency_list:add({ value = entry.value, context = { row = 1, col = 0 } })
            end

            harpoon.ui:toggle_quick_menu(recency_list)
        end)
    end
}
