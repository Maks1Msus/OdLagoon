local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Context = game:GetService("ContextActionService")
local Input = game:GetService("UserInputService")
local Run = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.AbilityConfig)
local Magic = require(Shared.Config.MagicConfig)
local Registry = require(Shared.Abilities.AbilityRegistry)
local Composer = require(Shared.Magic.SpellComposer)
local Hud = require(script.Parent:WaitForChild("Interface"):WaitForChild("AbilityHud"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local events = remotes:WaitForChild("Events")
local request = events:WaitForChild("AbilityRequest")
local magicRequest = events:WaitForChild("MagicRequest")
local player = Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Name, gui.ResetOnSpawn = "AbilityHUD", false
gui.Parent = player:WaitForChild("PlayerGui")

local Controls = require(script.Parent:WaitForChild("InputManager"))
local profile, element, form, binding, pendingCast
local bindings = table.clone(Config.Bindings)
local intensity, revision = 0, 0
local compose, settings = false, false
local message, messageUntil = "", 0
local render
local previousBackpack = StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Backpack)
StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
local reticle = Instance.new("ScreenGui")
reticle.Name,reticle.IgnoreGuiInset,reticle.ResetOnSpawn = "CastingAim",true,false
reticle.Enabled=false
reticle.Parent=player:WaitForChild("PlayerGui")
local dot=Instance.new("Frame")
dot.Size,dot.AnchorPoint,dot.Position=UDim2.fromOffset(5,5),Vector2.new(0.5,0.5),UDim2.fromScale(0.5,0.5)
dot.Rotation,dot.BackgroundColor3,dot.BorderSizePixel=45,Color3.fromRGB(255,235,189),0
dot.Parent=reticle
Instance.new("UIStroke",dot).Transparency=0.28

local function notify(text)
    message, messageUntil = tostring(text or ""), os.clock() + 1.65
end

local function recipe()
    return { Elements = element and { [element] = intensity } or {}, Form = form }
end

local function aim()
    local camera = workspace.CurrentCamera
    local c = player.Character
    local root = c and c:FindFirstChild("HumanoidRootPart")
    if not camera or not root then return nil end
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = { c }
    local center = camera.ViewportSize / 2
    local ray = camera:ViewportPointToRay(center.X, center.Y)
    local hit = workspace:Raycast(ray.Origin, ray.Direction * 180, params)
    local point = hit and hit.Position or ray.Origin + ray.Direction * 180
    local delta = point - (root.Position + Vector3.yAxis)
    return delta.Magnitude > 0.01 and delta.Unit or camera.CFrame.LookVector
end

local function action(id)
    if player:GetAttribute("OudLagoonMenuOpen") or Input:GetFocusedTextBox() then return end
    if id == "Keys" then settings = not settings; binding = nil
    elseif id == "MagicMode" then compose = not compose; settings = false; binding = nil
    elseif id == "Weapon" then events.InteractionRequest:FireServer("ToggleSword")
    elseif settings or not profile then return
    elseif Config.DefaultSlots[id] ~= nil then
        local direction=aim()
        if profile.Loadout.Abilities[id] ~= "" and direction then request:FireServer("Slot", id, direction)
        else notify("Empty ability slot") end
    elseif compose then
        if Magic.Elements[id] then
            intensity = element == id and math.min(intensity + 1, #Magic.Intensity) or 1
            element = id
            revision += 1
        elseif Magic.Forms[id] then
            form = id
            revision += 1
        elseif id == "Clear" then
            element, intensity, form = nil, 0, nil
            revision += 1
        elseif id == "CastMagic" and aim() then
            local spell, reason = Composer.Resolve(recipe(), Composer.Stats(profile))
            if spell and pendingCast and os.clock() < pendingCast.Expires then return end
            if spell then
                pendingCast = { RecipeId = spell.Id, Revision = revision, Expires = os.clock() + 2 }
                magicRequest:FireServer(recipe(), aim())
            else notify(reason) end
        end
    end
    render()
end

local draw = Hud.new(gui, Config, action, function(id)
    binding = id
    notify("Press a free key. Escape cancels.")
    render()
end)

render = function()
    reticle.Enabled = compose and not settings and not player:GetAttribute("OudLagoonMenuOpen")
    if player:GetAttribute("SpellAiming") ~= reticle.Enabled then player:SetAttribute("SpellAiming", reticle.Enabled) end
    if player:GetAttribute("ControlSettings") ~= settings then player:SetAttribute("ControlSettings", settings) end
    local c = player.Character
    local wear = c and c:GetAttribute("GateWear") or 0
    local overloaded = c and c:GetAttribute("GateOverloaded")
    local spell = element and form and Composer.Resolve(recipe(), Composer.Stats(profile))
    local slots = {}
    for slot, abilityId in pairs(profile and profile.Loadout.Abilities or Config.DefaultSlots) do
        local definition = Registry[abilityId]
        if definition then
            local remaining = math.ceil((c and c:GetAttribute("Cooldown_"..abilityId) or 0) - workspace:GetServerTimeNow())
            slots[slot] = { Label = remaining > 0 and remaining.."s" or definition.Name, Ready = remaining <= 0, Fraction = math.clamp(((c and c:GetAttribute("Cooldown_"..abilityId) or 0) - workspace:GetServerTimeNow()) / definition.Cooldown, 0, 1) }
        end
    end
    local projected = wear + (spell and spell.GateWear or 0)
    draw({ Hidden = player:GetAttribute("OudLagoonMenuOpen"), Settings = settings, Compose = compose,
        Binding = binding, Bindings = bindings, Wear = wear, MaxWear = Magic.Gate.Max, Overloaded = overloaded,
        Projected = projected, Intensity = intensity, Slots = slots, Element = element, Form = form, Name = spell and spell.Name or
            ((element and element.." ×"..intensity or "Choose an element") .. "  ·  " .. (form or "Choose a form")),
        Estimate = spell and string.format("Mana %d   ·   Gate %d → %d%s", spell.ManaCost, wear, projected,
            projected >= Magic.Gate.Max and "  OVERLOAD" or "") or "",
        Risk = projected >= Magic.Gate.Max, CanCast = spell ~= nil and not overloaded
            and (player:GetAttribute("Mana") or 0) >= (spell and spell.ManaCost or 0),
        Message = os.clock() < messageUntil and message or (c and c:GetAttribute("AbilityPhase") or ""),
    })
end

local function bindKeys()
    for _, id in ipairs(Config.ActionOrder) do
        local name = "OudAbility_"..id
        Context:UnbindAction(name)
        if Config.CombatKeys[id] then continue end
        Context:BindActionAtPriority(name, function(_, state)
            if settings or binding or player:GetAttribute("OudLagoonMenuOpen") or Input:GetFocusedTextBox() then
                return Enum.ContextActionResult.Pass
            end
            if id ~= "MagicMode" and Config.DefaultSlots[id] == nil and not compose then
                return Enum.ContextActionResult.Pass
            end
            if state == Enum.UserInputState.Begin then action(id) end
            return Enum.ContextActionResult.Sink
        end, false, Enum.ContextActionPriority.High.Value + 1, Enum.KeyCode[bindings[id]])
    end
end

Input.InputBegan:Connect(function(input)
    if not binding or Input:GetFocusedTextBox() then return end
    local key = input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name or input.UserInputType.Name
    if key ~= "MouseButton1" and key ~= "MouseButton3" and input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    local id = binding
    binding = nil
    if key ~= "Escape" then
        if Config.CanBind(bindings, id, key) then request:FireServer("Bind", id, key)
        else notify("Key reserved or already assigned") end
    end
    render()
end)

local function onProfile(snapshot)
    if not snapshot or not snapshot.Loadout or (profile and snapshot.Revision < profile.Revision) then return end
    profile, bindings = snapshot, Config.Normalize(snapshot.Loadout.Bindings)
    Controls.Update(bindings)
    bindKeys()
    render()
end
events:WaitForChild("ProfileUpdated").OnClientEvent:Connect(onProfile)
events:WaitForChild("AbilityResult").OnClientEvent:Connect(function(c, kind, text, id, abilityId)
    if c ~= player.Character then return end
    if kind == "Started" and pendingCast and abilityId == pendingCast.RecipeId then
        pendingCast.CastId = id
    elseif kind == "Released" and pendingCast and pendingCast.CastId == id then
        if pendingCast.Revision == revision then element, form, intensity = nil, nil, 0 end
        pendingCast = nil
    elseif kind == "Interrupted" and pendingCast and pendingCast.CastId == id then
        pendingCast = nil
    elseif kind == "Error" and pendingCast and not pendingCast.CastId then
        pendingCast = nil
    end
    notify(text)
    render()
end)
player.CharacterAdded:Connect(function()
    StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
    compose, settings, binding, element, form, intensity, pendingCast = false, false, nil, nil, nil, 0, nil
end)
player:GetAttributeChangedSignal("OudLagoonMenuOpen"):Connect(function()
    if player:GetAttribute("OudLagoonMenuOpen") then binding = nil; settings = false end
    render()
end)
events:WaitForChild("CombatStateChanged").OnClientEvent:Connect(function(payload)
    if payload.Character ~= player.Character then return end
    if payload.RejectedMove and payload.State ~= "Attacking" then
        notify(payload.State == "Idle" and "Attack on cooldown" or "Action locked · "..payload.State)
    elseif payload.DashReply and payload.DashReply.Reason then
        notify("Dash · "..payload.DashReply.Reason)
    end
end)
events:WaitForChild("CombatVFX").OnClientEvent:Connect(function(d)
    if d.Target == player.Character and d.Result then
        local move=(d.MoveId or "Impact"):gsub(":(%d+):", " ×%1 ")
        notify(d.Result == "Hit" and string.format("%s   −%d HP",move,math.round(d.Damage or 0)) or d.Result)
    end
end)
local elapsed = 0
Run.Heartbeat:Connect(function(dt)
    elapsed += dt
    if elapsed < 0.12 then return end
    elapsed = 0
    local c = player.Character
    if c and c:GetAttribute("AbilityPhase") == "Startup" and aim() then
        request:FireServer("Aim", c:GetAttribute("AbilityCastId"), aim())
    end
    render()
end)
script.Destroying:Connect(function()
    for _, id in ipairs(Config.ActionOrder) do Context:UnbindAction("OudAbility_"..id) end
    if previousBackpack ~= nil then StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, previousBackpack) end
    gui:Destroy()
    player:SetAttribute("SpellAiming",false)
    player:SetAttribute("ControlSettings",false)
    reticle:Destroy()
end)
bindKeys()
render()
task.spawn(function()
    local fetch = remotes:WaitForChild("Functions"):WaitForChild("RequestProfile")
    local ok, snapshot = pcall(function() return fetch:InvokeServer() end)
    if ok then onProfile(snapshot) end
end)
