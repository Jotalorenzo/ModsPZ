-- What the window of the mutations says and where everything goes. No drawing and no decisions.
if isServer() then return end

local Catalog = require "PlagueGenetics/Catalog"
local Mutations = require "PlagueGenetics/core/Mutations"
local Style = require "PlagueGenetics/Style"

local View = {}

local PAD, GAP, INNER = 10, 8, 8
local FONT = UIFont.Small

local function describe(key, effects, cfg)
    local args = Catalog.textArgs(effects, cfg)
    return getText("IGUI_PG_" .. key, args[1], args[2], args[3])
end

-- Everything worked out for that screen and the current size of the letters. titleBar: height of the title bar of the window.
-- state = ClientState.get(), never nil. selected: an id of Catalog.mutations. carried: LabItems.carried.
--   width, height                               of the window
--   count {text, x, y}                          "Mutations: 1 / 3"
--   rows = {{id, active, lines, x, y, w, h}}    the list of the left
--   detail {x, y, w, h}                         the box of the right, with texts = {{lines, x, y, color}}, color: a name of Style.colors
--   make {x, y, w, h}                           its button
--   canMake                                     the player carries what it takes
function View.layout(state, cfg, selected, carried, screenW, screenH, titleBar)
    local line = Style.lineHeight(FONT)
    local layout = { rows = {}, texts = {}, canMake = Mutations.missing(carried, cfg) == nil }

    local listW = 0
    for _, mutation in ipairs(Catalog.mutations) do listW = math.max(listW, Style.width(FONT, getText("IGUI_PG_" .. mutation.id))) end
    listW = math.min(math.ceil(listW) + 2 * INNER, math.floor((screenW - 2 * PAD) / 3))
    local detailW = math.min(line * 34, screenW - 2 * PAD - listW - GAP)
    local top = titleBar + PAD
    layout.count = { text = getText("IGUI_PG_lab_count", Mutations.count(state.mutations), cfg.maxMutations), x = PAD, y = top }
    top = top + line + GAP

    local at = top
    for i, mutation in ipairs(Catalog.mutations) do
        local active = state.mutations[mutation.id] == true
        local lines = Style.wrap(FONT, getText("IGUI_PG_" .. mutation.id), listW - 2 * INNER, 2)
        if active then lines[#lines + 1] = getText("IGUI_PG_lab_active") end
        layout.rows[i] = { id = mutation.id, active = active, lines = lines, x = PAD, y = at, w = listW, h = #lines * line + INNER }
        at = at + layout.rows[i].h + 4
    end

    local x, y = PAD + listW + GAP, top + INNER
    local function write(text, color, gap)
        local lines = Style.wrap(FONT, text, detailW - 2 * INNER)
        layout.texts[#layout.texts + 1] = { lines = lines, x = x + INNER, y = y, color = color }
        y = y + #lines * line + (gap or 0)
    end
    local mutation = Catalog.mutation(selected)
    write(getText("IGUI_PG_" .. selected), "text", 4)
    write("+ " .. describe(selected .. "_gain", mutation.gain, cfg), "gain")
    write("- " .. describe(selected .. "_loss", mutation.loss, cfg), "red", GAP)
    write(getText("IGUI_PG_lab_cost"), "muted")
    local function cost(key, needed, has, gap) write(getText("IGUI_PG_lab_" .. key, needed, has), has >= needed and "text" or "red", gap) end
    cost("fragments", cfg.mutationFragments, carried.fragments)
    cost("tissue", cfg.mutationTissue, carried.tissue)
    cost("syringe", 1, carried.syringe, GAP)
    write(getText("IGUI_PG_lab_risk", math.floor(cfg.rejectionChance * 100 + 0.5)), "amber", GAP)

    local label = math.max(Style.width(FONT, getText("IGUI_PG_lab_make")), Style.width(FONT, getText("IGUI_PG_lab_working")))
    layout.make = { x = x + INNER, y = y, w = math.min(math.ceil(label) + 24, detailW - 2 * INNER), h = line + 12 }
    y = y + layout.make.h + GAP

    write(getText("IGUI_PG_lab_body"), "muted")
    local before = #layout.texts
    for _, rejection in ipairs(Catalog.rejectionEffects) do
        if state.rejectionEffects[rejection.id] then
            write(getText("IGUI_PG_" .. rejection.id) .. ": " .. describe(rejection.id .. "_desc", rejection.effects, cfg), "red")
        end
    end
    if state.sickHours then
        write(getText("IGUI_PG_lab_sick", state.sickHours) .. " " .. describe("sickness_desc", Catalog.sickness.effects, cfg), "red")
    end
    if #layout.texts == before then write(getText("IGUI_PG_lab_body_none"), "muted") end

    layout.detail = { x = x, y = top, w = detailW, h = math.max(at - 4, y + INNER) - top }
    layout.width, layout.height = x + detailW + PAD, top + layout.detail.h + PAD
    return layout
end

function View.rowAt(layout, x, y)
    for _, row in ipairs(layout.rows) do
        if x >= row.x and x < row.x + row.w and y >= row.y and y < row.y + row.h then return row end
    end
    return nil
end

return View
