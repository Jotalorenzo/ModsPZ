local SIO = require("SIO/SIO_Core")
local ItemRules = require("SIO/SIO_ItemRules")
local Capacity = require("SIO/SIO_Capacity")
local Compatibility = require("SIO/SIO_Compatibility")

local Audit = { REPORT_FILE = "SurvivalInventoryOverhaul_CompatibilityReport.txt" }

local function safeCall(object, method, fallback, ...)
    if not object or not object[method] then return fallback end
    local ok, value = pcall(object[method], object, ...)
    if not ok or value == nil then return fallback end
    return value
end

local function fullTypeOf(script)
    local fullType = safeCall(script, "getFullName", nil)
    if fullType then return tostring(fullType) end
    local moduleName = tostring(safeCall(script, "getModuleName", "Unknown"))
    local name = tostring(safeCall(script, "getName", safeCall(script, "getType", "Unknown")))
    return moduleName .. "." .. name
end

local function moduleOf(fullType)
    return string.match(fullType or "", "^([^.]+)") or "Unknown"
end

local function addIssue(report, severity, fullType, message)
    table.insert(report.issues, { severity = severity, fullType = fullType, message = message })
end

local function writeReport(report)
    if not getFileWriter then return false end
    local writer = getFileWriter(Audit.REPORT_FILE, true, false)
    if not writer then return false end
    writer:write("Survival Inventory Overhaul compatibility audit\n")
    writer:write("API version: " .. tostring(SIO.COMPATIBILITY_API_VERSION) .. "\n")
    writer:write(string.format(
        "Scanned: %d | Registry/metadata: %d | High-confidence inferred: %d | Low-confidence fallback: %d | Failed: %d\n\n",
        report.scanned, report.explicit, report.inferred, report.fallback, report.failed
    ))
    local hard, soft = Compatibility.getConflicts()
    writer:write("Hard conflicts: " .. (#hard > 0 and table.concat(hard, ", ") or "none") .. "\n")
    writer:write("Soft conflicts: " .. (#soft > 0 and table.concat(soft, ", ") or "none") .. "\n\n")
    writer:write("Module totals:\n")
    local modules = {}
    for name in pairs(report.modules) do table.insert(modules, name) end
    table.sort(modules)
    for _, name in ipairs(modules) do writer:write(string.format("  %-28s %d\n", name, report.modules[name])) end
    writer:write("\nItems needing review:\n")
    table.sort(report.issues, function(a, b)
        if a.severity ~= b.severity then return a.severity < b.severity end
        return a.fullType < b.fullType
    end)
    if #report.issues == 0 then writer:write("  None.\n") end
    for _, issue in ipairs(report.issues) do
        writer:write(string.format("  [%s] %s - %s\n", issue.severity, issue.fullType, issue.message))
    end
    writer:close()
    return true
end

function Audit.run(player)
    Compatibility.activateAdapters()
    local report = {
        scanned = 0, explicit = 0, inferred = 0, fallback = 0, failed = 0,
        modules = {}, issues = {},
    }
    local scripts = getScriptManager and getScriptManager():getAllItems() or nil
    if not scripts then
        SIO.notify(player, SIO.getText("UI_SIO_AuditUnavailable", "Compatibility audit is unavailable."))
        return nil
    end

    for index = 0, scripts:size() - 1 do
        local script = scripts:get(index)
        if script and not safeCall(script, "getObsolete", false) then
            local fullType = fullTypeOf(script)
            local moduleName = moduleOf(fullType)
            report.modules[moduleName] = (report.modules[moduleName] or 0) + 1
            local ok, item = pcall(instanceItem, fullType)
            if not ok or not item then
                report.failed = report.failed + 1
                addIssue(report, "ERROR", fullType, "could not create a temporary item for analysis")
            else
                report.scanned = report.scanned + 1
                local definition = ItemRules.getDefinition(item)
                if definition.confidence == "explicit" then report.explicit = report.explicit + 1
                elseif definition.confidence == "high" then report.inferred = report.inferred + 1
                else
                    report.fallback = report.fallback + 1
                    if moduleName ~= "Base" then
                        addIssue(report, "REVIEW", fullType, string.format(
                            "low-confidence %dx%d inferred size; register a definition or add SIO metadata",
                            definition.width, definition.height
                        ))
                    end
                end

                if math.min(definition.width, definition.height) > SIO.Settings.playerGridWidth() then
                    addIssue(report, "BLOCKED", fullType, string.format(
                        "%dx%d cannot fit a %d-column player grid in either orientation",
                        definition.width, definition.height, SIO.Settings.playerGridWidth()
                    ))
                end
                if item:IsInventoryContainer() then
                    local rule = Capacity.getCarrierRule(item)
                    local nativeCapacity = safeCall(item:getInventory(), "getCapacity", 0)
                    if nativeCapacity > 0 and rule.bonusTiles <= 0 then
                        addIssue(report, "REVIEW", fullType, "container has capacity but supplies no worn bulk")
                    end
                end
            end
        end
    end

    writeReport(report)
    Audit.lastReport = report
    local summary = SIO.formatText(
        "UI_SIO_AuditSummaryFormat", "%d items checked; %d need review. Report: Zomboid/Lua/%s",
        report.scanned, #report.issues, Audit.REPORT_FILE
    )
    SIO.notify(player, summary)
    print("[SurvivalInventoryOverhaul] " .. summary)
    return report
end

SIO.CompatibilityAudit = Audit
return Audit
