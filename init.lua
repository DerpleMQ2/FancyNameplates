local mq      = require('mq')
local ImGui   = require('ImGui')
local anp     = require('plugin.AnimatedNameplates')
local Globals = require('utils.globals')
local Ui      = require('utils.ui')

-- ImGui Variables
local openGUI = true
local debug   = false

local function LuaNameplatesUI()
    if mq.TLO.MacroQuest.GameState() == "CHARSELECT" then
        openGUI = false
        return
    end

    if openGUI then
        -- Animated AnimatedNameplates
        local font_size = 25
        ImGui.PushFont(nil, font_size)

        if mq.TLO.Target.ID() > 0 then
            local targetNameplatePos = anp.ProjectWorldCoordinatesToScreen(mq.TLO.Target.X(), mq.TLO.Target.Y(), mq.TLO.Target.Z() + mq.TLO.Target.Height())
            local targetName = mq.TLO.Target.CleanName() or "Unknown Target"
            local targetPctHPs = string.format("%d%%", mq.TLO.Target.PctHPs() or 0)

            local canvasSize = ImVec2(500, 50)
            local buffCount = mq.TLO.Target.CachedBuffCount()
            local assumedHeadOffset = ImVec2(0, 35 + (math.ceil(buffCount / 10) * (Ui.Settings.IconSize + Ui.Settings.Padding.y))) -- TODO: come up with better ways like using bones.

            local curPos = targetNameplatePos - canvasSize / 2 - assumedHeadOffset

            if debug then
                Ui.SetCursorPos(curPos)
                Ui.RenderNamePlateRect(canvasSize, Ui.ImVec4ToColor(Globals.Constants.Colors.LightGrey), 2, 0, true)
            end

            -- move down by padding amount so we can start rending objects
            Ui.SetCursorPos(curPos + Ui.Settings.Padding)


            for i = 1, buffCount do
                local buff = mq.TLO.Target.Buff(i)

                if buff() and buff.ID() > 0 then
                    Ui.DrawInspectableSpellIcon(buff.SpellIcon(), buff)
                    if i < buffCount and i % 10 ~= 0 then Ui.SameLine() end
                end
            end

            local textColor = IM_COL32(255, 255, 255, 255)
            local r, g, b, a = Ui.GetConColorBySpawn(mq.TLO.Target)
            local conColor = IM_COL32(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), math.floor(a * 255))
            curPos = Ui.GetCursorPos()
            local startXPos = curPos.x

            Ui.RenderNamePlateText(textColor, targetName)
            -- right justify this text by moving the  over by the width of the text minus the width of the name
            curPos.x = (curPos.x + canvasSize.x) - (ImGui.CalcTextSizeVec(targetPctHPs).x + Ui.Settings.Padding.x * 2)
            Ui.SetCursorPos(curPos)
            Ui.RenderNamePlateText(textColor, targetPctHPs)
            Ui.SetCursorPos(ImVec2(startXPos, Ui.GetCursorPos().y))
            Ui.RenderFancyHPBar("TargetHPBar", mq.TLO.Target.PctHPs() or 0, ImGui.GetTextLineHeight() * .75, canvasSize.x - Ui.Settings.Padding.x * 2, conColor, "")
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
