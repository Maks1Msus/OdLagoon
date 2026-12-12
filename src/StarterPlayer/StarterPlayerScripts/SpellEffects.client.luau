-- Client-only effects. Server supplies contacts and release frames, never rendered instances.
local Replicated=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local player=game:GetService("Players").LocalPlayer
local events=Replicated:WaitForChild("Remotes"):WaitForChild("Events")
local Audio=require(Replicated.Shared.Combat.CombatSFXClient)
local actors=require(Replicated.Shared.Config.CombatVFXConfig)
local Debris=game:GetService("Debris")
local tween=game:GetService("TweenService")
local folder=Instance.new("Folder")
folder.Name="LocalSpellEffects"
folder.Parent=workspace
local shots, seen, effects={},setmetatable({},{__mode="k"}),0
local function quality() return player:GetAttribute("VFX") or 1 end
local function near(pos)
    local cam=workspace.CurrentCamera
    return cam and (cam.CFrame.Position-pos).Magnitude<=125
end
local function carrier(pos,lifetime,essential)
    if effects>=64 or (not essential and (effects>=44 or quality()==0)) then return end
    local p=Instance.new("Part")
    p.Size=Vector3.one*0.1
    p.Position=pos
    p.Anchored=true
    p.CanQuery,p.CanCollide,p.CanTouch,p.CastShadow=false,false,false,false
    p.Transparency=1
    p.Parent=folder
    effects+=1
    p.Destroying:Once(function() effects-=1 end)
    Debris:AddItem(p,lifetime)
    return p
end
local function attach(parent,offset)
    local a=Instance.new("Attachment")
    a.Position=offset
    a.Parent=parent
    return a
end
local function beam(a,b,color,width,curve,time)
    local line=Instance.new("Beam")
    line.Attachment0,line.Attachment1=a,b
    line.Width0,line.Width1=width,width
    line.CurveSize0,line.CurveSize1=curve,curve
    line.Color=ColorSequence.new(color)
    line.LightEmission=0.7
    line.FaceCamera=true
    line.Segments=10
    line.Parent=a
    if time then tween:Create(line,TweenInfo.new(time),{Width0=0,Width1=0}):Play() end
    return line
end
local function ring(p,radius,color,width,vertical,time)
    local points={}
    for i=0,3 do
        local angle=i*math.pi/2
        local x,y=math.cos(angle),math.sin(angle)
        local a=attach(p,(vertical and Vector3.new(x,y,0) or Vector3.new(x,0,y))*radius)
        a.Axis=vertical and Vector3.new(-y,x,0) or Vector3.new(-y,0,x)
        points[i+1]=a
    end
    for i=1,4 do beam(points[i],points[i%4+1],color,width,radius*0.552285,time) end
end
local function sparks(p,color,amount,speed,fire,scale,lifetime)
    if quality()==0 then return end
    local e=Instance.new("ParticleEmitter")
    e.Texture=fire and "rbxasset://textures/particles/fire_main.dds" or "rbxasset://textures/particles/sparkles_main.dds"
    e.Color=ColorSequence.new(Color3.new(1,0.96,0.81),color)
    e.Size=NumberSequence.new(scale or 0.42,0)
    e.Transparency=NumberSequence.new(0.08,1)
    e.LightEmission=0.82
    e.Lifetime=NumberRange.new(0.13,0.33)
    e.Speed=NumberRange.new(speed*0.4,speed)
    e.Drag=3
    e.SpreadAngle=Vector2.new(180,180)
    e.Rate=0
    e.Parent=p
    e:Emit(math.ceil(amount*quality()))
    Debris:AddItem(e,lifetime or 0.45)
    return e
end
local function burst(pos,color,power,fire)
    if not near(pos) then return end
    local p=carrier(pos,0.47)
    if not p then return end
    sparks(p,color,12*power,10*power,fire,0.65*power)
    local cam=workspace.CurrentCamera
    p.CFrame=CFrame.lookAt(pos,cam.CFrame.Position)
    ring(p,0.83*power,color,0.095*power,true,0.22)
    if quality()<0.75 then return end
    for i=1,math.floor(7*power) do
        local theta=i*2.4
        local dir=Vector3.new(math.cos(theta),math.sin(theta),0)
        beam(attach(p,dir*0.27),attach(p,dir*(0.6+math.random()*1.1)*power),color,0.058,0,0.15)
    end
end
local function finish(id)
    local shot=shots[id]
    if shot then shot.part:Destroy() shots[id]=nil end
end
events:WaitForChild("SpellFX").OnClientEvent:Connect(function(d)
    local fire=d.Ability:find("^Fire")~=nil
    local scale=d.Ability:find(":2:") and 1.25 or 1
    local age=math.max(0,workspace:GetServerTimeNow()-d.ServerTime)
    if d.Stage=="Impact" then
        finish(d.Id)
        if age<0.45 then burst(d.Origin,d.Color,scale,fire) end
        return
    end
    if d.Caster and age<0.4 and d.Ability~="SwordUppercut" then Audio:Cue(d.Caster,fire and "FireRelease" or "WindRelease") end
    local life=d.Form=="Area" and d.Duration or d.Form=="Projectile" and d.Range/d.Speed or 0.32
    if age>=life then return end
    local p=carrier(d.Origin,life-age+0.05,true)
    if not p then return end
    if d.Form=="Area" then
        ring(p,d.Radius,d.Color,0.14,false)
        ring(p,d.Radius*0.93,d.Color,0.05,false)
        for i=1,math.floor(12*quality()*scale) do
            local angle=i*2.4
            local a=attach(p,Vector3.new(math.cos(angle),0,math.sin(angle))*d.Radius*0.89)
            local e=sparks(a,d.Color,3,4,fire,0.77,life)
            if e then e.Rate=5 e.SpreadAngle=Vector2.new(15,15) end
        end
    elseif d.Form=="Projectile" then
        p.CFrame=CFrame.lookAt(d.Origin,d.Origin+d.Direction)
        ring(p,d.Radius,d.Color,0.12,true)
        ring(p,d.Radius*0.54,d.Color,fire and 0.3 or 0.07,true)
        local trail=Instance.new("Trail")
        trail.Attachment0,trail.Attachment1=attach(p,Vector3.xAxis*d.Radius),attach(p,-Vector3.xAxis*d.Radius)
        trail.Color=ColorSequence.new(d.Color)
        trail.Transparency=NumberSequence.new(0.22,1)
        trail.Lifetime=0.16
        trail.FaceCamera=true
        trail.Parent=p
        shots[d.Id]={part=p,data=d,next=0}
    elseif d.Form=="Forward" then
        p.CFrame=CFrame.lookAt(d.Origin,d.Origin+d.Direction)
        for i=-1,1 do
            local x=i*d.Width*0.45
            beam(attach(p,Vector3.new(x*0.22,0,0)),attach(p,Vector3.new(x,0,-d.Range)),d.Color,0.24,2*i,0.27)
        end
        sparks(p,d.Color,19,9,fire,0.8)
    else
        local radius=fire and d.Radius or 1.6
        ring(p,radius,d.Color,0.32,false,0.3)
        ring(p,radius*0.7,d.Color,0.17,true,0.29)
        sparks(p,d.Color,29,14,fire,1.3)
    end
end)
events:WaitForChild("CombatVFX").OnClientEvent:Connect(function(d)
    if not d.Target or not d.Target.Parent or workspace:GetServerTimeNow()-d.ServerTime>0.45 then return end
    local root=d.Target:FindFirstChild("HumanoidRootPart")
    if not root or not near(root.Position) then return end
    if d.Action=="Dash" and d.Direction then
        local p=carrier(root.Position,0.21)
        if p then
            for i=-1,1,2 do
                local x=root.CFrame.RightVector*i
                beam(attach(p,x),attach(p,x+d.Direction*4),Color3.fromRGB(177,208,232),0.09,0,0.19)
            end
        end
    elseif d.Result then
        local color=({Blocked=Color3.fromRGB(161,208,255),Parried=Color3.fromRGB(255,209,94),
            PostureBreak=Color3.fromRGB(213,148,255)})[d.Result]
        local power=({Parried=1.4,PostureBreak=1.9,Blocked=0.72})[d.Result] or (d.MoveId=="Heavy" and 1.35 or 0.72)
        local delta=d.Origin and d.Origin-root.Position
        local pos=root.Position+(delta and delta.Magnitude>0.1 and delta.Unit*0.8 or Vector3.zero)
        burst(pos,color or (d.WeaponId=="Sword" and Color3.fromRGB(203,238,255) or Color3.fromRGB(255,191,133)),power)
    end
end)
local function startup(m,now)
    local root=m:FindFirstChild("HumanoidRootPart")
    if not root or not near(root.Position) then return end
    local state=seen[m] or {}
    seen[m]=state
    local id=m:GetAttribute("AbilityCastId")
    local tag=m:GetAttribute("AbilityId")
    if id and id~=state.id and tag and m:GetAttribute("AbilityPhase")=="Startup" then
        state.id=id
        local fire=tag:find("^Fire")~=nil
        local color=m:GetAttribute(actors.Attributes.CastColor) or Color3.new(1,0.8,0.5)
        local arm=m:FindFirstChild("Right Arm") or root
        local a=attach(arm,-Vector3.yAxis)
        Debris:AddItem(a,0.6)
        sparks(a,color,tag:find(":2:") and 22 or 13,3,fire,0.87)
        if tag~="SwordUppercut" then Audio:Cue(m,fire and "FireStart" or "WindStart") end
    end
    for _,attr in {"InterruptedAt","EvadedAt","BrakeDust"} do
        local stamp=m:GetAttribute(attr)
        if stamp and stamp~=state[attr] and now-stamp<0.35 then
            state[attr]=stamp
            if attr=="BrakeDust" then
                local p=carrier(root.Position-Vector3.yAxis*2.7,0.45)
                if p then sparks(p,Color3.fromRGB(169,152,132),10,5,false,0.5) end
            else
                burst(root.Position,attr=="EvadedAt" and Color3.fromRGB(133,247,252) or Color3.fromRGB(227,127,164),0.84)
            end
        end
    end
end
local nextCheck=0
Run.RenderStepped:Connect(function()
    local now=workspace:GetServerTimeNow()
    for id,shot in shots do
        local p,d=shot.part,shot.data
        local distance=math.max(0,now-d.ServerTime)*d.Speed
        if not p.Parent or distance>=d.Range then finish(id) continue end
        local pos=d.Origin+d.Direction*distance
        p.CFrame=CFrame.lookAt(pos,pos+d.Direction)*CFrame.Angles(0,0,now*6)
        if now>=shot.next then shot.next=now+0.07 sparks(p,d.Color,4,3,d.Ability:find("^Fire")~=nil,0.85) end
    end
    if now<nextCheck then return end
    nextCheck=now+0.06
    for _,pl in game:GetService("Players"):GetPlayers() do if pl.Character then startup(pl.Character,now) end end
    local enemies=workspace:FindFirstChild("Enemies")
    if enemies then for _,m in enemies:GetChildren() do startup(m,now) end end
end)
script.Destroying:Connect(function() folder:Destroy() end)
