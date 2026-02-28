local mq            = require('mq')
local Globals       = require('utils.globals')
local Math          = require('utils.math')
local ImAnim        = require('ImAnim')
local animSpellGems = mq.FindTextureAnimation('A_SpellGems')

Ui                  = {}

Ui.Settings         = {
    Padding               = ImVec2(8, 4),
    CursorPos             = ImVec2(0, 0),
    LastCursorLinePos     = ImVec2(0, 0),
    IconSize              = 40,
    LineStartXPos         = 0,
    BarRounding           = 6.0,
    BarBorderThickness    = 2.5,
    ProgBarTrendState     = {},
    ProgBarAnimState      = {},
    TogglePulseState      = {},
    TooltipAnimationState = {
        was_hovered = -1,
        tooltip_time = 0.0,
    },
}

function Ui.SetCursorPos(pos)
    Ui.Settings.CursorPos = ImVec2(pos.x, pos.y)
    Ui.Settings.LastCursorLinePos = ImVec2(pos.x, pos.y)
    Ui.Settings.LineStartXPos = pos.x
end

function Ui.GetCursorPos()
    return ImVec2(Ui.Settings.CursorPos.x, Ui.Settings.CursorPos.y)
end

function Ui.MoveCursor(pos)
    pos = pos + Ui.Settings.Padding

    Ui.Settings.LastCursorLinePos.x = Ui.Settings.CursorPos.x + pos.x
    Ui.Settings.LastCursorLinePos.y = Ui.Settings.CursorPos.y

    -- assume we moved to a new line
    Ui.Settings.CursorPos.y = Ui.Settings.CursorPos.y + pos.y
    Ui.Settings.CursorPos.x = Ui.Settings.LineStartXPos
end

function Ui.SameLine()
    -- roll back the y position but move x over
    Ui.Settings.CursorPos = ImVec2(Ui.Settings.LastCursorLinePos.x, Ui.Settings.LastCursorLinePos.y)
end

function Ui.GetDeltaTime()
    local dt = ImGui.GetIO().DeltaTime
    if dt <= 0 then dt = 1.0 / 60.0 end
    if dt > 0.1 then dt = 0.1 end
    return dt
end

function Ui.ImVec4ToColor(vec)
    return IM_COL32(math.floor(vec.x * 255), math.floor(vec.y * 255), math.floor(vec.z * 255), math.floor(vec.w * 255))
end

--- Get the con color based on the provided color value.
--- @param color string The color value to determine the con color.
--- @return number, number, number, number The corresponding con color in RGBA format
function Ui.GetConColor(color)
    if color then
        if color:lower() == "dead" then
            return 0.4, 0.4, 0.4, 0.8
        end

        if color:lower() == "grey" then
            return 0.6, 0.6, 0.6, 0.8
        end

        if color:lower() == "green" then
            return 0.02, 0.8, 0.2, 0.8
        end

        if color:lower() == "light blue" then
            return 0.02, 0.8, 1.0, 0.8
        end

        if color:lower() == "blue" then
            return 0.02, 0.4, 1.0, 1.0
        end

        if color:lower() == "yellow" then
            return 0.8, 0.8, 0.02, 0.8
        end

        if color:lower() == "red" then
            return 0.8, 0.2, 0.2, 0.8
        end
    end

    return 1.0, 1.0, 1.0, 1.0
end

--- @param spawn MQSpawn The spawn object for which to determine the con color.
--- @return number, number, number, number The con color associated with the given spawn in RGBA format.
function Ui.GetConColorBySpawn(spawn)
    if not spawn or not spawn or spawn.Dead() then return Ui.GetConColor("Dead") end

    return Ui.GetConColor(spawn.ConColor())
end

function Ui.RenderAnimatedPercentage(id, barPct, height, width, colLow, colMid, colHigh, colHighlight, label)
    local targetPct = Math.Clamp(tonumber(barPct) or 0, 0, 100)
    local now = Globals.GetTimeSeconds()
    local drawList = ImGui.GetForegroundDrawList()

    local pct = targetPct
    local animState = Ui.Settings.ProgBarAnimState[id]

    if not animState then
        -- First render: initialize with current target
        animState = { lastTarget = targetPct, }
        Ui.Settings.ProgBarAnimState[id] = animState
    end

    -- Detect HP changes and update animation target
    if targetPct ~= animState.lastTarget then
        animState.lastTarget = targetPct
    end

    -- Tween the displayed HP value using ImAnim
    -- Using OutCubic for a smooth deceleration as it approaches target
    local easeDesc = ImAnim.EasePreset(IamEaseType.OutCubic)
    pct = ImAnim.TweenFloat(
        ImHashStr(id),               -- unique id for this bar
        ImHashStr(id .. "_channel"), -- channel for HP value
        targetPct,                   -- target value
        0.25,                        -- duration (seconds) - snappy but smooth
        easeDesc,                    -- easing function
        IamPolicy.Crossfade,         -- policy for target changes
        Ui.GetDeltaTime(),           -- delta time
        targetPct                    -- initial value
    )

    local fraction = pct / 100

    local trend = Ui.Settings.ProgBarTrendState[id]
    if not trend then
        trend = { lastPct = pct, direction = 1, }
        Ui.Settings.ProgBarTrendState[id] = trend
    else
        -- Use a tiny dead-zone to avoid noisy direction flips from rounding jitter.
        if targetPct < (trend.lastPct - 0.05) then
            trend.direction = -1
        elseif targetPct > (trend.lastPct + 0.05) then
            trend.direction = 1
        end
        trend.lastPct = pct
    end

    local minX, minY = 0, 0
    local maxX, maxY = 0, 0

    local curPos = Ui.GetCursorPos()
    minX, minY = curPos.x, curPos.y
    maxX, maxY = curPos.x + width, curPos.y + height

    local barW = maxX - minX
    local barH = maxY - minY


    -- Background shell
    local bgTop = IM_COL32(28, 30, 41, 247)
    local bgBottom = IM_COL32(10, 13, 20, 247)

    drawList:AddRectFilledMultiColor(
        ImVec2(minX + 1, minY + 1),
        ImVec2(maxX - 1, maxY - 1),
        bgTop, bgTop, bgBottom, bgBottom
    )
    drawList:AddRectFilled(
        ImVec2(minX + 1, minY + 1),
        ImVec2(maxX - 1, minY + math.max(2, barH * 0.35)),
        IM_COL32(255, 255, 255, 14),
        Ui.Settings.BarRounding
    )

    local fillWidth = barW * fraction

    if fillWidth > 0 then
        -- Red -> amber -> green edge color based on current HP
        local edge
        if fraction < 0.5 then
            edge = Math.ColorLerp(colLow, colMid, fraction / 0.5)
        else
            edge = Math.ColorLerp(colMid, colHigh, (fraction - 0.5) / 0.5)
        end

        local topLeft = ImGui.GetColorU32(colLow)
        local topRight = ImGui.GetColorU32(edge)
        local bottomLeft = ImGui.GetColorU32(colLow)
        local bottomRight = ImGui.GetColorU32(edge)
        local fillMaxX = minX + fillWidth
        local fillRounding = math.min(Ui.Settings.BarRounding, barH * 0.5, fillWidth * 0.5)

        -- Rounded base keeps the visible HP shape aligned with the rounded container.
        local baseFillColor = Ui.ImVec4ToColor(colLow)
        IM_COL32(
            math.floor((colLow.x + edge.x) * 128),
            math.floor((colLow.y + edge.y) * 128),
            math.floor((colLow.z + edge.z) * 128),
            244
        )

        drawList:AddRectFilled(
            ImVec2(minX, minY),
            ImVec2(fillMaxX, maxY),
            baseFillColor,
            fillRounding
        )

        -- Keep square-corner gradient layers slightly inset so rounded corners remain clean.
        local innerMinX = minX + 1
        local innerMaxX = fillMaxX - 1
        local innerMinY = minY + 1
        local innerMaxY = maxY - 1

        if innerMaxX > innerMinX and innerMaxY > innerMinY then
            drawList:AddRectFilledMultiColor(
                ImVec2(innerMinX, innerMinY),
                ImVec2(innerMaxX, innerMaxY),
                topLeft, topRight, bottomRight, bottomLeft
            )

            -- Gloss strip on top of the filled area.
            local glossMaxY = math.min(innerMaxY, minY + math.max(2, barH * 0.45))
            if glossMaxY > innerMinY then
                drawList:AddRectFilledMultiColor(
                    ImVec2(innerMinX, innerMinY),
                    ImVec2(innerMaxX, glossMaxY),
                    IM_COL32(255, 255, 255, 14),
                    IM_COL32(255, 255, 255, 8),
                    IM_COL32(255, 255, 255, 2),
                    IM_COL32(255, 255, 255, 8)
                )
            end
        end

        -- Animated sheen sweep (subtle).
        if fillWidth > 12 then
            -- When HP is animating, sheen sweeps in direction of change
            -- Otherwise, continuous gentle sweep
            local isAnimating = math.abs(targetPct - pct) > 0.5
            local sweepSpeed = isAnimating and 1.2 or 0.65
            local sweepBase = (now * sweepSpeed) % 1
            local sweep = (isAnimating or trend.direction < 0) and (1.0 - sweepBase) or sweepBase
            local sheenCenter = minX + (fillWidth * sweep)
            local sheenHalf = math.min(16, fillWidth * 0.22)
            local sheenLeft = math.max(minX + 1, sheenCenter - sheenHalf)
            local sheenRight = math.min(fillMaxX - 1, sheenCenter + sheenHalf)
            if sheenRight > sheenLeft then
                local sheenMid = (sheenLeft + sheenRight) * 0.5
                -- Brighter sheen during HP animation
                local sheenAlpha = isAnimating and 0.25 or 0.18
                drawList:AddRectFilledMultiColor(
                    ImVec2(sheenLeft, minY),
                    ImVec2(sheenMid, maxY),
                    IM_COL32(255, 255, 255, 0),
                    IM_COL32(255, 255, 255, math.floor(sheenAlpha * 255)),
                    IM_COL32(255, 255, 255, math.floor((sheenAlpha * 0.55) * 255)),
                    IM_COL32(255, 255, 255, 0)
                )
                drawList:AddRectFilledMultiColor(
                    ImVec2(sheenMid, minY),
                    ImVec2(sheenRight, maxY),
                    IM_COL32(255, 255, 255, math.floor(sheenAlpha * 255)),
                    IM_COL32(255, 255, 255, 0),
                    IM_COL32(255, 255, 255, 0),
                    IM_COL32(255, 255, 255, math.floor((sheenAlpha * 0.55) * 255))
                )
            end
        end
    end

    -- Segment ticks (10% each).
    for i = 1, 9 do
        local tx = minX + (barW * (i / 10))
        local reached = tx <= (minX + fillWidth)
        local a = reached and 0.64 or 0.34
        drawList:AddLine(
            ImVec2(tx, minY + 1),
            ImVec2(tx, maxY - 1),
            IM_COL32(255, 255, 255, math.floor(a * 255)),
            1.0
        )
    end

    drawList:AddRect(
        ImVec2(minX, minY),
        ImVec2(maxX, maxY),
        colHighlight, --IM_COL32(255, 255, 255, 180),
        Ui.Settings.BarRounding,
        0,
        Ui.Settings.BarBorderThickness
    )

    local text = label or string.format('%d%%', math.floor(pct + 0.5))
    local textW = ImGui.CalcTextSize(text)
    local textX = minX + ((maxX - minX - textW) * 0.5)
    local textY = minY + ((barH - ImGui.GetTextLineHeight()) * 0.5)
    drawList:AddText(ImVec2(textX + 1, textY + 1), IM_COL32(0, 0, 0, 230), text)
    drawList:AddText(ImVec2(textX, textY), IM_COL32(255, 255, 255, 255), text)
end

-- Draw a horizontal gradient HP bar using ImDrawList:AddRectFilledMultiColor.
function Ui.RenderFancyHPBar(id, hpPct, height, width, hpHighlight, label)
    local hpLow = Globals.Constants.Colors.HPLowColor
    local hpMid = Globals.Constants.Colors.HPMidColor
    local hpHigh = Globals.Constants.Colors.HPHighColor

    Ui.RenderAnimatedPercentage(id, hpPct, height, width, hpLow, hpMid, hpHigh, hpHighlight, label)
end

function Ui.RenderNamePlateText(color, text)
    local size = ImGui.CalcTextSizeVec(text)
    local draw_list = ImGui.GetForegroundDrawList()
    draw_list:AddText(Ui.Settings.CursorPos, color, text)

    Ui.MoveCursor(size)
end

function Ui.RenderNamePlateRect(size, color, rounding, thickness, filled)
    local draw_list = ImGui.GetForegroundDrawList()
    local max = Ui.Settings.CursorPos + size
    if filled then
        draw_list:AddRectFilled(Ui.Settings.CursorPos, max, color, rounding, 0)
    else
        draw_list:AddRect(Ui.Settings.CursorPos, max, color, rounding, 0, thickness)
    end

    Ui.MoveCursor(size)
end

--- Draws an inspectable spell icon.
---
--- @param iconID number The ID of the icon to be drawn.
--- @param spell MQSpell The spell data to be used for the icon.
function Ui.DrawInspectableSpellIcon(iconID, spell)
    local cursor = Ui.GetCursorPos()
    local draw_list = ImGui.GetForegroundDrawList()

    local max = cursor + ImVec2(Ui.Settings.IconSize, Ui.Settings.IconSize)


    animSpellGems:SetTextureCell(iconID or 0)

    local mouse = ImGui.GetIO().MousePos
    local hovered =
        mouse.x >= cursor.x and mouse.x <= max.x and
        mouse.y >= cursor.y and mouse.y <= max.y

    local clicked = hovered and ImGui.IsMouseClicked(0)

    draw_list:AddTextureAnimation(animSpellGems, cursor, ImVec2(Ui.Settings.IconSize, Ui.Settings.IconSize))

    if clicked then
        spell:Inspect()
    end


    Ui.MoveCursor(ImVec2(Ui.Settings.IconSize, Ui.Settings.IconSize))
end

return Ui
