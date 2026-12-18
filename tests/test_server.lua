-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Copyright (c) 2026 Sillyw0rld
-- The BeamMP server plugin without a server: store, checks on reports,
-- deltas to players, chunked messages, the event for other plugins, saving
-- and reloading, and standing down when BJR:ME's plugin is installed.
local decode=dofile('tests/json_decode.lua')
local encode=dofile('tests/json_encode.lua')

local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local function write(path,s) local f=assert(io.open(path,'wb'));f:write(s);f:close() end
local function exists(path) local f=io.open(path,'r');if f then f:close();return true end;return false end
local base=os.tmpname();os.remove(base)
local function install(root,withBjrme)
    assert(os.execute('mkdir -p "'..root..'/BJRMEPI/lib"'))
    for _,f in ipairs({'main.lua','lib/RatingStore.lua','lib/RatingIdentity.lua','ratings-seed.json'}) do
        write(root..'/BJRMEPI/'..f,read('server/BJRMEPI/'..f))
    end
    if withBjrme then assert(os.execute('mkdir -p "'..root..'/RacePrep"'));write(root..'/RacePrep/RacePrep.lua','-- BJR:ME') end
end

local registered,toClients,globals
local function boot(root)
    registered,toClients,globals={},{},{}
    MP={RegisterEvent=function(event,fn) registered[event]=fn end,
        TriggerClientEvent=function(pid,event,data) toClients[#toClients+1]={pid=pid,event=event,data=data} end,
        GetPlayerName=function(pid) return ({[1]='Alice',[2]='Bob'})[pid] end,
        GetPlayerVehicles=function(pid) if pid==1 then return {[0]='Alice:1-0:{"jbm":"etk800"}',[1]='Alice:1-1:{"jbm":"etk800"}'} end return {} end,
        TriggerLocalEvent=function(event,...) return _G[registered[event]](...) end,
        TriggerGlobalEvent=function(event,...) globals[#globals+1]={event=event,args={...}} end}
    Util={JsonEncode=encode,JsonDecode=decode,JsonPrettify=function(s) return s end}
    FS={Exists=exists}
    print=function() end
    dofile(root..'/BJRMEPI/main.lua')
    print=_G.__print
end
_G.__print=print

-- 1. loads, registers its events, sends the store to a joining player
local root=base..'/Server'
install(root)
boot(root)
for _,event in ipairs({'BJRMEPIGetRatings','BJRMEPIComputedRating','BJRMEPIChunk','BJRMEPIQuery','onPlayerJoin','onPlayerDisconnect','onVehicleDeleted'}) do
    assert(registered[event],'registers '..event)
end
local seed=decode(read('server/BJRMEPI/ratings-seed.json'))
BJRMEPI_GetRatings(1)
local store=decode(toClients[1].data)
local n,stripped=0,0
for k,e in pairs(store.entries) do n=n+1;if e.source=='measured' and e.parts==nil then stripped=stripped+1 end end
local seedCount=0;for _ in pairs(seed.entries) do seedCount=seedCount+1 end
assert(toClients[1].event=='BJRMEPIRatings' and n==seedCount,'full store to the joining player')
assert(stripped>0,'measured entries go without their parts lists')

-- 2. a player's report is checked, stored, saved and shared
local parts={['/etk800_body']='etk800_body',['/etk800_body/etk800_engine']='etk800_engine_i6_3.0_diesel'}
local function report(sid,config,extra)
    local p={model='etk800',config=config,parts=parts,serverVehicleID=sid,pi=600,pi_speed=590,pi_technical=610,
        raw={pi=610,pi_speed=600,pi_technical=620},ratingRevision=seed.constants.rawRevision,anchored=false,
        presentation={tuningShare=0,weightShare=0,carName='ETK 800'}}
    for k,v in pairs(extra or {}) do p[k]=v end
    return encode(p)
end
toClients={}
BJRMEPI_ComputedRating(1,report('1-0','my_build'))
assert(#toClients==1 and toClients[1].pid==-1,'one delta to everyone')
local delta=decode(toClients[1].data)
assert(delta.delta==true and delta.vehicles['1']['1-0'],'car mapping in the delta')
local key=delta.vehicles['1']['1-0']
assert(delta.entries[key] and delta.entries[key].source=='computed','the new rating')
assert(exists(root..'/BJRMEPI/ratings.json'),'saved to ratings.json')
assert(#globals==1 and globals[1].event=='onBjrmePiRated' and globals[1].args[2]=='1-0','event for other plugins')
local view=decode(globals[1].args[3])
assert(view.class and view.pi and view.car=='ETK 800','rating view: class, PI, car name')

-- 3. reports that must be ignored
toClients={}
BJRMEPI_ComputedRating(1,report('2-0','not_mine'))
BJRMEPI_ComputedRating(3,report('3-0','no_such_player'))
BJRMEPI_ComputedRating(1,report('1-5','not_spawned'))
BJRMEPI_ComputedRating(1,(report('1-0','other_model',{model='pickup'})))
BJRMEPI_ComputedRating(1,report('1-0','outdated',{ratingRevision='old-formula'}))
assert(#toClients==0,'another player\'s car, unknown players, missing cars, wrong model and old formulas are ignored')

-- 4. short reports: known key accepted quietly, unknown key asks for the full one
BJRMEPI_ComputedRating(1,encode({model='etk800',key=key,serverVehicleID='1-0'}))
assert(#toClients==0,'known key, same car: nothing to send')
BJRMEPI_ComputedRating(1,encode({model='etk800',key='etk800/unknown/abc',serverVehicleID='1-0'}))
assert(#toClients==1 and toClients[1].event=='BJRMEPIRatingMissing' and toClients[1].data=='1-0','unknown key: ask for the full report')

-- 5. a long report in pieces
toClients={}
local long=report('1-1','second_car')
local pieces=math.ceil(#long/300)
for i=1,pieces do BJRMEPI_Chunk(1,'7|'..i..'|'..pieces..'|BJRMEPIComputedRating|'..long:sub((i-1)*300+1,i*300)) end
assert(#toClients==1 and decode(toClients[1].data).vehicles['1']['1-1'],'pieces joined into one report')
BJRMEPI_Chunk(1,'8|2|3|BJRMEPIComputedRating|x')
BJRMEPI_Chunk(1,'9|1|1|BJRMEPIChunk|x')
assert(#toClients==1,'out-of-order and nested pieces are dropped')

-- 6. other plugins can ask; disconnects and deleted cars clear the mapping
local q=decode(BJRMEPI_Query(1,'1-0'))
assert(q.key==key and q.pi==view.pi,'query by player and car')
toClients={}
BJRMEPI_VehicleDeleted(1,1)
assert(decode(toClients[1].data).vehicles['1']['1-1']==false,'deleted car mapping removed')
BJRMEPI_Disconnect(1)
assert(toClients[2].data:find('"1":false'),'disconnect clears the player')
assert(BJRMEPI_Query(1,'1-0')==nil)

-- 7. restart: the saved rating is kept, shipped ratings merged in
boot(root)
local saved=decode(read(root..'/BJRMEPI/ratings.json'))
assert(saved.entries[key] and saved.entries[key].source=='computed','calculated rating kept across restarts')

-- 8. BJR:ME's plugin on the same server: stand down
local both=base..'/Both'
install(both,true)
boot(both)
assert(next(registered)==nil,'inactive next to BJR:ME: no events registered')

os.execute('rm -rf "'..base..'"')
print('PASS: server store, report checks, deltas, chunks, plugin event and query, restart, stands down for BJR:ME')
