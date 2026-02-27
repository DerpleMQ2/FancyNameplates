local mq      = require('mq')
local ImGui   = require('ImGui')
local anp     = require('plugin.AnimatedNameplates')
local Globals = require('utils.globals')
local Math    = require('utils.math')
local ImAnim  = require('ImAnim')



Ui              = {}

Ui.TempSettings = {
    ProgBarTrendState     = {},
    ProgBarAnimState      = {},
    TogglePulseState      = {},
    TooltipAnimationState = {
        was_hovered = -1,
        tooltip_time = 0.0,
    },
    MarqueeScrollX        = {},
}

function Ui.GetDeltaTime()
    local dt = ImGui.GetIO().DeltaTime
    if dt <= 0 then dt = 1.0 / 60.0 end
    if dt > 0.1 then dt = 0.1 end
    return dt
end

-- ImGui Variables
local openGUI = true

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

local function RenderAnimatedPercentage(id, barPct, height, colLow, colMid, colHigh, label, posOverride)
    local targetPct = Math.Clamp(tonumber(barPct) or 0, 0, 100)
    local availX = ImGui.GetContentRegionAvailVec().x
    local width = math.max(1, tonumber(availX) or 1)
    local barHeight = height or 16
    local now = Globals.GetTimeSeconds()
    local drawList = posOverride ~= nil and ImGui.GetForegroundDrawList() or ImGui.GetWindowDrawList()

    local pct = targetPct
    local animState = Ui.TempSettings.ProgBarAnimState[id]

    if not animState then
        -- First render: initialize with current target
        animState = { lastTarget = targetPct, }
        Ui.TempSettings.ProgBarAnimState[id] = animState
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

    local trend = Ui.TempSettings.ProgBarTrendState[id]
    if not trend then
        trend = { lastPct = pct, direction = 1, }
        Ui.TempSettings.ProgBarTrendState[id] = trend
    else
        -- Use a tiny dead-zone to avoid noisy direction flips from rounding jitter.
        if targetPct < (trend.lastPct - 0.05) then
            trend.direction = -1
        elseif targetPct > (trend.lastPct + 0.05) then
            trend.direction = 1
        end
        trend.lastPct = pct
    end

    -- clean this up later.
    if posOverride == nil then
        ImGui.InvisibleButton(id, width, barHeight)
    end

    local minX, minY = 0, 0
    local maxX, maxY = 0, 0

    if posOverride then
        minX, minY = math.floor(posOverride.min.x), math.floor(posOverride.min.y)
        maxX, maxY = math.floor(posOverride.max.x), math.floor(posOverride.max.y)
    else
        minX, minY = ImGui.GetItemRectMin()
        maxX, maxY = ImGui.GetItemRectMax()
    end
    local barW = maxX - minX
    local barH = maxY - minY
    local barRounding = 3.0

    -- Background shell
    local bgTop = IM_COL32(28, 30, 41, 247)
    local bgBottom = IM_COL32(10, 13, 20, 247)
    drawList:AddRectFilledMultiColor(
        ImVec2(minX, minY),
        ImVec2(maxX, maxY),
        bgTop, bgTop, bgBottom, bgBottom
    )
    drawList:AddRectFilled(
        ImVec2(minX + 1, minY + 1),
        ImVec2(maxX - 1, minY + math.max(2, barH * 0.35)),
        IM_COL32(255, 255, 255, 14),
        2.0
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
        local fillRounding = math.min(barRounding, barH * 0.5, fillWidth * 0.5)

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
        local a = reached and 0.14 or 0.07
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
        IM_COL32(255, 255, 255, 71),
        3.0,
        0,
        1.0
    )

    local text = label or string.format('%d%%', math.floor(pct + 0.5))
    local textW = ImGui.CalcTextSize(text)
    local textX = minX + ((maxX - minX - textW) * 0.5)
    local textY = minY + ((barH - ImGui.GetTextLineHeight()) * 0.5)
    drawList:AddText(ImVec2(textX + 1, textY + 1), IM_COL32(0, 0, 0, 230), text)
    drawList:AddText(ImVec2(textX, textY), IM_COL32(255, 255, 255, 255), text)

    return posOverride and false or ImGui.IsItemClicked()
end

-- Draw a horizontal gradient HP bar using ImDrawList:AddRectFilledMultiColor.
local function RenderFancyHPBar(id, hpPct, height, burning, posOverride)
    local now = Globals.GetTimeSeconds()
    local drawList = posOverride ~= nil and ImGui.GetForegroundDrawList() or ImGui.GetWindowDrawList()

    local hpLow = Globals.Constants.Colors.HPLowColor
    local hpMid = Globals.Constants.Colors.HPMidColor
    local hpHigh = Globals.Constants.Colors.HPHighColor

    local clicked = RenderAnimatedPercentage(id, hpPct, height, hpLow, hpMid, hpHigh, nil, posOverride)

    local minX, minY = ImGui.GetItemRectMin()
    local maxX, maxY = ImGui.GetItemRectMax()

    -- burn pulse
    if burning == true then
        local pulse = 0.5 + 0.5 * math.sin(now * 10.0)
        local glowA = (0.14 + (0.22 * pulse))
        drawList:AddRect(
            ImVec2(minX - 1, minY - 1),
            ImVec2(maxX + 1, maxY + 1),
            IM_COL32(255, 51, 51, glowA * 255),
            3.0,
            0,
            2.2
        )
    end

    return clicked
end

local function LuaNameplatesUI()
    if mq.TLO.MacroQuest.GameState() == "CHARSELECT" then
        openGUI = false
        return
    end

    if openGUI then
        -- Animated AnimatedNameplates
        local base_dist = 100
        local min_scale = 50
        local dist = mq.TLO.Target.Distance() or 1
        local scale = math.max(base_dist / math.max(dist, 1), min_scale) / 100

        local font_size = math.floor(40 * scale)
        ImGui.PushFont(nil, font_size)

        if mq.TLO.Target.ID() > 0 then
            local targetNameplatePos = anp.ProjectWorldCoordinatesToScreen(mq.TLO.Target.X(), mq.TLO.Target.Y(), mq.TLO.Target.Z() + mq.TLO.Target.Height())
            local draw_list = ImGui.GetForegroundDrawList()
            local targetName = mq.TLO.Target.CleanName() or "Unknown Target"
            local targetNameSize = ImGui.CalcTextSizeVec(targetName)

            local r, g, b, a = Ui.GetConColorBySpawn(mq.TLO.Target)
            local nameplateColor = IM_COL32(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), math.floor(a * 255))
            local padding = ImVec2(8 * scale, 4 * scale)
            local hpBarHeight = math.floor(15 * scale)
            local hpBarWidth = math.floor(400 * scale)
            local min_bar_rect = ImVec2(targetNameplatePos.x - hpBarWidth / 2, targetNameplatePos.y - hpBarHeight)
            local max_bar_rect = ImVec2(targetNameplatePos.x + hpBarWidth / 2, targetNameplatePos.y)
            local min = ImVec2(targetNameplatePos.x - targetNameSize.x / 2, min_bar_rect.y - targetNameSize.y - padding.y * 2 - hpBarHeight)
            local max = ImVec2(targetNameplatePos.x + targetNameSize.x / 2, max_bar_rect.y + padding.y)
            local min_rect = ImVec2(math.min(min_bar_rect.x, min.x) - padding.x, min.y - padding.y * 2)
            local max_rect = ImVec2(math.max(max_bar_rect.x, max.x) + padding.x, max.y + padding.y * 2)

            draw_list:AddText(min, nameplateColor, targetName)
            draw_list:AddRect(min_rect, max_rect, nameplateColor, 3.0, 0, 2.0)
            RenderFancyHPBar("TargetHPBar", mq.TLO.Target.PctHPs() or 0, hpBarHeight, false, { min = min_bar_rect, max = max_bar_rect, })
        end

        ImGui.PopFont()
    end
end

mq.bind("/lnp", function(...)
    printf("arg: %s", table.concat({ ..., }, ", "))
end)

mq.imgui.init('LuaNameplates', LuaNameplatesUI)

while openGUI do
    mq.doevents()
    mq.delay(10)
end
