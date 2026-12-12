local Config = {
    DefaultSlots = { Slot1 = "SwordUppercut", Slot2 = "", Slot3 = "", Slot4 = "" },
    Bindings = {
        Light = "MouseButton1", Heavy = "R", Block = "F", Dash = "Q", Weapon = "Two",
        Slot1 = "Z", Slot2 = "X", Slot3 = "C", Slot4 = "V", MagicMode = "G", CastMagic = "T",
        Fire = "One", Wind = "Three", Projectile = "Seven", Forward = "Eight", Area = "Nine", Self = "Zero",
    },
    ActionOrder = { "Slot1", "Slot2", "Slot3", "Slot4", "MagicMode", "CastMagic",
        "Fire", "Wind", "Projectile", "Forward", "Area", "Self", "Light", "Heavy", "Block", "Dash", "Weapon" },
    CombatKeys = { Light=true, Heavy=true, Block=true, Dash=true, Weapon=true },
    CastSpeed = { Startup = 0.35, Active = 0.25, Recovery = 0.45 },
    TurnScale = 0.4,
    AimRadiansPerSecond = math.rad(200),
}
-- Exclude locomotion, combat, chat, character menu and Roblox system shortcuts.
local allowed = {}
for _, key in ipairs({ "MouseButton1", "MouseButton3", "R", "F", "Q", "Z","X","C","V","G","T","H","J","K","L","Y","U","I","O","P","N","M",
    "One","Two","Three","Four","Five","Six","Seven","Eight","Nine","Zero" }) do allowed[key] = true end

function Config.CanBind(bindings, action, key)
    if not Config.Bindings[action] or not allowed[key] then return false end
    if key:match("^Mouse") and not Config.CombatKeys[action] then return false end
    for other, name in pairs(bindings) do
        if other ~= action and name == key then return false end
    end
    return true
end
-- Keep valid legacy choices, including keys now used by a new default.
function Config.Normalize(saved)
    local out, used = {}, {}
    for _, action in ipairs(Config.ActionOrder) do
        local key = type(saved) == "table" and saved[action]
        if type(key) == "string" and Config.CanBind(out, action, key) then
            out[action], used[key] = key, true
        end
    end
    for _, action in ipairs(Config.ActionOrder) do
        if not out[action] then
            local key = Config.Bindings[action]
            if used[key] then
                for _, free in ipairs({"H","J","K","L","N","M","U","Y","I","O","P","Four","Five","Six","Z","X","C","V","T","G","Q","R","F","One","Two","Three","Seven","Eight","Nine","Zero"}) do
                    if not used[free] then key = free break end
                end
            end
            out[action], used[key] = key, true
        end
    end
    return out
end
return Config
