-- Static legacy registration is discoverable by Viewpoint 0.1.7 Addons.
-- Only private bindings; vanilla object, inventory and save data remain native.
local registered = false
local function register()
    if registered or not Viewpoint or not Viewpoint.ModelPacks then return end
    local ok, result = pcall(function()
        return Viewpoint.ModelPacks.register("ProjectViewpointShelves", "media/container-states/package.properties")
    end)
    if ok and result then
        registered = true
        print("[PVS] ProjectViewpointShelves 0.4.9 model pack registered.")
    elseif not ok then print("[PVS] Model registration failed: " .. tostring(result)) end
end
Events.OnGameBoot.Add(register)
Events.OnGameStart.Add(register)
register()
