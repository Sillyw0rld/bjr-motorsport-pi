# Measured data

These are the in-game measurements behind the ratings. They are produced from the mod's own data files
each time a version is built, so they always match the ratings the mod ships. The test tools that
produced them aren't published.

## all-ratings.csv

Every car the mod has a rating for, whether it was measured or calculated: Automation cars and BeamNG
factory configurations. This is the same list the mod uses, so a car's class and PI here are what you
see in game for the stock car.

| Column | Meaning |
|---|---|
| `model`, `config` | the car's model and configuration (for Automation cars, the export's config code) |
| `kind` | `automation` or `beamng` |
| `class`, `pi` | the class and PI the mod shows for the stock car |
| `pi_speed`, `pi_technical` | the two halves of the rating: straight-line speed, and braking and cornering |
| `rating` | `measured` (tested in game), `calculated` (worked out by the formula from the car's data) or `estimated` (a rough rating for a car that couldn't be tested properly because of a fault, see the note) |
| `based_on` | for calculated cars: the measured configuration of the same model the calculation was lined up with. Empty when no configuration of that model was measured |
| `note` | anything special about the car, for example a test that went wrong |

## measured-ratings.csv

Every car that has a measured rating: 58 Automation cars and 97 BeamNG factory configurations.

| Column | Meaning |
|---|---|
| `model`, `config` | the car's model and configuration (for Automation cars, the export's config code) |
| `kind` | `automation` or `beamng` |
| `class`, `pi` | the class and PI the mod shows for the stock car |
| `pi_speed`, `pi_technical` | the two halves of the rating: straight-line speed, and braking and cornering |
| `raw_pi` | the rating before the class curve. It can be below 100, or negative, for very slow cars |
| `drive` | drivetrain, where recorded (FWD, RWD, AWD) |
| `measured_with` | the test version and the tyre type used, where recorded |
| `note` | anything special about the measurement, for example a re-measure or a test that went wrong |

## rig-readings.csv

The test readings themselves for 149 cars: 57 Automation cars and 92 BeamNG factory configurations. An
empty cell means that test has no valid result for the car, for example because the car is too slow
for it or spun.

| Column | Unit | Meaning |
|---|---|---|
| `model`, `config`, `kind` | | as above |
| `zeroTo60` | seconds | 0 to 60 mph |
| `sixtyTo100` | seconds | 60 to 100 mph |
| `brake60` | metres | stopping distance from 60 mph |
| `brake120` | metres | stopping distance from 120 mph |
| `lat60` | g | cornering grip at 60 mph |
| `lat120` | g | cornering grip at 120 mph |

All tests ran on a flat test map. The ratings assume 40 kg of fuel, the car's Sport mode where it has
one, and warm tyres of the type Kagoni's Tyre Simulation applies to the car.
