# How the PI and classes were built

This is how I arrived at the Performance Index (PI) and car classes, and how I tested them. It's the
same rating BeamJoy-Revived: Motorsport Expansion (BJR:ME) uses. The formula itself is in the source
code (`client/lua/ge/extensions/bjrmepi/rating.lua`). The measured results are in [data/](data/README.md).

## The goal

One number from 100 to 999 and a class from E to X for any car, whether it's an Automation export or
one of BeamNG's own cars, stock or upgraded. Two cars with the same PI should be about equally quick
around a typical circuit, so a class makes for close racing. That's the idea of Forza Motorsport's PI,
and the target I set.

## Step 1: rate a car from its own data

Each car is rated by a virtual lap built from what the game knows about it: weight and weight
distribution, engine torque and gearing, tyres, aerodynamics and brakes. The lap mixes straights
(acceleration and top speed), braking zones and corners of different speeds. A faster lap means a
higher PI, on a scale where the same percentage of lap time is worth the same PI anywhere.

Rules I set for what counts:
- **Only parts change PI, never tuning.** Moving a slider in the tuning menu never changes your rating,
  as in Forza. Race parts that unlock more tuning carry a small, shown "tuning potential".
- **A factory configuration counts as built.** If BeamNG ships a config with more boost or a higher
  rev limit, that's part of the car, so it counts. The player's own tuning still doesn't.
- **The tyre the simulation really uses.** Ratings use the tyre type Kagoni's Tyre Simulation actually
  applies to each car (road, sport, semi-slick or slick), not a guess from the car's name.

## Step 2: measure real cars in the game

A model is only as good as what it's checked against, so I measured cars in game with my own test
procedure: a separate game instance on a flat test map, running each car through the same set of tests:
- **Acceleration** from standstill to top speed, keeping the best run.
- **Braking** from several speeds.
- **Cornering** on a circle at increasing speeds, for grip at low and high speed.

Quality checks throw out bad runs: a car that rolled, got damaged, spun at once or ran with the wrong
setup is rejected, and every result is tied to the exact car and configuration that produced it. Cars
that can't be measured fairly (some spin on the cornering test at once, some utility vehicles are too
slow for it) are rated by the formula and carry a note.

So far that's **58 Automation cars** and **97 BeamNG factory configurations**. Measured cars use their
measured rating directly. The results are published in [data/](data/README.md). The test tools
themselves aren't.

## Step 3: fit, then check blind

The formula's constants were fitted to the measured cars. A change to the formula is only accepted if
it improves a **blind check**: the cars are split into groups, the formula is fitted without one group
and then rates that group, and this is repeated for every group. A formula that only fits the cars it
has already seen doesn't pass.

What that changed over the versions:
- Weight transfer and suspension softness came in when blind checks showed stiff, light cars were
  rated too high.
- BeamNG's own cars got their own grip, braking and aerodynamics. The downforce and drag of BeamNG's
  factory configurations were measured directly in game instead of assumed; this mod ships that table
  for 1,013 configurations.
- Some ideas were rejected because they made the blind check worse, even when they fitted better.
- Extras were removed when measurements didn't support them.

## Step 4: upgrades

An upgraded car is rated as its stock rating plus the formula's estimate of what its parts change. The
formula's error for that particular car then mostly cancels out, because it's the same on both sides.

## Step 5: the class curve

With plain PI, fast stock cars and upgraded cars piled up at the top: in BJR:ME, 27 of 67 fully
upgraded Automation cars hit 999 X. Like Forza, I added a smooth curve that leaves the lower classes as
they were and makes each higher class harder to reach. Now no car reaches X on its own engine; X is for
extreme builds.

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

## How this mod is kept the same as BJR:ME

This mod is built from the same rating files BJR:ME uses. Its tests check that:
- every BeamNG factory configuration in the shipped ratings gets exactly the same PI and class here as
  in BJR:ME;
- the formula gives exactly the same results as BJR:ME's on a fixed set of test cars;
- the BeamMP server plugin stores and shares ratings the same way BJR:ME's does.

## What's still being checked

- **Same PI, same lap time.** Racing Automation and BeamNG cars rated at the same PI on real circuits,
  to confirm the classes are fair across both kinds of car.
- **Tyre compounds on every car.** Re-measuring the compound steps per car instead of using an average.
- **BeamNG cars are harder to predict than Automation cars**, so measured factory configurations stay
  the reference and more are added over time.
