-- The genetic samples on the screen: whose they are and what they are worth. Only texts: the server knows the truth.
if isServer() then return end

require "ISUI/ISToolTipInv"

local Samples = { TYPE = "PlagueGenetics.GeneticSample" }

-- The game passes the tooltip through getText, which formats it: a % in a name has to be doubled.
local function plain(text)
    local escaped = tostring(text):gsub("%%", "%%%%")
    return escaped
end

-- The game shows the tooltip of the item, which here depends on its data: it is written in this client only.
function Samples.describe(item)
    if not item or item:getFullType() ~= Samples.TYPE then return end
    local md = item:getModData()
    if md.pg_owner and md.pg_value then item:setTooltip(plain(getText("Tooltip_PG_GeneticSample_of", md.pg_owner, md.pg_value))) end
end

-- The sample of that list of clicked items that this player can use, or nil. In single player all are theirs, see Death.claim.
function Samples.usable(player, items)
    for i = 1, #items do
        for _, item in ipairs(items[i].items or { items[i] }) do
            if item:getFullType() == Samples.TYPE and (not isClient() or item:getModData().pg_owner == player:getUsername()) then return item end
        end
    end
    return nil
end

local setItem = ISToolTipInv.setItem
function ISToolTipInv:setItem(item)
    Samples.describe(item)
    return setItem(self, item)
end

local new = ISToolTipInv.new
function ISToolTipInv:new(item)
    Samples.describe(item)
    return new(self, item)
end

return Samples
