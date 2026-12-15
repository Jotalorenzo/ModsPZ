-- Optional client-only bridge. Shared eligibility, damage logic and context controls stay native to VDD.
local models=require "BasileDoors3D_ModelNames"
local function install()
    local D=DDV01
    if not D or D.VERSION~="1.1.0" or not D.Visual or type(D.Visual.refresh)~="function" then return end
    local V=D.Visual
    if V.refresh==V.BasileDoors3DRefresh then D.BasileDoors3DBridgeActive=true;return end
    local original=V.refresh
    local function refresh(door)
        local current=door and door:getSpriteModel()
        if not current or not models[current:getModelScriptName()] then return original(door) end
        -- Let the reference restore its own tracked overlay/private garage sprite.
        -- This synchronous scope never changes its user option or shared support predicate.
        local enabled=V.enabled
        V.enabled=false
        local ok,result=pcall(original,door)
        V.enabled=enabled
        if not ok then error(result) end
        return result
    end
    V.refresh=refresh
    V.BasileDoors3DRefresh=refresh
    D.BasileDoors3DBridgeActive=true
end
Events.OnGameBoot.Add(install)
Events.OnGameStart.Add(install)
install()
