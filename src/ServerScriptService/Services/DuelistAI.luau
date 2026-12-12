-- Server-only decisions. Combat services own hit confirmation, costs and cooldowns.
local Shared = game:GetService("ReplicatedStorage").Shared
local States = require(Shared.Constants.CombatStates)
local MagicConfig = require(Shared.Config.MagicConfig)
local State = require(script.Parent.CombatStateService)
local Combat = require(script.Parent.CombatService)
local Combo = require(script.Parent.ComboService)
local Dash = require(script.Parent.DashService)
local Ability = require(script.Parent.AbilityService)
local Magic = require(script.Parent.MagicService)
local Directions = require(Shared.Combat.DodgeDirections)
local Duelist = {}
local random = Random.new()

local function aimAt(entry, target, form, intensity, element)
    local offset = target.Position - entry.Root.Position - Vector3.yAxis
    local velocity = target.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
    if form == "Projectile" then
        local speed = MagicConfig.Elements[element].Speed * MagicConfig.Intensity[intensity].Speed
        offset += velocity * math.min(0.55, offset.Magnitude / speed)
    elseif form == "Area" then
        offset += velocity * 0.18 - Vector3.yAxis * 3
    end
    return offset.Magnitude > 0.01 and offset.Unit or entry.Root.CFrame.LookVector
end

local function cast(entry, target, profile, now, element, form, intensity)
    local aim = aimAt(entry, target, form, intensity, element)
    if not Magic:CastNPC(entry.Model, { [element] = intensity }, form, aim) then return false end
    entry.NextSpell = now + profile.SpellInterval
    entry.Form, entry.Element, entry.Intensity = form, element, intensity
    return true
end

local function visible(entry, target)
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = { entry.Model, target.Parent }
    params.RespectCanCollide = true
    return not workspace:Raycast(entry.Root.Position, target.Position - entry.Root.Position, params)
end

local function dodge(entry, direction, travel)
    local root = entry.Root
    local vector = Directions.ToWorld(root.CFrame, direction)
    if not vector then return false end
    local endPoint = root.Position + vector * travel
    if (endPoint - entry.Home.Position).Magnitude > entry.Config.LeashRange then return false end
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = { entry.Model }
    params.RespectCanCollide = true
    if workspace:Blockcast(root.CFrame, root.Size * 0.8, vector * travel, params)
        or not workspace:Raycast(endPoint, -Vector3.yAxis * 7, params) then return false end
    return Dash:PerformNPCDodge(entry.Model, direction, travel)
end

local function defend(entry, profile, target, distance, now)
    local enemy = target.Parent
    local attack = State:GetAttackAnimationState(enemy)
    local castState = State:GetAbility(enemy)
    local action = attack or castState
    if not action or action.Phase ~= "Startup" then return false end
    if attack then
        local _, weapon = Combat:GetWeapon(enemy)
        if distance > weapon.AttackRange + 2 then return false end
    elseif castState.AbilityId:find("Wind:%d:Self") then
        return false
    end
    if distance > 0.1 and target.CFrame.LookVector:Dot((entry.Root.Position - target.Position).Unit) < 0.15
        and not (castState and castState.AbilityId:find("Self")) then return false end
    local time = workspace:GetServerTimeNow()
    local remaining = (action.PhaseEndsAt or action.StartedAt + action.Duration) - time
    if remaining <= 0 then return false end
    if time - action.StartedAt < profile.ReactionTime then return false end
    if remaining > 0.14 then return true end
    if entry.RespondedAt == action.StartedAt then return false end
    entry.RespondedAt = action.StartedAt
    local roll = random:NextNumber()
    if roll < profile.DodgeChance or distance > 11 then
        local left = random:NextNumber() < 0.5
        if dodge(entry, left and "Left" or "Right", 9)
            or dodge(entry, left and "Right" or "Left", 9) or dodge(entry, "Backward", 10) then
            return true
        end
    end
    -- A failed dodge must not turn into a free parry.
    if roll < profile.DodgeChance then return false end
    local parry = roll < profile.DodgeChance + profile.ParryChance
    if (parry or roll < profile.DodgeChance + profile.ParryChance + profile.BlockChance)
        and State:StartBlock(entry.Model, not parry) then
        entry.BlockEndsAt = now + (parry and entry.Config.ParryDuration or entry.Config.BlockDuration)
        return true
    end
    return false
end

function Duelist.Busy(entry, profile, state)
    local model, target = entry.Model, entry.DuelTarget
    if state == States.Stunned then
        if entry.TryParry == nil then entry.TryParry = random:NextNumber() < profile.ComboParryChance end
        local source = target and target.Parent and State:GetAttackAnimationState(target.Parent)
        if entry.TryParry and source and source.Phase == "Startup"
            and workspace:GetServerTimeNow() - source.StartedAt >= profile.ReactionTime
            and State:TryComboParry(model) then
            entry.BlockEndsAt = os.clock() + entry.Config.ParryDuration
        end
        return
    end
    if not target or not target.Parent then return end
    local distance = (target.Position - entry.Root.Position).Magnitude
    if state == States.Attacking then
        local swing = State:GetAttackAnimationState(model)
        if swing and swing.Phase == "Recovery" then
            local incoming = State:GetAttackAnimationState(target.Parent)
            if incoming and incoming.Phase == "Startup" and defend(entry, profile, target, distance, os.clock()) then
                return
            end
        end
        local combo = Combo:GetComboState(model)
        local _, weapon = Combat:GetWeapon(model)
        if combo.HitConfirmed and not combo.BufferedAttack and Combo:GetNextMove(model)
            and distance <= weapon.AttackRange + 1 then
            Combo:BufferAttack(model)
        end
    elseif state == States.Dodging and entry.ForwardId and distance <= 7 then
        Combat:BeginNPCDashAttack(model, entry.ForwardId)
    elseif state == States.UsingAbility then
        local ability = State:GetAbility(model)
        if ability and ability.Phase == "Startup" then
            Ability:SetAim(model, ability.CastId, aimAt(entry, target, entry.Form, entry.Intensity, entry.Element))
        end
    end
end

local function pressure(character)
    return (character:GetAttribute("CombatPosture") or 0) / math.max(1, character:GetAttribute("CombatMaxPosture") or 100)
end

local function reposition(entry, target, retreat)
    local root = entry.Root
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = {entry.Model, target.Parent}
    params.RespectCanCollide = true
    local side = random:NextNumber() < 0.5 and -1 or 1
    for _, sign in {side, -side} do
        local offset = root.CFrame.RightVector * sign * 4 - root.CFrame.LookVector * (retreat and 5 or 0)
        local goal = root.Position + offset
        if (goal - entry.Home.Position).Magnitude < entry.Config.LeashRange - 1
            and not workspace:Blockcast(root.CFrame, root.Size * 0.9, offset, params)
            and workspace:Raycast(goal, -Vector3.yAxis * 6, params) then return goal end
    end
end

-- Return true to close the distance. Otherwise hold position and face the target.
function Duelist.Decide(entry, profile, target, distance, facing, now)
    local model = entry.Model
    entry.ForwardId, entry.TryParry = nil, nil
    if target ~= entry.DuelTarget then
        entry.DuelTarget = target
        entry.NextDecisionAt = now + profile.ReactionTime
    end
    if not visible(entry, target) then return true, nil, true end
    if not facing then return false end
    if defend(entry, profile, target, distance, now) then
        entry.StepUntil = nil
        return false
    end
    if entry.StepUntil and now < entry.StepUntil then return false, entry.StepGoal end
    if now < entry.NextDecisionAt then return distance > 8 end
    entry.NextDecisionAt = now + 0.12
    local enemyState = State:GetState(target.Parent)
    local ready = now >= (entry.NextSpell or 0)
    if ready and entry.Humanoid.Health < entry.Humanoid.MaxHealth * 0.55
        and distance > 9 and now >= (entry.NextHeal or 0)
        and cast(entry, target, profile, now, "Wind", "Self", 2) then
        entry.NextHeal = now + profile.HealInterval
        return false
    end
    local retreat = pressure(model) > 0.77 or (profile.Ranged and distance < 10)
    if distance < 13 and now >= (entry.NextStep or 0) and (retreat or
        (distance >= 6 and enemyState == States.Idle and random:NextNumber() < 0.16)) then
        entry.NextStep = now + (retreat and 1.15 or 2.5)
        entry.StepGoal = reposition(entry, target, retreat)
        if entry.StepGoal then
            entry.StepUntil = now + (retreat and 0.44 or 0.29)
            return false, entry.StepGoal
        end
    end
    if profile.Ranged and (model:GetAttribute("Mana") or 100) >= 5 and not model:GetAttribute("GateOverloaded") then
        if ready then
            local index = entry.RangeIndex or 0
            local form = distance < 10 and "Forward" or (index % 2 == 0 and "Area" or "Projectile")
            if cast(entry, target, profile, now, index % 3 == 0 and "Fire" or "Wind", form, random:NextInteger(1, 2)) then
                entry.RangeIndex = index + 1
                return false
            end
        elseif distance <= 24 then return false end
    end
    if distance > 8 then
        if not profile.Ranged and distance >= 12 and distance <= 24 and State:GetDashLightCooldownRemaining(model) <= 0
            and (not ready or entry.OpenWithDash) then
            local ok, id = dodge(entry, "Forward", distance - 3)
            if ok then
                entry.ForwardId = id
                entry.OpenWithDash = false
                return false
            end
        end
        if ready then
            local index = entry.RangeIndex or 0
            local form = distance <= 11 and "Forward" or (index % 2 == 0 and "Projectile" or "Area")
            local element = math.floor(index / 2) % 2 == 0 and "Wind" or "Fire"
            if cast(entry, target, profile, now, element, form, random:NextInteger(1, 2)) then
                entry.RangeIndex = index + 1
                entry.OpenWithDash = true
                return false
            end
        end
        return true
    end
    if enemyState == States.Dodging or enemyState == States.Ragdolled then return false end
    local options = { Strength = entry.Config.Strength }
    local index = entry.MeleeIndex or 0
    local swing = State:GetAttackAnimationState(target.Parent)
    local punish = swing and swing.Phase == "Recovery"
        and swing.StartedAt + swing.Duration - workspace:GetServerTimeNow() > 0.32
    if enemyState == States.Blocking or pressure(target.Parent) >= 0.72 or punish or index % 5 == 3 then
        if Combat:PerformNPCMove(model, "Heavy", options) then
            entry.MeleeIndex = index + 1
            return false
        end
    end
    if index % 5 == 1 and Ability:Use(model, "SwordUppercut", aimAt(entry, target)) then
        entry.Form = nil
        entry.MeleeIndex = index + 1
        return false
    end
    if ready and index % 5 == 4 then
        local pulse = distance < 5.5 and random:NextNumber() < 0.5
        local element = (pulse or random:NextNumber() < 0.5) and "Fire" or "Wind"
        if cast(entry, target, profile, now, element,
            pulse and "Self" or "Forward", random:NextInteger(1, 2)) then
            entry.MeleeIndex = index + 1
            return false
        end
    end
    if Combat:PerformNPCMove(model, "Light1", options) then entry.MeleeIndex = index + 1 end
    return false
end

return Duelist
