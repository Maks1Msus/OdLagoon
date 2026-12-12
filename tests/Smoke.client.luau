local r=game:GetService("ReplicatedStorage")
local player=game:GetService("Players").LocalPlayer
local gui=player:WaitForChild("PlayerGui")
local events=r:WaitForChild("Remotes"):WaitForChild("Events")
local interaction=events:WaitForChild("InteractionRequest")
task.spawn(function()
    local stand=workspace:WaitForChild("SwordStand",10)
    local prompt=stand:WaitForChild("Pedestal"):WaitForChild("PickupPoint"):WaitForChild("SwordPrompt")
    local deadline=os.clock()+16
    while prompt.Enabled and os.clock()<deadline do task.wait(0.1) end
    assert(not prompt.Enabled, "Owned sword prompt still visible")
    print("[Polish] Owner pickup prompt hidden PASS")
end)
local function toggle()
    if player:GetAttribute("SmokeToggle")~=nil then interaction:FireServer("ToggleSword") end
end
player:GetAttributeChangedSignal("SmokeToggle"):Connect(toggle)
toggle()
player:GetAttributeChangedSignal("SmokeInput"):Connect(function()
    local input=player:GetAttribute("SmokeInput")
    if input=="Attack" then
        events.CombatRequest:FireServer("Attack")
    elseif input=="BlockStart" or input=="BlockEnd" then
        events.CombatStateRequest:FireServer(input)
    end
end)
events:WaitForChild("CombatVFX").OnClientEvent:Connect(function(d)
    if d.Result=="Blocked" and d.Attacker and game.Players:GetPlayerFromCharacter(d.Attacker)
        and d.Target and game.Players:GetPlayerFromCharacter(d.Target) then
        print("[Polish] PvP impact received",player.Name,d.Damage)
    end
end)
local count=0
events:WaitForChild("SpellFX").OnClientEvent:Connect(function(d)
    if d.Stage=="Release" then count+=1 print("[Polish] release",d.Ability,count) end
end)
local panel=gui:WaitForChild("AbilityHUD",20):WaitForChild("AbilityBar",10)
assert(gui:WaitForChild("OudLagoonGui",10):WaitForChild("Interface",10))
assert(panel:WaitForChild("Bindings",10):FindFirstChild("Dash"))
assert(gui.AbilityHUD:WaitForChild("Equip",10))
local bindings=require(r.Shared.Config.AbilityConfig)
local legacy=bindings.Normalize({Slot1="Two",Dash="Two",Heavy="MouseButton3",Block="W"})
local used={}
for _,action in bindings.ActionOrder do
    local key=legacy[action]
    assert(key and key~="W" and not used[key])
    used[key]=true
end
assert(legacy.Slot1=="Two" and legacy.Heavy=="MouseButton3")
print("[Polish] HUD + binding migration PASS")
local ids,assets={},{}
local function collect(t)
    for _,v in t do
        if type(v)=="table" then collect(v)
        elseif type(v)=="string" and v:match("^rbxassetid://[1-9]") and not ids[v] then
            local a=Instance.new("Animation")
            a.AnimationId=v
            ids[v]=true
            table.insert(assets,a)
        end
    end
end
local conf=r.Shared.Config
collect(require(conf.MovementAnimationConfig).Slots)
collect(require(conf.CombatAnimationConfig).Common)
collect(require(conf.CombatAnimationConfig).Weapons)
local failures=0
game:GetService("ContentProvider"):PreloadAsync(assets,function(id,status)
    if status~=Enum.AssetFetchStatus.Success then failures+=1 warn("[Polish] inaccessible",id) end
end)
print("[Polish] Animation IDs",#assets,"failed",failures)
for _,a in assets do a:Destroy() end
