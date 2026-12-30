--[[
The buttons of the controller, drawn (AndreWesleyPS, 2026-12): the same as in the Journal (journal/pad.lua), and in the
satchel of XIUI, so they all speak the same way: a circle with the sign of the button, a cross for the D-pad and
a box for the rest.

A hint is { button, words }; the buttons: cross circle square triangle dpad updown leftright, or any other name (L1,
R1, Enter), that goes in a box.
]]

local imgui = require('imgui')
local ffxi = require('ffxistyle')

local M = {}

local WHITE, RIM, BASE = { 0.93, 0.93, 0.94, 1 }, { 0.66, 0.66, 0.84, 0.7 }, { 0.16, 0.15, 0.27, 1 }
local DRAWN = { cross = true, circle = true, square = true, triangle = true, dpad = true, updown = true, leftright = true }

local function u32(color)
    return imgui.GetColorU32({ color[1], color[2], color[3], color[4] or 1 })
end

local function text_w(words)
    local w = imgui.CalcTextSize(words)

    return type(w) == 'number' and w or 0
end

-- How wide a button is, `size` tall.
function M.Width(name, size)
    return DRAWN[name] and size or text_w(name) + size * 0.7
end

function M.Glyph(draw, name, x, y, size)
    local cx, cy, r = x + size * 0.5, y + size * 0.5, size * 0.5
    local a, thick = r * 0.45, math.max(1.5, size * 0.14)

    if not DRAWN[name] then
        local w = M.Width(name, size)

        draw:AddRectFilled({ x, y + 1 }, { x + w, y + size - 1 }, u32(BASE), 4)
        draw:AddRect({ x, y + 1 }, { x + w, y + size - 1 }, u32(RIM), 4, 0, 1.5)
        draw:AddText({ x + size * 0.35, cy - imgui.GetTextLineHeight() * 0.5 }, u32(WHITE), name)
        return w
    end

    if name == 'dpad' or name == 'updown' or name == 'leftright' then
        local w = r * 0.36
        local lit, off = u32(WHITE), u32({ 0.36, 0.35, 0.50, 1 })

        draw:AddRectFilled({ cx - w, cy - r }, { cx + w, cy + r }, name == 'leftright' and off or lit, 2)
        draw:AddRectFilled({ cx - r, cy - w }, { cx + r, cy + w }, name == 'updown' and off or lit, 2)
        if name ~= 'leftright' then draw:AddRectFilled({ cx - w, cy - r }, { cx + w, cy + r }, lit, 2) end
        return size
    end

    draw:AddCircleFilled({ cx, cy }, r, u32(BASE), 24)
    draw:AddCircle({ cx, cy }, r, u32(RIM), 24, 1.5)

    if name == 'cross' then
        local c = u32({ 0.55, 0.72, 1.0, 1 })

        draw:AddLine({ cx - a, cy - a }, { cx + a, cy + a }, c, thick)
        draw:AddLine({ cx - a, cy + a }, { cx + a, cy - a }, c, thick)
    elseif name == 'circle' then
        draw:AddCircle({ cx, cy }, a * 1.15, u32({ 1.0, 0.45, 0.45, 1 }), 20, thick)
    elseif name == 'square' then
        draw:AddRect({ cx - a, cy - a }, { cx + a, cy + a }, u32({ 1.0, 0.60, 0.85, 1 }), 0, 0, thick)
    else
        draw:AddTriangle(
            { cx, cy - a * 1.2 }, { cx + a * 1.15, cy + a * 0.8 }, { cx - a * 1.15, cy + a * 0.8 },
            u32({ 0.45, 0.90, 0.75, 1 }), thick
        )
    end
    return size
end

-- Hints one after the other from x. Returns how wide they are; without `draw` it only measures.
function M.Row(draw, x, y, hints, color)
    local size = imgui.GetTextLineHeight()

    size = type(size) == 'number' and size or 14

    local at = x

    for i, hint in ipairs(hints) do
        if i > 1 then at = at + (hints[i - 1][2] == '' and size * 0.4 or size * 1.2) end
        if draw then M.Glyph(draw, hint[1], at, y, size) end
        at = at + M.Width(hint[1], size)

        if hint[2] ~= '' then
            at = at + size * 0.45
            if draw then draw:AddText({ at, y }, u32(color or WHITE), hint[2]) end
            at = at + text_w(hint[2])
        end
    end
    return at - x
end

function M.Center(draw, x, y, w, hints, color)
    M.Row(draw, x + (w - M.Row(nil, 0, 0, hints)) / 2, y, hints, color)
end

-- The strip under a window, as the Journal's: at least as wide as the window, over it when there is no room under.
function M.Strip(x, y, w, hints)
    local draw = imgui.GetForegroundDrawList()
    local line = imgui.GetTextLineHeight()
    local C = ffxi.C
    local total = M.Row(nil, 0, 0, hints)
    local sw, sh = math.max(w, total + 24), line + 16
    local screen = imgui.GetIO().DisplaySize
    local left = math.max(0, math.min(x + (w - sw) / 2, screen.x - sw))
    local top = math.min(y, screen.y - sh)

    draw:AddRectFilled({ left, top }, { left + sw, top + sh }, u32(C.panel), 4)
    draw:PushClipRect({ left + 1, top + 1 }, { left + sw - 1, top + sh - 1 }, true)
    for row = 0, math.floor(sh / 5) do
        draw:AddLine({ left, top + row * 5 }, { left + sw, top + row * 5 }, u32(row % 2 == 0 and C.stripe or C.stripe_dark), 2)
    end
    draw:PopClipRect()
    draw:AddRect({ left, top }, { left + sw, top + sh }, u32(C.line), 4, 0, 1)
    M.Center(draw, left, top + (sh - line) / 2, sw, hints)
end

return M
