--[[
The look of the menus of FFXI (AndreWesleyPS, 2026-12), as in the Journal and in the satchel of XIUI: dark violet panels
with fine stripes, thin lavender lines, white text, golden titles and cursor, and the pink of the chosen line.
]]

local imgui = require('imgui')

local M = {}

M.C = {
    panel = { 20 / 255, 17 / 255, 48 / 255, 0.94 },
    popup = { 0.078, 0.067, 0.188, 0.97 },
    stripe = { 24 / 255, 22 / 255, 52 / 255, 0.90 },
    stripe_dark = { 16 / 255, 12 / 255, 44 / 255, 0.90 },
    inner = { 0.055, 0.045, 0.135, 1.0 },
    locked = { 0.035, 0.030, 0.085, 1.0 },
    button = { 0.125, 0.110, 0.260, 1.0 },
    button_hover = { 0.190, 0.165, 0.360, 1.0 },
    button_on = { 0.245, 0.210, 0.440, 1.0 },
    line = { 0.66, 0.66, 0.84, 0.55 },
    line_inner = { 0.35, 0.35, 0.55, 0.40 },
    gold = { 0.850, 0.700, 0.400, 1.0 },
    cursor = { 0.95, 0.80, 0.48, 1.0 },
    shade = { 0.05, 0.04, 0.14, 0.90 },
    white = { 0.930, 0.930, 0.940, 1.0 },
    dim = { 0.680, 0.690, 0.780, 1.0 },
    pink = { 1.00, 0.48, 0.68, 1.0 },
    grab = { 0.90, 0.72, 0.82, 0.90 },
    grab_hover = { 0.95, 0.78, 0.87, 0.95 },
    grab_on = { 1.00, 0.85, 0.92, 1.0 },
    scroll_bg = { 0.080, 0.070, 0.173, 0.60 },
    full = { 1.00, 0.40, 0.40, 1.0 },
}

local C = M.C

function M.on()
    return true
end

local COLORS = {
    { 'ImGuiCol_WindowBg', C.panel },
    { 'ImGuiCol_PopupBg', C.popup },
    { 'ImGuiCol_TitleBg', C.inner },
    { 'ImGuiCol_TitleBgActive', C.button },
    { 'ImGuiCol_TitleBgCollapsed', C.inner },
    { 'ImGuiCol_Border', C.line },
    { 'ImGuiCol_Button', C.button },
    { 'ImGuiCol_ButtonHovered', C.button_hover },
    { 'ImGuiCol_ButtonActive', C.button_on },
    { 'ImGuiCol_FrameBg', C.inner },
    { 'ImGuiCol_FrameBgHovered', C.button },
    { 'ImGuiCol_FrameBgActive', C.button_hover },
    { 'ImGuiCol_Header', C.button },
    { 'ImGuiCol_HeaderHovered', C.button_hover },
    { 'ImGuiCol_HeaderActive', C.button_on },
    { 'ImGuiCol_Separator', C.line_inner },
    { 'ImGuiCol_Text', C.white },
    { 'ImGuiCol_TextDisabled', C.dim },
    { 'ImGuiCol_ScrollbarBg', C.scroll_bg },
    { 'ImGuiCol_ScrollbarGrab', C.grab },
    { 'ImGuiCol_ScrollbarGrabHovered', C.grab_hover },
    { 'ImGuiCol_ScrollbarGrabActive', C.grab_on },
    { 'ImGuiCol_CheckMark', C.gold },
    { 'ImGuiCol_SliderGrab', C.grab },
    { 'ImGuiCol_SliderGrabActive', C.grab_on },
    { 'ImGuiCol_TextSelectedBg', { 1.00, 0.48, 0.68, 0.35 } },
}

local VARS = {
    { 'ImGuiStyleVar_WindowRounding', 5.0 },
    { 'ImGuiStyleVar_WindowBorderSize', 1.0 },
    { 'ImGuiStyleVar_PopupRounding', 4.0 },
    { 'ImGuiStyleVar_PopupBorderSize', 1.0 },
    { 'ImGuiStyleVar_FrameRounding', 3.0 },
}

local pushed = {} -- { colors, vars } for each Push

function M.Push()
    local colors, vars = 0, 0

    if M.on() then
        for _, one in ipairs(COLORS) do
            local id = _G[one[1]]

            if type(id) == 'number' then
                imgui.PushStyleColor(id, one[2])
                colors = colors + 1
            end
        end
        for _, one in ipairs(VARS) do
            local id = _G[one[1]]

            if type(id) == 'number' then
                imgui.PushStyleVar(id, one[2])
                vars = vars + 1
            end
        end
    end
    pushed[#pushed + 1] = { colors, vars }
end

function M.Pop()
    local last = table.remove(pushed) or { 0, 0 }

    if last[2] > 0 then imgui.PopStyleVar(last[2]) end
    if last[1] > 0 then imgui.PopStyleColor(last[1]) end
end

local function u32(color, alpha)
    return imgui.GetColorU32({ color[1], color[2], color[3], (color[4] or 1) * (alpha or 1) })
end

-- Right after Begin: the fine stripes of the game's menus under the title bar, and a second line inside the
-- border, on the window's own draw list (under everything the window draws next).
function M.Backdrop(always)
    if not always and not M.on() then return end

    local draw = imgui.GetWindowDrawList()
    local x, y = imgui.GetWindowPos()
    local w, h = imgui.GetWindowSize()

    if draw == nil or type(x) ~= 'number' or type(w) ~= 'number' or w <= 0 or h <= 0 then return end

    local title = imgui.GetFrameHeight()

    title = type(title) == 'number' and title or 0

    local top = y + title
    local light, dark = u32(C.stripe), u32(C.stripe_dark)

    draw:PushClipRect({ x + 1, top }, { x + w - 1, y + h - 1 }, true)
    for row_y = top, y + h, 5 do
        local row = math.floor((row_y - top) / 5)

        draw:AddLine({ x, row_y }, { x + w, row_y }, row % 2 == 0 and light or dark, 2.0)
    end
    draw:PopClipRect()

    draw:AddLine({ x + 1, top }, { x + w - 1, top }, u32(C.line), 1)
    draw:AddRect({ x + 2.5, top + 2.5 }, { x + w - 2.5, y + h - 2.5 }, u32(C.line_inner), 4, 0, 1)
end

-- The arrow of the chosen line (as the Journal's), at the left of a box of height h.
function M.Arrow(draw, x, y, h)
    local cy = y + h * 0.5
    local shift = math.floor(math.sin(os.clock() * 6) * 1.5 + 0.5)
    local left = x + 1 + shift

    draw:AddTriangleFilled({ left - 1, cy - 7 }, { left + 10, cy }, { left - 1, cy + 7 }, u32(C.shade))
    draw:AddTriangleFilled({ left, cy - 5 }, { left + 8, cy }, { left, cy + 5 }, u32(C.cursor))
end

return M
