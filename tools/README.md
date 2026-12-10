# SprintJumpDiag

Diagnostic UE4SS mod used to find how the game's jump works. Not part of the release.

Install by copying `SprintJumpDiag` into `ue4ss\Mods\` and adding an empty `enabled.txt` next to `Scripts`.
It logs to `UE4SS.log`:

- every property and function of the player character, its movement component and its `ChangeSpeedDataAsset`, plus the same for mounts;
- movement mode changes, and speed ~60 times a second while airborne.

Use it after a game update to check whether the jump is still movement mode 6/1 and the movement component is still `DsPCMovementComponent`. Remove `enabled.txt` when done: it logs a lot.

# JumpTestRig + media scripts

Used to record the comparison media in `media/`. Not part of the release.

`JumpTestRig` is a UE4SS mod (install like SprintJumpDiag). Its hotkeys:

| Key | Action |
|---|---|
| Alt+F8 | save the start spot (position and facing) |
| Alt+F9 | save the current camera view as the fixed recording camera |
| F8 | reset: teleport to the start, face along the run, switch to the fixed camera |
| F9 | release the fixed camera |

The spot and camera are saved to `%TEMP%\JumpTestRig_spot.txt`. While a start is saved, the mod writes the player's state to `%TEMP%\JumpTestRig_state.txt`.

`media/jump_rig.py` (Windows, Python 3, no packages) stays running and waits for **Insert** in game. Each press: reset, hold W + Ctrl, press Space a fixed distance past the start (`--jump-dist`, default 450), release on landing, toggle SprintJumpMomentum with Ctrl+F6 and repeat, then toggle back. So it needs `Debug = true` in SprintJumpMomentum. Ctrl+C quits.

`media/overlay.py <recording.mp4>` (needs `numpy`, `pillow`, `imageio-ffmpeg`) builds `media/overlay_comparison.mp4` and `media/jump_trail.png` from one recording of both runs. Run it from the repo root.

`media/banner.py <recording.mp4>` builds `media/banner_1300x372.png` from the same recording. The GIF is made from the overlay video with ffmpeg (`fps=25,scale=720:-1`, palettegen/paletteuse).
