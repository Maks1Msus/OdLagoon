local Theme = require(script.Parent:WaitForChild("Theme"))
local Colors = Theme.Colors
local px = UDim2.fromOffset
local Hud = {}

function Hud.new(gui, config, onAction, onRebind)
    local panel = Theme.frame(gui, "AbilityBar", UDim2.new(1, -18, 1, -75), px(312, 103), Colors.Panel)
    panel.AnchorPoint = Vector2.one
    Theme.outline(panel)
    local player = game:GetService("Players").LocalPlayer
    local scale = Instance.new("UIScale", panel)
    local function resize()
        scale.Scale = math.clamp(math.min(gui.AbsoluteSize.Y/620,gui.AbsoluteSize.X/670),0.52,1)
    end
    gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
    resize()
    local buttons,shades = {},{}
    for i = 1, 4 do
        local slot = "Slot" .. i
        buttons[slot] = Theme.button(panel, slot, "", px(8 + (i - 1) * 75, 7), px(71, 33), function() onAction(slot) end)
        buttons[slot].TextSize = 11
        buttons[slot].TextWrapped = true
        shades[slot] = Theme.frame(buttons[slot], "Cooldown", px(0,0), UDim2.fromScale(1,0), Colors.Ink)
        shades[slot].BackgroundTransparency=0.46
        shades[slot].AnchorPoint=Vector2.new(0,1)
        shades[slot].Position=UDim2.fromScale(0,1)
    end
    buttons.MagicMode = Theme.button(panel, "Composer", "", px(8, 46), px(175, 24), function() onAction("MagicMode") end)
    buttons.MagicMode.TextSize = 13
    local settings = Theme.frame(panel, "Bindings", px(0, -402), px(312, 398), Colors.Panel)
    local composer = Theme.frame(panel, "Recipe", px(0, -210), px(312, 206), Colors.Panel)
    Theme.outline(settings)
    Theme.outline(composer)
    local keys = Theme.button(panel, "Controls", "Keys", px(190, 46), px(114, 24), function() onAction("Keys") end)
    keys.TextSize = 13
    local equip = Theme.button(gui, "Equip", "", UDim2.new(1,-184,1,-24), px(142,40), function() onAction("Weapon") end)
    equip.AnchorPoint=Vector2.one
    equip.TextSize=13
    Theme.outline(equip)
    local equipScale = Instance.new("UIScale", equip)
    local function placeEquip()
        local factor = math.clamp(gui.AbsoluteSize.X / 620, 0.45, 1)
        equipScale.Scale = factor
        equip.Position = UDim2.new(1, -184 * factor, 1, -24)
        panel.Position = UDim2.new(1, -18 * factor, 1, -34 - 40 * factor)
    end
    gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeEquip)
    placeEquip()
    local track = Theme.frame(panel, "Gate", px(8, 78), px(296, 18), Colors.Surface)
    local forecast = Theme.frame(track,"Forecast",px(0,0), UDim2.fromScale(0,1),Colors.Accent)
    forecast.BackgroundTransparency=0.47
    local fill = Theme.frame(track, "Wear", px(0, 0), UDim2.fromScale(0,1), Colors.Mana)
    for i=1,19 do
        Theme.frame(track,"Tick",UDim2.fromScale(i/20,0),UDim2.new(0,1,1,0),Colors.Panel)
    end
    local label = Theme.label(track, "Value", "", px(5,0), px(286,18), 11)
    label.ZIndex = fill.ZIndex + 1

    local name = Theme.label(composer, "Name", "", px(8, 5), px(294, 24), 14)
    local estimate = Theme.label(composer, "Estimate", "", px(8, 30), px(294, 24), 13)
    local formActions = { "Fire", "Wind", "Projectile", "Forward", "Area", "Self" }
    for i, action in ipairs(formActions) do
        local column, row = (i-1)%2, math.floor((i-1)/2)
        buttons[action] = Theme.button(composer, action, "", px(8 + 150*column, 60 + row*34), px(145, 29),
            function() onAction(action) end)
        buttons[action].TextSize = 13
    end
    buttons.CastMagic = Theme.button(composer, "Cast", "", px(8, 166), px(188, 32), function() onAction("CastMagic") end)
    Theme.button(composer, "Clear", "Clear", px(202, 166), px(101, 32), function() onAction("Clear") end)
    local bindingButtons = {}
    for i, action in ipairs(config.ActionOrder) do
        local column, row = (i-1)%2, math.floor((i-1)/2)
        bindingButtons[action] = Theme.button(settings, action, "", px(8 + column*150, 7 + row*32), px(145, 28),
            function() onRebind(action) end)
        bindingButtons[action].TextSize = 12
    end
    local options = {"Shake","Hitstop","VFX","MixCombat","MixAmbience","MixUI"}
    local names = {"Camera","Hitstop","Effects","Combat","Ambience","Interface"}
    for i,attr in options do
        local btn
        local function update()
            local value=player:GetAttribute(attr) or 1
            btn.Text=names[i].."   "..math.round(value*100).."%"
        end
        btn=Theme.button(settings,attr,"",px(8+(i-1)%2*150,297+math.floor((i-1)/2)*32),px(145,28),function()
            local value=player:GetAttribute(attr) or 1
            player:SetAttribute(attr,value==0 and 1 or value-0.5)
            update()
        end)
        btn.TextSize=12
        update()
    end
    local glyph={Fire="◆",Wind="≈",Area="◎",Projectile="→",Forward="»",Self="◇"}
    local status = Theme.label(panel, "Feedback", "", px(0,-27), px(312,25), 13)
    status.TextColor3 = Colors.Accent
    local digits = { MouseButton1="M1", MouseButton3="M3", One="1", Two="2", Three="3", Four="4", Five="5", Six="6", Seven="7", Eight="8", Nine="9", Zero="0" }
    local previousWear
    return function(view)
        panel.Visible = not view.Hidden
        equip.Visible = not view.Hidden and not view.Settings
        settings.Visible = view.Settings
        composer.Visible = view.Compose and not view.Settings
        local bindings = view.Bindings
        local function key(action) return digits[bindings[action]] or bindings[action] end
        for action, button in pairs(bindingButtons) do
            button.Text = action .. "   " .. (view.Binding == action and "Press key…" or key(action))
        end
        local ratio = math.clamp(view.Wear / view.MaxWear, 0, 1)
        if ratio ~= previousWear then
            previousWear = ratio
            game:GetService("TweenService"):Create(fill, TweenInfo.new(0.13), {Size=UDim2.fromScale(ratio, 1)}):Play()
        end
        forecast.Size = UDim2.fromScale(math.clamp(view.Projected/view.MaxWear,0,1),1)
        forecast.BackgroundColor3 = view.Risk and Colors.Error or Colors.Accent
        fill.BackgroundColor3 = ratio<0.6 and Colors.Mana:Lerp(Colors.Accent,ratio/0.6)
            or Colors.Accent:Lerp(Colors.Health,(ratio-0.6)/0.4)
        local char=player.Character
        local now=workspace:GetServerTimeNow()
        local cooling=char and view.Wear>0 and now>=(char:GetAttribute("GateCoolingAt") or math.huge)
        local state=view.Overloaded and "OVERLOAD" or cooling and "COOLING" or ratio>=0.8 and "CRITICAL" or "GATE"
        if view.Overloaded and char then
            local waitTime = math.ceil((char:GetAttribute("GateUnlockAt") or 0) - now)
            if waitTime > 0 then state ..= "  "..waitTime.."s" end
        end
        label.Text=state.."    "..math.ceil(view.Wear).." / "..view.MaxWear
            ..(view.Projected>view.Wear and ("    → "..math.ceil(view.Projected)) or "")
        local equipped=char and char:FindFirstChildOfClass("Tool")
        equip.Text=(equipped and "Sheathe" or "Draw sword").."  ["..key("Weapon").."]"
        keys.Text="Settings"
        for i = 1, 4 do
            local action = "Slot"..i
            local entry = view.Slots[action]
            shades[action].Size = UDim2.fromScale(1,entry and entry.Fraction or 0)
            buttons[action].Text = key(action).."   "..(entry and (entry.Ready and "Uppercut" or entry.Label) or "·")
            Theme.setButtonEnabled(buttons[action], entry ~= nil and entry.Ready)
        end
        buttons.MagicMode.Text = (view.Compose and "Close magic" or "Compose magic") .. "   [" .. key("MagicMode") .. "]"
        name.Text = view.Name
        estimate.Text = view.Estimate
        estimate.TextColor3 = view.Risk and Colors.Error or Colors.Muted
        for _, action in ipairs(formActions) do
            buttons[action].Text = key(action).."  "..glyph[action].."  "..action..(action==view.Element and " ×"..view.Intensity or "")
            Theme.setButtonEnabled(buttons[action], true, action == view.Element or action == view.Form)
        end
        buttons.CastMagic.Text = "Cast   [" .. key("CastMagic") .. "]"
        Theme.setButtonEnabled(buttons.CastMagic, view.CanCast, true)
        status.Position = px(0, settings.Visible and -429 or composer.Visible and -236 or -27)
        status.Text = view.Message
    end
end
return Hud
