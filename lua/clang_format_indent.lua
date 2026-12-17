local M = {}

local function parse_int(text, key)
    local val = tonumber(text:match(key .. ":%s*(%-?%d+)"))
    if val and val > 0 then
        return val
    end
    return nil
end

function M.apply()
    vim.opt_local.expandtab = false
    vim.opt_local.tabstop = 8
    vim.opt_local.softtabstop = 8
    vim.opt_local.shiftwidth = 8
    vim.opt_local.smartindent = true
    vim.opt_local.cindent = true

    local buf_path = vim.api.nvim_buf_get_name(0)
    if buf_path == "" then
        return
    end

    local buf_dir = vim.fs.dirname(buf_path)
    local cfg_path = vim.fs.find(".clang-format", { upward = true, path = buf_dir })[1]
    if not cfg_path then
        return
    end

    local lines = vim.fn.readfile(cfg_path)
    local raw = table.concat(lines, "\n")

    local indent = parse_int(raw, "IndentWidth")
    local tab_width = parse_int(raw, "TabWidth") or indent
    local use_tab = raw:match("UseTab:%s*([%a_]+)")

    if not indent or not use_tab then
        local style_dir = vim.fs.dirname(cfg_path)
        local res = vim.system(
            { "clang-format", "-style=file", "-dump-config" },
            { cwd = style_dir, text = true }
        ):wait()
        if res.code == 0 and res.stdout then
            indent = indent or parse_int(res.stdout, "IndentWidth")
            tab_width = tab_width or parse_int(res.stdout, "TabWidth") or indent
            use_tab = use_tab or res.stdout:match("UseTab:%s*([%a_]+)")
        end
    end

    if indent then
        vim.opt_local.shiftwidth = indent
        vim.opt_local.softtabstop = indent
    end
    if tab_width then
        vim.opt_local.tabstop = tab_width
    end
    if use_tab then
        vim.opt_local.expandtab = (use_tab == "Never")
    end
end

return M
