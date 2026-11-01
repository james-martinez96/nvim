-- Animated 3D skull splash screen for Neovim.
-- A tiny software ray-marcher renders a procedural skull as ASCII, once per frame.
-- Brightness maps to a color gradient, and the eye sockets glow.

local uv = vim.uv or vim.loop
local sqrt, abs, max, min, floor = math.sqrt, math.abs, math.max, math.min, math.floor

local opts = {
    fps = 20,
    max_height = 30,   -- rows used by the skull (width is always 2x this)
    spin = 0.07,       -- radians of rotation per frame
    theme = "bone",    -- "bone", "ice", "toxic" or "ember" (see `themes` below)
    eyes = true,       -- glowing eye sockets
    show_logo = true,  -- draw the NEOVIM logo under the skull when the window is tall enough
}

-- shadow -> mid -> light is the skull gradient; eye is the socket glow;
-- logo is a top-to-bottom gradient for the NEOVIM letters
local themes = {
    bone  = { shadow = "#30356a", mid = "#9490b0", light = "#f4f0dc", eye = "#ff2d2d", logo = { "#7a78ff", "#f4f0dc" } },
    ice   = { shadow = "#0b2a55", mid = "#3a8fd0", light = "#e8faff", eye = "#00e5ff", logo = { "#2f6bff", "#bff4ff" } },
    toxic = { shadow = "#0c3b1a", mid = "#3fbf4f", light = "#e6ffd0", eye = "#ff2bd6", logo = { "#1f9d3a", "#e6ffd0" } },
    ember = { shadow = "#3b0d0d", mid = "#c0452a", light = "#ffe2b0", eye = "#ffd400", logo = { "#c0392b", "#ffe2b0" } },
}

local header = {
    "███▄▄▄▄      ▄████████  ▄██████▄   ▄█    █▄   ▄█    ▄▄▄▄███▄▄▄▄   ",
    "███▀▀▀██▄   ███    ███ ███    ███ ███    ███ ███  ▄██▀▀▀███▀▀▀██▄ ",
    "███   ███   ███    █▀  ███    ███ ███    ███ ███▌ ███   ███   ███ ",
    "███   ███  ▄███▄▄▄     ███    ███ ███    ███ ███▌ ███   ███   ███ ",
    "███   ███ ▀▀███▀▀▀     ███    ███ ███    ███ ███▌ ███   ███   ███ ",
    "███   ███   ███    █▄  ███    ███ ███    ███ ███  ███   ███   ███ ",
    "███   ███   ███    ███ ███    ███ ███    ███ ███  ███   ███   ███ ",
    " ▀█   █▀    ██████████  ▀██████▀   ▀██████▀  █▀    ▀█   ███   █▀  ",
}

-- brightness ramps: skull shading, and eye glow (4 intensity levels)
local ramp = { ".", ":", "-", "=", "+", "*", "#", "%", "@" }
local eye_ramp = { ".", "o", "O", "@" }

-- hide the built-in intro screen. This must run at load time, not inside VimEnter
vim.opt.shortmess:append("I")

---------------------------------------------------------------------------
-- Colors
---------------------------------------------------------------------------
local function hex2rgb(h)
    return tonumber(h:sub(2, 3), 16), tonumber(h:sub(4, 5), 16), tonumber(h:sub(6, 7), 16)
end

local function lerp(c1, c2, t)
    local r1, g1, b1 = hex2rgb(c1)
    local r2, g2, b2 = hex2rgb(c2)
    return string.format("#%02x%02x%02x",
        floor(r1 + (r2 - r1) * t + 0.5),
        floor(g1 + (g2 - g1) * t + 0.5),
        floor(b1 + (b2 - b1) * t + 0.5))
end

local function lerp3(a, b, c, t)
    if t < 0.5 then return lerp(a, b, t * 2) end
    return lerp(b, c, (t - 0.5) * 2)
end

-- Highlight group names by cell class: 1-9 skull shading, 11-14 eye glow
local group_names = {}
for i = 1, #ramp do group_names[i] = "HeaderSkull" .. i end
for i = 1, #eye_ramp do group_names[10 + i] = "HeaderEye" .. i end

-- colorschemes run `:hi clear`, which deletes custom groups, so this is
-- re-applied whenever a colorscheme loads
local function set_highlights()
    local th = themes[opts.theme] or themes.bone

    -- base group: only used (via winhighlight) to keep the normal background
    local ok, normal = pcall(vim.api.nvim_get_hl, 0, { name = "Normal", link = false })
    if not ok then normal = {} end
    vim.api.nvim_set_hl(0, "HeaderSkull", { fg = th.light, bg = normal.bg })

    for i = 1, #ramp do
        local t = (i - 1) / (#ramp - 1)
        vim.api.nvim_set_hl(0, "HeaderSkull" .. i, { fg = lerp3(th.shadow, th.mid, th.light, t) })
    end

    local dim_eye = lerp(th.eye, "#000000", 0.65)
    for i = 1, #eye_ramp do
        local t = (i - 1) / (#eye_ramp - 1)
        vim.api.nvim_set_hl(0, "HeaderEye" .. i, { fg = lerp(dim_eye, th.eye, t), bold = i >= 3 })
    end

    for i = 1, #header do
        local t = (i - 1) / (#header - 1)
        vim.api.nvim_set_hl(0, "HeaderLogo" .. i, { fg = lerp(th.logo[1], th.logo[2], t), bold = true })
    end

    vim.api.nvim_set_hl(0, "HeaderHiddenCursor", { blend = 100, nocombine = true })
end

---------------------------------------------------------------------------
-- Skull model: a signed distance function (negative inside, positive outside)
-- Model space: +y is up, +z is the direction the skull faces.
---------------------------------------------------------------------------
local function smin(a, b, k)
    local h = max(k - abs(a - b), 0) / k
    return min(a, b) - h * h * k * 0.25
end

local function skull_sdf(x, y, z)
    local ax = abs(x)

    -- cranium
    local cx, cy, cz = x / 0.85, (y - 0.30) / 0.80, (z + 0.05) / 0.95
    local d = (sqrt(cx * cx + cy * cy + cz * cz) - 1) * 0.80

    -- upper face
    local fx, fy, fz = x / 0.58, (y + 0.40) / 0.45, (z - 0.35) / 0.48
    d = smin(d, (sqrt(fx * fx + fy * fy + fz * fz) - 1) * 0.45, 0.25)

    -- cheekbones
    local kx, ky, kz = (ax - 0.52) / 0.20, (y + 0.25) / 0.15, (z - 0.45) / 0.25
    d = smin(d, (sqrt(kx * kx + ky * ky + kz * kz) - 1) * 0.15, 0.12)

    -- jaw
    local jx, jy, jz = x / 0.46, (y + 0.80) / 0.28, (z - 0.25) / 0.45
    d = smin(d, (sqrt(jx * jx + jy * jy + jz * jz) - 1) * 0.28, 0.12)

    -- eye sockets
    local ex, ey, ez = (ax - 0.34) / 0.27, (y + 0.05) / 0.24, (z - 0.74) / 0.30
    d = max(d, -(sqrt(ex * ex + ey * ey + ez * ez) - 1) * 0.24)

    -- nose cavity
    local nx, ny, nz = x / 0.09, (y + 0.42) / 0.16, (z - 0.88) / 0.25
    d = max(d, -(sqrt(nx * nx + ny * ny + nz * nz) - 1) * 0.09)

    -- mouth slit between the upper and lower teeth
    local slit = max(max(ax - 0.42, abs(y + 0.62) - 0.035), 0.25 - z)
    return max(d, -slit)
end

---------------------------------------------------------------------------
-- Renderer: orthographic ray-march.
-- Returns H strings of W characters, plus H tables of per-cell color classes.
---------------------------------------------------------------------------
local function render_skull(W, H, yaw, pitch, pulse)
    local cy, sy = math.cos(yaw), math.sin(yaw)
    local cp, sp = math.cos(pitch), math.sin(pitch)
    local eyes_on = opts.eyes

    -- world -> model rotation (applied to vectors, so rays are marched in model space)
    local function inv(vx, vy, vz)
        local y1 = cp * vy + sp * vz
        local z1 = -sp * vy + cp * vz
        return cy * vx - sy * z1, y1, sy * vx + cy * z1
    end

    local exx, exy, exz = inv(1, 0, 0)
    local eyx, eyy, eyz = inv(0, 1, 0)
    local ezx, ezy, ezz = inv(0, 0, 1)
    local dx, dy, dz = -ezx, -ezy, -ezz -- ray direction in model space

    local lx, ly, lz = inv(-0.5, 0.7, 0.8) -- light from upper left, front
    local ll = sqrt(lx * lx + ly * ly + lz * lz)
    lx, ly, lz = lx / ll, ly / ll, lz / ll

    local step = 2.8 / H -- world units per character row
    local lines, classes, row = {}, {}, {}

    for j = 0, H - 1 do
        local wy = (H / 2 - j - 0.5) * step
        local crow = {}
        for i = 0, W - 1 do
            local wx = (i - W / 2 + 0.5) * step * 0.5 -- cells are ~2x taller than wide
            local ch, code = " ", 0

            if wx * wx + wy * wy < 1.25 * 1.25 then
                local ox = wx * exx + wy * eyx + 3 * ezx
                local oy = wx * exy + wy * eyy + 3 * ezy
                local oz = wx * exz + wy * eyz + 3 * ezz

                local t, hit = 1.4, false
                for _ = 1, 48 do
                    local d = skull_sdf(ox + dx * t, oy + dy * t, oz + dz * t)
                    if d < 0.004 then hit = true; break end
                    t = t + d * 0.9
                    if t > 4.6 then break end
                end

                if hit then
                    local px, py, pz = ox + dx * t, oy + dy * t, oz + dz * t

                    -- is this point on the inside wall of an eye socket?
                    local sx, sy2, sz = (abs(px) - 0.34) / 0.27, (py + 0.05) / 0.24, (pz - 0.74) / 0.30
                    local er = sqrt(sx * sx + sy2 * sy2 + sz * sz)

                    if eyes_on and abs(er - 1) < 0.08 and sz < 0.1 then
                        -- glow gets brighter deeper inside the socket
                        local g = min(1, max(0, 0.3 - 0.7 * sz)) * pulse
                        local lv = min(#eye_ramp, floor(g * #eye_ramp) + 1)
                        ch, code = eye_ramp[lv], 10 + lv
                    else
                        -- surface normal (tetrahedral gradient)
                        local e = 0.01
                        local f1 = skull_sdf(px + e, py - e, pz - e)
                        local f2 = skull_sdf(px - e, py - e, pz + e)
                        local f3 = skull_sdf(px - e, py + e, pz - e)
                        local f4 = skull_sdf(px + e, py + e, pz + e)
                        local nx = f1 - f2 - f3 + f4
                        local ny = -f1 - f2 + f3 + f4
                        local nz = -f1 + f2 - f3 + f4
                        local nl = sqrt(nx * nx + ny * ny + nz * nz)
                        nx, ny, nz = nx / nl, ny / nl, nz / nl

                        local diff = max(0, nx * lx + ny * ly + nz * lz)
                        local ndv = max(0, -(nx * dx + ny * dy + nz * dz))
                        local rim = (1 - ndv) ^ 3 * 0.25

                        -- cheap ambient occlusion: darkens sockets and crevices
                        local d1 = skull_sdf(px + nx * 0.10, py + ny * 0.10, pz + nz * 0.10)
                        local d2 = skull_sdf(px + nx * 0.25, py + ny * 0.25, pz + nz * 0.25)
                        local d3 = skull_sdf(px + nx * 0.45, py + ny * 0.45, pz + nz * 0.45)
                        local occ = (0.10 - d1) + 0.7 * (0.25 - d2) + 0.5 * (0.45 - d3)
                        local ao = min(1, max(0, 1 - 2.2 * occ))

                        -- soft shadow towards the light
                        local shadow, st = 1, 0.04
                        if diff > 0 then
                            for _ = 1, 20 do
                                local sd = skull_sdf(px + lx * st, py + ly * st, pz + lz * st)
                                shadow = min(shadow, 6 * sd / st)
                                if shadow < 0.02 then break end
                                st = st + min(max(sd, 0.03), 0.3)
                                if st > 2.5 then break end
                            end
                            shadow = max(shadow, 0)
                        end

                        local b = (0.10 + 0.75 * diff * shadow) * ao + rim

                        -- tooth grooves, drawn as shading
                        local dy_m = abs(py + 0.62)
                        if pz > 0.5 and abs(px) < 0.36 and dy_m > 0.035 and dy_m < 0.2 then
                            if abs(((abs(px) + 0.05) % 0.10) - 0.05) < 0.018 then
                                b = b * 0.35
                            end
                        end

                        if b >= 0.05 then
                            local lv = floor(min(b, 0.999) * #ramp) + 1
                            ch, code = ramp[lv], lv
                        end
                    end
                end
            end

            row[i + 1] = ch
            crow[i + 1] = code
        end
        lines[j + 1] = table.concat(row)
        classes[j + 1] = crow
    end
    return lines, classes
end

---------------------------------------------------------------------------
-- Splash screen
---------------------------------------------------------------------------
local function show_header()
    if vim.fn.argc() > 0 then return end
    if vim.api.nvim_buf_line_count(0) > 1 or vim.api.nvim_buf_get_lines(0, 0, -1, false)[1] ~= "" then
        return
    end

    local buf = vim.api.nvim_get_current_buf()
    local win = vim.api.nvim_get_current_win()
    local win_w = vim.api.nvim_win_get_width(win)
    local win_h = vim.api.nvim_win_get_height(win)

    -- layout: logo goes under the skull only if the window is tall enough
    local logo_w = 0
    for _, line in ipairs(header) do
        logo_w = max(logo_w, vim.fn.strdisplaywidth(line))
    end
    local with_logo = opts.show_logo and win_h >= 36 and win_w >= logo_w + 2
    local reserved = with_logo and (#header + 1) or 0

    local H = min(opts.max_height, win_h - 2 - reserved, floor(win_w / 2))
    if H < 8 then return end -- window too small for a skull
    local W = H * 2

    local top = max(0, floor((win_h - H - reserved) / 2))
    local pad = string.rep(" ", max(0, floor((win_w - W) / 2)))
    local logo_pad = string.rep(" ", max(0, floor((win_w - logo_w) / 2)))

    -- initial buffer: blank top margin, placeholder skull rows, optional logo
    local lines = {}
    for _ = 1, top + H do table.insert(lines, "") end
    if with_logo then
        table.insert(lines, "")
        for _, line in ipairs(header) do table.insert(lines, logo_pad .. line) end
    end

    -- buffer options
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.bo[buf].buflisted = false

    -- window options (restored when the splash goes away)
    local old_fillchars = vim.wo[win].fillchars
    local old_winhl = vim.wo[win].winhighlight
    local old_guicursor = vim.o.guicursor
    local old_wo = {
        number = vim.wo[win].number,
        relativenumber = vim.wo[win].relativenumber,
        signcolumn = vim.wo[win].signcolumn,
        cursorline = vim.wo[win].cursorline,
    }

    set_highlights()
    local hl_group = vim.api.nvim_create_augroup("HeaderSkullHighlights", { clear = true })
    vim.api.nvim_create_autocmd("ColorScheme", { group = hl_group, callback = set_highlights })

    vim.wo[win].fillchars = "eob: "
    vim.wo[win].winhighlight = "Normal:HeaderSkull"
    vim.o.guicursor = "a:HeaderHiddenCursor"
    vim.wo[win].number = false
    vim.wo[win].relativenumber = false
    vim.wo[win].signcolumn = "no"
    vim.wo[win].cursorline = false

    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)

    -- static gradient on the logo rows
    if with_logo then
        local logo_ns = vim.api.nvim_create_namespace("header_logo")
        for i, line in ipairs(header) do
            vim.api.nvim_buf_set_extmark(buf, logo_ns, top + H + i, 0, {
                end_col = #(logo_pad .. line),
                hl_group = "HeaderLogo" .. i,
                priority = 200,
                strict = false,
            })
        end
    end

    vim.bo[buf].modifiable = false

    local ns = vim.api.nvim_create_namespace("header_skull")
    local plen = #pad
    local frame = 0

    local function draw()
        local pitch = 0.12 + 0.08 * math.sin(frame * 0.04)
        local pulse = 0.8 + 0.2 * math.sin(frame * 0.15)
        local rows, classes = render_skull(W, H, frame * opts.spin, pitch, pulse)
        for i = 1, #rows do rows[i] = pad .. rows[i] end

        vim.bo[buf].modifiable = true
        vim.api.nvim_buf_set_lines(buf, top, top + H, false, rows)
        vim.bo[buf].modifiable = false

        -- one extmark per run of equal color class
        vim.api.nvim_buf_clear_namespace(buf, ns, top, top + H)
        for j = 1, H do
            local c = classes[j]
            local i = 1
            while i <= W do
                local k = c[i]
                if k ~= 0 then
                    local e = i
                    while e < W and c[e + 1] == k do e = e + 1 end
                    vim.api.nvim_buf_set_extmark(buf, ns, top + j - 1, plen + i - 1, {
                        end_col = plen + e,
                        hl_group = group_names[k],
                        priority = 200,
                        strict = false,
                    })
                    i = e + 1
                else
                    i = i + 1
                end
            end
        end
    end

    draw() -- first frame immediately, so there is no empty flash

    local timer = uv.new_timer()
    local function stop()
        if timer and not timer:is_closing() then
            timer:stop()
            timer:close()
        end
    end

    timer:start(0, floor(1000 / opts.fps), vim.schedule_wrap(function()
        if not vim.api.nvim_buf_is_valid(buf) then
            return stop()
        end
        frame = frame + 1
        draw()
    end))

    local function restore_win(w)
        vim.wo[w].fillchars = old_fillchars
        vim.wo[w].winhighlight = old_winhl
        for name, value in pairs(old_wo) do
            vim.wo[w][name] = value
        end
    end

    -- Keeps the cursor and window options sane while the splash is alive:
    --  * the cursor is hidden only while the splash buffer is the current one
    --  * splits made from the splash window copy its options (no numbers, no
    --    sign column...), so any window that inherited them gets them reset.
    --    Those windows are recognised by the winhighlight value only we set.
    local function fix_windows()
        local on_splash = vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_get_current_buf() == buf
        vim.o.guicursor = on_splash and "a:HeaderHiddenCursor" or old_guicursor
        for _, w in ipairs(vim.api.nvim_list_wins()) do
            if vim.api.nvim_win_get_buf(w) ~= buf and vim.wo[w].winhighlight == "Normal:HeaderSkull" then
                restore_win(w)
            end
        end
    end

    local state_group = vim.api.nvim_create_augroup("HeaderSkullState", { clear = true })
    vim.api.nvim_create_autocmd({ "BufEnter", "BufWinEnter", "WinEnter" }, {
        group = state_group,
        callback = function()
            fix_windows()
            vim.schedule(fix_windows) -- again after the event, in case options are applied late
        end,
    })

    vim.api.nvim_create_autocmd("BufWipeout", {
        buffer = buf,
        once = true,
        callback = function()
            stop()
            pcall(vim.api.nvim_del_augroup_by_id, hl_group)
            vim.o.guicursor = old_guicursor
            if vim.api.nvim_win_is_valid(win) then
                restore_win(win)
            end
            -- the buffer is gone: one last pass, then stop watching
            vim.schedule(function()
                fix_windows()
                pcall(vim.api.nvim_del_augroup_by_id, state_group)
            end)
        end,
    })
end

vim.api.nvim_create_autocmd("VimEnter", { callback = show_header })
