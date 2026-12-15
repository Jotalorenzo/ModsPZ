-- Bundled independently under unique BTI/BEI filenames. No extra dependency.
BetterIdleVisualSyncV1=BetterIdleVisualSyncV1 or {protocol=1,specs={},debug=false}
local N=BetterIdleVisualSyncV1
N.module="BetterIdleVisualSync42V1"
function N.Integer(v,lo,hi)
    return type(v)=="number" and v==v and v>=lo and v<=hi and v==math.floor(v)
end
function N.SetDebug(enabled) N.debug=enabled==true end
function N.Log(origin,text)
    if N.debug then print("["..origin.."/MP] "..text) end
end
N.specs.BEI={version="1.1.1",active="BEI_ExhaustedIdle",fade=0.8,maxMs=4000,
    clips={bentDouble="Bob_EmoteBentDouble"}}
