-- TODO: update treesitter to main branch
-- TODO: add nvim-treesitter-textobjects
-- TODO: automate tree-sitter-cli installation
return {
    {
        "nvim-treesitter/nvim-treesitter",
        lazy = false,
        branch = "main",
        -- dependencies = { "nvim-treesitter/nvim-treesitter-textobjects" },
        build = ":TSUpdate",
        config = function()
            local parsers = {
                "c",
                "cpp",
                "go",
                "lua",
                "python",
                "rust",
                "tsx",
                "jsx",
                "javascript",
                "typescript",
                "vimdoc",
                "vim",
                "bash",
                "gdscript",
                "godot_resource",
                "gdshader",
                "c_sharp",
				-- tmux already has a filetype...?
                -- "tmux",
                "yaml",
                "json",
                "v",
                -- "duckyscript",
            }

            -- custom parsers must be registered before install()
            vim.api.nvim_create_autocmd("User", {
                pattern = "TSUpdate",
                callback = function()
                    local parser_config = require("nvim-treesitter.parsers")

					---@diagnostic disable: missing-fields
                    parser_config.tmux = {
                        install_info = {
                            path = "/mnt/usb/treesitter-parsers/tree-sitter-tmux",
							-- url = "https://github.com/Freed-Wu/tree-sitter-tmux.git"
                        },
                    }

					---@diagnostic disable: missing-fields
                    -- register local duckyscript parser
                    -- parser_config.duckyscript = {
                    --     install_info = {
                    --         path = "/mnt/usb/duckyscript/tree-sitter-duckyscript",
                    --     },
                    -- }

					---@diagnostic disable: missing-fields
                    -- register local c64 asm parser
                    -- parser_config.c64 = {
                    --     install_info = {
                    --         path = "/mnt/usb/C64 lsp/tree-sitter-c64asm",
                    --     },
                    -- }
                end,
            })

            -- vim.filetype.add({
            --     extension = {
            --         duckyscript = "duckyscript",
            --         duck = "duckyscript",
            --         ds = "duckyscript",
            --     },
            -- })
            -- vim.filetype.add({
            --     extension = {
            --         asm = "c64",
            --         c64 = "c64",
            --         prg = "c64", -- Optional: if you write code directly in pseudo-source files
            --     },
            -- })

            local nvim_treesitter = require("nvim-treesitter")
            nvim_treesitter.setup({})
            nvim_treesitter.install(parsers)

            -- resolve filetypes from parser names (cs, sh, help, etc.)
            local ft_patterns = { "javascriptreact", "typescriptreact" }
            for _, lang in ipairs(parsers) do
                vim.list_extend(ft_patterns, vim.treesitter.language.get_filetypes(lang))
            end
            -- vim.list_extend(ft_patterns, { "duckyscript", "c64" })

            vim.api.nvim_create_autocmd("FileType", {
                pattern = ft_patterns,
                callback = function()
                    -- syntax highlighting, provided by Neovim
                    if not pcall(vim.treesitter.start) then
                        return
                    end
                    -- folds, provided by Neovim
                    -- vim.wo.foldmethod = "expr"
                    vim.wo.foldexpr = "v:lua.vim.treesitter.foldexpr()"
                    -- indentation, provided by nvim-treesitter
                    -- vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
                    if vim.bo.filetype ~= "vlang" then -- vlang does not use ;
                        vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
                    end
                end,
            })
        end,
    },
}
