-- Included only by build_playtest.py --smoke. Never run against production profiles.
local Players=game:GetService("Players")
local services=script.Parent.Services
local data=require(services.DataService)
local state=require(services.CombatStateService)
local weapon=require(services.WeaponService)
local pickup=require(services.SwordPickupService)
state:OnStateChanged(function(c,kind)
    if kind=="Dodging" and Players:GetPlayerFromCharacter(c) then
        local dodge=state:GetDodgeAnimationState(c)
        if dodge then print("[Polish] Dash",dodge.DirectionId,dodge.Kind) end
    end
end)
local magic=require(services.MagicService)
local ability=require(services.AbilityService)
local waitUntil=os.clock()+25
repeat task.wait(0.1) until workspace:FindFirstChild("Enemies") or os.clock()>waitUntil
assert(workspace.Enemies:FindFirstChild("TrainingEnemy1") and workspace.Enemies:FindFirstChild("TrainingMage"))
local templates=game.ReplicatedStorage.VFX
for _,name in {"Block","Dash","Parry","Punch-01","Punch-02","Punch-03"} do
    local item=assert(templates:FindFirstChild(name),name)
    assert(item:FindFirstChildWhichIsA("ParticleEmitter",true),name)
end
assert(#require(game.ReplicatedStorage.Shared.Config.CombatAnimationConfig).Validate()==0)
print("[Polish] VFX templates + slots PASS")
local fake={UserId=-777777,Name="RoundTrip",Parent=Players}
local profile=assert(data:LoadProfile(fake))
profile.Loadout.Bindings.Dash="H"
profile.Loadout.Abilities.Slot2="SwordUppercut"
profile.Stats.Attributes.Strength=23
data:ReleaseProfile(fake)
profile=assert(data:LoadProfile(fake))
assert(profile.Stats.Attributes.Strength==23 and profile.Loadout.Bindings.Dash=="H" and profile.Loadout.Abilities.Slot2=="SwordUppercut")
data:ReleaseProfile(fake)
print("[Polish] Profile save/load PASS")
-- Keep the timing check isolated from the live gate update loop.
local gate=require(services.GateService)
local settings=require(game.ReplicatedStorage.Shared.Config.MagicConfig).Gate
local dummy=Instance.new("Model")
Instance.new("Humanoid",dummy)
dummy.Parent=workspace
local record=gate:Register(dummy,settings.Stability)
assert(gate:Charge(dummy,settings.Max) and dummy:GetAttribute("GateOverloaded"))
local time=record.LastCast
local recovery=(settings.Max-settings.UnlockWear)/(settings.Recovery*settings.OverloadRecoveryScale)
local duration=math.max(settings.Delay+recovery, settings.LockDuration)
assert(math.abs(dummy:GetAttribute("GateUnlockAt")-workspace:GetServerTimeNow()-duration)<0.2)
-- Simulate elapsed cooldown on just this record, without advancing other characters.
record.LastCast=time-duration-1
record.LockedUntil=time-1
record.Wear=settings.UnlockWear
gate:Step(0,time)
assert(not dummy:GetAttribute("GateOverloaded") and not dummy:GetAttribute("GateUnlockAt"))
dummy:Destroy()
print("[Polish] Gate overload + unlock PASS")
local combat=require(services.CombatService)
local enemies=require(services.EnemyCombatService)
local enemyType=require(game.ReplicatedStorage.Shared.Config.EnemyConfig).Types.TrainingEnemy
local function untilTrue(predicate,seconds,description)
    local deadline=os.clock()+seconds
    repeat
        if predicate() then return end
        task.wait()
    until os.clock()>=deadline
    error("Timed out: "..description)
end

-- Keep the duel reproducible. Only AI decisions and character movement are
-- suspended. Hit detection, timing, block, damage and stun use real services.
local function duel(p,c)
    local npc=workspace.Enemies.TrainingEnemy1
    local home=npc:GetPivot()
    local spawn=c:GetPivot()
    enemies:Unregister(npc)
    local a,b=c.HumanoidRootPart,npc.HumanoidRootPart
    a.Anchored,b.Anchored=true,true
    local ok,reason=pcall(function()
        local pos=home.Position
        local front=pos+Vector3.zAxis*4
        c:PivotTo(CFrame.lookAt(front,pos))
        npc:PivotTo(CFrame.lookAt(pos,front))
        local hp=c.Humanoid.Health
        local enemyHP=npc.Humanoid.Health
        assert(state:StartBlock(npc,true))
        assert(not state:IsParryActive(npc,c))
        local guard=state:ApplyDamage(npc,10,a.Position,c)
        assert(guard.Result=="Blocked" and guard.Damage>0 and guard.Damage<10)
        state:StopBlock(npc)
        print("[Polish] Ordinary guard PASS")
        assert(combat:PerformNPCMove(npc,"Light1",{Strength=10}))
        local swing=assert(state:GetAttackAnimationState(npc))
        task.wait(swing.Duration-0.13)
        assert(state:StartBlock(c))
        untilTrue(function() return state:GetState(npc)=="Stunned" end,1,"player parry")
        assert(c.Humanoid.Health==hp and not state:TryComboParry(npc))
        assert(state:StopBlock(c))
        local before=npc.Humanoid.Health
        task.wait(0.35)
        assert(combat:PerformAttack(p))
        untilTrue(function() return npc.Humanoid.Health<before end,1,"counter after parry")
        print("[Polish] Parry + delayed counter PASS",before-npc.Humanoid.Health)
        task.wait(1.3)
        npc.Humanoid.Health=enemyHP
    end)
    c:PivotTo(spawn)
    npc:PivotTo(home)
    a.Anchored,b.Anchored=false,false
    b:SetNetworkOwner(nil)
    enemies:Register(npc,enemyType,home)
    assert(ok,reason)
end
local ready={}
local function versus(attacker,defender)
    local x,y=attacker.Character,defender.Character
    local a,b=x.HumanoidRootPart,y.HumanoidRootPart
    local startA,startB=x:GetPivot(),y:GetPivot()
    a.Anchored,b.Anchored=true,true
    local ok,reason=pcall(function()
        local left,right=Vector3.new(-2,3,14),Vector3.new(2,3,14)
        x:PivotTo(CFrame.lookAt(left,right))
        y:PivotTo(CFrame.lookAt(right,left))
        local hp=y.Humanoid.Health
        defender:SetAttribute("SmokeInput","BlockStart")
        untilTrue(function() return state:IsBlocking(y) end,4,"remote guard")
        task.wait(0.42)
        attacker:SetAttribute("SmokeInput","Attack")
        untilTrue(function() return y.Humanoid.Health<hp end,4,"remote attack")
        assert(state:IsBlocking(y) and y:GetAttribute("CombatPosture")>0)
        defender:SetAttribute("SmokeInput","BlockEnd")
        untilTrue(function() return not state:IsBlocking(y) end,4,"release guard")
        print("[Polish] Two-client blocked hit PASS",hp-y.Humanoid.Health)
        task.wait(1)
    end)
    x:PivotTo(startA)
    y:PivotTo(startB)
    a.Anchored,b.Anchored=false,false
    assert(ok,reason)
end
local count=0
local function check(p)
    local c=p.Character or p.CharacterAdded:Wait()
    c:WaitForChild("HumanoidRootPart")
    task.wait(3)
    assert(data:GetProfile(p))
    count+=1
    local first=count==1
    c:PivotTo(CFrame.new(first and -9 or 9,4,0))
    print("[Polish] Server players",count)
    local spawn=c:GetPivot()
    local point=workspace.SwordStand.Pedestal.PickupPoint
    c:PivotTo(CFrame.new(point.WorldPosition+Vector3.new(first and -4 or 4,1.5,0)))
    assert(pickup:TryGive(p))
    assert(weapon:Has(p,"Sword"))
    task.wait(0.4)
    c:PivotTo(spawn)
    assert(weapon:Equip(p,"Sword"))
    assert(c:FindFirstChildOfClass("Tool"):FindFirstChild("LagoonSword"))
    print("[Polish] Stand pickup PASS",p.Name)
    local aim=Vector3.new(0,0,-1)
    assert(ability:Use(c,"SwordUppercut",aim))
    assert(not ability:Use(c,"SwordUppercut",aim))
    task.wait(1.2)
    assert(c:GetAttribute("Cooldown_SwordUppercut"))
    assert(weapon:Unequip(p))
    task.wait(0.3)
    assert(c:FindFirstChild("SheathedSword"))
    print("[Polish] Equipment + cooldown PASS")
    p:SetAttribute("SmokeToggle",true)
    untilTrue(function() return weapon:GetEquippedWeaponId(p)=="Sword" end,8,"client draw")
    p:SetAttribute("SmokeToggle",false)
    untilTrue(function() return c:FindFirstChild("SheathedSword") end,8,"client sheathe")
    print("[Polish] Client equip round trip PASS",p.Name)
    local npc=workspace.Enemies.TrainingMage
    if first then
        npc:SetAttribute("AIProfile","Passive")
        for _,form in {"Projectile","Forward","Area","Self"} do
            local before=npc:GetAttribute("Mana") or 100
            assert(magic:CastNPC(npc,{Fire=1},form,Vector3.new(0,-0.25,-1).Unit))
            task.wait(1.25)
            assert(npc:GetAttribute("Mana")<before)
        end
        local before=npc:GetAttribute("Mana")
        assert(magic:CastNPC(npc,{Wind=2},"Self",aim))
        state:ApplyStun(npc,0.5,"Ability")
        task.wait(1.2)
        assert(npc:GetAttribute("Mana")==before)
        print("[Polish] Four releases and interrupt PASS")
        assert(magic:CastNPC(npc,{Wind=2},"Projectile",aim))
        task.wait(1.25)
        assert(npc:GetAttribute("Mana")<before)
        print("[Polish] Wind release PASS")
        npc:SetAttribute("AIProfile","Mage")
        duel(p,c)
    end
    print("[Polish] Server smoke PASS",p.Name)
    table.insert(ready,p)
    if #ready==2 then versus(ready[1],ready[2]) end
end
Players.PlayerAdded:Connect(check)
for _,p in Players:GetPlayers() do task.spawn(check,p) end
