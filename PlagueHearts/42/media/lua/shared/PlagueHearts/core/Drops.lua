-- What a heart gives: fragments when destroyed, and the cache beside it. Pure.
local API = require "PlagueHearts/API"

local Drops = {}

Drops.FRAGMENT = "PlagueHearts.BioFragment"

-- ctx (optional) is handed to the "fragmentDrop" modifiers: {player = who landed the last blow, heart, tier, participants}.
function Drops.fragmentCount(tier, rng, cfg, ctx)
    local n = rng(cfg.tiers[tier].fragMin, cfg.tiers[tier].fragMax)
    n = API.applyModifiers("fragmentDrop", n, ctx or { tier = tier })
    return math.max(0, math.floor(n + 0.5))
end

local function entry(item, chance, min, max) return { item = item, chance = chance, min = min or 1, max = max or min or 1 } end

-- chance in %. Other mods may insert their own entries.
Drops.CACHES = {
    PlagueCacheT1 = {
        entry("Base.Hat_GasMask", 20), entry("Base.Hat_BuildersRespirator", 25), entry("Base.GasmaskFilter", 45, 1, 2),
        entry("Base.RespiratorFilters", 40), entry("Base.Gloves_Surgical", 50, 1, 2), entry("Base.Bandage", 70, 1, 3),
        entry("Base.AlcoholWipes", 50), entry("Base.Antibiotics", 25), entry("Base.DuctTape", 25), entry("PlagueHearts.Syringe", 25),
        entry("Base.Bullets9mmBox", 25),
    },
    PlagueCacheT2 = {
        entry("Base.HazmatSuit", 45), entry("Base.Oxygen_Tank", 60, 1, 2), entry("Base.Hat_GasMask", 40), entry("Base.GasmaskFilter", 75, 1, 3),
        entry("Base.Gloves_LeatherGloves", 35), entry("Base.DuctTape", 50), entry("Base.FirstAidKit", 40), entry("Base.Disinfectant", 40),
        entry("Base.Antibiotics", 50), entry("PlagueHearts.Syringe", 50), entry("Base.ShotgunShellsBox", 40, 1, 2), entry("Base.Bullets9mmBox", 45, 1, 2),
        entry("Base.Shotgun", 15),
    },
    PlagueCacheT3 = {
        entry("Base.HazmatSuit", 80), entry("Base.Oxygen_Tank", 90, 2, 3), entry("Base.GasmaskFilter", 90, 2, 4), entry("Base.AssaultRifle", 50),
        entry("Base.556Clip", 70, 1, 3), entry("Base.556Box", 90, 2, 4), entry("Base.Vest_BulletArmy", 60), entry("Base.Hat_Army", 50),
        entry("Base.Bag_ALICEpack_Army", 45), entry("Base.FirstAidKit_Military", 70), entry("Base.PipeBomb", 30, 1, 2), entry("Base.Katana", 10),
        entry("PlagueHearts.Syringe", 100), entry("Base.Antibiotics", 80, 1, 2),
    },
}

function Drops.cacheTable(tier) return "PlagueCacheT" .. tier end

-- List of {item, count}.
function Drops.rollCache(tier, rng)
    local entries, list = Drops.CACHES[Drops.cacheTable(tier)], {}
    for i = 1, #entries do
        local e = entries[i]
        if rng(1, 100) <= e.chance then list[#list + 1] = { item = e.item, count = rng(e.min, e.max) } end
    end
    return list
end

return Drops
