# Launch Control for Assetto Corsa Rally

## 1.2 (29 Dec 2026)
- The launch rpm are held steadily in every mode. Before, some cars swung around the target, mostly the Peugeot 206 WRC and the Rally2 cars on gravel and snow.
- The revs go to the target directly. The mod remembers the throttle that held them (`user\learned.txt`), so only the very first launch of a car in a mode can overshoot a little.
- World Rally Cars: asphalt and gravel rpm were swapped. More grip needs more rpm: Peugeot 206 WRC 5500 / 5300 / 4500, Citroen Xsara WRC and WRC mods 5700 / 5500 / 4700 (asphalt / gravel / snow).
- A short lift of the throttle no longer interrupts the launch: the pedal counts as released after 0.12 s.
- Only one copy of the mod works at a time, and it works once per frame. A second copy in the Mods folder made the throttle cut twice as strong.
- Only the Peugeot 206 WRC matches the 206 entry, not other 206 models.
- `user\config.lua`: a new list `control` for the rpm controller of a single car. Like `cars`, your entries come before the built-in ones.
- The mod can show its data in the separate Debug Overlay tool. Without it nothing changes.

## 1.1 (29 Dec 2026)
- The keys can be changed in ACR Launcher: Mods page, UE4SS list, click Launch Control. The change works from the next game start.
- Newer versions of the launcher accept wheel buttons there too.
- Asphalt, gravel and snow can each have a key of their own. They have none by default.
- A key chosen in the launcher wins over the one from Setup. Without it the keys from Setup are used as before.
- If the same wheel button is set in Setup and in the launcher, one press counts once.
- An update with Install.cmd keeps the keys chosen in the launcher.
- Launch rpm and the way launch control works did not change.

## 1.0 (28 Dec 2026)
- First public version.
