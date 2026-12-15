local Search = {}

local function safeValue(object, methodName)
    local method = object and object[methodName] or nil
    if not method then return nil end
    local ok, value = pcall(method, object)
    if not ok or value == nil then return nil end
    return tostring(value)
end

function Search.terms(text)
    local normalized = string.lower(tostring(text or ""))
    local result = {}
    for term in string.gmatch(normalized, "%S+") do
        table.insert(result, term)
    end
    return result
end

function Search.entryText(entry)
    local values = {}
    local function append(value)
        if value and value ~= "" then table.insert(values, string.lower(tostring(value))) end
    end

    append(entry and entry.category)
    local items = entry and entry.items or nil
    if not items or #items == 0 then items = entry and { entry.item } or {} end
    for _, item in ipairs(items) do
        append(safeValue(item, "getDisplayName"))
        append(safeValue(item, "getName"))
        append(safeValue(item, "getFullType"))
        append(safeValue(item, "getType"))
        append(safeValue(item, "getDisplayCategory"))
        append(safeValue(item, "getCategory"))
    end
    return table.concat(values, " ")
end

function Search.matchesEntry(entry, terms)
    if type(terms) == "string" then terms = Search.terms(terms) end
    if not terms or #terms == 0 then return true end
    local haystack = Search.entryText(entry)
    for _, term in ipairs(terms) do
        if not string.find(haystack, term, 1, true) then return false end
    end
    return true
end

return Search
