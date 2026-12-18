-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Copyright (c) 2026 Sillyw0rld
-- BJR:ME PI server plugin for BeamMP: one shared ratings file for everyone.
-- Each player's game rates its own cars and reports them; the server checks
-- the report, keeps it in ratings.json next to this file and sends it to all
-- players, so everyone sees the same PI for every car. Measured ratings ship
-- with the mod and are never replaced by a player's report.
--
-- When the BJR:ME server plugin (RacePrep) is installed next to this one, it
-- already shares ratings: this plugin then stays inactive.
--
-- Other server plugins can listen for "onBjrmePiRated"
-- (playerID, serverVehicleID, JSON rating) - see API.md.

local pluginPath=debug.getinfo(1).source:gsub('^@',''):gsub('\\','/')
pluginPath=pluginPath:sub(1,(pluginPath:find('/main.lua',1,true) or (#pluginPath+1))-1)
local ESC=string.char(27)
local function log(msg) print(ESC..'[38;5;208m[BJR:ME PI]'..ESC..'[0m '..tostring(msg)) end

local function exists(path)
    if FS and FS.Exists then return FS.Exists(path) end
    local f=io.open(path,'r');if f then f:close();return true end;return false
end
local function readJson(path)
    if not exists(path) then return nil end
    local file=io.open(path,'r')
    if not file then return nil end
    local content=file:read('*a')
    file:close()
    local ok,data=pcall(Util.JsonDecode,content)
    if ok and type(data)=='table' then return data end
end

local serverRoot=pluginPath:match('^(.*)/[^/]+$') or '.'
if exists(serverRoot..'/RacePrep/RacePrep.lua') then
    log('BJR:ME is installed on this server and already shares PI ratings; BJR:ME PI stays inactive.')
    return
end

local RatingStore=dofile(pluginPath..'/lib/RatingStore.lua')
local RatingIdentity=dofile(pluginPath..'/lib/RatingIdentity.lua')
local ratingsFile=pluginPath..'/ratings.json'
local ratings
local ratingVehicles,ratingReports,ratingPresentations,chunks={},{},{},{}

-- shipped (measured) entries reach every client in its own copy of the data:
-- their parts lists stay out of the payload
local function wireEntry(e,key)
    if type(e)~='table' then return e end
    local meta=ratingPresentations[key]
    local strip=(e.source=='measured' or e.estimate) and e.parts~=nil
    if not meta and not strip then return e end
    local c={}
    for k,v in pairs(e) do if k~='parts' or not strip then c[k]=v end end
    c.presentation=meta
    return c
end
local function encodeRatings()
    local entries={}
    for k,e in pairs(ratings.entries) do entries[k]=wireEntry(e,k) end
    return (Util.JsonEncode({schemaVersion=1,entries=entries,constants=ratings.constants,vehicles=ratingVehicles})
        :gsub('"vehicles":%[%]','"vehicles":{}'))
end
local function encodeDelta(entries,vehicles)
    local out={}
    for k,e in pairs(entries or {}) do out[k]=wireEntry(e,k) end
    return (Util.JsonEncode({schemaVersion=1,delta=true,entries=out,vehicles=vehicles or {}})
        :gsub('"entries":%[%]','"entries":{}'):gsub('"vehicles":%[%]','"vehicles":{}'))
end
local function saveRatings()
    local file=io.open(ratingsFile..'.tmp','w')
    if not file then return false end
    local ok=pcall(function() file:write(Util.JsonPrettify(Util.JsonEncode(ratings))) end)
    file:close()
    if not ok then os.remove(ratingsFile..'.tmp');return false end
    if os.rename(ratingsFile..'.tmp',ratingsFile) then return true end
    -- Windows cannot rename over an existing file
    os.remove(ratingsFile)
    return os.rename(ratingsFile..'.tmp',ratingsFile)~=nil
end

function BJRMEPI_GetRatings(playerID)
    if ratings then MP.TriggerClientEvent(playerID,'BJRMEPIRatings',encodeRatings()) end
end
function BJRMEPI_ComputedRating(playerID,data)
    if type(data)~='string' or #data>1048576 or not MP.GetPlayerName(playerID) then return end
    local now=os.time()
    local budget=ratingReports[playerID]
    if not budget or now-budget.at>=10 then budget={at=now,count=0};ratingReports[playerID]=budget end
    budget.count=budget.count+1
    if budget.count>20 then return end
    local ok,p=pcall(Util.JsonDecode,data)
    if not ok or type(p)~='table' then return end
    local sid=type(p.serverVehicleID)=='string' and p.serverVehicleID or ''
    local owner,veh=sid:match('^(%d+)%-(%d+)$')
    if tonumber(owner)~=tonumber(playerID) then return end
    -- the car must be one of the sender's own vehicles, of the named model
    if MP.GetPlayerVehicles then
        local vehicles=MP.GetPlayerVehicles(playerID)
        if type(vehicles)~='table' or not (vehicles[tonumber(veh)] or vehicles[veh]) then return end
        local raw=vehicles[tonumber(veh)] or vehicles[veh]
        if type(raw)=='string' then
            local parsed,vehicleData=pcall(Util.JsonDecode,raw:match('({.*)$') or '')
            if parsed and type(vehicleData)=='table' and vehicleData.jbm and vehicleData.jbm~=p.model then return end
        end
    end
    local e,key
    if p.parts==nil and type(p.key)=='string' then
        -- short report: a rating the server already holds, by its key
        key=p.key
        e=#key<=600 and type(p.model)=='string' and key:sub(1,#p.model+1)==p.model..'/' and ratings.entries[key] or nil
        if not e then MP.TriggerClientEvent(playerID,'BJRMEPIRatingMissing',sid);return end
    else
        e,key=RatingStore.validate(p,RatingIdentity,ratings.constants)
        if not e then return end
    end
    -- an anchored rating replaces an older blind one for the same parts
    local old=ratings.entries[key]
    local changed=not old or (old.source=='computed' and not old.anchored and e.anchored==true)
    if changed then
        ratings.entries[key]=e
        if not saveRatings() then ratings.entries[key]=old;log('Could not save ratings.json');return end
    end
    local pid=tostring(playerID)
    local meta=RatingStore.presentation(p)
    local oldMeta=ratingPresentations[key]
    local viewChanged=meta and (not oldMeta or meta.tuningShare~=oldMeta.tuningShare or meta.carName~=oldMeta.carName)
    if meta then ratingPresentations[key]=meta end
    ratingVehicles[pid]=ratingVehicles[pid] or {}
    local mappingChanged=ratingVehicles[pid][sid]~=key
    ratingVehicles[pid][sid]=key
    if changed or mappingChanged or viewChanged then
        MP.TriggerClientEvent(-1,'BJRMEPIRatings',encodeDelta((changed or viewChanged) and {[key]=ratings.entries[key]} or nil,{[pid]={[sid]=key}}))
        local view=RatingStore.present(ratings.entries[key],ratingPresentations[key],ratings.constants)
        if view and MP.TriggerGlobalEvent then
            MP.TriggerGlobalEvent('onBjrmePiRated',playerID,sid,Util.JsonEncode({pi=view.pi,class=view.class,
                pi_speed=view.pi_speed,pi_technical=view.pi_technical,model=view.model,config=view.config,
                car=view.carName or view.model,source=view.source,key=key}))
        end
    end
end
-- large client messages arrive in uncompressed pieces (client bjrmepi/net)
function BJRMEPI_Chunk(playerID,data)
    if type(data)~='string' then return end
    local id,i,n,event,body=data:match('^(%d+)|(%d+)|(%d+)|(BJRMEPI[%w_]+)|(.*)$')
    i,n=tonumber(i),tonumber(n)
    if not id or event=='BJRMEPIChunk' or not i or not n or n<1 or n>4096 or i>n then chunks[playerID]=nil;return end
    local c=chunks[playerID]
    if i==1 then c={id=id,event=event,n=n,parts={},size=0};chunks[playerID]=c end
    if not c or c.id~=id or c.event~=event or c.n~=n or #c.parts~=i-1 then chunks[playerID]=nil;return end
    c.parts[i]=body;c.size=c.size+#body
    if c.size>1048576 then chunks[playerID]=nil;return end
    if i==n then chunks[playerID]=nil;MP.TriggerLocalEvent(event,playerID,table.concat(c.parts)) end
end
function BJRMEPI_Disconnect(playerID)
    chunks[playerID]=nil
    ratingVehicles[tostring(playerID)]=nil;ratingReports[playerID]=nil
    if ratings then MP.TriggerClientEvent(-1,'BJRMEPIRatings',encodeDelta(nil,{[tostring(playerID)]=false})) end
end
function BJRMEPI_VehicleDeleted(playerID,vehID)
    local group=ratingVehicles[tostring(playerID)]
    local sid=tostring(playerID)..'-'..tostring(vehID)
    if group then group[sid]=nil end
    if ratings then MP.TriggerClientEvent(-1,'BJRMEPIRatings',encodeDelta(nil,{[tostring(playerID)]={[sid]=false}})) end
end
--- for other server plugins: the stored rating of a player's car, as JSON
function BJRMEPI_Query(playerID,serverVehicleID)
    local key=(ratingVehicles[tostring(playerID)] or {})[tostring(serverVehicleID)]
    local view=key and RatingStore.present(ratings.entries[key],ratingPresentations[key],ratings.constants)
    return view and Util.JsonEncode({pi=view.pi,class=view.class,pi_speed=view.pi_speed,pi_technical=view.pi_technical,
        model=view.model,config=view.config,car=view.carName or view.model,source=view.source,key=key}) or nil
end

ratings=readJson(ratingsFile) or readJson(pluginPath..'/ratings-seed.json')
if not ratings or type(ratings.entries)~='table' or not ratings.constants then
    error('BJR:ME PI: ratings.json and ratings-seed.json are missing or invalid')
end
-- a ratings.json saved by an older version gets the newer shipped ratings
do
    local seed=readJson(pluginPath..'/ratings-seed.json')
    local merged,dropped=RatingStore.mergeSeed(ratings,seed)
    if dropped>0 then log('Dropped '..dropped..' calculated ratings from an older formula; they are recalculated when the car spawns') end
    log('Shipped ratings merged: '..merged..' entries')
end
MP.RegisterEvent('BJRMEPIGetRatings','BJRMEPI_GetRatings')
MP.RegisterEvent('BJRMEPIComputedRating','BJRMEPI_ComputedRating')
MP.RegisterEvent('BJRMEPIChunk','BJRMEPI_Chunk')
MP.RegisterEvent('BJRMEPIQuery','BJRMEPI_Query')
MP.RegisterEvent('onPlayerJoin','BJRMEPI_GetRatings')
MP.RegisterEvent('onPlayerDisconnect','BJRMEPI_Disconnect')
MP.RegisterEvent('onVehicleDeleted','BJRMEPI_VehicleDeleted')
log('Sharing car ratings from '..ratingsFile)
