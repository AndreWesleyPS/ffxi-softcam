-- The options window of softcam, in the colors and fonts of the Start menu (mainmenu).

local imgui = require('imgui')
local ffxi = require('ffxistyle')
local buttons = require('buttons')

local M = {}

local C = ffxi.C
local title_font, text_font = nil, nil
local mouse_x, mouse_y = nil, nil

local function load_font(name)
    local path = addon.path .. '../mainmenu/assets/fonts/' .. name
    local file = io.open(path, 'rb')

    if file == nil then return nil end -- no Start menu: the font of ImGui
    file:close()
    return imgui.AddFontFromFileTTF(path, 30)
end

function M.Load()
    title_font = load_font('CarroisGothicSC-Regular.ttf')
    text_font = load_font('FiraSans-Regular.ttf')
end

local function u32(color, alpha)
    return imgui.GetColorU32({ color[1], color[2], color[3], (color[4] or 1) * (alpha or 1) })
end

local function font(one, size, run)
    if one then imgui.PushFont(one, size) end

    local ok, why = pcall(run)

    if one then imgui.PopFont() end
    if not ok then error(why, 0) end
end

local function width(words)
    local w = imgui.CalcTextSize(words)

    return type(w) == 'number' and w or 0
end

local function text(draw, x, y, words, color)
    draw:AddText({ x + 2, y + 2 }, u32(C.shade), words)
    draw:AddText({ x, y }, u32(color or C.white), words)
end

local function panel(draw, x, y, w, h, u)
    draw:AddRectFilled({ x, y }, { x + w, y + h }, u32(C.panel), 6 * u)
    for row = 4 * u, h - 4 * u, 6 * u do
        draw:AddLine({ x + 3 * u, y + row }, { x + w - 3 * u, y + row }, u32(C.stripe, 0.8), 2 * u)
    end
    draw:AddRect({ x, y }, { x + w, y + h }, u32(C.line), 6 * u, 0, 1.5 * u)
    draw:AddRect({ x + 4 * u, y + 4 * u }, { x + w - 4 * u, y + h - 4 * u }, u32(C.line_inner), 4 * u, 0, u)
end

-- rows: { name, about, value (words), part (0..1, for a bar) }. pick: { row(i), change(i, step), close() }.
local function paint(draw, rows, chosen, pick, x, y, w, u)
    local mx, my = imgui.GetMousePos()
    local moved = mouse_x ~= nil and (math.abs(mx - mouse_x) > 2 or math.abs(my - mouse_y) > 2)
    local clicked = imgui.IsMouseClicked(0)
    local line = 52 * u

    mouse_x, mouse_y = mx, my

    panel(draw, x, y, w, 74 * u, u)
    font(title_font, 40 * u, function()
        text(draw, math.floor(x + (w - width('Camera')) / 2), y + 16 * u, 'Camera', C.gold)
    end)

    local top = y + 84 * u
    local h = #rows * line + 24 * u

    panel(draw, x, top, w, h, u)
    font(title_font, 30 * u, function()
        for i, one in ipairs(rows) do
            local row_y = top + 12 * u + (i - 1) * line
            local on = i == chosen
            local color = on and C.pink or C.white
            local over = mx >= x and mx < x + w and my >= row_y and my < row_y + line

            if on then
                draw:AddRectFilled({ x + 10 * u, row_y }, { x + w - 10 * u, row_y + line }, u32(C.button_hover, 0.85), 4 * u)
                local ax, ay = x + 22 * u + math.sin(os.clock() * 6) * 2 * u, row_y + line / 2
                draw:AddTriangleFilled({ ax, ay - 9 * u }, { ax + 15 * u, ay }, { ax, ay + 9 * u }, u32(C.cursor))
            end
            text(draw, x + 50 * u, row_y + 11 * u, one.name, color)
            text(draw, x + w - 34 * u - width(one.value), row_y + 11 * u, one.value, on and C.gold or C.white)

            if one.part then
                local bx, bw, by = x + w - 270 * u, 150 * u, row_y + line / 2 - 5 * u

                draw:AddRectFilled({ bx, by }, { bx + bw, by + 10 * u }, u32(C.inner), 5 * u)
                draw:AddRectFilled({ bx, by }, { bx + math.max(10 * u, bw * one.part), by + 10 * u }, u32(C.cursor), 5 * u)
                draw:AddRect({ bx, by }, { bx + bw, by + 10 * u }, u32(C.line), 5 * u, 0, u)
            end

            if over and (moved or clicked) then pick.row(i) end
            -- A click changes it: on a bar, the left half of the window lowers and the right half raises.
            if over and clicked then pick.change(i, (one.part and mx < x + w - 195 * u) and -1 or 1) end
        end
    end)

    local below = top + h + 10 * u

    panel(draw, x, below, w, 100 * u, u)
    font(text_font, 22 * u, function()
        local about = rows[chosen].about

        text(draw, math.floor(x + (w - width(about)) / 2), below + 16 * u, about, C.white)
        buttons.Center(draw, x, below + 60 * u, w,
            { { 'dpad', 'Move and change' }, { 'cross', 'Toggle' }, { 'circle', 'Close' } })
    end)
end

function M.Draw(rows, chosen, pick)
    local size = imgui.GetIO().DisplaySize
    local sw, sh = size.x or size[1], size.y or size[2]
    local u = sh / 1080
    local w = 720 * u
    local h = (84 + #rows * 52 + 24 + 110) * u
    local x, y = math.floor((sw - w) / 2), math.floor((sh - h) / 2)
    local flags = bit.bor(
        ImGuiWindowFlags_NoDecoration or 0, ImGuiWindowFlags_NoMove or 0, ImGuiWindowFlags_NoSavedSettings or 0,
        ImGuiWindowFlags_NoBackground or 0, ImGuiWindowFlags_NoNav or 0, ImGuiWindowFlags_NoDocking or 0
    )

    imgui.SetNextWindowPos({ x, y })
    imgui.SetNextWindowSize({ w, h })
    imgui.PushStyleVar(ImGuiStyleVar_WindowPadding, { 0, 0 })

    local ok, why = true, nil

    if imgui.Begin('Camera##softcam', { true }, flags) then
        ok, why = pcall(function() paint(imgui.GetWindowDrawList(), rows, chosen, pick, x, y, w, u) end)
    end
    imgui.End()
    imgui.PopStyleVar(1)
    if not ok then error(why, 0) end
end

return M
