require 'ToxicZones/Logic'
require 'ISUI/ISPanel'
local T=ToxicZones
local C={zones={},revision=0,lastSequence=0,lastState=0,blur=0,state={}};T.Client=C
T.addFixedZones(C.zones)
function C.command(command,args)
 args=args or {};args.revision=C.revision
 if isClient()then sendClientCommand(T.MODULE,command,args)
 elseif T.Server then T.Server.command(getSpecificPlayer(0),command,args)end
end
function C.receive(command,a)
 if type(a)~='table'then return end
 if command=='zones'then
  C.zones=a.zones or {};T.addFixedZones(C.zones);if ToxicZonesJ then ToxicZonesJ.clouds(C.zones)end;C.revision=tonumber(a.revision)or 0
  if T.AdminPanel and T.AdminPanel.instance then T.AdminPanel.instance:refreshList()end
 elseif command=='saved'then
  if T.AdminPanel and T.AdminPanel.instance then T.AdminPanel.instance.zoneId=a.id end
 elseif command=='message'then
  C.message=tostring(a.text or '');C.messageUntil=getTimestampMs()+7000
 elseif command=='state'then
  local seq=tonumber(a.sequence)or 0;if seq<=C.lastSequence then return end
  C.lastSequence=seq;C.lastState=getTimestampMs();C.state=a
  local p=getSpecificPlayer(0)
  if p and not p:isDead()then
   if ToxicZonesJ then ToxicZonesJ.symptoms(p,a.symptomMode or 0,a.cut==true)end
   p:getModData().ToxicZonesExposure=T.number(a.exposure,0,0,1)
   local damage=T.number(a.damage,0,0,20)
   if damage>0 and not p:isGodMod()and not p:isInvincible()then p:getBodyDamage():ReduceGeneralHealth(damage)end
   if a.itemId and a.used then
    local worn=p:getWornItems()
    for i=0,worn:size()-1 do local item=worn:get(i):getItem();if item:getID()==a.itemId and item.setUsedDelta then item:setUsedDelta(T.number(a.used,0,0,1));break end end
   end
  end
 end
end
Events.OnServerCommand.Add(function(module,command,a)if module==T.MODULE then C.receive(command,a)end end)
local HUD=ISPanel:derive('ToxicZonesHUD')
-- A visual overlay must never own a click or count as an interactive window.
function HUD:instantiate()
 ISPanel.instantiate(self)
 self:setWantMouseEvents(false)
 self:setWantExtraMouseEvents(false)
 self.javaObject:setConsumeMouseEvents(false)
end
function HUD:onMouseDown()return false end
function HUD:onMouseUp()return false end
function HUD:onRightMouseDown()return false end
function HUD:onRightMouseUp()return false end
function HUD:onMouseMove()return false end
function HUD:onMouseWheel()return false end
function HUD:isMouseOver()return false end
function HUD:prerender()end
-- World-anchored isometric puffs. The UI compositor has no world depth buffer.
function HUD:outsideClouds(p,w,h)
 if not getTexture or not isoToScreenX or not isoToScreenY then return end
 if ToxicZonesJ and ToxicZonesJ.viewpointCloudsActive and ToxicZonesJ.viewpointCloudsActive()then return end
 C.cloudTexture=C.cloudTexture or getTexture('media/textures/ToxicZones_Cloud.png')
 if not C.cloudTexture then return end
 local zoom=getCore():getZoom(0);local scale=1/math.max(.25,zoom)
 local px,py,z=p:getX(),p:getY(),math.floor(p:getZ());local clock=getTimestampMs()/1000
 for _,zone in pairs(C.zones)do
  if zone.enabled~=false and z>=zone.minZ and z<=zone.maxZ then
   local lowX=math.floor(math.max(zone.x-zone.radius,px-100)/8)*8
   local hiX=math.min(zone.x+zone.radius,px+100)
   local lowY=math.floor(math.max(zone.y-zone.radius,py-100)/8)*8
   local hiY=math.min(zone.y+zone.radius,py+100)
   for x=lowX,hiX,8 do for y=lowY,hiY,8 do
    local dx,dy=x-zone.x,y-zone.y;local distance=math.sqrt(dx*dx+dy*dy)
    local edge=math.min(1,math.max(0,(zone.radius-distance)/18))
    if edge>0 then
     local driftX=2*math.sin(clock*.08+x*.1+y*.07)
     local driftY=2*math.cos(clock*.06+y*.08-x*.05)
     for layer=0,1 do
      local sx=isoToScreenX(0,x+driftX,y+driftY,z+layer*.65)
      local sy=isoToScreenY(0,x+driftX,y+driftY,z+layer*.65)
      local size=1024*scale;local height=640*scale
      if sx+size/2>0 and sx-size/2<w and sy+height/2>0 and sy-height/2<h then
       self:drawTextureScaled(C.cloudTexture,sx-size/2,sy-height/2,size,height,edge*.28,.68,.72,.32)
      end
     end
    end
   end end
  end
 end
end
local function updateVisual(player)
 local density=0
 if player and not player:isDead() then
  local _,strength=T.at(C.zones,player:getX(),player:getY(),player:getZ())
  density=strength
 end
 if ToxicZonesJ then ToxicZonesJ.visual(C.blur,density)end
 return density
end

function HUD:render()
 local p=getSpecificPlayer(0);if not p or p:isDead()then return end
 local w,h=getCore():getScreenWidth(),getCore():getScreenHeight();self:setWidth(w);self:setHeight(h)
 self:outsideClouds(p,w,h)
 -- UI-only composition: never read, overwrite or rebind the world framebuffer.
 -- Density remains visible with a working mask; exposure adds veiling until recovery.
 local visualIntensity=updateVisual(p)
 local nativeFog=ToxicZonesJ and ToxicZonesJ.viewpointFogActive and ToxicZonesJ.viewpointFogActive()
 local indoors=p.isInARoom and p:isInARoom()
 local gas=(nativeFog and not indoors)and 0 or math.min(1,visualIntensity)
 local veil=math.min(.52,gas*(indoors and .44 or .23)+C.blur*.09)
 if veil>.001 then
  self:drawRect(0,0,w,h,veil,.68,.72,.22)
  -- Soft horizontal density variation, bounded alpha and no input capture.
  local t=getTimestampMs()/1000
  for band=0,23 do
   local y=h*band/24
   local alpha=gas*(.012+.012*math.sin(band*.65+t*.22))
   self:drawRect(0,y,w,h/24+1,alpha,.70,.73,.27)
  end
 end
 if C.message and getTimestampMs()<(C.messageUntil or 0)then self:drawTextCentre(C.message,w/2,65,1,1,.65,1,UIFont.Small)end
end
function C.reset()
 C.lastSequence=0;C.lastState=0;C.state={};C.blur=0
 if ToxicZonesJ then ToxicZonesJ.visual(0,0)end
end
Events.OnCreatePlayer.Add(function(index)if index==0 then C.reset()end end)
Events.OnGameStart.Add(function()
 C.reset();if ToxicZonesJ then ToxicZonesJ.clouds(C.zones)end;C.command('request')
 if C.hud then C.hud:removeFromUIManager()end
 C.hud=HUD:new(0,0,getCore():getScreenWidth(),getCore():getScreenHeight())
 C.hud:initialise();C.hud:instantiate()
 -- Deliberately never add this drawing surface to UIManager's interactive list.
 C.hud.localWorldActionsOverlay=true;C.hud:setCapture(false)
end)
Events.OnTick.Add(function()
 local p=getSpecificPlayer(0);local fresh=p and not p:isDead()and (getTimestampMs()-C.lastState<5000 or (not isClient() and getGameSpeed()==0))
 local blur=fresh and T.number(C.state.exposure,0,0,1)or 0
 C.blur=C.blur+(blur-C.blur)*.08
 updateVisual(p)
 if ToxicZonesJ and fresh then ToxicZonesJ.symptoms(p,C.state.symptomMode or 0,false)end
end)
Events.OnMainMenuEnter.Add(function()C.reset();if C.hud then C.hud:removeFromUIManager();C.hud=nil end;if T.AdminPanel and T.AdminPanel.instance then T.AdminPanel.instance:close()end end)

function C.drawOverlay()
 if C.hud then C.hud:render()end
end
Events.OnPreUIDraw.Add(C.drawOverlay)
