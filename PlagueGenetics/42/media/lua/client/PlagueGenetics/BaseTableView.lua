-- What the window of the base says and where everything goes. No drawing and no decisions: levels, costs and what is missing come
-- in state.view, from the server (BaseTree.view). state = ClientState.base(), never nil. cfg = Config.get(), only for the numbers
-- of the descriptions.
if isServer() then return end

local Catalog = require "PlagueGenetics/Catalog"
local FieldLab = require "PlagueGenetics/core/FieldLab"
local Notifications = require "PlagueGenetics/Notifications"
local Style = require "PlagueGenetics/Style"

local View = {}

local PAD, GAP, INNER = 10, 8, 8
local FONT = UIFont.Small

local function widest(texts)
    local width = 0
    for i = 1, #texts do width = math.max(width, Style.width(FONT, texts[i])) end
    return width
end

-- The row of a branch, without its place: {branch, name, level, look, next, title, text, note, buy = {text}}.
--   look: "available", "locked" or "max"     next: the level its button buys     buy: nil when the branch is complete
local function readRow(branch, entry, cfg, nameW, textW)
    local row = { branch = branch.id, look = entry.state, name = Style.wrap(FONT, getText("IGUI_PG_branch_" .. branch.id), nameW, 2),
        level = getText("IGUI_PG_base_level", entry.level, #branch.levels), text = {}, note = {} }
    if entry.state == "max" then
        row.title = Style.wrap(FONT, getText("IGUI_PG_base_complete"), textW)
        return row
    end
    row.next = entry.level + 1
    local upgrade = branch.levels[row.next]
    local args = Catalog.textArgs(upgrade.effects, cfg)
    row.title = Style.wrap(FONT, getText("IGUI_PG_base_next", getText("IGUI_PG_" .. upgrade.id)), textW)
    row.text = Style.wrap(FONT, getText("IGUI_PG_" .. upgrade.id .. "_desc", args[1], args[2]), textW)
    row.buy = { text = getText("IGUI_PG_base_buy", entry.cost) }
    if entry.state == "locked" then
        local note = entry.tier and getText("IGUI_PG_base_needs_tier", entry.tier) or Notifications.reason(entry.reason, "base")
        row.note = Style.wrap(FONT, note, textW)
    end
    return row
end

local function logText(entry)
    if entry.upgradeId then return getText("IGUI_PG_base_log_upgrade", entry.username, getText("IGUI_PG_" .. entry.upgradeId)) end
    return getText("IGUI_PG_base_log_deliver", entry.username, entry.count, entry.points)
end

local function radarText(entry)
    local direction = getText("IGUI_PG_dir_" .. FieldLab.direction(entry.dx, entry.dy))
    if entry.tier then return getText("IGUI_PG_radar_heart_tier", entry.distance, direction, entry.tier) end
    return getText("IGUI_PG_radar_heart", entry.distance, direction)
end

-- The radar and the hazmat table, between the branches and the log. Returns where the next thing goes.
function View.fieldLab(layout, state, garments, at, rowW, textW, line)
    layout.radar, layout.suitLines, layout.garments = {}, {}, {}
    if state.radar then
        layout.radarTitle = { text = getText("IGUI_PG_radar_title"), x = 0, y = at }
        at = at + line + 4
        for i = 1, #state.radar do
            layout.radar[#layout.radar + 1] = { text = Style.wrap(FONT, radarText(state.radar[i]), rowW, 1)[1], x = 0, y = at }
            at = at + line
        end
        local more = (state.radarTotal or #state.radar) - #state.radar
        local note = #state.radar == 0 and getText("IGUI_PG_radar_empty") or more > 0 and getText("IGUI_PG_radar_more", more) or nil
        if note then
            layout.radar[#layout.radar + 1] = { text = Style.wrap(FONT, note, rowW, 1)[1], x = 0, y = at }
            at = at + line
        end
        at = at + GAP
    end
    if state.suitRepair then
        layout.suitTitle = { text = getText("IGUI_PG_suit_title"), x = 0, y = at }
        at = at + line + 4
        local label = getText("IGUI_PG_suit_repair")
        local buttonW = math.ceil(Style.width(FONT, label)) + 24
        if #garments == 0 then
            layout.suitLines[1] = { text = Style.wrap(FONT, getText("IGUI_PG_suit_none"), rowW, 1)[1], x = 0, y = at }
            at = at + line
        end
        for i = 1, #garments do
            local height = line + 8
            layout.garments[i] = { id = garments[i].id, text = Style.wrap(FONT, garments[i].name, rowW - buttonW - GAP, 1)[1], x = INNER, y = at + 4,
                button = { text = label, x = rowW - buttonW, y = at, w = buttonW, h = height } }
            at = at + height + 4
        end
        at = at + GAP
    end
    return at
end

-- Everything worked out for that screen and the current size of the letters. titleBar: height of the title bar of the window.
--   width, height                           of the window
--   points, delivered = lines, pointsX, pointsY     the two texts of the top, one below the other
--   deliver {x, y, w, h}                    its button
--   body {x, y, w, h}, contentHeight        where the branches and the log are seen and how tall they are together: it may scroll
--   rows = {{...readRow, x, y, w, h, nameX, textX, buy = {text, x, y, w, h}}}, logTitle {text, x, y}, log = {{text, x, y}}:
--   radarTitle {text, x, y}, radar = {{text, x, y}}      only with the radar (state.radar); its hearts, nearest first
--   suitTitle {text, x, y}, suitLines = {{text, x, y}}, garments = {{id, text, x, y, button = {text, x, y, w, h}}}
--     only with the hazmat table (state.suitRepair); garments is what the player carries and can be repaired: list of {id, name}
--   relative to the body
function View.layout(state, cfg, screenW, screenH, titleBar, garments)
    local line = Style.lineHeight(FONT)
    local names, prices = {}, {}
    for i, branch in ipairs(Catalog.baseBranches) do
        local entry = state.view[branch.id]
        names[2 * i - 1], names[2 * i] = getText("IGUI_PG_branch_" .. branch.id), getText("IGUI_PG_base_level", entry.level, #branch.levels)
        prices[i] = entry.cost and getText("IGUI_PG_base_buy", entry.cost) or ""
    end
    local full = screenW - 2 * PAD
    local nameW, buyW = math.min(math.ceil(widest(names)), math.floor(full / 4)), math.ceil(widest(prices)) + 24
    local textW = math.min(line * 26, full - nameW - buyW - 4 * INNER)
    local rowW = nameW + textW + buyW + 4 * INNER
    local layout = { rows = {}, log = {}, width = rowW + 2 * PAD }

    local y = titleBar + PAD
    local deliverW = math.ceil(Style.width(FONT, getText("IGUI_PG_base_deliver", 99))) + 24
    layout.deliver = { x = PAD + rowW - deliverW, y = y, w = deliverW, h = line + 14 }
    layout.points, layout.pointsX, layout.pointsY = getText("IGUI_PG_base_points", state.points), PAD, y
    local cores = state.coresDelivered
    layout.delivered = Style.wrap(FONT, getText("IGUI_PG_base_delivered", cores.t1, cores.t2, cores.t3), rowW - deliverW - GAP)
    y = y + math.max(layout.deliver.h, (1 + #layout.delivered) * line) + GAP

    local at = 0
    for i, branch in ipairs(Catalog.baseBranches) do
        local row = readRow(branch, state.view[branch.id], cfg, nameW, textW)
        local lines = math.max(#row.name + 1, #row.title + #row.text + #row.note)
        row.x, row.y, row.w, row.h = 0, at, rowW, math.max(lines * line, line + 8) + 2 * INNER
        row.nameX, row.textX = INNER, nameW + 2 * INNER
        if row.buy then
            row.buy.x, row.buy.w, row.buy.h = rowW - INNER - buyW, buyW, line + 8
            row.buy.y = at + math.floor((row.h - row.buy.h) / 2)
        end
        layout.rows[i] = row
        at = at + row.h + GAP
    end
    at = View.fieldLab(layout, state, garments or {}, at, rowW, textW, line)
    layout.logTitle = { text = getText("IGUI_PG_base_log"), x = 0, y = at }
    at = at + line + 4
    for i = #state.log, 1, -1 do
        layout.log[#layout.log + 1] = { text = Style.wrap(FONT, logText(state.log[i]), rowW, 1)[1], x = 0, y = at }
        at = at + line
    end
    if #state.log == 0 then
        layout.log[1] = { text = Style.wrap(FONT, getText("IGUI_PG_base_log_empty"), rowW, 1)[1], x = 0, y = at }
        at = at + line
    end
    layout.contentHeight = at

    -- Some lines of the log are seen without scrolling when there is room for them, and the whole log never makes it taller.
    local wanted = math.min(at, layout.logTitle.y + 6 * line)
    layout.body = { x = PAD, y = y, w = rowW, h = math.min(wanted, screenH - y - PAD) }
    layout.height = y + layout.body.h + PAD
    return layout
end

function View.maxScroll(layout) return math.max(0, layout.contentHeight - layout.body.h) end

-- The row whose button is at that point of the body, scrolled down by `scroll`, or nil.
function View.buttonAt(layout, x, y, scroll)
    y = y + scroll
    for _, row in ipairs(layout.rows) do
        local buy = row.buy
        if buy and x >= buy.x and x < buy.x + buy.w and y >= buy.y and y < buy.y + buy.h then return row end
    end
    return nil
end

-- The garment whose button is at that point of the body, scrolled down by `scroll`, or nil.
function View.garmentAt(layout, x, y, scroll)
    y = y + scroll
    for _, garment in ipairs(layout.garments) do
        local b = garment.button
        if x >= b.x and x < b.x + b.w and y >= b.y and y < b.y + b.h then return garment end
    end
    return nil
end

return View
