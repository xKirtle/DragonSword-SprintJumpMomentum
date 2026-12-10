# SprintJumpDiag

Diagnostic UE4SS mod used to find how the game's jump works. Not part of the release.

Install by copying `SprintJumpDiag` into `ue4ss\Mods\` and adding an empty `enabled.txt` next to `Scripts`.
It logs to `UE4SS.log`:

- every property and function of the player character, its movement component and its `ChangeSpeedDataAsset`, plus the same for mounts;
- movement mode changes, and speed ~60 times a second while airborne.

Use it after a game update to check whether the jump is still movement mode 6/1 and the movement component is still `DsPCMovementComponent`. Remove `enabled.txt` when done: it logs a lot.
