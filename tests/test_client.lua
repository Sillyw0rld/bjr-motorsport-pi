-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Copyright (c) 2026 Sillyw0rld
-- The bjrmePi extension without the game: shipped ratings, rating a new car
-- (the car itself is never changed), the vehicle selector, BeamMP sync and
-- standing down when BJR:ME is installed.
package.path='client/lua/?.lua;'..package.path
local jsonDecode=dofile('tests/json_decode.lua')
local jsonEncodeT=dofile('tests/json_encode.lua')

local function readJson(gamePath)
    local f=io.open('client'..gamePath,'r');if not f then return nil end
    local s=f:read('*a');f:close();return jsonDecode(s)
end
local function copy(t) if type(t)~='table' then return t end local o={} for k,v in pairs(t) do o[k]=copy(v) end return o end

-- game globals ---------------------------------------------------------
local files={}
local queued={}
local hooks={}
local ui={}
local vehicles={}
local bjrmeFile=false
jsonReadFile=function(p) return readJson(p) end
readFile=function() return nil end
deepcopy=copy
log=function() end
serialize=function(v) return 'SERIALIZED' end
_G.jsonEncode=jsonEncodeT
_G.jsonDecode=jsonDecode
FS={fileExists=function(_,p) if p=='/lua/ge/extensions/raceprepRatings.lua' then return bjrmeFile end return files[p]==true end}
extensions={hook=function(name,...) hooks[#hooks+1]={name=name,args={...}} end}
guihooks={trigger=function(name,data) ui[#ui+1]={name=name,data=data} end}
local function makeVehicle(id,model)
    local v={id=id,JBeam=model,commands={}}
    function v:getID() return self.id end
    function v:queueLuaCommand(cmd) self.commands[#self.commands+1]=cmd;queued[#queued+1]={id=self.id,cmd=cmd} end
    vehicles[id]=v
    return v
end
getObjectByID=function(id) return vehicles[id] end
getAllVehicles=function() local out={} for _,v in pairs(vehicles) do out[#out+1]=v end return out end
local injected={}
be={getPlayerVehicle=function(_,n) return nil end,executeJS=function(_,js) injected[#injected+1]=js end}
local bundles={}
core_vehicle_manager={getVehicleData=function(id) return bundles[id] end}
local models={}
local originalGetModel=function(key) return models[key] end
core_vehicles={getModel=originalGetModel,getConfig=function() return {Drivetrain='RWD'} end,
    getModelsData=function() local o={} for k in pairs(models) do o[k]={} end return o end}
package.loaded['jbeam/loader']={loadJbeam=function(id) return {vdata=bundles[id].vdata} end,
    loadJbeamOnlyConfig=function() return nil end}
package.loaded['/lua/ge/extensions/ui/vehicleSelector/tileGrouping']={groupModeFunctions={}}
-- BeamNG 0.41 builds a car tile's name from the (decorated) model Name
local originalClusterTile=function(items)
    local _,c=next(items.configsByKey)
    return {name='Brand '..(items.subCluster or core_vehicles.getModel(c.model_key).model.Name)}
end
package.loaded['/lua/ge/extensions/ui/vehicleSelector/tileClustering']={createTileFromClusteredItems=originalClusterTile}
package.loaded['/lua/ge/extensions/ui/vehicleSelector/tileSorting']={getSortFunction=function() return function() return false end end}

-- one factory trim of a made-up BeamNG car as the seed stores trims: the
-- hash of its fitted parts tree and the formula's value for it. It has a
-- race gearbox, which a complete factory trim never earns tuning potential for.
local TRIM_PARTS={['/pitestcar_body']='pitestcar_body',['/pitestcar_body/pitestcar_engine']='pitestcar_engine',
    ['/pitestcar_body/pitestcar_transmission']='pitestcar_transmission_race',
    ['/pitestcar_body/pitestcar_radiator']='pitestcar_radiator'}
local TRIM_KEY
do
    local read=jsonReadFile
    jsonReadFile=function(p)
        local d=read(p)
        if d and p:find('ratings%-seed%.json$') then
            local I=require('ge/extensions/bjrmepi/ratingIdentity')
            TRIM_KEY=I.key('pitestcar','factory_trim',TRIM_PARTS)
            d.entries[TRIM_KEY]={model='pitestcar',config='factory_trim',native=true,source='measured',
                pi=450,pi_speed=452,pi_technical=447,class='C',raw={pi=455,pi_speed=458,pi_technical=450},
                formula={pi=300,pi_speed=310,pi_technical=290},factoryHardware=I.hash(TRIM_PARTS),
                factoryCoolingNeutral=I.hash(TRIM_PARTS)}
            -- a second trim of the same car: only the hardware tells them apart
            local street={}
            for k,v in pairs(TRIM_PARTS) do street[k]=v end
            street['/pitestcar_body/pitestcar_transmission']='pitestcar_transmission'
            d.entries[I.key('pitestcar','street_trim',street)]={model='pitestcar',config='street_trim',native=true,
                source='measured',pi=380,pi_speed=385,pi_technical=372,class='D',raw={pi=380,pi_speed=385,pi_technical=372},
                formula={pi=250,pi_speed=255,pi_technical=240},factoryHardware=I.hash(street)}
        end
        return d
    end
end
local Pi=dofile('client/lua/ge/extensions/bjrmePi.lua')
local rating=require('ge/extensions/bjrmepi/rating')
local identity=require('ge/extensions/bjrmepi/ratingIdentity')
local seed=readJson('/lua/ge/extensions/bjrmepi/ratings-seed.json')
Pi.onExtensionLoaded()
assert(Pi.mode()=='own','single player without BJR:ME: this mod rates cars')

-- 1. shipped ratings: a factory config shows exactly BJR:ME's stored rating
local checked=0
for cfgKey,entryKey in pairs(seed.baselines) do
    local e=seed.entries[entryKey]
    local model,config=cfgKey:match('^([^/]+)/(.+)$')
    local got=Pi.getConfig(model,config)
    assert(got and got.pi==e.pi and got.class==e.class,
        ('shipped rating differs for %s: %s vs %s'):format(cfgKey,tostring(got and got.pi),tostring(e.pi)))
    checked=checked+1
end
assert(checked>=900,'the shipped baselines cover the factory configs ('..checked..')')

-- 2. a spawned car whose exact parts are in the data: no collection needed
local policy=require('ge/extensions/bjrmepi/tuningPolicy')
local measured
for key,e in pairs(seed.entries) do
    if e.source=='measured' and e.native and type(e.parts)=='table' and identity.key(e.model,e.config,e.parts)==key
        and select(3,policy.bonus({activeParts=e.parts,activePartsData={}},e.pi))==0 then measured={key=key,e=e};break end
end
assert(measured,'a measured BeamNG config with its parts list')
makeVehicle(11,measured.e.model)
bundles[11]={vdata={model=measured.e.model,activeParts=copy(measured.e.parts),activePartsData={}},
    config={partConfigFilename='vehicles/'..measured.e.model..'/'..measured.e.config..'.pc',vars={}}}
Pi.onVehicleSpawned(11)
for _=1,3 do Pi.onUpdate(0.6) end
local got=assert(Pi.getVehicle(11),'measured car rated from the shipped data')
assert(got.pi==measured.e.pi and got.class==measured.e.class,'measured car: same PI as BJR:ME')
assert(#vehicles[11].commands==0,'a shipped rating sends nothing to the car')
local sawRated=false
for _,h in ipairs(hooks) do if h.name=='onBjrmePiRated' and h.args[1]==11 then sawRated=true end end
assert(sawRated,'other mods hear onBjrmePiRated')

-- 3. an unknown car: one read-only collection request, then the formula
local fixture=dofile('tests/fixtures/rating-golden-v6.lua').fixtures[1]
makeVehicle(12,'testcar')
local vd={model='testcar',activeParts={['/testcar_body']='testcar_body',['/testcar_body/testcar_engine']='testcar_engine'},
    activePartsData={},nodes={},wheels={},powertrain={},directoriesLoaded={}}
bundles[12]={vdata=vd,config={partConfigFilename='vehicles/testcar/base.pc',vars={['$boost']=2},partsTree={}}}
Pi.onVehicleSpawned(12)
for _=1,3 do Pi.onUpdate(0.6) end
assert(#vehicles[12].commands==1,'exactly one command for an unknown car, got '..#vehicles[12].commands)
local cmd=vehicles[12].commands[1]
assert(cmd:find('extensions.load("bjrmePiRating") bjrmePiRating.collect(',1,true),'the read-only collector: '..cmd)
assert(not cmd:lower():find('power') and not cmd:find('raceprep'),'never a power or BJR:ME command')
local token=cmd:match(',"([^"]+)"%)$')
local static=copy(fixture.static);static.drive=fixture.drive
Pi.onStatic(12,token,static)
local e=assert(Pi.getVehicle(12),'unknown car rated by the formula')
local want=rating.compute(copy(fixture.static),seed.constants,fixture.drive)
-- compute returns the raw value and the PI on the class curve
assert(want and e.raw and e.raw.pi==want.raw.pi and e.pi==want.pi and e.pi==rating.curve(want.raw.pi,seed.constants),
    'formula result with the class curve')
assert(e.class==rating.classOf(e.pi) and e.source=='computed')
local stale=Pi.onStatic(12,token,static);assert(stale==nil,'a repeated reply is ignored')

-- 3b. a BeamNG car whose parts are a complete factory trim, saved under
-- another name: found again by its fitted hardware and anchored to it
assert(TRIM_KEY,'the test trim is in the data the mod loaded')
local trim={model='pitestcar',parts=TRIM_PARTS,raw={pi=455},formula={pi=300}}
makeVehicle(13,'pitestcar')
local vd13={model='pitestcar',activeParts=copy(TRIM_PARTS),activePartsData={},nodes={},wheels={},powertrain={},directoriesLoaded={}}
assert(select(3,policy.bonus(vd13,450))>0,'the trim has a race part (otherwise the check below proves nothing)')
bundles[13]={vdata=vd13,config={partConfigFilename='vehicles/pitestcar/my_preset.pc',vars={},partsTree={}}}
Pi.onVehicleSpawned(13)
for _=1,3 do Pi.onUpdate(0.6) end
assert(#vehicles[13].commands==1,'a renamed factory trim is collected once')
local token13=vehicles[13].commands[1]:match(',"([^"]+)"%)$')
local st13=copy(fixture.static);st13.drive=fixture.drive
local expectSt=copy(st13)
expectSt.nativeAero=require('ge/extensions/bjrmepi/nativeAero').lookup('pitestcar','my_preset',TRIM_PARTS)
local formulaNow=assert(rating.compute(expectSt,seed.constants,fixture.drive))
Pi.onStatic(13,token13,st13)
local a=assert(Pi.getVehicle(13),'renamed factory trim rated')
assert(a.anchored and a.anchorKey==TRIM_KEY,'anchored to the factory trim, got '..tostring(a.anchorKey))
assert(a.raw.pi==math.floor(trim.raw.pi+(formulaNow.raw.pi-trim.formula.pi)+0.5),
    'stock PI + (formula now - the trim\'s own formula value): '..tostring(a.raw.pi))
assert(a.pi==rating.curve(a.raw.pi,seed.constants) and a.class==rating.classOf(a.pi))
assert(type(a.enginePotential)=='string' and a.enginePotential~='','the rating regime is recorded')
assert(not a.tuningPotentialPI,'a complete factory trim carries no tuning potential')
assert(a.stockSource=='measured','the unmodified measured trim keeps its measured label')
be.getPlayerVehicle=function(_,n) return vehicles[13] end
Pi.requestState()
assert(ui[#ui].name=='BjrmePiCurrent' and ui[#ui].data.measured==true and ui[#ui].data.pi==a.pi,'the app says measured')
be.getPlayerVehicle=function(_,n) return nil end
-- the trim with a radiator upgrade is still found as that trim (its
-- cooling-neutral hardware matches), but it is a modified car: not measured
makeVehicle(14,'pitestcar')
local parts14=copy(TRIM_PARTS);parts14['/pitestcar_body/pitestcar_radiator/pitestcar_radiator_fan']='pitestcar_fan_race'
bundles[14]={vdata={model='pitestcar',activeParts=parts14,activePartsData={},nodes={},wheels={},powertrain={},directoriesLoaded={}},
    config={partConfigFilename='vehicles/pitestcar/my_preset.pc',vars={},partsTree={}}}
Pi.onVehicleSpawned(14)
for _=1,3 do Pi.onUpdate(0.6) end
local token14=vehicles[14].commands[1]:match(',"([^"]+)"%)$')
local st14=copy(fixture.static);st14.drive=fixture.drive
Pi.onStatic(14,token14,st14)
local m14=assert(Pi.getVehicle(14),'modified trim rated')
assert(m14.anchored and m14.anchorKey==TRIM_KEY,'the upgraded trim is anchored to it, got '..tostring(m14.anchorKey))
assert(not m14.stockSource,'a modified car is not labelled measured')
for _,c in ipairs(vehicles[13].commands) do assert(not c:lower():find('power'),'never a power command') end

-- 4. vehicle selector: badges, class grouping, PI sorting, all reversible
local cfgKey,entryKey=next(seed.baselines)
local model,config=cfgKey:match('^([^/]+)/(.+)$')
local tile={key=config,model_key=model,Configuration='Factory',Name='Factory'}
models[model]={model={key=model,Name='Car',default_pc=config},configs={[config]=tile}}
ui_vehicleSelector_general={getDisplayDataOptions=function() return {{key='groupMode',options={}},{key='sortMode',options={}}} end,clearCache=function() end}
Pi.decorateSelector()
local shown=core_vehicles.getModel(model)
assert(tile.Name:find('%['..seed.entries[entryKey].class..' '..seed.entries[entryKey].pi..'%]'),'tile badge: '..tile.Name)
assert(shown.model.Name:find('%[[A-Z] %d+%]'),'model badge')
local options=ui_vehicleSelector_general.getDisplayDataOptions()
assert(options[1].options[1].value=='Performance Class' and options[2].options[1].value=='PI','group and sort choices')
-- a car tile shows the class and PI range of its own configs, not the model's default
local clustering=package.loaded['/lua/ge/extensions/ui/vehicleSelector/tileClustering']
assert(clustering.createTileFromClusteredItems==Pi.clusterTileWrapper,'tile builder hooked')
local pair
do
    local byModel={}
    for key,ek in pairs(seed.baselines) do
        local m,c=key:match('^([^/]+)/(.+)$')
        local e=seed.entries[ek]
        if m~=model and e then
            byModel[m]=byModel[m] or {}
            for _,o in ipairs(byModel[m]) do
                if o.e.pi<e.pi and o.e.class==e.class then pair={model=m,lo=o,hi={config=c,e=e}} end
                if o.e.pi>e.pi and o.e.class==e.class then pair={model=m,lo={config=c,e=e},hi=o} end
            end
            byModel[m][#byModel[m]+1]={config=c,e=e}
        end
        if pair then break end
    end
end
assert(pair,'the seed has a car with two configs in one class')
local lo={key=pair.lo.config,model_key=pair.model,Configuration='Lo'}
local hi={key=pair.hi.config,model_key=pair.model,Configuration='Hi'}
local own={key='my_build',model_key=pair.model,Configuration='Mine'}
models[pair.model]={model={key=pair.model,Name='Range',default_pc=pair.lo.config},configs={[lo.key]=lo,[hi.key]=hi,my_build=own}}
core_vehicles.getModel(pair.model)
local function clusterName(list,sub)
    local items={configsByKey={},count=#list,subCluster=sub}
    for _,c in ipairs(list) do items.configsByKey[c.key]=c end
    return clustering.createTileFromClusteredItems(items,{key='g'},'model').name
end
local want=string.format('Brand Range  [%s %d–%d]',pair.lo.e.class,pair.lo.e.pi,pair.hi.e.pi)
assert(clusterName({lo,hi})==want,'range badge: '..clusterName({lo,hi})..' want '..want)
assert(clusterName({hi})==string.format('Brand Range  [%s %d]',pair.hi.e.class,pair.hi.e.pi),'one config: its rating')
assert(clusterName({own})=='Brand Range','an unrated tile never shows the default config rating: '..clusterName({own}))
assert(clusterName({lo,hi},'Sub')==want:gsub('Range','Sub'),'a sub-model tile gets a badge too')
assert(Pi.rangeBadge({{class='A',pi=601},{class='S',pi=716}})=='A 601 | 716 S','mixed classes: one mirrored tag')
local less=Pi.sortWrapper('PI')
assert(less({name='X  [A 601–642]'},{name='Y  [S 716]'}) and not less({name='Y  [S 716]'},{name='X  [A 601–642]'}),'PI sort reads a range')

-- 5. BeamMP: ask the server, accept its store, report the car once
local sent={}
local handlers={}
TriggerServerEvent=function(event,payload) sent[#sent+1]={event=event,payload=payload};return true end
AddEventHandler=function(event,fn) handlers[event]=fn end
MPVehicleGE={getVehicleByGameID=function(id) return {isLocal=true,ownerID=3,serverVehicleString='3-'..id} end,
    getVehicles=function() return {} end}
Pi.onUpdate(0.1)
assert(handlers.BJRMEPIRatings and handlers.BJRMEPIRatingMissing,'client listens for the server')
assert(sent[#sent].event=='BJRMEPIGetRatings','client asks for the store')
-- the server's store: shipped entries arrive without their parts lists
local wire=copy(measured.e);wire.parts=nil
-- (constants left out: the test decoder reads no exponents; the game's does)
local storeJson=jsonEncodeT({schemaVersion=1,entries={[measured.key]=wire},vehicles={}})
assert(pcall(jsonDecode,storeJson),'test payload decodes')
handlers.BJRMEPIRatings(storeJson)
for _=1,12 do Pi.onUpdate(0.5) end
local joined,report={},nil
for _,s in ipairs(sent) do
    if s.event=='BJRMEPIChunk' then
        local id,i,n,event,body=s.payload:match('^(%d+)|(%d+)|(%d+)|([%w_]+)|(.*)$')
        joined[#joined+1]=body
        if tonumber(i)==tonumber(n) then report=jsonDecode(table.concat(joined));joined={} end
    elseif s.event=='BJRMEPIComputedRating' then report=jsonDecode(s.payload) end
end
assert(report and report.serverVehicleID and report.model,'the car rating went to the server')
assert(report.presentation and report.presentation.weightShare==0,'no BJR:ME weight bonus outside BJR:ME')
-- the selector's rating tags become coloured class badges, ranges included
assert(#injected>=1 and injected[1]:find('rp%-badge') and injected[1]:find('\\u2013',1,true),'selector badge script sent')

-- 6. BJR:ME mounts later: stand down, restore the selector, answer from BJR:ME
bjrmeFile=true
for _=1,5 do Pi.onUpdate(0.5) end
assert(Pi.mode()=='bjrme','BJR:ME detected after it mounted')
assert(core_vehicles.getModel==originalGetModel,'selector hook removed')
assert(clustering.createTileFromClusteredItems==originalClusterTile,'tile builder restored')
assert(not tile.Name:find('%['),'tile labels restored: '..tile.Name)
local before=#queued
local v,status=Pi.getVehicle(12)
assert(v==nil and status=='Waiting for BJR:ME ratings','waits for BJR:ME to load')
raceprepRatings={getVehicle=function(id) return {pi=612,class='A',source='measured'} end,
    getConfig=function() return {pi=401,class='C'} end,getServerVehicle=function() return {pi=702,class='S'} end,
    getPlayer=function() return {pi=900,class='R'} end}
assert(Pi.getVehicle(12).pi==612 and Pi.getConfig('a','b').class=='C' and Pi.getServerVehicle('1-2').pi==702
    and Pi.getPlayer(1).class=='R','API answers from BJR:ME')
Pi.onVehicleSpawned(13);for _=1,4 do Pi.onUpdate(0.6) end
assert(#queued==before,'inactive: no collection while BJR:ME rates cars')
assert(Pi.source()=='BJR:ME')
Pi.onExtensionUnloaded()
print('PASS: shipped ratings match BJR:ME on '..checked..' factory configs; read-only collection; selector; BeamMP report; stands down for BJR:ME')
