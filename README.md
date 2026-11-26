# Squirrel With A Gun – 3D (SBS) & 1st Person

A UE4SS mod that adds half side-by-side stereo 3D (for 3D TVs, projectors and VR players in SBS mode) and a 1st person camera.

![Half SBS 3D in game](docs/screenshot.jpg)

## Features

- **3D:** toggle in **Options → Graphics → 3D** or with **F8**. Each eye gets its own render, with full lighting, shadows and TAA. The squirrel sits at screen depth. The HUD and menus show in both eyes.
- **1st person:** press **L1** (or **V**) to switch cameras. L1 is unused in the default controls.
  - You see from the squirrel's eyes and can look up to 80°. The body is hidden but still casts a shadow.
  - It also works while climbing trees and people (the camera stays out of what you climb) and in the car, drone, boat and tank (from the driver's seat).
  - Cutscenes and the sniper scope use the game's camera.

## Install

1. Extract `SBS3D-<version>-with-UE4SS.zip` into the game folder, the one with `SquirrelGun.exe` (Steam → **Manage** → **Browse local files**). This zip includes UE4SS (build `560411f1`) with its sample mods off. If you already have UE4SS, use `SBS3D-<version>.zip` instead.
2. Turn on **3D** in the game, then set your display to half SBS.

**Uninstall:** delete `ue4ss\Mods\SBS3D`. To remove UE4SS as well, delete `dwmapi.dll` and the `ue4ss` folder. The mod doesn't change any game files.

## Settings

The settings are in `SquirrelGun\Binaries\Win64\ue4ss\Mods\SBS3D\settings.ini`. Changes apply while the game is running.

| Setting | Default | |
|---|---|---|
| `Enabled` | false | Also set from the menu and F8 |
| `ToggleKey` | F8 | Any UE4SS key name, or `None` |
| `Depth` | 0.035 | Eye separation as a fraction of the convergence distance (0.02–0.06) |
| `Convergence` | 0 | Distance in cm shown at screen depth; 0 means the distance to the squirrel |
| `SwapEyes` | false | Swaps the left and right images |
| `UIDepth` | 0 | HUD depth: 0 puts it at the screen, 0.005–0.02 slightly in front |
| `CameraKey` | V | Keyboard key for 1st person, or `None` |
| `FirstPersonConvergence` | 150 | Distance in cm shown at screen depth in 1st person; closer surfaces take over |

## Limitations

- Untested in 1st person: aiming and shooting, climbing people, swimming, the boat, the tank (needs Pride Mode), and custom control profiles.
- Untested with 3D on: using the mouse in menus.
- Loading-screen movies show flat in each eye.

## How it works and building

`native/swag3d.dll` creates UE 5.2's built-in emulated stereo device at runtime. It hooks that device's eye offset and projection, and paints the UI once per half. The engine code is found by byte pattern, and if a pattern doesn't match the mod logs it and does nothing. `mod/SBS3D/Scripts/main.lua` passes the camera's FOV and distance to the DLL, adds the menu row, and runs the 1st person camera from a hook on `SC_CamHelper`'s tick.

```
native\build.cmd                    # builds mod\SBS3D\native\swag3d.dll (needs VS C++ build tools)
powershell -File tools\package.ps1  # builds the dist\ ZIPs and installs them (-NoInstall to skip installing)
```

Logs are in `ue4ss\UE4SS.log` (lines tagged `[SBS3D]`) and `Mods\SBS3D\native\swag3d.log`. Setting `DEV = true` in `main.lua` turns on a Lua REPL that runs `Mods\SBS3D\dev.lua`.
