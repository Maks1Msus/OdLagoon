-- Cosmetic R6 layer for the local player and nearby actors. Restore the Animator's
-- original output before evaluation, including joints with no keyframe this frame.
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config.CombatVFXConfig)
local Audio = require(Shared.Combat.CombatSFXClient)
local A = Config.Attributes
local localPlayer = Players.LocalPlayer
local actors, originals = {}, {}
local function pose(x,y,z)
    return CFrame.Angles(math.rad(x),math.rad(y),math.rad(z))
end
local function restore()
    for joint, cf in originals do
        if joint.Parent then joint.Transform = cf end
    end
    table.clear(originals)
end
Run.PreAnimation:Connect(restore)
script.Destroying:Connect(restore)

local function addActor(model)
    if not model or actors[model] then return end
    local h = model:FindFirstChildOfClass("Humanoid")
    local torso, root = model:FindFirstChild("Torso"), model:FindFirstChild("HumanoidRootPart")
    if not h or not root or not torso or not h:IsA("Humanoid") then return end
    local joints = {root:FindFirstChild("RootJoint"),torso:FindFirstChild("Right Shoulder"),
        torso:FindFirstChild("Left Shoulder"),torso:FindFirstChild("Neck")}
    for i=1,4 do if not joints[i] or not joints[i]:IsA("Motor6D") then return end end
    actors[model] = { h=h, root=root, joints=joints, last={}, lean=Vector3.zero,
        stride=0, speed=0, y=0, stance=0, moving=false, air=false, overload=false, critical=false }
end
local function refresh()
    local camera = workspace.CurrentCamera
    for m,r in actors do
        if not m.Parent or not r.root.Parent or not r.joints[1].Parent or r.h.Health<=0
            or (camera and (r.root.Position-camera.CFrame.Position).Magnitude>115) then actors[m]=nil end
    end
    local function consider(m)
        local root=m and m:FindFirstChild("HumanoidRootPart")
        if root and camera and (root.Position-camera.CFrame.Position).Magnitude<=110 then addActor(m) end
    end
    for _,p in Players:GetPlayers() do consider(p.Character) end
    local folder=workspace:FindFirstChild("Enemies")
    if folder then for _,m in folder:GetChildren() do consider(m) end end
end
local function stepSound(m,h)
    local mat=h.FloorMaterial.Name
    local soft=mat=="Grass" or mat=="Sand" or mat=="Ground" or mat=="Mud" or mat=="Snow"
    local metal=mat=="Metal" or mat=="DiamondPlate" or mat=="CorrodedMetal"
    Audio:Cue(m,metal and "MetalStep" or soft and "SoftStep" or "HardStep")
end
local function progress(now,at,duration)
    return math.clamp((now-at)/math.max(0.001,duration),0,1)
end
local function update(m,r,now,dt)
    local h, root = r.h,r.root
    if not root.Parent or h.Health<=0 then return end
    local state=m:GetAttribute(A.State) or "Idle"
    if state=="Ragdolled" then r.down=true return end
    if r.down then r.up=now r.down=false end
    local tool=m:FindFirstChildOfClass("Tool")
    local sword=tool and tool:GetAttribute("CombatWeaponId")=="Sword" or false
    if r.sword~=nil and r.sword~=sword then
        r.draw=now
        Audio:Cue(m,sword and "Draw" or "Sheathe")
    end
    r.sword=sword
    local v=root.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity)
    local flat=Vector3.new(v.X,0,v.Z)
    local speed=flat.Magnitude
    local air=h.FloorMaterial==Enum.Material.Air
    if r.air and not air then
        r.land=now
        r.weight=math.clamp(-r.y/48,0.2,1.3)
        Audio:Cue(m,"Land")
    elseif not r.air and air and v.Y>5 then Audio:Cue(m,"Jump") end
    if not air and speed>2 and state=="Idle" then
        r.stride+=math.min(speed,34)*dt
        local length=speed>20 and 5.6 or 4.1
        if r.stride>=length then r.stride%=length stepSound(m,h) end
    else r.stride=0 end
    local moving=speed>2
    -- Cross the walk/run boundary once, without flickering on small speed changes.
    local running=moving and not air and speed>(r.running and 18 or 21)
    if running~=r.running and moving and r.moving and not air then
        r.shiftAt, r.runDirection = now, running and -1 or 1
    end
    r.running=running
    if moving~=r.moving then
        r.transition=now
        r.strength=math.clamp(math.max(speed,r.speed)/21,0.4,1.3)
        if not moving and not air and state=="Idle" and r.peak and r.peak>21 then
            m:SetAttribute("BrakeDust",now)
        end
        r.peak=0
    end
    r.peak=math.max(r.peak or 0,speed)
    r.moving,r.air,r.y,r.speed=moving,air,v.Y,speed
    local cool=m:GetAttribute("GateOverloaded") or false
    local critical=(m:GetAttribute("GateWear") or 0)>=80
    if cool~=r.overload then Audio:Cue(m,cool and "Overload" or "Recovered")
    elseif critical and not r.critical then Audio:Cue(m,"GateCritical") end
    r.critical,r.overload=critical,cool
    local stance=state=="Idle" and (m:GetAttribute("CombatUntil") or 0)>now
    r.stance+=((stance and 1 or 0)-r.stance)*(1-math.exp(-12*dt))
    local lean=state=="Idle" and flat/32 or Vector3.zero
    r.lean=r.lean:Lerp(lean,1-math.exp(-11*dt))
    local torso,right,left,neck=CFrame.identity,CFrame.identity,CFrame.identity,CFrame.identity
    if state=="Idle" then
        local shift=math.sin(progress(now,r.transition or -1,0.23)*math.pi)*(moving and -1 or 1)*(r.strength or 0)
        local change=math.sin(progress(now,r.shiftAt or -1,0.28)*math.pi)*(r.runDirection or 0)
        local land=math.sin(progress(now,r.land or -1,0.34)*math.pi)*(r.weight or 0)
        local up=1-progress(now,r.up or -1,0.42)
        torso=pose(math.clamp(r.lean.Z*6+shift*7+change*5-land*14-up*21,-30,12),math.clamp(-r.lean.X*9,-10,10),0)
        neck=pose(land*6-change*2,0,0)
        local draw=math.sin(progress(now,r.draw or -1,0.38)*math.pi)
        right=pose(0,-draw*38,draw*89)
        if sword then
            right*=pose(-10*r.stance,-18*r.stance,(33+math.sin(now*3)*2)*r.stance)
            left=pose(0,0,-12*r.stance)
        end
    elseif state=="Attacking" then
        local phase,move=m:GetAttribute(A.Phase),m:GetAttribute(A.MoveId)
        local t=progress(now,m:GetAttribute("SwingAt") or now,m:GetAttribute("SwingDuration") or 1)
        local wind=phase=="Startup" and math.sin(t*math.pi) or 0
        local extend=phase=="Active" and math.sin(t*math.pi) or 0
        local miss=phase=="Recovery" and m:GetAttribute("LastContact")~=m:GetAttribute(A.AttackId)
            and math.sin(t*math.pi) or 0
        if move=="DashLight" then
            torso=pose(-15*wind-9*extend,0,(sword and -17 or 11)*wind)
            right=pose(0,-22*wind,(sword and 39 or -28)*wind)
            left=pose(0,0,26*wind)
        elseif move=="Heavy" then
            torso=pose((sword and 9 or -12)*wind,0,(sword and 14 or -17)*wind)
            right=pose(0,12*wind,(sword and 19 or -12)*wind)
        end
        torso*=pose(-11*miss,0,-9*miss)
    elseif state=="UsingAbility" then
        local id=m:GetAttribute("AbilityId") or ""
        local phase=m:GetAttribute("AbilityPhase")
        local at=m:GetAttribute("CastPhaseAt") or now
        local t=progress(now,at,(m:GetAttribute("AbilityPhaseEndsAt") or now)-at)
        local lift=phase=="Startup" and math.sin(t*math.pi/2) or phase=="Active" and 1 or 1-t
        local release=phase=="Active" and math.sin(t*math.pi) or 0
        if id=="SwordUppercut" then
            torso=pose(-15*lift+20*release,0,18*lift)
            right=pose(0,-26*lift,48*release-27*lift)
        elseif id:find("Projectile") then
            right=pose(0,16*lift,88*lift+14*release)
            left=pose(0,20*lift,-43*lift)
            torso=pose(-9*release,0,-19*lift)
        elseif id:find("Forward") then
            right=pose(-17*lift,0,73*lift+24*release)
            left=pose(17*lift,0,-73*lift-24*release)
            torso=pose(-16*release,0,0)
        elseif id:find("Area") then
            right=pose(0,0,150*lift-44*release)
            left=pose(0,0,-127*lift+42*release)
            neck=pose(15*lift,0,0)
        else
            right=pose(0,-55*lift,61*lift)
            left=pose(0,55*lift,-61*lift)
            torso=pose(9*release-7*lift,0,0)
        end
    elseif state=="Blocking" and sword then
        right=pose(-8,-20,12)
        torso=pose(0,0,13)
    elseif state=="Stunned" then
        local cause=m:GetAttribute("StunCause")
        if cause=="GateOverload" then
            torso=pose(-25,0,4*math.sin(48*now))
            right,left=pose(0,0,66),pose(0,0,-66)
        elseif cause=="PostureBreak" then
            torso=pose(-29,0,12)
            right,left=pose(0,0,-24),pose(0,0,24)
        end
    end
    local recoil=math.sin(progress(now,r.hit or -1,0.23)*math.pi)
    torso*=pose(11*recoil,(r.side or 0)*13*recoil,0)
    if r.block then right*=pose(0,0,-18*recoil) end
    local layers={torso,right,left,neck}
    for i,joint in r.joints do
        if not joint.Parent then continue end
        originals[joint]=joint.Transform
        if now<(r.freeze or 0) and r.last[i] then
            joint.Transform=r.last[i]
        else
            joint.Transform*=layers[i]
            r.last[i]=joint.Transform
        end
    end
end
local nextRefresh=0
Run.PreSimulation:Connect(function(dt)
    local now=workspace:GetServerTimeNow()
    if now>=nextRefresh then refresh() nextRefresh=now+0.25 end
    for m,r in actors do update(m,r,now,dt) end
end)

local freeze={Parried=0.065,Blocked=0.02,PostureBreak=0.085,Heavy=0.07,Light3=0.055}
game:GetService("ReplicatedStorage"):WaitForChild("Remotes"):WaitForChild("Events"):WaitForChild("CombatVFX").OnClientEvent:Connect(function(p)
    if not p.Result or not p.Target then return end
    local now=workspace:GetServerTimeNow()
    if now-p.ServerTime>0.45 then return end
    local victim=actors[p.Target]
    if victim then
        victim.hit=now
        victim.block=p.Result=="Blocked"
        victim.side=p.Origin and math.sign(victim.root.CFrame:PointToObjectSpace(p.Origin).X) or 0
    end
    if p.Target~=localPlayer.Character and p.Attacker~=localPlayer.Character then return end
    local duration=freeze[p.Result] or freeze[p.MoveId] or 0.032
    for _,r in {victim, p.Attacker and actors[p.Attacker]} do
        if r then r.freeze=now+duration*(localPlayer:GetAttribute("Hitstop") or 1) end
    end
end)
