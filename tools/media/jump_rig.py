"""Repeatable sprint-jump macro for DragonSword: Awakening, driven by the JumpTestRig UE4SS mod.

Each run:
  1. presses F8 (JumpTestRig: teleport to the saved START, lock the fixed camera),
  2. holds W + Ctrl (sprint),
  3. presses Space when the character is JUMP_DIST units past the start line (world position),
  4. releases W + Ctrl the moment the game reports the landing.

Default sequence: run, Ctrl+F6 (toggle SprintJumpMomentum), run, Ctrl+F6 (toggle back).
So the two runs are one vanilla and one modded, in whichever order your current state gives;
the UE4SS log ("JUMP [vanilla]" / "JUMP [3]") says which was which.

Usage:  python jump_rig.py [--jump-dist 450] [--runs 2]
Leave it running in a terminal. In the game, press Insert to run the sequence (as often as you
like). Keep your hands off the keyboard while it runs. Ctrl+C in the terminal quits.
"""
import argparse
import ctypes
import os
import sys
import time
from ctypes import wintypes

STATE_FILE = os.path.join(os.environ.get("TEMP", "."), "JumpTestRig_state.txt")

# Scan codes (set 1).
SC = {"W": 0x11, "CTRL": 0x1D, "SPACE": 0x39, "F6": 0x40, "F8": 0x42, "F9": 0x43}
KEYEVENTF_KEYUP, KEYEVENTF_SCANCODE = 0x0002, 0x0008
MOVE_WALKING, MOVE_CUSTOM, CUSTOM_JUMP = 1, 6, 1


class KEYBDINPUT(ctypes.Structure):
    _fields_ = [("wVk", wintypes.WORD), ("wScan", wintypes.WORD), ("dwFlags", wintypes.DWORD),
                ("time", wintypes.DWORD), ("dwExtraInfo", ctypes.POINTER(ctypes.c_ulong))]


class INPUT(ctypes.Structure):
    class _U(ctypes.Union):
        _fields_ = [("ki", KEYBDINPUT), ("pad", ctypes.c_byte * 32)]
    _anonymous_ = ("u",)
    _fields_ = [("type", wintypes.DWORD), ("u", _U)]


held = set()


def key(name, down):
    flags = KEYEVENTF_SCANCODE | (0 if down else KEYEVENTF_KEYUP)
    inp = INPUT(type=1)
    inp.ki = KEYBDINPUT(0, SC[name], flags, 0, None)
    ctypes.windll.user32.SendInput(1, ctypes.byref(inp), ctypes.sizeof(inp))
    (held.add if down else held.discard)(name)


def tap(name, hold=0.06):
    key(name, True); time.sleep(hold); key(name, False)


def release_all():
    for name in list(held):
        key(name, False)


def read_state():
    """Returns (resets, mode, custom, dist, speed) or None if the file is mid-write."""
    try:
        with open(STATE_FILE, "r") as f:
            parts = f.read().split()
        if len(parts) != 5:
            return None
        return int(parts[0]), int(parts[1]), int(parts[2]), float(parts[3]), float(parts[4])
    except (OSError, ValueError):
        return None


def wait_state(pred, timeout, what):
    end = time.perf_counter() + timeout
    while time.perf_counter() < end:
        s = read_state()
        if s and pred(s):
            return s
        time.sleep(0.002)
    raise TimeoutError(f"timed out waiting for {what}")


def run(jump_dist):
    before = read_state()
    if before is None:
        raise SystemExit(f"No state in {STATE_FILE}. Is JumpTestRig loaded and a START saved (Alt+F8)?")
    tap("F8")  # reset to START + fixed camera
    wait_state(lambda s: s[0] > before[0], 2.0, "reset")
    time.sleep(0.8)  # let the character settle

    key("W", True); time.sleep(0.03); key("CTRL", True)
    s = wait_state(lambda s: s[3] >= jump_dist, 6.0, f"reaching jump distance {jump_dist}")
    tap("SPACE")
    print(f"  jump pressed at dist={s[3]:.0f} speed={s[4]:.0f}")
    wait_state(lambda s: s[1] == MOVE_CUSTOM and s[2] == CUSTOM_JUMP, 1.0, "takeoff")
    s = wait_state(lambda s: s[1] == MOVE_WALKING, 4.0, "landing")
    key("CTRL", False); key("W", False)
    print(f"  landed at dist={s[3]:.0f} speed={s[4]:.0f}")
    time.sleep(1.5)
    return s[3]


def toggle_mod():
    key("CTRL", True); time.sleep(0.03); tap("F6"); key("CTRL", False)
    time.sleep(0.5)


def sequence(a):
    landings = []
    try:
        for r in range(a.runs):
            print(f"Run {r + 1}/{a.runs}")
            landings.append(run(a.jump_dist))
            if r < a.runs - 1:
                toggle_mod()
        if a.runs % 2 == 0:
            toggle_mod()  # back to the state you started in
        tap("F9")  # release the fixed camera
    except (TimeoutError, KeyboardInterrupt) as e:
        print(f"Stopped: {e}")
    finally:
        release_all()
    for i, d in enumerate(landings, 1):
        print(f"Run {i}: landed {d:.0f} units past the start line")
    print("Done. Press Insert in game to run again.", flush=True)


VK_INSERT, MOD_NOREPEAT, WM_HOTKEY = 0x2D, 0x4000, 0x0312


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--jump-dist", type=float, default=450, help="distance past the start line to jump at (default 450)")
    ap.add_argument("--runs", type=int, default=2, help="number of runs; the mod is toggled between runs (default 2)")
    a = ap.parse_args()

    user32 = ctypes.windll.user32
    if not user32.RegisterHotKey(None, 1, MOD_NOREPEAT, VK_INSERT):
        raise SystemExit("Could not register the Insert hotkey (is another copy of this script running?)")
    print("Ready. Press Insert in the game to start (Ctrl+C here to quit).", flush=True)
    msg = wintypes.MSG()
    try:
        while True:
            # Poll so Ctrl+C in the terminal still works.
            if user32.PeekMessageW(ctypes.byref(msg), None, WM_HOTKEY, WM_HOTKEY, 1):
                if msg.message == WM_HOTKEY:
                    sequence(a)
                    while user32.PeekMessageW(ctypes.byref(msg), None, WM_HOTKEY, WM_HOTKEY, 1):
                        pass  # ignore presses made during the run
            time.sleep(0.02)
    except KeyboardInterrupt:
        pass
    finally:
        release_all()
        user32.UnregisterHotKey(None, 1)


if __name__ == "__main__":
    sys.exit(main())
