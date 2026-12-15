ToxicZones=ToxicZones or {}
local T=ToxicZones
T.VERSION="0.1.21";T.MODULE="ToxicZones";T.DATA="ToxicZones.FixedZones.v1"
T.defaults={MaskMinutes=30,RespiratorMinutes=10,AirMinutes=60,ExposureSeconds=20,RecoverySeconds=30,DamagePerSecond=1,MaximumZones=64}
function T.number(v,default,lo,hi)
 local n=tonumber(v);if not n or n~=n or n==math.huge or n==-math.huge then return default end
 return math.max(lo,math.min(hi,n))
end
function T.setting(name)
 local s=SandboxVars and SandboxVars.ToxicZones or {}
 return T.number(s[name],T.defaults[name],name=="DamagePerSecond" and 0 or 0.1,10000)
end
function T.admin(p)
 if not p then return false end
 if not isClient() and not isServer() then return true end
 local level=string.lower(tostring(p:getAccessLevel() or ""));return level=="admin" or level=="overseer"
end
function T.zone(a,id)
 if type(a)~="table" then return nil,"Invalid zone" end
 local name=type(a.name)=="string" and a.name:gsub("[%c]","") or ""
 if #name<1 or #name>64 then return nil,"Name must contain 1-64 characters" end
 local function n(k,lo,hi)local v=tonumber(a[k]);if not v or v~=v or v<lo or v>hi then return nil end;return v end
 local x,y=n("x",0,100000),n("y",0,100000);local radius=n("radius",1,1000);local strength=n("strength",0.1,5)
 local minZ,maxZ=n("minZ",-32,32),n("maxZ",-32,32)
 if not x or not y or not radius or not strength or not minZ or not maxZ then return nil,"Invalid coordinates, radius, strength or floors" end
 minZ,maxZ=math.floor(minZ),math.floor(maxZ)
 if minZ>maxZ then return nil,"Minimum floor must not exceed maximum floor" end
 return {id=id,name=name,x=x,y=y,radius=radius,strength=strength,minZ=minZ,maxZ=maxZ,enabled=a.enabled~=false}
end
function T.at(zones,x,y,z)
 local best,intensity=nil,0;z=math.floor(z)
 for _,a in pairs(zones or {}) do
  if a.enabled~=false and z>=a.minZ and z<=a.maxZ then
   local dx,dy=x-a.x,y-a.y;local distance=math.sqrt(dx*dx+dy*dy)
   if distance<a.radius then
    local density=math.min(1,(a.radius-distance)/math.min(8,a.radius))*a.strength
    if density>intensity then best,intensity=a,density end
   end
  end
 end
 return best,intensity
end
local known={['Base.Hat_GasMask']=true,['Base.Hat_NBCmask']=true,['Base.Military_MaskHelmet_GasMask-M80']=true,['Base.Medical_Red_GasMask']=true}
local function tag(item,k)return ItemTag and ItemTag[k] and item.hasTag and item:hasTag(ItemTag[k])end
function T.protection(p)
 local worn=p:getWornItems();local best
 for i=0,worn:size()-1 do
  local item=worn:get(i):getItem()
  if item and item:getCondition()>0 and item.getUsedDelta then
   local kind
   if tag(item,'SCBA') then
    if item.hasTank and item:hasTank() and item:isActivated() then kind='scba' end
   elseif tag(item,'RESPIRATOR') or item:getFullType()=='Base.Hat_BuildersRespirator' then
    if item.hasFilter and item:hasFilter() then kind='respirator' end
   elseif tag(item,'GAS_MASK') or known[item:getFullType()] then
    if item.hasFilter and item:hasFilter() then kind='mask' end
   end
   local used=T.number(item:getUsedDelta(),0,0,1)
   if kind and used>0 then
    local minutes=T.setting(kind=='scba' and 'AirMinutes' or kind=='respirator' and 'RespiratorMinutes' or 'MaskMinutes')
    if not best or minutes*used>best.minutes*best.used then best={item=item,kind=kind,used=used,minutes=minutes} end
   end
  end
 end
 return best
end
function T.step(exposure,dt,intensity,protected)
 dt=T.number(dt,0,0,2);exposure=T.number(exposure,0,0,1)
 if intensity>0 and not protected then
  exposure=math.min(1,exposure+dt*intensity/T.setting('ExposureSeconds'))
  return exposure,exposure>0.2 and dt*intensity*T.setting('DamagePerSecond') or 0
 end
 return math.max(0,exposure-dt/T.setting('RecoverySeconds')),0
end

-- Initial placement estimated from the supplied map cell screenshots using Build 42 256-tile cells.
-- Stable IDs allow existing saves to acquire defaults without deleting custom zones.
T.fixedZones={
 ['fixed-research']={id='fixed-research',name='Research Facility',placementVersion=2,x=5658,y=12484,radius=210,minZ=-32,maxZ=32,strength=1,enabled=true},
 ['fixed-knox']={id='fixed-knox',name='Knox Boundary Camp',placementVersion=2,x=12493,y=4250,radius=188,minZ=-32,maxZ=32,strength=1,enabled=true},
 ['fixed-guns']={id='fixed-guns',name='Guns Unlimited',placementVersion=2,x=2603,y=10940,radius=158,minZ=-32,maxZ=32,strength=1,enabled=true}
}
function T.addFixedZones(zones)
 local changed=false
 for id,a in pairs(T.fixedZones)do
  if zones[id]==nil or zones[id].placementVersion~=a.placementVersion then local copy={};for k,v in pairs(a)do copy[k]=v end;zones[id]=copy;changed=true end
 end
 return changed
end

function T.migrateSupplyDefaults()
 local settings=SandboxVars and SandboxVars.ToxicZones
 if settings and settings.MaskMinutes==10 and settings.RespiratorMinutes==2 and settings.AirMinutes==15 then
  for name,value in pairs({MaskMinutes=30,RespiratorMinutes=10,AirMinutes=60})do
   settings[name]=value
   if getSandboxOptions then local option=getSandboxOptions():getOptionByName('ToxicZones.'..name);if option then option:setValue(value)end end
  end
 end
end

function T.symptomMode(intensity,active,kind,immune)
 if intensity<=0 or immune then return 0 end
 if not active then return 1 end
 return kind=='respirator' and 2 or 0
end
function T.cutStep(elapsed,interval,dt,intensity,mode)
 if mode~=1 then return 0,false end
 elapsed=elapsed+dt*intensity
 if elapsed>=interval then return 0,true end
 return elapsed,false
end
