-- Multiplayer: tells the server which drawers and doors we hold open, and shows the ones other players hold open.
-- The states come from and go to Java (ShelfContents3D_poll / ShelfContents3D_remote, from the mod's jar).

local MODULE = "ShelfContents3D"

local function onTick()
    if not isClient() or type(ShelfContents3D_poll) ~= "function" then return end
    local ok, data = pcall(ShelfContents3D_poll)
    if not ok or data == nil or data == "" then return end
    local p = getSpecificPlayer(0)
    if p == nil then return end
    sendClientCommand(p, MODULE, "open", { d = data })
end

local function onServerCommand(module, command, args)
    if module ~= MODULE or command ~= "open" or type(args) ~= "table" then return end
    if type(args.d) ~= "string" or type(ShelfContents3D_remote) ~= "function" then return end
    pcall(ShelfContents3D_remote, args.d, tostring(args.p))
end

if Events ~= nil then
    if Events.OnTick ~= nil then Events.OnTick.Add(onTick) end
    if Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(onServerCommand) end
end
