-- Fallback defaults (used when no .clang-format is found)
vim.opt_local.expandtab = false        -- Use actual tab characters
vim.opt_local.tabstop = 8              -- A tab is 8 spaces wide visually
vim.opt_local.softtabstop = 8          -- How many spaces <Tab> feels like
vim.opt_local.shiftwidth = 8           -- Indentation amount
vim.opt_local.smartindent = true       -- Auto-indent for C-style syntax
vim.opt_local.cindent = true           -- More C-aware indentation

-- Override from nearest .clang-format if present
require("clang_format_indent").apply()
