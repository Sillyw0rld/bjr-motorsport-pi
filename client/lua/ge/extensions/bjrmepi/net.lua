-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Copyright (c) 2026 Sillyw0rld
-- Client -> server events for BeamMP. The launcher compresses packets over
-- 400 bytes and the server's unpack buffer can be too small for long JSON
-- (a parts list): it then retries with a 30 MB buffer and the game hitches.
-- Payloads over CHUNK bytes go as uncompressed pieces; the server plugin's
-- BJRMEPIChunk joins them and fires the original event.
local N={CHUNK=300}
local serial=0
function N.available() return type(rawget(_G,'TriggerServerEvent'))=='function' and type(rawget(_G,'AddEventHandler'))=='function' end
function N.on(event,handler)
    local register=rawget(_G,'AddEventHandler')
    if type(register)~='function' then return false end
    register(event,handler)
    return true
end
function N.send(event,payload)
    local trigger=rawget(_G,'TriggerServerEvent')
    if type(trigger)~='function' then return false end
    payload=tostring(payload or '')
    if #payload<=N.CHUNK then return trigger(event,payload) end
    serial=serial%99999+1
    local n=math.ceil(#payload/N.CHUNK)
    for i=1,n do
        local result=trigger('BJRMEPIChunk',serial..'|'..i..'|'..n..'|'..event..'|'..payload:sub((i-1)*N.CHUNK+1,i*N.CHUNK))
        if result==false then return false end
    end
    return true
end
return N
