-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Copyright (c) 2026 Sillyw0rld
-- BJR:ME PI: a Performance Index (100-999) and class (E to X) for every car,
-- in single player and on BeamMP servers. It reads each car's own data and
-- never changes a car: no power, grip, tuning or parts are touched.
--
-- The formula, the measured data and the class curve are the ones
-- BJR:Motorsport Expansion uses (shared files under bjrmepi/). When BJR:ME or
-- Motorsport: Ascension is installed, it already rates every car; this mod
-- then stays inactive and its API answers from BJR:ME's ratings, so other
-- mods can always ask bjrmePi. See API.md.
local M={version='0.1.3-beta'}
local rating=require('ge/extensions/bjrmepi/rating')
local identity=require('ge/extensions/bjrmepi/ratingIdentity')
local Net=require('ge/extensions/bjrmepi/net')

local DATA='/lua/ge/extensions/bjrmepi/'
-- BJR:ME and Motorsport: Ascension ship their rating extension under this path
local BJRME_FILE='/lua/ge/extensions/raceprepRatings.lua'

local seed=(jsonReadFile and jsonReadFile(DATA..'ratings-seed.json')) or {entries={}}
-- stock tyre compounds of the Automation cars in the measured data, by
-- "model/front|rear" (the rating counts the compound the tyre simulation uses)
local catalog={stocks=((jsonReadFile and jsonReadFile(DATA..'tyre-stocks.json')) or {}).stocks or {},parts={}}
local entries,constants=deepcopy(seed.entries or {}),seed.constants

M.vehicles,M.statuses,M.remoteVehicles={},{},{}
local mode -- 'own': this mod rates cars; 'bjrme': BJR:ME does, this mod delegates
local modeCheckAt=0
local function bjrmeInstalled() return FS~=nil and FS.fileExists~=nil and FS:fileExists(BJRME_FILE)==true end
M.bjrmeInstalled=bjrmeInstalled

local function rawOf(e,field)
    local r=type(e)=='table' and type(e.raw)=='table' and tonumber(e.raw[field])
    return r or (type(e)=='table' and tonumber(e[field])) or nil
end
local function curve(raw) return rating.curve(raw,constants or false) end

---------------------------------------------------------------- presentation
-- Race gearbox, differential and suspension parts carry a small "tuning
-- potential" share, as in BJR:ME (tuning itself never changes PI). Other
-- players use the share the car's owner reported.
-- A car whose fitted hardware is a complete factory trim is judged on that
-- trim's parts: BeamNG's own trims carry no share (their published PI
-- already includes their race hardware). Other cars use their fitted parts.
local function tuningShare(entry,model,vd,rpi)
    local policy=require('ge/extensions/bjrmepi/tuningPolicy')
    local base=require('ge/extensions/bjrmepi/anchorSelection').presentationBase(seed,model,entry.config,
        vd and vd.activeParts or entry.parts,identity.hash)
    if vd and not base then
        local _,_,share=policy.bonus(vd,rpi or 0)
        return share
    end
    local _,share=policy.catalogBonus(base and base.parts or entry.parts,nil,rpi or 0)
    return share
end
local function withPotential(entry,vd)
    if not entry then return nil end
    local rpi=rawOf(entry,'pi')
    local share=0
    if vd then
        share=tuningShare(entry,entry.model or vd.model,vd,rpi)
    elseif type(entry.presentation)=='table' then
        share=tonumber(entry.presentation.tuningShare) or 0
    end
    if share==0 then
        if type(entry.raw)=='table' or not (constants and constants.curve) then return entry end
        local out={}
        for k,v in pairs(entry) do out[k]=v end
        out.raw={pi=rawOf(entry,'pi'),pi_speed=rawOf(entry,'pi_speed'),pi_technical=rawOf(entry,'pi_technical')}
        for _,f in ipairs({'pi','pi_speed','pi_technical'}) do
            if out.raw[f] then out[f]=curve(out.raw[f]) end
        end
        out.class=rating.classOf(out.pi)
        return out
    end
    local out={}
    for k,v in pairs(entry) do out[k]=v end
    local basePI=rpi and curve(rpi) or entry.pi
    out.performancePI=basePI
    local tunPI=rpi and (curve(rating.bonusRaw(rpi,share))-basePI) or math.floor((entry.pi or 0)*share+.5)
    if tunPI>0 then out.tuningPotentialPI=tunPI end
    local raw={}
    for _,f in ipairs({'pi','pi_speed','pi_technical'}) do
        local rf=rawOf(entry,f)
        if rf then
            raw[f]=math.floor(rating.bonusRaw(rf,share)+.5)
            out[f]=curve(rating.bonusRaw(rf,share))
        end
    end
    if next(raw) then out.raw=raw end
    out.class=rating.classOf(out.pi)
    return out
end
local function badge(e) return e and e.class and e.pi and string.format('%s %d',e.class,e.pi) or 'Rating pending' end
M.badge=badge
M.classes=rating.classes
function M.classOf(pi) return rating.classOf(pi) end

---------------------------------------------------------------- vehicles
local function vehicle(id) return getObjectByID and getObjectByID(id) or (be and be:getObjectByID(id)) end
-- Gameplay walking uses a vehicle object; it is never rated.
local function isWalkingAvatar(id,bundle)
    local d=bundle or (core_vehicle_manager and core_vehicle_manager.getVehicleData and core_vehicle_manager.getVehicleData(id))
    local model=d and d.vdata and d.vdata.model
    if not model then
        local v=vehicle(id)
        model=v and (v.JBeam or (v.getJBeamFilename and v:getJBeamFilename()))
    end
    return model=='unicycle'
end
local function mpVehicle(id)
    return MPVehicleGE and MPVehicleGE.getVehicleByGameID and MPVehicleGE.getVehicleByGameID(id)
end
-- single player: every car is local; BeamMP: only the player's own cars are
-- rated here (their owners rate the others and the server shares them)
local function isLocal(id)
    local v=mpVehicle(id)
    return not v or v.isLocal==true
end
local function configKey(d)
    local fn=d.config and d.config.partConfigFilename
    if type(fn)=='string' then return fn:match('([^/\\]+)%.pc$') or 'default' end
    return 'default'
end
local identities={}
local function currentIdentity(id)
    local d=core_vehicle_manager and core_vehicle_manager.getVehicleData and core_vehicle_manager.getVehicleData(id)
    if isWalkingAvatar(id,d) then return nil,true end
    if not d or not d.vdata then return end
    local cached=identities[id]
    if cached and cached.bundle==d and cached.vdata==d.vdata then return cached end
    local model=d.vdata.model or (vehicle(id) and vehicle(id).JBeam)
    if not model then return end
    local parts=d.vdata.activeParts or identity.flatten(d.config.partsTree)
    local out={model=model,config=configKey(d),parts=parts,
        key=identity.key(model,configKey(d),parts),bundle=d,vdata=d.vdata}
    identities[id]=out
    return out
end

---------------------------------------------------------------- anchoring
-- Other part combinations of a car with a measured or calibrated stock
-- rating are anchored to it: PI = stock PI + (formula now - formula of the
-- stock config). The formula's own error for that car cancels out.
local function anchorBase(model,config,parts)
    return require('ge/extensions/bjrmepi/anchorSelection').select(seed,model,config,parts,identity.hash)
end
-- compiled without tuning variables, except a factory trim's own boost and
-- rev limit; a car matched to a surveyed trim gets that trim's settings
local function ratingVars(model,config,parts)
    local base,_,control=anchorBase(model,config,parts)
    return require('ge/extensions/bjrmepi/factoryEngine').vars(model,config,nil,control and base.config)
end
local function anchor(e,model,config,parts)
    local base,key,control=anchorBase(model,config or e.config,parts or e.parts)
    if not base then
        if type(e.raw)~='table' then
            e.raw={pi=e.pi,pi_speed=e.pi_speed,pi_technical=e.pi_technical}
            for _,f in ipairs({'pi','pi_speed','pi_technical'}) do
                if e.raw[f] then e[f]=curve(e.raw[f]) end
            end
            if e.pi then e.class=rating.classOf(e.pi) end
        end
        return e
    end
    local raw={}
    for _,f in ipairs({'pi','pi_speed','pi_technical'}) do
        local b,fb,ef=rawOf(base,f),tonumber((control or base.formula)[f]),rawOf(e,f)
        if b and fb and ef then
            raw[f]=math.floor(b+(ef-fb)+0.5)
            e[f]=curve(raw[f])
        end
    end
    if next(raw) then e.raw=raw end
    e.class=rating.classOf(e.pi)
    e.anchored=true
    e.anchorKey=key
    e.method='anchored to the '..tostring(base.source)..' stock rating'
    -- the unmodified factory car: its rating is the stock one, so the app
    -- says measured when the stock rating was measured
    local fitted=parts or e.parts
    if base.factoryHardware and type(fitted)=='table' and identity.hash(fitted)==base.factoryHardware then
        e.stockSource=base.source
    end
    return e
end
local function potentialKey(model,config,parts)
    local base=require('ge/extensions/bjrmepi/anchorSelection').factory(seed,model,config,parts,identity.hash)
    local version=base and 'native-seed-v1' or '2.33.0'
    if require('common/bjrmepi/nativePackages').selection(model,parts) then version='native-seed-packages-c1' end
    if model=='sbr' and require('ge/extensions/bjrmepi/nativeStageFits').aero(model,parts) then version='native-sbr-aero-1' end
    return identity.hash({enginePotential='bjrmePi:'..version})
end
-- a computed entry from an older formula or rating regime, or one that can
-- now be anchored, is recomputed; measured and shipped factory ratings are
-- never replaced
local function stale(e,model,config,parts)
    if not e or e.source~='computed' then return false end
    if e.ratingRevision~=(constants and constants.rawRevision) then return true end
    if e.native and parts and seed.entries and seed.entries[identity.key(model,config,parts)] then return false end
    if parts and e.enginePotential~=potentialKey(model,config,parts) then return true end
    return not e.anchored and anchorBase(model,config or e.config,parts or e.parts)~=nil
end

---------------------------------------------------------------- server sync
local serverReady,handlers,nextRequest,requestsSent=false,false,0,0
local serverCopy,sendFull,lastPublish,modelNames={},{},{},{}
local clock=0
local nextBadgeInject=0
local function publish(id,i,e)
    if not serverReady or not Net.available() or not isLocal(id) then return end
    local v=mpVehicle(id)
    local sid=v and v.serverVehicleString
    if not sid and MPVehicleGE and MPVehicleGE.getServerVehicleID then sid=MPVehicleGE.getServerVehicleID(id) end
    if not sid then return end
    local owner=tostring(v and v.ownerID or sid:match('^(%d+)%-'))
    local share=tuningShare(e,i.model,i.bundle.vdata,rawOf(e,'pi'))
    if not i.carName then
        if not modelNames[i.model] then
            local info=core_vehicles and core_vehicles.getModel and core_vehicles.getModel(i.model)
            modelNames[i.model]=tostring(info and info.model and info.model.Name or i.model:gsub('_',' ')):gsub('%s*%[[EDCBASRPX] %d+%]$',''):sub(1,120)
        end
        i.carName=modelNames[i.model]
    end
    -- shares rounded: summed shares do not survive JSON bit for bit
    local function r4(x) return math.floor((tonumber(x) or 0)*10000+.5)/10000 end
    local function same(a,b) return math.abs((tonumber(a) or -1)-(tonumber(b) or -2))<1e-6 end
    share=r4(share)
    local meta={tuningShare=share,weightShare=0,carName=i.carName}
    local confirmed=M.remoteVehicles[owner];local got=e.presentation
    if confirmed and confirmed[sid]==i.key and got and same(got.tuningShare,share) and got.carName==meta.carName then return end
    -- an identical report goes out at most once a minute
    local sig=i.key..'|'..share..'|'..tostring(e.pi)
    local last=lastPublish[sid]
    if last and last.sig==sig and clock-last.at<60 then return end
    lastPublish[sid]={sig=sig,at=clock}
    -- the parts list is large: send it only for a rating the server lacks
    if serverCopy[i.key]==e and not sendFull[sid] then
        Net.send('BJRMEPIComputedRating',jsonEncode({model=i.model,key=i.key,serverVehicleID=tostring(sid),presentation=meta}))
        return
    end
    sendFull[sid]=nil
    Net.send('BJRMEPIComputedRating',jsonEncode({model=i.model,config=i.config,parts=i.parts,
        serverVehicleID=tostring(sid),pi=e.pi,pi_speed=e.pi_speed,pi_technical=e.pi_technical,raw=e.raw,
        ratingRevision=e.ratingRevision,enginePotential=e.enginePotential,anchored=e.anchored==true,presentation=meta}))
end

---------------------------------------------------------------- vehicle selector
local candidates={}
local function indexEntries()
    candidates={}
    for _,e in pairs(entries) do if e.model and e.config then candidates[e.model..'/'..e.config]=true end end
end
indexEntries()
local partsKeyCache,resolveQueue,resolveQueued,labelsFound={},{},{},false
-- one queued config per frame: compile its .pc parts once, in the background
function M.resolveNext()
    local job=table.remove(resolveQueue,1)
    if not job then return false end
    resolveQueued[job.key]=nil
    local pk=false
    local pc=jsonReadFile and jsonReadFile('/vehicles/'..job.model..'/'..job.config..'.pc')
    if pc then
        local ok,res=pcall(require('jbeam/loader').loadJbeamOnlyConfig,{'/vehicles/'..job.model..'/','/vehicles/common/'},pc)
        if ok and res then pk=identity.key(job.model,job.config,identity.flatten(res.partsTree)) end
    end
    partsKeyCache[job.key]=pk
    return true,pk
end
local selectorDirty=true
local decorated,decoratedModels,decoratedBJI={},{},{}
local originalGetModel,originalDisplayOptions,originalSortFunction,grouping,originalClassGrouping
local clustering,originalClusterTile
local function configEntry(model,config)
    local key=seed.baselines and seed.baselines[model..'/'..config]
    if key and entries[key] then return withPotential(entries[key]) end
end
local function decorate(model)
    local single,count,default,factory,factoryCount=nil,0,nil,nil,0
    local defaultKey=model and model.model and model.model.default_pc
    for _,c in pairs(model and model.configs or {}) do
        count=count+1
        local key=(c.model_key or model.model.key)..'/'..c.key
        local baseline=seed.baselines and seed.baselines[key]
        local e=baseline and entries[baseline]
        if not e and candidates[key] then
            -- an unknown config is labelled only from its own .pc parts,
            -- resolved in the background (never while the selector builds)
            local pk=partsKeyCache[key]
            if pk then e=entries[pk]
            elseif pk==nil and not resolveQueued[key] then
                resolveQueued[key]=true;resolveQueue[#resolveQueue+1]={key=key,model=c.model_key or model.model.key,config=c.key}
            end
        end
        if e then
            e=withPotential(e)
            single=e
            if defaultKey and c.key==defaultKey then default=e end
            if baseline and entries[baseline] then factory=e;factoryCount=factoryCount+1 end
            if not decorated[c] then decorated[c]={Configuration=c.Configuration,Name=c.Name,performance=c['Performance Class'],PI=c.PI} end
            local original=decorated[c]
            c.Configuration=(original.Configuration or c.key)..'  ['..badge(e)..']'
            c.Name=(original.Name or original.Configuration or c.key)..'  ['..badge(e)..']'
            c['Performance Class'],c.PI=e.class,e.pi
            c.BjrmePiRating=e
        end
    end
    local shown=default or (factoryCount==1 and factory) or (count==1 and single)
    if model and model.model and shown then
        local m=model.model
        if not decoratedModels[m] then decoratedModels[m]={Name=m.Name,performance=m['Performance Class']} end
        m.Name=(decoratedModels[m].Name or m.key)..'  ['..badge(shown)..']'
        m['Performance Class']=shown.class
    end
    return model
end
-- A car tile in the vehicle selector holds the configurations of one group
-- (one class when grouped by Performance Class). Its badge covers exactly
-- those: one rating, or the lowest and highest PI. The model's own badge is
-- its default configuration, which may belong to another class entirely.
local function rangeBadge(list)
    local lo,hi
    for _,e in ipairs(list) do
        if not lo or e.pi<lo.pi then lo=e end
        if not hi or e.pi>hi.pi then hi=e end
    end
    if not lo then return nil end
    if lo.pi==hi.pi then return badge(lo) end
    if lo.class==hi.class then return string.format('%s %d–%d',lo.class,lo.pi,hi.pi) end
    -- two classes: one mirrored tag, low class left, high class right (E 230 | 556 B)
    return string.format('%s %d | %d %s',lo.class,lo.pi,hi.pi,hi.class)
end
M.rangeBadge=rangeBadge
local function badgeTile(tile,items)
    if type(tile)~='table' or type(tile.name)~='string' or type(items)~='table' then return tile end
    local list={}
    for _,c in pairs(items.configsByKey or {}) do
        if type(c)=='table' and type(c.BjrmePiRating)=='table' and tonumber(c.BjrmePiRating.pi) then list[#list+1]=c.BjrmePiRating end
    end
    local b=rangeBadge(list)
    -- an unrated tile shows no badge, never another tile's rating
    local rated=tile.name:find('  %[[EDCBASRPX] %d+[^%]]*%]$')
    if rated then tile.name=tile.name:sub(1,rated-1) end
    if b then tile.name=tile.name..'  ['..b..']' end
    return tile
end
M.badgeTile=badgeTile
-- the original BeamJoy keeps its own copied labels
local function decorateBJI(list)
    for _,model in pairs(list or {}) do
        if type(model)=='table' and type(model.configs)=='table' then
            for _,config in pairs(model.configs) do
                local modelKey=config.model_key or model.key
                local e=modelKey and config.key and configEntry(modelKey,config.key)
                if e and config.label then
                    if not decoratedBJI[config] then decoratedBJI[config]=config.label end
                    config.label=decoratedBJI[config]:gsub('%s*%[[EDCBASRPX] %d+%]$','')..'  ['..badge(e)..']'
                end
            end
        end
    end
end
local function restoreMetadata()
    for c,original in pairs(decorated) do
        c.Configuration,c.Name,c['Performance Class'],c.PI=original.Configuration,original.Name,original.performance,original.PI
        c.BjrmePiRating=nil
    end
    for m,original in pairs(decoratedModels) do m.Name,m['Performance Class']=original.Name,original.performance end
    for c,original in pairs(decoratedBJI) do c.label=original end
    decorated,decoratedModels,decoratedBJI={},{},{}
end
local function unhookSelector()
    if core_vehicles and originalGetModel and core_vehicles.getModel==M.modelWrapper then core_vehicles.getModel=originalGetModel end
    originalGetModel=nil
    restoreMetadata()
    local general=rawget(_G,'ui_vehicleSelector_general')
    if general and originalDisplayOptions then
        if general.getDisplayDataOptions==M.optionsWrapper then
            for _,option in ipairs(originalDisplayOptions()) do
                for n=#(option.options or {}),1,-1 do if option.options[n].bjrmePi then table.remove(option.options,n) end end
            end
            general.getDisplayDataOptions=originalDisplayOptions
        end
        if general.clearCache then general.clearCache() end
    end
    originalDisplayOptions=nil
    if grouping then grouping.groupModeFunctions['Performance Class']=originalClassGrouping;grouping=nil end
    if clustering and clustering.createTileFromClusteredItems==M.clusterTileWrapper then clustering.createTileFromClusteredItems=originalClusterTile end
    clustering,originalClusterTile=nil,nil
    if originalSortFunction then
        local sorting=require('/lua/ge/extensions/ui/vehicleSelector/tileSorting')
        if sorting.getSortFunction==M.sortWrapper then sorting.getSortFunction=originalSortFunction end
        originalSortFunction=nil
    end
end
function M.decorateSelector()
    if not core_vehicles then return end
    restoreMetadata()
    if not originalGetModel then
        originalGetModel=core_vehicles.getModel
        M.modelWrapper=function(...) return decorate(originalGetModel(...)) end
        core_vehicles.getModel=M.modelWrapper
    end
    local models={}
    for _,e in pairs(entries) do if e.model then models[e.model]=true end end
    local installed=core_vehicles.getModelsData and core_vehicles.getModelsData()
    for model in pairs(models) do
        if (installed and installed[model]~=nil) or (not installed and FS and FS:fileExists('/vehicles/'..model..'/info.json')) then
            core_vehicles.getModel(model)
        end
    end
    local BJI_Veh=rawget(_G,'BJI_Veh')
    if BJI_Veh then decorateBJI(BJI_Veh.allVehicleConfigs) end
    local general=rawget(_G,'ui_vehicleSelector_general')
    if general and general.clearCache then general.clearCache() end
    if general and not originalDisplayOptions then
        originalDisplayOptions=general.getDisplayDataOptions
        M.optionsWrapper=function(...)
            local options=originalDisplayOptions(...)
            for _,option in ipairs(options) do
                local wanted=option.key=='groupMode' and 'Performance Class' or option.key=='sortMode' and 'PI'
                if wanted then
                    local found=false
                    for _,choice in ipairs(option.options or {}) do if choice.value==wanted then found=true end end
                    if not found then table.insert(option.options,{label=wanted,value=wanted,bjrmePi=true}) end
                end
            end
            return options
        end
        general.getDisplayDataOptions=M.optionsWrapper
        grouping=require('/lua/ge/extensions/ui/vehicleSelector/tileGrouping')
        originalClassGrouping=grouping.groupModeFunctions['Performance Class']
        grouping.groupModeFunctions['Performance Class']=function(c)
            for n,class in ipairs(rating.classes) do if c==class then return 'Class '..class,n end end
            return c or 'Unrated',99
        end
        -- car tiles (clusters) are built here since BeamNG 0.41; optional
        local ok,module=pcall(require,'/lua/ge/extensions/ui/vehicleSelector/tileClustering')
        if ok and type(module)=='table' and type(module.createTileFromClusteredItems)=='function' then
            clustering=module
            originalClusterTile=clustering.createTileFromClusteredItems
            M.clusterTileWrapper=function(items,group,mode) return badgeTile(originalClusterTile(items,group,mode),items) end
            clustering.createTileFromClusteredItems=M.clusterTileWrapper
        end
        local sorting=require('/lua/ge/extensions/ui/vehicleSelector/tileSorting')
        originalSortFunction=sorting.getSortFunction
        M.sortWrapper=function(sortMode)
            if sortMode~='PI' then return originalSortFunction(sortMode) end
            return function(a,b)
                local ea=a.model_key and a.config_key and configEntry(a.model_key,a.config_key)
                local eb=b.model_key and b.config_key and configEntry(b.model_key,b.config_key)
                -- car tiles sort by the lowest PI in their badge ("A 601–671")
                local pa=(ea and ea.pi) or tonumber((a.name or ''):match('%[[A-Z] (%d+)')) or 1000
                local pb=(eb and eb.pi) or tonumber((b.name or ''):match('%[[A-Z] (%d+)')) or 1000
                if pa==pb then return (a.name or '')<(b.name or '') end
                return pa<pb
            end
        end
        sorting.getSortFunction=M.sortWrapper
    end
    selectorDirty=false
end

---------------------------------------------------------------- rating a car
local pending,requests,pendGiveUp,nonce={},{},{},0
local function rated(id,e)
    if extensions and extensions.hook then extensions.hook('onBjrmePiRated',id,withPotential(e,(identities[id] or {}).vdata)) end
end
local function evaluate(st,i)
    if constants and constants.v7 and not st.nativeAero then
        st.nativeAero=require('ge/extensions/bjrmepi/nativeAero').lookup(i.model,i.config,i.parts)
    end
    if constants and constants.v7 and constants.v7.native and constants.v7.native.tyreResponse then
        require('ge/extensions/bjrmepi/nativeTyreResponse').attach(st,i.model,i.parts,catalog)
    end
    local e,err=rating.compute(st,constants,st.drive)
    if not e then return nil,err end
    e.model,e.config,e.parts,e.partsHash=i.model,i.config,i.parts,identity.hash(i.parts)
    e=anchor(e,i.model,i.config,i.parts)
    e.enginePotential=potentialKey(i.model,i.config,i.parts)
    return e
end
M.evaluate=evaluate
--- the vehicle-side collector's reply (bjrmePiRating.collect)
function M.onStatic(id,requestID,st)
    local request=requests[id]
    if not request or request.token~=requestID then return end
    requests[id]=nil
    local i=currentIdentity(id)
    if not i or i.key~=request.identity.key then pending[id]=clock+0.5;return end
    if type(st)~='table' or st.error then
        M.statuses[id]='Car rating unavailable'..(type(st)=='table' and ': '..tostring(st.error) or '')
        log('W','bjrmePi',tostring(type(st)=='table' and st.error or 'no data'))
        return
    end
    local e,err=evaluate(st,i)
    if not e then M.statuses[id]='Car rating unavailable: '..tostring(err);log('W','bjrmePi',tostring(err));return end
    e.flag=seed.flags and seed.flags[i.model..'/'..tostring(i.config)] or nil
    -- shipped and server ratings (measured, calibrated) take precedence
    if not entries[i.key] or stale(entries[i.key],i.model,i.config,i.parts) then
        entries[i.key]=e;indexEntries();selectorDirty=true
    end
    M.vehicles[id],M.statuses[id]=i.key,nil
    rated(id,entries[i.key])
    publish(id,i,entries[i.key])
end
local function collect(id)
    local i,avatar=currentIdentity(id)
    if avatar then return end
    if not i or not isLocal(id) then
        -- spawn data and BeamMP ownership can lag the object: retry briefly
        if (pendGiveUp[id] or clock)<clock then
            pendGiveUp[id]=nil
            M.statuses[id]=not i and 'Car rating unavailable: vehicle data pending' or nil
            return
        end
        pendGiveUp[id]=pendGiveUp[id] or clock+30
        pending[id]=clock+0.5
        return
    end
    pendGiveUp[id]=nil
    M.vehicles[id]=i.key
    if entries[i.key] and not stale(entries[i.key],i.model,i.config,i.parts) then
        M.statuses[id]=nil
        rated(id,entries[i.key])
        publish(id,i,entries[i.key])
        return
    end
    if not constants then M.statuses[id]='Waiting for rating model';pending[id]=clock+2;return end
    M.statuses[id]='Calculating car rating'
    local d=i.bundle
    -- compiled without tuning variables (tuning never changes PI), except
    -- a factory config's own boost and rev limit (bjrmepi/factoryEngine)
    local cfg=deepcopy(d.config)
    cfg.vars=ratingVars(i.model,i.config,i.parts)
    local ok,bundle=pcall(require('jbeam/loader').loadJbeam,id,nil,d.vdata.directoriesLoaded,cfg)
    if not ok or not bundle then M.statuses[id]='Rating unavailable: default-parts compilation failed';return end
    -- a private copy of the car's data goes to the collector; the car itself
    -- is not modified
    local data=require('ge/extensions/bjrmepi/ratingShadow').build(i,bundle.vdata,false,{},catalog)
    local info=core_vehicles.getConfig(i.model,i.config)
    nonce=nonce+1
    local token=tostring(nonce)
    requests[id]={token=token,identity=i,drive=info and info.Drivetrain,at=clock}
    vehicle(id):queueLuaCommand(string.format('extensions.load("bjrmePiRating") bjrmePiRating.collect(%s,%q)',serialize(data),token))
end

---------------------------------------------------------------- server messages
function M.onRatingMissing(sid)
    if type(sid)=='string' and sid~='' then sendFull[sid]=true;lastPublish[sid]=nil end
end
function M.onRatings(payload)
    local ok,d=pcall(jsonDecode,payload)
    if not ok or type(d)~='table' or type(d.entries)~='table' then return end
    -- shipped entries arrive without their parts lists: restore from the seed
    local function restore(k,v)
        if type(v)=='table' and v.parts==nil and seed.entries and seed.entries[k] then v.parts=seed.entries[k].parts end
        return v
    end
    if d.delta then
        for k,v in pairs(d.entries) do entries[k]=restore(k,v);serverCopy[k]=entries[k] end
        for pid,map in pairs(type(d.vehicles)=='table' and d.vehicles or {}) do
            if map==false then M.remoteVehicles[pid]=nil
            elseif type(map)=='table' then
                M.remoteVehicles[pid]=M.remoteVehicles[pid] or {}
                for sid,key in pairs(map) do M.remoteVehicles[pid][sid]=key or nil end
            end
        end
        if not serverReady then return end -- a delta before the full store: wait for it
    else
        entries=d.entries;serverCopy={}
        for k,v in pairs(entries) do serverCopy[k]=restore(k,v) end
        if d.constants then constants=d.constants end
        M.remoteVehicles=type(d.vehicles)=='table' and d.vehicles or {}
    end
    indexEntries()
    serverReady=true
    if not d.delta or next(d.entries) then selectorDirty=true end
    if extensions and extensions.hook then extensions.hook('onBjrmePiRatingsChanged') end
    for id in pairs(M.vehicles) do
        local i=currentIdentity(id)
        if i then
            M.vehicles[id]=i.key
            if entries[i.key] and not stale(entries[i.key],i.model,i.config,i.parts) then publish(id,i,entries[i.key]) else pending[id]=clock+0.5 end
        end
    end
end

---------------------------------------------------------------- public API
local function bjrme() return mode=='bjrme' and rawget(_G,'raceprepRatings') or nil end
local WAITING='Waiting for BJR:ME ratings'
--- rating of a car in this game: entry, or nil and a status text
function M.getVehicle(id)
    if mode=='bjrme' then local r=bjrme();if not r then return nil,WAITING end;return r.getVehicle(id) end
    local i,avatar=currentIdentity(id)
    if avatar then return end
    if not i then return nil,'Choose a car first' end
    if not isLocal(id) then
        local v=mpVehicle(id)
        local sid=v and v.serverVehicleString
        if sid then return M.getServerVehicle(sid) end
    end
    local entry=entries[i.key]
    if entry and (require('common/bjrmepi/nativePackages').selection(i.model,i.parts)
        or require('ge/extensions/bjrmepi/anchorSelection').factory(seed,i.model,i.config,i.parts,identity.hash))
        and stale(entry,i.model,i.config,i.parts) then
        return nil,'Waiting for current fitted car rating'
    end
    return withPotential(entry,i.bundle.vdata),not entry and (M.statuses[id] or 'Waiting for car rating') or nil
end
--- rating of a factory configuration (vehicle selector), or nil
function M.getConfig(model,config)
    if mode=='bjrme' then local r=bjrme();if not r then return nil,WAITING end;return r.getConfig(model,config) end
    if type(model)~='string' or type(config)~='string' then return nil end
    return configEntry(model,config)
end
--- rating of one car on the server by BeamMP's "playerID-vehicleID"
function M.getServerVehicle(sid)
    if mode=='bjrme' then local r=bjrme();if not r then return nil,WAITING end;return r.getServerVehicle(sid) end
    sid=tostring(sid or '')
    local owner=sid:match('^(%d+)%-')
    for _,v in pairs(MPVehicleGE and MPVehicleGE.getVehicles and MPVehicleGE.getVehicles() or {}) do
        if v.serverVehicleString==sid and v.gameVehicleID and v.isLocal then
            local i=currentIdentity(v.gameVehicleID)
            return i and withPotential(entries[i.key],i.bundle.vdata) or nil
        end
    end
    local key=owner and (M.remoteVehicles[owner] or {})[sid]
    if key and entries[key] then return withPotential(entries[key]) end
end
--- rating of a player's current car on the server (BeamMP player ID)
function M.getPlayer(playerID)
    if mode=='bjrme' then local r=bjrme();if not r then return nil,WAITING end;return r.getPlayer(playerID) end
    local group=M.remoteVehicles[tostring(playerID)] or {}
    if MPVehicleGE and MPVehicleGE.getVehicles then
        for _,v in pairs(MPVehicleGE.getVehicles()) do
            if tostring(v.ownerID)==tostring(playerID) and v.isSpawned and not v.isDeleted then
                if v.isLocal and v.gameVehicleID then
                    local e=M.getVehicle(v.gameVehicleID);if e then return e end
                end
                local key=group[v.serverVehicleString]
                if key and entries[key] then return withPotential(entries[key]) end
            end
        end
    end
    -- a player with exactly one rated car
    local sole,count=nil,0
    for _,key in pairs(group) do sole=key;count=count+1 end
    if count==1 and entries[sole] then return withPotential(entries[sole]) end
end
--- 'bjrmePi' when this mod rates cars, 'BJR:ME' when it reads BJR:ME's
function M.source() return mode=='bjrme' and 'BJR:ME' or 'bjrmePi' end

---------------------------------------------------------------- UI app
local lastShown
local function showCurrent()
    if not guihooks or not be then return end
    local veh=be.getPlayerVehicle and be:getPlayerVehicle(0)
    local id=veh and veh:getID()
    local e,status
    if id then e,status=M.getVehicle(id) end
    local out={class=e and e.class or nil,pi=e and e.pi or nil,
        speed=e and e.pi_speed or nil,technical=e and e.pi_technical or nil,
        tuning=e and e.tuningPotentialPI or nil,
        measured=e and (e.source=='measured' or e.stockSource=='measured') or false,
        status=(not id and 'No car') or (not e and (status or 'Rating pending')) or nil,
        source=M.source()}
    local sig=tostring(out.class)..tostring(out.pi)..tostring(out.tuning)..tostring(out.status)..out.source
    if sig~=lastShown then lastShown=sig;guihooks.trigger('BjrmePiCurrent',out) end
end
function M.requestState() lastShown=nil;showCurrent() end

---------------------------------------------------------------- mode
local function resetState()
    entries=deepcopy(seed.entries or {});constants=seed.constants;indexEntries()
    serverReady,handlers,nextRequest,requestsSent=false,false,0,0
    serverCopy,sendFull,lastPublish={},{},{}
    pending,requests,pendGiveUp,identities={},{},{},{}
    M.vehicles,M.statuses,M.remoteVehicles={},{},{}
    selectorDirty=true
end
local function setMode(wanted)
    if wanted==mode then return end
    local was=mode
    mode=wanted
    if wanted=='bjrme' then
        unhookSelector();resetState()
        log('I','bjrmePi','BJR:ME is installed and rates every car: BJR:ME PI stays inactive and answers from its ratings')
    elseif was=='bjrme' then
        resetState()
        for _,v in pairs(getAllVehicles and getAllVehicles() or {}) do pending[v:getID()]=clock+1 end
    end
end
function M.mode() return mode end

---------------------------------------------------------------- game hooks
function M.onVehicleSpawned(id)
    if mode~='own' then return end
    pending[id]=not isWalkingAvatar(id) and clock+1 or nil
    requests[id],M.vehicles[id],identities[id],M.statuses[id],pendGiveUp[id]=nil,nil,nil,nil,nil
end
function M.onVehicleDestroyed(id)
    pending[id],requests[id],M.vehicles[id],M.statuses[id],identities[id],pendGiveUp[id]=nil,nil,nil,nil,nil,nil
end
function M.onVehicleSelectorOpen() selectorDirty=true end
function M.onExtensionLoaded()
    setMode(bjrmeInstalled() and 'bjrme' or 'own')
    if mode=='own' then
        for _,v in pairs(getAllVehicles and getAllVehicles() or {}) do
            local id=v:getID()
            if not isWalkingAvatar(id) then pending[id]=clock+1 end
        end
    end
end
function M.onUpdate(dt)
    clock=clock+(dt or 0)
    -- mods can mount after this one (BeamMP downloads): keep checking
    if clock>=modeCheckAt then
        modeCheckAt=clock+2
        setMode(bjrmeInstalled() and 'bjrme' or 'own')
    end
    if mode~='own' then showCurrent();return end
    if not handlers and Net.available() then
        Net.on('BJRMEPIRatings',M.onRatings)
        Net.on('BJRMEPIRatingMissing',M.onRatingMissing)
        handlers=true
    end
    if handlers and clock>=nextRequest then
        if not serverReady then
            -- a server without the BJR:ME PI plugin never answers: back off
            requestsSent=requestsSent+1
            nextRequest=clock+(requestsSent<=12 and 5 or 60)
            Net.send('BJRMEPIGetRatings','')
        else
            nextRequest=clock+5
            for id in pairs(M.vehicles) do
                if isLocal(id) then
                    local i=currentIdentity(id)
                    if i and entries[i.key] then publish(id,i,entries[i.key]) end
                end
            end
        end
    end
    for id,at in pairs(pending) do
        if clock>=at then
            pending[id]=nil
            local ok,err=pcall(collect,id)
            if not ok then M.statuses[id]='Car rating unavailable';log('W','bjrmePi',tostring(err)) end
        end
    end
    for id,r in pairs(requests) do
        if clock-r.at>10 then requests[id]=nil;M.statuses[id]='Rating unavailable: collection timed out' end
    end
    if #resolveQueue>0 then
        local _,pk=M.resolveNext()
        if pk and entries[pk] then labelsFound=true end
        if #resolveQueue==0 and labelsFound then labelsFound=false;selectorDirty=true end
    end
    if selectorDirty and clock>=1 then
        local ok,err=pcall(M.decorateSelector)
        if not ok then selectorDirty=false;log('W','bjrmePi','Selector decoration: '..tostring(err)) end
    end
    -- coloured class badges in the vehicle selector, as in BJR:ME; sent again
    -- now and then because a UI reload drops the script
    if clock>=nextBadgeInject then
        nextBadgeInject=clock+10
        require('ge/extensions/bjrmepi/selectorBadges').inject()
    end
    showCurrent()
end
function M.onClientEndMission()
    if mode=='own' then resetState() end
end
function M.onExtensionUnloaded()
    unhookSelector()
end
return M
