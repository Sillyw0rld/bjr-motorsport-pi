# BJR:ME PI (beta)

A **Performance Index (PI)** from 100 to 999 and a **class** from E to X for every car in
BeamNG.drive: your Automation exports and BeamNG's own cars, stock or upgraded. It works in single
player and on BeamMP servers.

This is the rating system from **[BeamJoy-Revived: Motorsport Expansion (BJR:ME)](https://github.com/Sillyw0rld/bjr-motorsport-expansion-public)** as a mod of its own,
for anyone who wants car classes without the whole expansion.

> **Beta, still work in progress.** Ratings will keep changing as more cars are measured. If a rating
> looks wrong, please report it (see [Reporting a wrong rating](#reporting-a-wrong-rating)).

## What you get

- **Vehicle selector:** every configuration shows its class and PI as a coloured badge, and every
  car shows the range of its configurations. You can group cars by *Performance Class* and sort them
  by *PI*. On BeamJoy-Revived servers, its car lists show them too.
- **UI app "BJR:ME PI"** (add it from the UI apps menu): the class and PI of the car you're driving,
  whether that rating was measured or calculated, and the tuning potential of race parts.
- **On BeamMP with the server plugin:** everyone sees the same rating for every car, including other
  players' cars.
- **Nothing on your car changes.** This mod only reads the car. It adds no parts and changes no power,
  grip or tuning.

## Screenshots

The vehicle selector grouped by *Performance Class*. Each car shows the class and PI range of its configurations in that
class:

![Vehicle selector grouped into Class B, A and S](docs/screenshots/selector-classes.jpg)

With the normal grouping, a car whose configurations fall in two classes shows both ends in one
tag: **E 230 | 475 C** means its slowest configuration is E 230 and its fastest is C 475.

![Vehicle selector with the normal grouping, showing two-class tags](docs/screenshots/selector-types.jpg)

Open a car to see the class and PI of each of its configurations:

![Civetta Scintilla configurations in class A, each with its PI](docs/screenshots/selector-configs.jpg)

The "BJR:ME PI" app while driving: the Scintilla GTs Corse is a measured A 642.

![The BJR:ME PI app showing A 642, measured](docs/screenshots/ui-app.jpg)

## The classes

| Class | PI |
|---|---|
| E | up to 300 |
| D | 301–400 |
| C | 401–500 |
| B | 501–600 |
| A | 601–700 |
| S | 701–800 |
| R | 801–900 |
| P | 901–998 |
| X | 999 |

Two cars with the same PI should be about equally quick around a typical circuit. That's the same idea
as the PI in Forza Motorsport.

## Installing

Download the files from the Releases page. Don't unzip the client mod.

**Single player:** put `bjrmePi.zip` in the `mods` folder of your BeamNG.drive user folder.

**BeamMP server owners:**
1. Put `bjrmePi.zip` in `Resources/Client/`. Players download it automatically when they join.
2. Unzip `bjrmePi-server.zip` into `Resources/Server/`, so that you have
   `Resources/Server/BJRMEPI/main.lua`.
3. Restart the server.

**Installing with BeamJoy-Revived's plugin page:** use `bjrme-plugin.zip` instead. It holds both parts
inside a `Resources` folder (`Resources/Client/bjrmePi.zip` and `Resources/Server/BJRMEPI/`), so the
installer puts each one in the right place. Restart the server afterwards.

Without the server plugin, players still see ratings for their own cars and in the vehicle selector,
but not for other players' cars. The server keeps the ratings it has collected in
`Resources/Server/BJRMEPI/ratings.json`, so they're still there after a restart.

**Already running BJR:ME or Motorsport: Ascension?** You don't need this mod: both include the same
rating. If you install it anyway, it notices and stays inactive, and the BJR:ME rating keeps working as
before. The server plugin does the same when the BJR:ME server plugin (`RacePrep`) is installed next to
it.

## Where the numbers come from

- **Measured:** I tested the car in game with my own test procedure (acceleration, braking and
  cornering on a flat test map), and it uses that measured rating. So far that's 58 Automation cars and
  97 BeamNG factory configurations.
- **Calculated:** every other car is rated by a formula that reads the car's own data: weight and
  balance, engine and gearing, tyres, aerodynamics and brakes. The formula is checked against the
  measured cars.
- **Upgraded cars** are rated as their stock rating plus what the formula says the new parts change.

The UI app tells you which kind of rating your car has. Some cars carry a note, for example when a car
spun on the cornering test and had to be rated by the formula.

How the formula was built and tested is in [METHODOLOGY.md](METHODOLOGY.md). The measured results, and a
list of every car's class and PI, are in the [data](data/README.md) folder. My test tools aren't
published, but the data they produced is.

## What changes PI, and what doesn't

- **Parts change PI. Tuning never does.** Moving a slider in the tuning menu doesn't change your rating,
  just like in Forza.
- **A factory configuration counts as built.** If BeamNG ships a config with more boost or a higher rev
  limit, that's part of the car, so it counts.
- **Race parts carry a small "tuning potential".** Race gearboxes, differentials and suspension let you
  tune more, so they add a little PI, shown in the UI app.
- Ratings assume the car's Sport driving mode where it has one, 40 kg of fuel and warm tyres. You don't
  need Kagoni's Tyre Simulation (KTS): ratings use the tyre type it would apply to each car.

## Known limits (beta)

- **Cars from other mods** (not Automation exports, not BeamNG's own cars) are rated by the formula
  only, so expect bigger errors there.
- **The first time you spawn an unmeasured car**, its rating takes a moment ("Waiting for car rating").
- **Same PI, same lap time** is still being checked: racing Automation and BeamNG cars rated at the
  same PI on real circuits.
- BJR:ME's upgrade parts (tyres, engine stages, weight stages and so on) aren't part of this mod.

## Reporting a wrong rating

Open an issue with:
- the car and configuration (the name in the vehicle selector);
- the PI and class it shows, and whether the app says measured or calculated;
- what you compared it with: lap times on which track, same conditions, which other cars.

Ratings only change on evidence someone else can reproduce.

## For mod makers

Other mods and server plugins can read the ratings. See [API.md](API.md).

## Building from source

You need Python 3 and LuaJIT.

```
python3 tests/run.py       # all tests
python3 tools/build.py     # builds dist/bjrmePi.zip, dist/bjrmePi-server.zip and dist/bjrme-plugin.zip
```

## How it came together

This rating system was built for
[BeamJoy-Revived: Motorsport Expansion (BJR:ME)](https://github.com/Sillyw0rld/bjr-motorsport-expansion-public),
and it's still part of it. BJR:ME uses it for race classes, PI limits and the upgrade shop, which shows
what each part does to your PI. This mod is the same rating, taken straight from BJR:ME: each release
says which BJR:ME version its ratings match, and every car I measure for BJR:ME ends up here too.

I started it in October 2026 as a simple formula for the cars on my BeamMP server. Over the next two
months it grew into what it is now: an in-game test procedure, a formula checked against the measured
cars, and a Forza-style class curve.

- **Your own Automation cars** are rated by the formula. I check it [blind](METHODOLOGY.md): on cars
  it wasn't fitted to, it lands on average about a quarter of a class from the measured rating.
- **BeamNG's own cars** are harder for a formula, so I measure them directly: 97 factory configurations
  tested in game, and downforce and drag measured for 1,013 configurations. The rest are calculated
  with the help of those measurements.
- The formula was reworked several times, whenever the blind checks showed it was off.

It's still a beta: every new batch of measured cars makes it more accurate. And BJR:ME isn't the only
place it's headed, but more on that later.

## Credits and licence

By Sillyw0rld, from BeamJoy-Revived: Motorsport Expansion. Thanks to Captain Nugget for
BeamJoy-Revived, Kagoni for Kagoni's Tyre Simulation, the BeamMP team, BeamNG GmbH and Camshaft
Software (Automation). See [NOTICE](NOTICE).

Licensed under the GNU AGPL 3.0 or later, with an extra permission for BeamNG.drive: see
[LICENSING.md](LICENSING.md).
