local modules = {}
local function require(m) return assert(m) end
local function typeof(t) return t.IsA and "Instance" or type(t) end
local Shared = {Config={},Weapons={},Constants={},Combat={}}
local game = {GetService=function() return {Shared=Shared,IsStudio=function() return true end} end}
local script={Parent=modules}
local vectorLib=vector
local vector={}
local mt={}
function vector.create(x,y,z) return setmetatable({x=x,y=y,z=z},mt) end
function vector.magnitude(v) return math.sqrt(v.x*v.x+v.y*v.y+v.z*v.z) end
mt.__index=function(a,k)
 if k=="Magnitude" then return vector.magnitude(a) end
 if k=="Unit" then return a*(1/a.Magnitude) end
 if k=="Dot" then return function(a,b) return a.x*b.x+a.y*b.y+a.z*b.z end end
end
mt.__add=function(a,b) return vector.create(a.x+b.x,a.y+b.y,a.z+b.z) end
mt.__sub=function(a,b) return vector.create(a.x-b.x,a.y-b.y,a.z-b.z) end
mt.__unm=function(a) return a*(-1) end
mt.__mul=function(a,b) if type(b)=="number" then return vector.create(a.x*b,a.y*b,a.z*b) end return vector.create(a.x*b.x,a.y*b.y,a.z*b.z) end
local Vector3={new=vector.create,yAxis=vector.create(0,1,0)}
local Color3={fromRGB=vector.create}
local RaycastParams={new=function() return {} end}
local workspace={Raycast=function(_,_,v) return v.y == -7 end, Blockcast=function() end,GetServerTimeNow=function() return 10 end}
local Random={new=function() return {NextNumber=function() return 0.25 end,NextInteger=function() return 1 end} end}
Shared.Config.WeaponComboConfig=(function()
-- MODULE ReplicatedStorage/Shared/Config/WeaponComboConfig.lua
end)()
Shared.Config.WeaponComboConfig.Validate()
Shared.Weapons.WeaponRegistry={}
Shared.Constants.CombatStates=(function()
-- MODULE ReplicatedStorage/Shared/Constants/CombatStates.lua
end)()
Shared.Config.MagicConfig=(function()
-- MODULE ReplicatedStorage/Shared/Config/MagicConfig.luau
end)()
local config=(function()
-- MODULE ReplicatedStorage/Shared/Config/EnemyConfig.lua
end)()
config.Validate()
local combo=(function()
-- MODULE ServerScriptService/Services/ComboService.lua
end)()
modules.ComboService=combo
local h={Health=150,MaxHealth=150}
local m={GetAttribute=function() return nil end,Parent=true,IsA=function() return true end, FindFirstChildOfClass=function() return h end}
local action,attack,enemy
modules.CombatService={GetWeapon=function() return "Sword",{AttackRange=9} end,
PerformNPCMove=function(_,_,move) action=move return true end,
BeginNPCDashAttack=function() action="DashLight" return true end}
modules.CombatStateService={GetState=function() return enemy or "Idle" end,GetAttackAnimationState=function() return attack end,GetAbility=function() end,GetDashLightCooldownRemaining=function() return 0 end}
modules.AbilityService={Use=function(_,_,id,aim) assert(vector.magnitude(aim)>0.99) action=id return true end}
modules.MagicService={CastNPC=function(_,_,elements,form,aim) assert(math.abs(vector.magnitude(aim)-1)<0.001) action=next(elements)..form return true end}
modules.DashService={PerformNPCDodge=function(_,_,dir) action=dir return true,1 end}
Shared.Combat.DodgeDirections={ToWorld=function() return vector.create(1,0,0) end}
local ai=(function()
-- MODULE ServerScriptService/Services/DuelistAI.luau
end)()
local zero=vector.create(0,0,0)
local target={Position=vector.create(4,0,0),Parent=m,AssemblyLinearVelocity=zero,CFrame={LookVector=vector.create(-1,0,0)}}
local entry={Model=m,Root={Position=zero,CFrame={},Size=vector.create(2,2,1)},Home={Position=zero},Humanoid=h,Config=config.Types.TrainingEnemy,DuelTarget=target,NextDecisionAt=0}
local profile=config.Profiles.Duelist
for _,start in {"Light1","DashLight"} do
 assert(combo:BeginSeries(m,"Sword",1,start=="DashLight" and start or nil))
 ai.Busy(entry,profile,"Attacking")
 assert(not combo:GetContinuation(m,1,os.clock()))
 for id=1,2 do
  assert(combo:ConfirmHit(m,id))
  ai.Busy(entry,profile,"Attacking")
  assert(combo:GetContinuation(m,id,os.clock())=="Light"..(id+1))
  assert(combo:Advance(m,id+1,id,os.clock()))
 end
 assert(combo:ConfirmHit(m,3))
 ai.Busy(entry,profile,"Attacking")
 assert(not combo:GetContinuation(m,3,os.clock()))
 combo:Reset(m,"Parried")
 assert(not combo:GetContinuation(m,3,os.clock()))
end
local function step(distance,t,expected)
 action=nil
 target.Position=vector.create(distance,0,0)
 ai.Decide(entry,profile,target,distance,true,t)
 assert(action==expected,tostring(action).." expected "..expected)
end
step(4,1,"Light1")
step(4,2,"SwordUppercut")
enemy="Blocking"
step(4,3,"Heavy")
enemy=nil
step(18,4,"WindProjectile")
step(18,5,"Forward")
target.Position=vector.create(6,0,0)
ai.Busy(entry,profile,"Dodging")
assert(action=="DashLight")
step(30,8,"WindArea")
h.Health=50
step(15,12,"WindSelf")
attack={Phase="Startup",StartedAt=9.84,Duration=0.2}
step(5,13,"Left")
attack={Phase="Recovery",StartedAt=9.95,Duration=0.65}
step(5,14,"Heavy")
attack=nil
entry.MeleeIndex=4
step(4,18,"FireSelf")
entry.MeleeIndex=4
step(7,22,"FireForward")
assert(combo:BeginSeries(m,"Sword",11))
combo:ConfirmHit(m,11)
ai.Busy(entry,profile,"Attacking")
assert(combo:GetContinuation(m,11,os.clock()))
combo:Reset(m,"Parried")
assert(not combo:GetContinuation(m,11,os.clock()))
for _,rtt in {0.15,0.18,0.20,0.25} do
 local response = rtt + 0.18
 assert(response < profile.FinisherParryWindow and response < profile.Startup.Light3)
 assert(response + 0.20 < profile.ParriedStun)
 if rtt <= 0.20 then assert(response < profile.Startup.Light1) end
end
-- Before perception, an existing attack plan should continue exactly as if the
-- opponent hadn't started an attack. Freezing immediately would leak their input.
local control = table.clone(entry)
attack = nil
action = nil
ai.Decide(control,profile,target,5,true,24)
local expected = action
assert(expected == "Light1")
attack={Phase="Startup",StartedAt=9.89,Duration=0.2}
action=nil
ai.Decide(entry,profile,target,5,true,24)
assert(action==expected and entry.RespondedAt~=attack.StartedAt,"reaction before the configured delay")
local function response(dodge, parry, block, expectedAction)
 local options=table.clone(profile)
 options.DodgeChance,options.ParryChance,options.BlockChance=dodge,parry,block
 local e=table.clone(entry)
 e.RespondedAt=nil
 modules.CombatStateService.StartBlock=function(_,_,guardOnly)
  action=guardOnly and "Guard" or "Parry"
  return true
 end
 attack={Phase="Startup",StartedAt=9.82,Duration=0.25}
 action=nil
 ai.Decide(e,options,target,5,true,25)
 assert(action==expectedAction, tostring(action))
end
response(0,0,1,"Guard")
response(0,1,0,"Parry")
response(1,0,0,"Left")
print("Duelist scenarios and timing budgets passed")

