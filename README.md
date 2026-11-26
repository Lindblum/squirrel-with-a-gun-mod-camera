# Squirrel With A Gun – 3D (SBS) & 1st Person

A UE4SS mod for *Squirrel With A Gun* that adds half side-by-side stereo 3D, for 3D TVs, projectors and VR headsets/players in SBS mode, and a 1st person camera.

## Features

- **3D toggle** in **Options → Graphics → 3D** (title screen and pause menu), or **F8** anywhere.
- True stereo: the engine renders a separate view for each eye in the same frame (full lighting, shadows, post-processing, and per-eye temporal AA), squeezed into its half of the screen.
- The squirrel sits at screen depth, the world behind it, and things closer than the squirrel come out of the screen. The depth follows the camera's distance and FOV (aiming zoom).
- The HUD, menus, hints and videos appear in both eyes, at screen depth.
- **Camera mode:** press **L1** (or **V**) in gameplay to switch between the game's camera and **1st person**. L1 is unused in the game's default controls.
  - 1st person looks out from the squirrel's eyes, along the direction you look in; you can look up to 80° (the game's camera stops at 20°).
  - The squirrel's body is hidden from the camera but still casts a shadow. Held items stay visible.
  - The running bob is smoothed out.
  - Works in vehicles too: the view is from the driver's seat of the car or drone (the boat and tank use the same code but are untested). The seat position is held steady relative to the vehicle while it moves.
  - Climbing trees and people: the near clip plane goes down from 4 cm to 1 cm in 1st person, and the camera is kept on the squirrel's side of nearby surfaces, so you don't see inside what you're climbing.
  - Cutscenes, the sniper scope and other special cameras use the game's camera; 1st person comes back afterwards.
  - With 3D on, the depth in 1st person uses `FirstPersonConvergence`, or the distance to whatever is straight ahead if it is closer (a tree trunk while climbing), instead of the distance to the squirrel.

## Install

1. Download `SBS3D-<version>-with-UE4SS.zip`. It includes UE4SS (experimental build `560411f1`) with its bundled sample mods switched off.
2. Extract it into the game folder, the one with `SquirrelGun.exe`. On Steam: right-click the game → **Manage** → **Browse local files**.
3. Start the game and turn on **Options → Graphics → 3D**, or press **F8**. Then set your display or player to half SBS.

Already have UE4SS? Extract the mod-only `SBS3D-<version>.zip` instead.

## Settings

`SquirrelGun\Binaries\Win64\ue4ss\Mods\SBS3D\settings.ini`. It is created on first run, and changes apply while the game runs.

| Setting | Default | |
|---|---|---|
| `Enabled` | false | Also set from the menu and F8 |
| `ToggleKey` | F8 | Any UE4SS key name, or `None` |
| `Depth` | 0.035 | Strength: eye separation as a fraction of the convergence distance (0.02–0.06) |
| `Convergence` | 0 | Distance (cm) at screen depth; 0 = the distance to the squirrel |
| `SwapEyes` | false | Swap the left/right images |
| `UIDepth` | 0 | HUD/menu depth: 0 = at the screen, 0.005–0.02 = slightly in front |
| `CameraKey` | V | Keyboard key for the camera mode (the gamepad uses L1), or `None` |
| `FirstPersonConvergence` | 150 | 3D in 1st person: distance (cm) at screen depth |

## How it works

- `native/swag3d.dll`: Unreal Engine 5.2 still ships its emulated stereo device (`-emulatestereo`). The DLL creates it at runtime, so no command line or ini change is needed. It then replaces four of the device's virtual functions:
  - an on/off switch;
  - the eye offset;
  - an off-axis projection using the game camera's FOV and the full screen's aspect;
  - recording the view size.
  
  It also hooks the game layer's Slate paint so the whole UI is drawn twice, squeezed into each half. Everything is found by byte patterns and checked first; if a game update breaks a pattern, the mod logs it and changes nothing.
- `mod/SBS3D/Scripts/main.lua` (UE4SS): loads the DLL with `package.loadlib`, feeds it the camera's FOV and the distance to the squirrel every frame, and adds the 3D row to the graphics menu. The row is a copy of the Depth of Field row; its left/right and confirm presses are hooked. While 3D is on, the script also clips the top-level UI widgets to their bounds, so widgets parked off-screen don't show in the other eye.
- 1st person: the script hooks the squirrel's camera helper (`SC_CamHelper`) tick and moves the squirrel's camera to its eyes after the game has placed it. L1 is the squirrel's `IA_BumperL` input action, which the game binds but doesn't use; its events are hooked. The body meshes are set to owner-no-see with hidden shadows on, and the camera manager's upper pitch limit is raised while 1st person is active. Also while it's active, the near clip plane is set with `r.SetNearClipPlane`, the camera helper ticks after physics, and a small sphere sweep from the squirrel's centre to its eyes keeps the camera out of walls. Vehicles carry the squirrel, which stays the player with its own camera; the eye offset is kept in the vehicle's frame. Version 1.1.0 used F5 for the camera, which the game also binds as a developer key; 1.2.0 moves an F5 setting to V.

Logs: `ue4ss\UE4SS.log` (lines tagged `[SBS3D]`) and `Mods\SBS3D\native\swag3d.log`.

## Known limitations

- Menus were tested with keyboard and gamepad-style navigation; using the mouse in menus while 3D is on is untested.
- Loading screens and other full-window movies are shown flat, once per eye.
- Objects very close to the camera (for example the title screen's close-ups) have strong pop-out.
- 1st person was tested walking, climbing a tree, driving the car and flying the drone, without a gun. Aiming and shooting, climbing people, swimming, the boat and the tank (which needs Pride Mode) are untested.
- Custom control profiles are untested: the camera mode follows the L1 action (`IA_BumperL`), so it should move with whatever button a profile binds to it.

## Build

Requires Visual Studio C++ build tools.

```
native\build.cmd                         # builds mod\SBS3D\native\swag3d.dll
powershell -File tools\package.ps1       # build + dist\ ZIPs + install into the Steam copy
powershell -File tools\package.ps1 -NoInstall
```

`tools\` also has the reverse-engineering helpers used to find the engine code (`swre.py`, `patcheck.py`), plus dev scripts to launch the game, send keys and mouse movement, take screenshots and measure SBS disparity. Set `DEV = true` in `main.lua` to enable an in-game Lua REPL: it runs `Mods\SBS3D\dev.lua` and writes the output to `dev_out.txt`.

## Uninstall

Delete `SquirrelGun\Binaries\Win64\ue4ss\Mods\SBS3D`. To remove UE4SS too, delete `dwmapi.dll` and the `ue4ss` folder next to the game's exe. The mod changes no game files or game settings.
