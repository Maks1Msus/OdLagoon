local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Remote = require(script.Parent.RemoteService)
local Combat = require(script.Parent.CombatService)
local Targeting = {}

function Targeting.ValidDirection(v)
    return typeof(v) == "Vector3" and v.Magnitude >= 0.99 and v.Magnitude <= 1.01
end

function Targeting.Turn(current, aim, radians)
    local angle = math.acos(math.clamp(current:Dot(aim), -1, 1))
    if angle <= radians or angle < 0.0001 then return aim end
    local tangent = aim - current * current:Dot(aim)
    if tangent.Magnitude < 0.0001 then
        tangent = current:Cross(math.abs(current.Y) < 0.9 and Vector3.yAxis or Vector3.xAxis)
    end
    return (current * math.cos(radians) + tangent.Unit * math.sin(radians)).Unit
end

local function filter(caster)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { caster }
    return params
end

local function actor(part)
    local model = part:FindFirstAncestorOfClass("Model")
    while model and not model:FindFirstChildOfClass("Humanoid") do
        model = model:FindFirstAncestorOfClass("Model")
    end
    return model
end

-- Resolve the release point from server geometry before committing resources.
function Targeting.Prepare(caster, targeting, aim)
    local root = caster:FindFirstChild("HumanoidRootPart")
    if not root then return nil end
    local origin = root.Position + Vector3.new(0, 1, 0)
    local plan = { Origin = origin, Direction = aim, Filter = filter(caster) }
    if targeting.Type == "Area" then
        local hit = workspace:Raycast(origin, aim * targeting.Range, plan.Filter)
        local endpoint = hit and hit.Position or origin + aim * targeting.Range
        local groundFilter = plan.Filter
        if hit then
            local model = actor(hit.Instance)
            if model then
                groundFilter = filter(caster)
                groundFilter.FilterDescendantsInstances = { caster, model }
            elseif hit.Normal.Y < 0.45 then
                endpoint = endpoint + hit.Normal * 0.3
            end
        end
        local ground = workspace:Raycast(endpoint + Vector3.yAxis * 0.4, -Vector3.yAxis * targeting.Range, groundFilter)
        if not ground or ground.Normal.Y < 0.45 or actor(ground.Instance)
            or (ground.Position - origin).Magnitude > targeting.Range + 0.5 then return nil end
        plan.Center = ground.Position + Vector3.yAxis * 0.15
    end
    return plan
end

-- Only gameplay is simulated here. Clients reconstruct visuals against the server clock.
local active = {}
local serial = 0
local function emit(ctx, plan, stage, point)
    local t = ctx.Targeting
    local payload = {
        Stage = stage, Id = plan.Id, ServerTime = workspace:GetServerTimeNow(),
        Origin = point, Direction = plan.Direction, Caster = ctx.Caster, Ability = ctx.AbilityId,
        Form = t.Type, Color = ctx.Color, Radius = t.Radius, Range = t.Range,
        Duration = t.Duration, Speed = t.Speed, Width = t.Width,
    }
    for _, player in Players:GetPlayers() do
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if root and (root.Position - point).Magnitude <= 160 then
            Remote:GetEvent("SpellFX"):FireClient(player, payload)
        end
    end
end

local function scan(ctx, plan, center, box)
    local overlap = OverlapParams.new()
    overlap.FilterDescendantsInstances = { ctx.Caster }
    local targeting = ctx.Targeting
    local parts
    if box then
        parts = workspace:GetPartBoundsInBox(box, Vector3.new(targeting.Width, 6, targeting.Range), overlap)
    else
        if targeting.Type == "Area" then
            local d = targeting.Radius * 2
            parts = workspace:GetPartBoundsInBox(CFrame.new(center + Vector3.yAxis * 2), Vector3.new(d, 9, d), overlap)
        else
            parts = workspace:GetPartBoundsInRadius(center, targeting.Radius, overlap)
        end
    end
    local seen = {}
    for _, part in ipairs(parts) do
        local target = actor(part)
        if target and not seen[target] then
            seen[target] = true
            local root = target:FindFirstChild("HumanoidRootPart")
            local delta = root and root.Position - center
            local area = targeting.Type == "Area"
            local inside = delta and (box or (area and delta.Y >= -1.5 and delta.Y <= 6
                and Vector3.new(delta.X, 0, delta.Z).Magnitude <= targeting.Radius)
                or (not area and delta.Magnitude <= targeting.Radius))
            if inside then
                local origin = area and center + Vector3.yAxis * 2 or center
                local hit = workspace:Raycast(origin, root.Position - origin, plan.Filter)
                if not hit or hit.Instance:IsDescendantOf(target) then
                    Combat:ApplyAbilityEffect(ctx, target, center)
                    if ctx.Combat.ParryCaster and not ctx.StillCasting() then return end
                end
            end
        end
    end
end

local function step(effect, dt)
    local ctx, plan = effect.Context, effect.Plan
    local t = ctx.Targeting
    if t.Type == "Area" then
        effect.Age += dt
        if effect.Age >= t.Duration then return true end
        if effect.Age >= effect.Next then
            effect.Next += t.TickRate
            scan(ctx, plan, plan.Center)
        end
        return false
    end
    local distance = math.min(effect.Left, t.Speed * dt)
    if distance <= 0 then return false end
    local delta = plan.Direction * distance
    local hit = workspace:Spherecast(effect.Position, t.Radius, delta, plan.Filter)
    if hit or distance >= effect.Left then
        emit(ctx, plan, "Impact", hit and hit.Position or effect.Position + delta)
        local target = hit and actor(hit.Instance)
        if target then Combat:ApplyAbilityEffect(ctx, target, effect.Position) end
        return true
    end
    effect.Left -= distance
    effect.Position += delta
    return false
end

RunService.Heartbeat:Connect(function(dt)
    for i = #active, 1, -1 do
        local ok, done = pcall(step, active[i], dt)
        if not ok then warn("[Targeting]", done) end
        if not ok or done then table.remove(active, i) end
    end
end)

function Targeting.Release(ctx, plan)
    local t = ctx.Targeting
    serial += 1
    plan.Id = serial
    emit(ctx, plan, "Release", plan.Center or plan.Origin)
    if t.Type == "Projectile" then
        table.insert(active, { Context = ctx, Plan = plan, Left = t.Range, Position = plan.Origin })
    elseif t.Type == "Forward" then
        local box = CFrame.lookAt(plan.Origin, plan.Origin + plan.Direction) * CFrame.new(0, 0, -t.Range / 2)
        scan(ctx, plan, plan.Origin, box)
    elseif t.Type == "Area" then
        scan(ctx, plan, plan.Center)
        table.insert(active, { Context = ctx, Plan = plan, Age = 0, Next = t.TickRate })
    elseif t.Type == "Self" then
        if ctx.Combat.Restore then Combat:ApplyAbilityEffect(ctx, ctx.Caster, plan.Origin)
        else scan(ctx, plan, plan.Origin) end
    end
end
return Targeting
