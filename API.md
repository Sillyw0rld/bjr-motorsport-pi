# API for other mods

Other mods and server plugins can read the ratings. This API is a beta too: names may still change
before 1.0, and every change will be listed in [CHANGELOG.md](CHANGELOG.md).

When BJR:ME or Motorsport: Ascension is installed, this mod stays inactive, but the client functions
below still work: they answer with BJR:ME's ratings. So a mod that asks `bjrmePi` gets a rating with
either one installed.

## A rating

Every function that returns a rating returns a Lua table (or `nil` when the car has no rating yet):

| Field | Meaning |
|---|---|
| `pi` | PI, 100–999, including any tuning potential |
| `class` | `"E"`, `"D"`, `"C"`, `"B"`, `"A"`, `"S"`, `"R"`, `"P"` or `"X"` |
| `pi_speed`, `pi_technical` | the two halves of the rating: straight-line speed, and braking and cornering |
| `source` | `"measured"` (tested in game), `"computed"` (formula) or `"estimated"` |
| `model`, `config` | the car's model and configuration |
| `tuningPotentialPI` | PI added by race gearbox, differential or suspension parts, if any |
| `performancePI` | PI without that tuning potential (only set when there is some) |
| `flag` | a note about the car, for example why it couldn't be measured (factory configurations only) |

Other fields may be present; don't rely on them.

## Client (game Lua)

All functions are on the `bjrmePi` extension.

| Function | Returns |
|---|---|
| `bjrmePi.getVehicle(vehicleID)` | rating of a car in the game, by game vehicle ID; or `nil` and a status text such as `"Waiting for car rating"` |
| `bjrmePi.getConfig(model, config)` | rating of a factory configuration, as in the vehicle selector |
| `bjrmePi.getServerVehicle(serverVehicleID)` | BeamMP: rating of a car by its server ID (`"playerID-vehicleID"`) |
| `bjrmePi.getPlayer(playerID)` | BeamMP: rating of a player's current car |
| `bjrmePi.classOf(pi)` | the class letter for a PI |
| `bjrmePi.badge(rating)` | short text such as `"C 475"`, or `"Rating pending"` |
| `bjrmePi.source()` | `"bjrmePi"` when this mod rates cars, `"BJR:ME"` when it answers from BJR:ME |
| `bjrmePi.version` | this mod's version |

Hooks you can listen for in your own extension:

| Hook | When |
|---|---|
| `onBjrmePiRated(vehicleID, rating)` | one of your own cars got a new or changed rating |
| `onBjrmePiRatingsChanged()` | the ratings from the BeamMP server changed (other players' cars) |

```lua
local M = {}
function M.onBjrmePiRated(vehicleID, rating)
  log('I', 'myMod', 'car '..vehicleID..' is '..rating.class..' '..rating.pi)
end
return M
```

When BJR:ME is installed, these hooks don't fire. Ask `bjrmePi.getVehicle` instead; it answers from
BJR:ME's ratings.

## BeamMP server plugins

The server plugin (`Resources/Server/BJRMEPI`) sends a global event whenever a player's car gets a new
or changed rating:

```lua
function onCarRated(playerID, serverVehicleID, json)
  local r = Util.JsonDecode(json)
  print(r.car .. ' is ' .. r.class .. ' ' .. r.pi)
end
MP.RegisterEvent('onBjrmePiRated', 'onCarRated')
```

The JSON holds `pi`, `class`, `pi_speed`, `pi_technical`, `model`, `config`, `car` (the car's name),
`source` and `key`.

To ask for a car's stored rating at any time, trigger `BJRMEPIQuery` with the player ID and the server
vehicle ID (`"playerID-vehicleID"`). It answers with the same JSON, or `nil` if the car has no rating:

```lua
local future = MP.TriggerGlobalEvent('BJRMEPIQuery', playerID, serverVehicleID)
-- once future:IsDone(), future:GetResults() holds the answer
```

When the BJR:ME server plugin is installed, this plugin stays inactive and neither event exists.
