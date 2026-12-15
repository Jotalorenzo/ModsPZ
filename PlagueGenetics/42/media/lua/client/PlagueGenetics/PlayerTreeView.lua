-- What the window of the personal tree says and where everything goes. No drawing and no decisions: what can be bought comes in
-- state.view, from the server (PlayerTree.view). state = ClientState.get(), nil while it has not arrived. cfg = Config.get().
if isServer() then return end

local Catalog = require "PlagueGenetics/Catalog"
local Notifications = require "PlagueGenetics/Notifications"
local PlayerTree = require "PlagueGenetics/core/PlayerTree"
local Style = require "PlagueGenetics/Style"

local View = {}

local PAD, GAP, INNER = 10, 8, 6
local NOTE_LINES = 2
local NOTHING = { points = 0, maxTierParticipated = 0, perks = {}, view = {} }

-- What the server charges, or the client's own options while it has said nothing.
local function costs(state, cfg) return state.levelCosts or cfg.levelCosts end

-- The tier that perk still needs, or nil.
local function missingTier(state, cfg, perk)
    local tier = cfg.levelTierReq[perk.level]
    return tier > state.maxTierParticipated and tier or nil
end

-- The small line of a node, and how the node looks: "owned", "available" or "locked".
function View.node(state, cfg, perkId)
    local perk, entry = Catalog.perk(perkId), state.view[perkId] or { state = "locked" }
    if entry.state == "owned" then return getText("IGUI_PG_tree_owned"), "owned" end
    if entry.reason == "api_version" then return getText("IGUI_PG_tree_unavailable"), "locked" end
    local tier = missingTier(state, cfg, perk)
    if tier and entry.state == "locked" then return getText("IGUI_PG_tree_needs_tier", tier), "locked" end
    return getText("IGUI_PG_tree_cost", costs(state, cfg)[perk.level]), entry.state
end

-- {title, text, note, owned, canBuy, cost, needsCategory}. note: why it cannot be bought, or the chosen weapon category.
function View.detail(state, cfg, perkId)
    state = state or NOTHING
    local perk, entry = Catalog.perk(perkId), state.view[perkId] or { state = "locked" }
    local args = Catalog.textArgs(perk.effects, cfg)
    local detail = { title = getText("IGUI_PG_" .. perkId), text = getText("IGUI_PG_" .. perkId .. "_desc", args[1], args[2]),
        owned = entry.state == "owned", canBuy = entry.state == "available", cost = costs(state, cfg)[perk.level],
        needsCategory = PlayerTree.choosesCategory(perk, Catalog) and not state.combatCategory }
    local tier = missingTier(state, cfg, perk)
    if entry.reason == "tier" and tier then
        detail.note = getText("IGUI_PG_tree_needs_tier_long", tier)
    elseif entry.reason then
        detail.note = Notifications.reason(entry.reason)
        if tier and entry.reason == "chain" then detail.note = detail.note .. ". " .. getText("IGUI_PG_tree_needs_tier", tier) end
    elseif state.combatCategory and Catalog.branchOf(perkId).id == "combat" then
        detail.note = getText("IGUI_PG_tree_category", getText("IGUI_PG_weapon_" .. state.combatCategory))
    end
    return detail
end

-- Its texts in lines that fit in `width`, and the height they take.
function View.detailLines(detail, width)
    local lines = { title = Style.wrap(UIFont.Medium, detail.title, width, 1), text = Style.wrap(UIFont.Small, detail.text, width),
        note = detail.note and Style.wrap(UIFont.Small, detail.note, width, NOTE_LINES) or {} }
    lines.height = Style.lineHeight(UIFont.Medium) + (#lines.text + #lines.note) * Style.lineHeight(UIFont.Small)
    return lines
end

local function widestWord(text)
    local widest = 0
    for word in text:gmatch("%S+") do widest = math.max(widest, Style.width(UIFont.Small, word)) end
    return widest
end

-- The nodes and the names of the branches, without their places. Also the widest word of them all.
local function readTree(state, cfg)
    local nodes, branches, word = {}, {}, 0
    for column, branch in ipairs(Catalog.playerBranches) do
        local name = getText("IGUI_PG_branch_" .. branch.id)
        branches[column] = { text = name }
        word = math.max(word, Style.width(UIFont.Small, name))
        for _, perk in ipairs(branch.perks) do
            local node = { id = perk.id, column = column, level = perk.level }
            node.line, node.look = View.node(state, cfg, perk.id)
            word = math.max(word, widestWord(getText("IGUI_PG_" .. perk.id)), Style.width(UIFont.Small, node.line))
            nodes[#nodes + 1] = node
        end
    end
    return nodes, branches, word
end

-- Gives each node its place and its lines. Returns the height of a row and of all of them.
local function placeNodes(nodes, columnW)
    local titleLines, rows, small, textW = 1, 1, Style.lineHeight(UIFont.Small), columnW - 2 * INNER
    for _, node in ipairs(nodes) do
        node.title = Style.wrap(UIFont.Small, getText("IGUI_PG_" .. node.id), textW, 3)
        node.line = Style.wrap(UIFont.Small, node.line, textW, 1)[1]
        titleLines, rows = math.max(titleLines, #node.title), math.max(rows, node.level)
    end
    local rowH = (titleLines + 1) * small + 2 * INNER
    for _, node in ipairs(nodes) do
        node.x, node.y, node.w, node.h = (node.column - 1) * (columnW + GAP), (node.level - 1) * (rowH + GAP), columnW, rowH
    end
    return rowH, rows * rowH + (rows - 1) * GAP
end

-- Everything worked out for that screen and the current size of the letters. titleBar: height of the title bar of the window.
--   width, height                     of the window
--   hint {lines, x, y}, points, pointsX
--   branches = {{text, x, y, w}}
--   grid {x, y, w, h}, gridHeight     where the nodes are seen and how tall they are together: if it is more, it scrolls
--   nodes = {{id, title = lines, line, look, x, y, w, h}}, relative to the grid
--   detail {x, y, h, textW}, buy {x, y, w, h}
function View.layout(state, cfg, screenW, screenH, titleBar)
    local points = state and getText("IGUI_PG_tree_points", state.points) or getText("IGUI_PG_tree_loading")
    state = state or NOTHING
    local small = Style.lineHeight(UIFont.Small)

    -- The columns are as wide as the widest word, so no word is broken unless the screen is too narrow.
    local nodes, branches, word = readTree(state, cfg)
    local room = math.floor((screenW - 2 * PAD - (#branches - 1) * GAP) / #branches)
    local columnW = math.min(math.ceil(word) + 2 * INNER + 2, room)
    local gridW = #branches * columnW + (#branches - 1) * GAP
    local rowH, gridHeight = placeNodes(nodes, columnW)
    local layout = { nodes = nodes, branches = branches, gridHeight = gridHeight, width = gridW + 2 * PAD, points = points }

    local y = titleBar + PAD
    local pointsW = Style.width(UIFont.Small, points)
    layout.pointsX = layout.width - PAD - pointsW
    layout.hint = { x = PAD, y = y, lines = Style.wrap(UIFont.Small, getText("IGUI_PG_tree_hint"), math.max(1, gridW - pointsW - GAP), 1) }
    y = y + small + GAP
    for i, branch in ipairs(branches) do
        branch.x, branch.y, branch.w = PAD + (i - 1) * (columnW + GAP), y, columnW
        branch.text = Style.wrap(UIFont.Small, branch.text, columnW, 1)[1]
    end
    y = y + small + GAP

    -- As tall as the longest description, so nothing moves when another perk is chosen.
    local buyW, prices = 0, costs(state, cfg)
    for i = 1, #prices do buyW = math.max(buyW, Style.width(UIFont.Small, getText("IGUI_PG_tree_buy", prices[i])) + 24) end
    local detail = { x = PAD, textW = gridW - buyW - GAP, h = small + 14 }
    for _, node in ipairs(nodes) do
        local height = View.detailLines({ title = "", text = View.detail(nil, cfg, node.id).text }, detail.textW).height
        detail.h = math.max(detail.h, height + NOTE_LINES * small)
    end
    layout.grid = { x = PAD, y = y, w = gridW, h = math.max(rowH, math.min(gridHeight, screenH - y - 2 * GAP - detail.h - PAD)) }
    detail.y = y + layout.grid.h + 2 * GAP
    layout.detail, layout.height = detail, detail.y + detail.h + PAD
    layout.buy = { x = PAD + gridW - buyW, y = detail.y, w = buyW, h = small + 14 }
    return layout
end

function View.maxScroll(layout) return math.max(0, layout.gridHeight - layout.grid.h) end

-- The node at that point of the grid, scrolled down by `scroll`, or nil.
function View.nodeAt(layout, x, y, scroll)
    y = y + scroll
    for _, node in ipairs(layout.nodes) do
        if x >= node.x and x < node.x + node.w and y >= node.y and y < node.y + node.h then return node end
    end
    return nil
end

return View
