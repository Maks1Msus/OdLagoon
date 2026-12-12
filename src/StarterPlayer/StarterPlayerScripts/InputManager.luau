local player = game:GetService("Players").LocalPlayer
local Config = require(game:GetService("ReplicatedStorage").Shared.Config.AbilityConfig)
local Input = { Keys = table.clone(Config.Bindings), Changed = Instance.new("BindableEvent") }
function Input.Update(bindings)
    local old = Input.Keys.Block
    Input.Keys = Config.Normalize(bindings)
    if old ~= Input.Keys.Block then Input.Changed:Fire() end
end
function Input.Matches(event, action)
    local key = Input.Keys[action]
    return event.KeyCode.Name == key or event.UserInputType.Name == key
        or (action == "Heavy" and key == "R" and event.UserInputType.Name == "MouseButton3"
            and not table.find({Input.Keys.Light, Input.Keys.Block, Input.Keys.Dash, Input.Keys.Weapon}, "MouseButton3"))
end
function Input.Locked()
    return player:GetAttribute("OudLagoonMenuOpen") or player:GetAttribute("ControlSettings")
        or game:GetService("UserInputService"):GetFocusedTextBox() ~= nil
end
return Input
