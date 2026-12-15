require 'ToxicZones/Logic'
local T=ToxicZones
local S={states={},last=0,requests={}};T.Server=S
local function data()
 T.migrateSupplyDefaults()
 if not S.data then S.data=ModData.getOrCreate(T.DATA);S.data.zones=S.data.zones or {};S.data.revision=S.data.revision or 0;S.data.nextId=S.data.nextId or 1 end
 if T.addFixedZones(S.data.zones)then S.data.revision=S.data.revision+1;print("[ToxicZones] fixed location defaults installed")end
 return S.data
end
local function send(p,command,args)
 if isServer() then sendServerCommand(p,T.MODULE,command,args) elseif T.Client then T.Client.receive(command,args) end
end
function S.snapshot(p)local d=data();send(p,'zones',{zones=d.zones,revision=d.revision})end
local function broadcast()
 if isServer() then local ps=getOnlinePlayers();for i=0,ps:size()-1 do S.snapshot(ps:get(i))end else S.snapshot(getSpecificPlayer(0))end
end
local function reply(p,s)send(p,'message',{text=s})end
function S.command(p,command,a)
 if not p then return end;a=type(a)=='table' and a or {};local now=getTimestampMs()
 if command=='request' then if now-(S.requests[p] or -10000)<1000 then return end;S.requests[p]=now;S.snapshot(p);return end
 if not T.admin(p) then reply(p,'Only admins or overseers can edit toxic zones');return end
 local d=data()
 if a.revision~=d.revision then S.snapshot(p);reply(p,'Zones changed. Review the latest list, then save again.');return end
 if command=='save' then
  local id=a.id and tostring(a.id) or nil
  if id and not d.zones[id] then reply(p,'Zone no longer exists');return end
  if not id then local count=0;for _ in pairs(d.zones)do count=count+1 end;if count>=T.setting('MaximumZones')then reply(p,'Zone limit reached');return end;id=tostring(d.nextId)end
  local zone,err=T.zone(a.zone,id);if not zone then reply(p,err);return end
  if not a.id then d.nextId=d.nextId+1 end;d.zones[id]=zone;send(p,"saved",{id=id})
 elseif command=='delete' then local id=tostring(a.id);if not d.zones[id]then reply(p,'Zone no longer exists');return end;d.zones[id]=nil
 else return end
 d.revision=d.revision+1;broadcast();reply(p,command=='save' and 'Toxic zone saved' or 'Toxic zone deleted')
 print('[ToxicZones] '..tostring(p:getUsername())..' '..command..' zone '..tostring(a.id or d.nextId-1))
end
local function update(p,dt)
 if not p then return end
 if p:isDead()then p:getModData().ToxicZonesExposure=0;S.states[p]=nil;return end
 local zone,intensity=T.at(data().zones,p:getX(),p:getY(),p:getZ())
 local s=S.states[p] or {exposure=T.number(p:getModData().ToxicZonesExposure,0,0,1),damage=0,sequence=0,nextSend=0};S.states[p]=s
 local protection=T.protection(p);local active=protection~=nil
 if active and intensity>0 then
  local used=math.max(0,protection.used-dt*intensity/(protection.minutes*60))
  protection.item:setUsedDelta(used);protection.used=used;active=used>0
  s.pendingFilter={item=protection.item,used=used}
 end
 local mode=T.symptomMode(intensity,active,protection and protection.kind,p:isGodMod()or p:isInvincible())
 s.cutInterval=s.cutInterval or 15+(ZombRand and ZombRand(16)or math.random(0,15))
 local cut;s.cutElapsed,cut=T.cutStep(s.cutElapsed or 0,s.cutInterval,dt,intensity,mode)
 if cut then s.pendingCut=true;s.cutInterval=15+(ZombRand and ZombRand(16)or math.random(0,15))end
 if mode~=1 then s.pendingCut=false end
 local damage;s.exposure,damage=T.step(s.exposure,dt,intensity,active)
 p:getModData().ToxicZonesExposure=s.exposure
 if p:isGodMod()or p:isInvincible()then damage=0 end
 s.damage=s.damage+damage;s.nextSend=s.nextSend+dt
 if s.nextSend>=1 then
  s.nextSend=0;s.sequence=s.sequence+1
  local packet={sequence=s.sequence,exposure=s.exposure,damage=s.damage,intensity=intensity,zone=zone and zone.name or '',protected=active,kind=protection and protection.kind or 'none',symptomMode=mode,cut=s.pendingCut==true}
  local filter=s.pendingFilter or (protection and {item=protection.item,used=protection.used})
  if filter then packet.itemId=filter.item:getID();packet.used=filter.used;if isServer()and filter.item.syncItemFields then filter.item:syncItemFields()end end
  s.pendingFilter=nil
  send(p,'state',packet);s.damage=0;s.pendingCut=false
 end
end
function S.tick()
 if isClient()then return end
 local now=getTimestampMs();if S.last==0 then S.last=now;return end;if now-S.last<250 then return end
 local dt=math.min(2,math.max(0,(now-S.last)/1000));S.last=now
 if not isServer()and getGameSpeed and getGameSpeed()==0 then return end
 if isServer()then
  local present={};local ps=getOnlinePlayers();for i=0,ps:size()-1 do local p=ps:get(i);present[p]=true;update(p,dt)end
  for p in pairs(S.states)do if not present[p]then S.states[p]=nil;S.requests[p]=nil end end
 else update(getSpecificPlayer(0),dt)end
end
Events.OnClientCommand.Add(function(module,command,p,a)if module==T.MODULE then S.command(p,command,a)end end)
Events.OnTick.Add(S.tick)
Events.OnInitGlobalModData.Add(function()data()end)
