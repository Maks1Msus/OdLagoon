-- Client camera offsets live for one rendered frame only.
local Run=game:GetService("RunService")
local player=game:GetService("Players").LocalPlayer
local Replicated=game:GetService("ReplicatedStorage")
local events=Replicated:WaitForChild("Remotes"):WaitForChild("Events")
local Dash=require(Replicated.Shared.Config.DashConfig)
local impulse,side,fov=0,0,0
local shoulder=0
local obstruction=RaycastParams.new()
obstruction.RespectCanCollide=true
local lastCamera,lastOffset,applied,original
local gui=Instance.new("ScreenGui")
gui.Name="DirectionalFeedback"
gui.ResetOnSpawn=false
gui.IgnoreGuiInset=true
gui.Parent=player:WaitForChild("PlayerGui")
local arrow=Instance.new("Frame")
arrow.BackgroundTransparency=1
arrow.Position=UDim2.fromScale(0.5,0.5)
arrow.Size=UDim2.fromOffset(0,0)
arrow.Parent=gui
local mark=Instance.new("TextLabel")
mark.Size=UDim2.fromOffset(34,22)
mark.Position=UDim2.fromOffset(-17,-98)
mark.BackgroundTransparency=1
mark.Text="▲"
mark.TextSize=22
mark.TextColor3=Color3.fromRGB(255,131,99)
mark.TextTransparency=1
mark.Parent=arrow
local fade=Instance.new("Frame")
fade.BackgroundColor3=Color3.fromRGB(12,14,18)
fade.Size=UDim2.fromScale(1,1)
fade.BackgroundTransparency=1
fade.Parent=gui
local directionUntil=0
local function reset()
    if lastCamera and lastCamera.Parent then
        if applied and math.abs(lastCamera.FieldOfView-applied)<0.001 then lastCamera.FieldOfView=original end
        if lastOffset and lastCamera.CFrame==lastOffset.After then lastCamera.CFrame=lastOffset.Before end
    end
    lastCamera,lastOffset,applied=nil,nil,nil
end
local function respawn(c)
    impulse,fov,directionUntil,shoulder=0,0,0,0
    obstruction.FilterDescendantsInstances={c}
    local h=c:WaitForChild("Humanoid",8)
    if not h or c~=player.Character then return end
    local tween=game:GetService("TweenService")
    tween:Create(fade,TweenInfo.new(0.36),{BackgroundTransparency=1}):Play()
    h.Died:Once(function()
        if c==player.Character then
            tween:Create(fade,TweenInfo.new(0.6),{BackgroundTransparency=0.36}):Play()
        end
    end)
end
player.CharacterAdded:Connect(respawn)
if player.Character then task.spawn(respawn,player.Character) end
events:WaitForChild("CombatVFX").OnClientEvent:Connect(function(p)
    local c,cam=player.Character,workspace.CurrentCamera
    if not c or not cam or not p.Result or (c~=p.Attacker and c~=p.Target)
        or workspace:GetServerTimeNow()-p.ServerTime>0.45 then return end
    local power=({PostureBreak=1,Parried=0.8,Blocked=0.19})[p.Result]
        or ({Heavy=0.85,Light3=0.52,SwordUppercut=0.58})[p.MoveId] or 0.19
    impulse=math.max(impulse,power)
    side=c==p.Target and -1 or 1
    if c==p.Target and p.Origin and p.Result=="Hit" then
        local d=cam.CFrame:VectorToObjectSpace(p.Origin-c:GetPivot().Position)
        arrow.Rotation=math.deg(math.atan2(d.X,-d.Z))
        directionUntil=os.clock()+0.55
    end
end)
Run:BindToRenderStep("LagoonReset",Enum.RenderPriority.Camera.Value-1,reset)
Run:BindToRenderStep("LagoonCamera",Enum.RenderPriority.Camera.Value+1,function(dt)
    local cam=workspace.CurrentCamera
    local c=player.Character
    local h=c and c:FindFirstChildOfClass("Humanoid")
    mark.TextTransparency=math.clamp(1-(directionUntil-os.clock())*3,0,1)
    if not cam or not h or cam.CameraType==Enum.CameraType.Scriptable then return end
    local alive=h.Health>0 and not player:GetAttribute("OudLagoonMenuOpen")
    local dash=c:GetAttribute("CombatVFXState")=="Dodging"
    local sprint=h:GetAttribute(Dash.SprintIntentAttribute)
    local goal=alive and (dash and 5 or sprint and 3 or 0) or -4
    fov+=(goal-fov)*(1-math.exp(-11*dt))
    local amount=player:GetAttribute("Shake") or 1
    local strength=impulse*amount
    local before=cam.CFrame
    local kick=math.sin(os.clock()*63)*strength
    -- Keep the optical center clear in third person. Respect an existing shift-lock
    -- offset and pull the camera back in at walls instead of clipping through them.
    local root=c:FindFirstChild("HumanoidRootPart")
    local aiming=alive and root and player:GetAttribute("SpellAiming")
    local depth=aiming and (before.Position-cam.Focus.Position).Magnitude or 0
    local offset=0
    if depth>1.5 then
        local lateral=before:PointToObjectSpace(root.Position).X
        offset=math.clamp(2.15+lateral,0,2.15)*math.clamp((depth-1.5)/2,0,1)
    end
    shoulder+=(offset-shoulder)*(1-math.exp(-15*dt))
    if shoulder>0.01 then
        local wall=workspace:Spherecast(before.Position,0.3,before.RightVector*shoulder,obstruction)
        if wall then shoulder=math.max(0,wall.Distance-0.1) end
    else
        shoulder=0
    end
    cam.CFrame=before*CFrame.new(shoulder,0,0)*CFrame.Angles(math.rad(kick*0.68),math.rad(kick*side*0.45),math.rad(strength*side*0.25))
    lastOffset={Before=before,After=cam.CFrame}
    lastCamera=cam
    original=cam.FieldOfView
    cam.FieldOfView=math.clamp(original+fov*amount+strength*2,1,120)
    applied=cam.FieldOfView
    impulse*=math.exp(-17*dt)
end)
script.Destroying:Connect(function()
    Run:UnbindFromRenderStep("LagoonReset")
    Run:UnbindFromRenderStep("LagoonCamera")
    reset()
    gui:Destroy()
end)
