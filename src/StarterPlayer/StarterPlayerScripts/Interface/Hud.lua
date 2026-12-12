local PostureUI = require(game:GetService("ReplicatedStorage").Shared.Config.PostureConfig).UI
local Theme = require(script.Parent:WaitForChild("Theme"))
local Colors = Theme.Colors
local px = UDim2.fromOffset
local Hud = {}

local function createMeter(parent, name, y, color)
    local track = Theme.frame(parent, name, px(0, y), px(232, 20), Colors.Surface)
    local ghost = Theme.frame(track, "Previous", px(0,0), UDim2.fromScale(0,1), Colors.Accent)
    ghost.BackgroundTransparency = 0.32
    local fill = Theme.frame(track, "Fill", px(0, 0), UDim2.fromScale(0, 1), color)
    local label = Theme.label(track, "Value", "", px(8, 0), px(216, 20), 12)
    label.TextColor3 = Colors.Text
    label.ZIndex = 2
    Theme.outline(track)

    return function(current, maximum)
        local ratio = maximum > 0 and math.clamp(current / maximum, 0, 1) or 0
        if name == "Posture" then
            fill.BackgroundColor3 = ratio >= PostureUI.CriticalThreshold and Colors.Health
                or ratio >= PostureUI.HighThreshold and Color3.fromRGB(239, 165, 68) or color
        end
        local size = UDim2.fromScale(ratio, 1)
        local tween = game:GetService("TweenService")
        if name == "Health" and ratio < fill.Size.X.Scale then
            ghost.Size = fill.Size
            tween:Create(ghost, TweenInfo.new(0.52, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.14), {Size=size}):Play()
        else
            tween:Create(ghost, TweenInfo.new(0.1), {Size=size}):Play()
        end
        tween:Create(fill, TweenInfo.new(0.14), {Size=size}):Play()
        label.Text = maximum > 0 and string.format("%s   %d / %d",
            name == "Posture" and ratio >= 0.85 and "BREAK RISK" or name, math.round(current), math.round(maximum)) or name .. "   —"
    end
end

function Hud.new(parent, toggle)
    local status = Theme.frame(parent, "Vitals", UDim2.new(0, 24, 1, -24), px(232, 68))
    status.AnchorPoint = Vector2.new(0, 1)

    local button = Theme.button(parent, "OpenCharacter", "Character  [B]",
        UDim2.new(1, -24, 1, -24), px(152, 40), toggle)
    button.AnchorPoint = Vector2.one
    Theme.outline(button)
    local meters = Instance.new("UIScale", status)
    local actions = Instance.new("UIScale", button)
    local function layout()
        local scale = math.clamp(parent.AbsoluteSize.X / 620, 0.45, 1)
        meters.Scale, actions.Scale = scale, scale
        button.Position = UDim2.new(1, -24 * scale, 1, -24)
        status.Position = UDim2.new(0, 24 * scale, 1, -24)
    end
    parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
    layout()

    local tag = Theme.label(status, "Combat", "", px(1,-23), px(232,20),12)
    tag.TextColor3 = Colors.Accent
    local player = game:GetService("Players").LocalPlayer
    local runService = game:GetService("RunService")
    local elapsed = 0
    local watch = runService.Heartbeat:Connect(function(dt)
        elapsed += dt
        if elapsed < 0.12 then return end
        elapsed = 0
        local c = player.Character
        local now = workspace:GetServerTimeNow()
        local remaining = c and (c:GetAttribute("CombatUntil") or 0) - now or 0
        local evade = c and now - (c:GetAttribute("EvadedAt") or 0) < 0.45
        tag.Text = evade and "◇   EVADED" or remaining > 0 and ("◆   IN COMBAT   "..math.ceil(remaining).."s") or ""
    end)
    status.Destroying:Connect(function() watch:Disconnect() end)
    local shared = game:GetService("ReplicatedStorage").Shared
    if runService:IsStudio() and require(shared.Config.CombatConfig).DebugHitboxes then
        local attrs = require(shared.Config.CombatVFXConfig).Attributes
        local player = game:GetService("Players").LocalPlayer
        local debugLabel = Theme.label(status, "HeavyDebug", "", px(0, -24), px(310, 20), 12)
        local connection = runService.Heartbeat:Connect(function()
            local character = player.Character
            debugLabel.Visible = character ~= nil and character:GetAttribute(attrs.MoveId) == "Heavy"
            if debugLabel.Visible then
                local now = workspace:GetServerTimeNow()
                local starts = character:GetAttribute(attrs.ArmorStartsAt)
                local ends = character:GetAttribute(attrs.ArmorEndsAt)
                local armor = starts and ends and now >= starts and now < ends
                debugLabel.Text = "Heavy  " .. (character:GetAttribute(attrs.Phase) or "")
                    .. (armor and "   Super Armor" or "")
            end
        end)
        status.Destroying:Connect(function() connection:Disconnect() end)
    end

    return {
        Status = status,
        OpenButton = button,
        Health = createMeter(status, "Health", 0, Colors.Health),
        Posture = createMeter(status, "Posture", 24, Colors.Accent),
        Mana = createMeter(status, "Mana", 48, Colors.Mana),
    }
end

return Hud
