# Launch Control for Assetto Corsa Rally 1.1

Rally2 style launch control: hold full throttle on the start line, the rpm stays at the launch value and "L" blinks on the dash. During the launch the rpm limit rises until the car is moving.

## OFFLINE USE ONLY
The mod changes how the car starts. Do not use it online or in events with leaderboards.
It refuses to arm in a network session, but it **cannot recognise leaderboard events**. Before you enter one, disable the mod: delete `enabled.txt` from the `LaunchControl` folder and restart the game. If `mods.txt` contains `LaunchControl : 1`, change it to `LaunchControl : 0` too.

## You need
- Assetto Corsa Rally on Windows
- UE4SS, the mod loader. Version 3.0.1-1217 is in the package, the installer adds it if you have none.

Game updates can break the mod until it is updated.

## Installation
1. Close the game.
2. Extract the whole zip anywhere, for example to the desktop.
3. Double-click `Install.cmd`. If Windows shows a warning, choose More info > Run anyway.
4. Press your button for launch control, then the button for changing the mode. It can be a wheel button or a keyboard key F1 to F12. Enter keeps the default keys, F7 for launch control and F6 for the mode.
5. Start the game from Steam as usual.

The installer finds the game through Steam, copies the mod and adds UE4SS (the mod loader) only if you do not have it. Your other mods stay.

A small helper window starts minimised with the game, it reads the wheel. You can turn this off in `Setup.cmd`, "Automatic start"; then run `Start helper.cmd` before driving.

### With ACR Launcher
The launcher copies the mod. UE4SS has to be installed in the game. Then run `Setup.cmd` once in `acr\Binaries\Win64\ue4ss\Mods\LaunchControl`: it sets your buttons and lets the helper start with the game. The buttons can also be changed in the launcher, newer versions accept wheel buttons too.

### Without the installer
1. In Steam, right-click Assetto Corsa Rally > Manage > Browse local files. The game folder opens.
2. If you do not have UE4SS: copy the folder `acr` from `UE4SS` into the game folder. Skip this if you already have UE4SS, it would overwrite its settings.
3. Copy the folder `acr` from `Launch Control` into the game folder.
4. Run `Setup.cmd` in `acr\Binaries\Win64\ue4ss\Mods\LaunchControl`.

### If something is different
- Update: run `Install.cmd` of the new version. Your buttons and settings stay.
- Uninstall: run `Uninstall.cmd`.
- Change the buttons later: run `Install.cmd` again and answer Y.
- Rotary with fixed positions, more buttons, other keys: run `Setup.cmd` in the mod folder.
- The installer reports another dwmapi.dll: a mod such as ACR Rewind uses the same file as UE4SS. Only one of them can be installed.
- The mod does not load: open `ue4ss\Mods\mods.txt` in Notepad and add the line `LaunchControl : 1` above the line with Keybinds.
- Older UE4SS versions have the folder `Mods` directly in `Win64`. The installer recognises it.

## How to use it
1. Stop on the start line and select 1st gear (on gravel and snow also 2nd). Pull the handbrake.
2. Press the launch control button (F7 on the keyboard). "L" replaces the gear on the dash.
3. Press the throttle fully. The rpm is held and "L" blinks.
4. Release the clutch and the handbrake together. Launch control ends by itself, or when you change gear or lift.

Before full throttle it is cancelled by releasing the handbrake, selecting a gear that is not allowed, or pressing the button again.

| Key | Function |
|---|---|
| F7 | launch control on/off |
| F6 | next mode: asphalt, gravel, snow |
| F5 | manual gear display search, only if "L" does not appear |
| F8 | writes details to UE4SS.log |
| F9 | throttle test: hold full throttle in neutral, the rpm should drop for 2 s |

Keys can be changed in Setup, or in ACR Launcher: Mods page, UE4SS list, click Launch Control. There you can also give asphalt, gravel and snow a key of their own. A key chosen in the launcher wins over Setup and works from the next game start. A new stage preselects the mode by its name. After a change the dash shows A, G or S.

## Cars
| Car | Asphalt | Gravel | Snow |
|---|---|---|---|
| Skoda Fabia RS Rally2, VW Polo GTI R5, Hyundai i20 N Rally2, every car with "Rally2" or "R5" in its name, also from mods | 6900 | 6100 | 5400 |
| Peugeot 208 Rally4 | 5200 | 4800 | 4300 |
| Peugeot 206 WRC | 5300 | 5500 | 4500 |
| Citroen Xsara WRC | 5500 | 5700 | 4700 |
| Mod cars with "WRC" or "Rally1" in their name | 5500 | 5700 | 4700 |

Only the range of the Fabia R5 (5500 to 7400 rpm) comes from a real driver. The other values are derived from it or estimated. Other cars show "-". You can add cars in `user\config.lua`, see `user\README.txt`.

## Wheels and rotaries
Any wheel, button box, handbrake or gamepad that Windows sees as a game controller should work. Developed with a Fanatec wheel, others are not confirmed yet.

- **Encoder** (every click sends a pulse): choose "one button" for the modes.
- **Fixed positions** (the position stays pressed): give each mode its own position. The mode then always follows the rotary. On Fanatec set MPS to CONST in the Tuning Menu.
- **Swapping rims** can change button numbers. Run Setup again for the new rim.

## Problems
- **No "L", nothing happens:** is the helper window running, and does it show the car name? If not, run `Start helper.cmd`.
- **"-" on the dash:** the handbrake is not pulled, the car has no launch control, or you are in a network session. The reason is in `UE4SS.log`.
- **A button does not work:** run Setup, choose "Test buttons". Close the wheel software if the button does not appear.
- **Antivirus or SmartScreen warning:** the helper is a plain PowerShell script that reads the wheel and the game telemetry. You can read all of it in the folder `tools`. It does not use the network.
- **Still stuck:** Setup, "Diagnostic report", and post `user\report.txt` with your wheel and rim name.

Every start is saved to `user\starts.csv`.
