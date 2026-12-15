-- Field notes: reading one marks roughly where a living heart is. The note keeps its mark, so it can be shared.
if isClient() then return end

local Commands = require "PlagueHearts/Commands"
local Config = require "PlagueHearts/Config"
local State = require "PlagueHearts/State"
local World = require "PlagueHearts/World"

local Clues = { NOTE = "PlagueHearts.FieldNote" }

local function offset() return World.rng(-Config.CLUE_OFFSET, Config.CLUE_OFFSET) end

function Clues.onNoteRead(player, item)
    if not item or item:getFullType() ~= Clues.NOTE then return end
    local md = item:getModData()
    if not md.ph_heart then
        local alive = State.alive()
        local heart = alive[1] and alive[World.rng(1, #alive)]
        if heart then md.ph_heart, md.ph_x, md.ph_y = heart.id, heart.x + offset(), heart.y + offset() end
    end
    local heart = State.heart(md.ph_heart)
    if heart and heart.status ~= "destroyed" then
        Commands.reply(player, "clue", { x = md.ph_x, y = md.ph_y, tier = heart.tier })
    else
        Commands.reply(player, "clue", { cleared = true })
    end
end

return Clues
