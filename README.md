# DragonSword: Awakening - Sprint Jump Momentum

A [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) Lua mod for **DragonSword: Awakening** that keeps your sprint speed when you jump.

In the unmodded game, jumping out of a sprint slows you down to normal running speed in the air. This mod lets you carry your sprint momentum through the jump, plus a small extra boost by default.

![Sprint Jump Momentum](media/banner_1300x372.png)

![Vanilla and modded jump from the same spot with the same inputs](media/jump_trail.png)

![Overlay: modded in colour, vanilla as a blue ghost](media/overlay_comparison.gif)

Same start, same inputs, jump pressed at the same spot: the modded jump lands further. [Overlay video](media/overlay_comparison.mp4).

## What the game does

Measured in game with UE4SS:

| | Horizontal speed |
|---|---|
| Running | 600 |
| Sprinting | ~750 |
| Takeoff (from running *or* sprinting) | ~460 |
| Maximum air speed | 600 |

The character's jump is a custom movement mode (`MOVE_Custom`, sub-mode 1). Air speed is capped by `MaxCustomMovementSpeed`, which is 600, so a sprint-jump always ends up at running speed. Mounts don't have this problem because they raise their own caps while airborne.

## What the mod does

For the character you control on foot (mounts and NPCs are not touched):

- **While you're in a jump**, it raises the air speed cap to your ground speed before the jump × a momentum multiplier. On landing the cap goes back to the game's value.
- **At takeoff**, it can start you at that speed straight away instead of ~460 (on by default).
- It sets `LaunchCurveBlockDecelerationRate` to 0 (game default 0.4; mounts use 0.2).

Running jumps are unchanged by the cap: it is only raised above 600 when you were moving faster than that.

Default: **+10% momentum with instant takeoff speed** (a 750 sprint becomes ~825 in the air).

## Requirements

- DragonSword: Awakening (Steam)
- [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS/releases) — tested with **v4.0.0**

## Installation

1. Install UE4SS: extract `UE4SS_v4.0.0.zip` into `DragonSword  Awakening\DS\Binaries\Win64\` (so that `dwmapi.dll` and the `ue4ss` folder sit next to `DSClient-Win64-Shipping.exe`).
2. Extract this mod's zip into the game folder (the one that contains `DS`), merging folders.
   The script should end up at `DS\Binaries\Win64\ue4ss\Mods\SprintJumpMomentum\Scripts\main.lua`.
3. Launch the game. `UE4SS.log` should contain `[SprintJumpMomentum] v1.0.0 loaded`.

The mod is enabled by the `enabled.txt` file in its folder; you don't need to edit `mods.txt`.

**Uninstall:** delete `DS\Binaries\Win64\ue4ss\Mods\SprintJumpMomentum`.

## Configuration

Settings are at the top of `Scripts\main.lua`:

| Setting | Default | Meaning |
|---|---|---|
| `StartLevel` | `3` | Which momentum level is active (see table below). |
| `ZeroBlockDecel` | `true` | Set `LaunchCurveBlockDecelerationRate` to 0. `false` leaves the game value. |
| `Debug` | `false` | Enables the hotkeys below and logs each jump's speeds to `UE4SS.log`. |

Momentum levels (you can edit or add your own in the `Levels` table):

| # | Level | Air cap | Instant takeoff |
|---|---|---|---|
| 1 | Keep sprint speed | ground speed × 1.00 | no |
| 2 | Keep sprint speed, instant takeoff | × 1.00 | yes |
| 3 | **+10% (default)** | × 1.10 | yes |
| 4 | +15% | × 1.15 | yes |
| 5 | +20% | × 1.20 | yes |

### Debug hotkeys (only when `Debug = true`)

- **Ctrl+F6**: mod on/off. Off restores the full vanilla jump, so you can compare.
- **Ctrl+F7**: cycle the momentum level.

After editing `main.lua`, press **Ctrl+R** in game to reload Lua mods (if UE4SS hot reload is enabled), or restart the game.

## Compatibility

- Tested on Theresia. Other playable characters use the same movement component (`DsPCMovementComponent`), so they should work, but they haven't all been verified.
- Mods that change the player's `MaxCustomMovementSpeed` may conflict.
- Game updates may break the mod if the jump's movement mode or class names change. `tools/SprintJumpDiag` (in the source repository, not the release zip) logs the values needed to fix it.

## Building the release zip

```
python build.py
```

This writes `dist/DragonSword-SprintJumpMomentum-<version>.zip` with the `DS\...` folder structure, ready to upload.

## License

[MIT](LICENSE)
