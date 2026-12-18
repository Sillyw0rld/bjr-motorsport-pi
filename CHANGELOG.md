# Changelog

## 0.1.3-beta (2026-12-18)

Same ratings as BJR:ME 2.38.0.

- Changed: documentation; the mod (vehicle selector, UI app, sharing ratings); tests and build tools.
- Vehicle selector: class tags are coloured badges again, like in BJR:ME: the class letter in its colour and the PI on white.
- A car whose configurations fall in two classes shows both ends in one tag, for example E 230 | 475 C (slowest E 230, fastest C 475).
- New screenshot in the README of the normal grouping with two-class tags.

## 0.1.2-beta (2026-12-18)

Same ratings as BJR:ME 2.38.0.

- New screenshots, taken with this version.

## 0.1.1-beta (2026-12-18)

Same ratings as BJR:ME 2.38.0.

- Changed: documentation; the mod (vehicle selector, UI app, sharing ratings); tests and build tools.
- Vehicle selector: each car now shows the class and PI range of its own configurations in that group (for example A 601–671 under Class A), instead of the rating of its default configuration. Cars split into sub-models, like the Cherrier Ardente, now show a badge too.

## 0.1.0-beta

First public beta: the BJR:ME Performance Index and classes as a mod of their own.

- PI (100–999) and class (E to X) for Automation exports and BeamNG's own cars, stock or upgraded, in
  single player and on BeamMP.
- Class and PI in the vehicle selector, with grouping by Performance Class and sorting by PI.
- UI app "BJR:ME PI" for the car you're driving.
- BeamMP server plugin: everyone sees the same ratings, kept across server restarts.
- The same ratings as the current BJR:ME. Measured data published in `data/`.
- Stays inactive when BJR:ME or Motorsport: Ascension is installed; the API then answers from their
  ratings.
- API for other mods and server plugins (see API.md).
