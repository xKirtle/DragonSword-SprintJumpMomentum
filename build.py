"""Build the Nexus/GitHub release zip: dist/DragonSword-SprintJumpMomentum-<version>.zip

The zip contains the DS\\Binaries\\Win64\\ue4ss\\Mods\\SprintJumpMomentum folder structure,
so users extract it into the game folder that contains DS.
"""
import re
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
MOD_ROOT = ROOT / "mod"
SCRIPT = MOD_ROOT / "DS/Binaries/Win64/ue4ss/Mods/SprintJumpMomentum/Scripts/main.lua"


def main() -> None:
    match = re.search(r'local VERSION = "([^"]+)"', SCRIPT.read_text(encoding="utf-8"))
    if not match:
        raise SystemExit("VERSION not found in main.lua")
    version = match.group(1)

    dist = ROOT / "dist"
    dist.mkdir(exist_ok=True)
    out = dist / f"DragonSword-SprintJumpMomentum-{version}.zip"

    files = sorted(p for p in MOD_ROOT.rglob("*") if p.is_file())
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as zf:
        for path in files:
            zf.write(path, path.relative_to(MOD_ROOT).as_posix())
        # Docs go inside the mod folder so nothing lands in the game's root folder.
        mod_dir = SCRIPT.parent.parent.relative_to(MOD_ROOT).as_posix()
        zf.write(ROOT / "README.md", f"{mod_dir}/README.md")
        zf.write(ROOT / "LICENSE", f"{mod_dir}/LICENSE.txt")

    print(f"Built {out.relative_to(ROOT)}")
    with zipfile.ZipFile(out) as zf:
        for info in zf.infolist():
            print(f"  {info.file_size:>7}  {info.filename}")


if __name__ == "__main__":
    main()
