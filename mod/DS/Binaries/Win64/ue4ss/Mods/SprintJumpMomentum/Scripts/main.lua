-- SprintJumpMomentum: keep your sprint speed through a jump.
-- DragonSword: Awakening, UE4SS Lua mod. MIT License.
--
-- What the game does (measured with UE4SS):
--   * Sprinting moves you at ~750; the movement caps (MaxWalkSpeed/MaxCustomMovementSpeed) are 600.
--   * Jumping is a custom movement mode (6/1). Takeoff speed is ~460 and air speed is
--     capped at MaxCustomMovementSpeed (600), so a sprint-jump ends up at running speed.
-- What this mod does, for the character you control on foot (mounts untouched):
--   * While a jump is in progress, raises MaxCustomMovementSpeed to (ground speed x level multiplier),
--     so air speed climbs back to sprint speed instead of stopping at 600. Restored on landing.
--   * Optionally sets your speed to that value right at takeoff ("boost").
--   * Sets LaunchCurveBlockDecelerationRate to 0.0 (game default 0.4, mounts 0.2).
--
-- Hotkeys (only when Config.Debug = true):
--   Ctrl+F6  mod ON / OFF (OFF = full vanilla behaviour, everything restored)
--   Ctrl+F7  cycle momentum level (see Levels below)

---------------------------------------------------------------- settings
local Config = {
    ZeroBlockDecel = true,  -- set LaunchCurveBlockDecelerationRate to 0.0 while the mod is on
    StartLevel     = 3,     -- which entry of Levels is active when the game starts (3 = +10%)
    Debug          = false, -- true = enable the Ctrl+F6/Ctrl+F7 hotkeys and log each jump to UE4SS.log
}

-- carry: air speed cap = ground speed x carry.  boost: start the jump at that speed instead of ~460.
local Levels = {
    { name = "keep sprint speed",               carry = 1.00, boost = false },
    { name = "keep sprint speed, instant takeoff", carry = 1.00, boost = true },
    { name = "+10% momentum, instant takeoff",  carry = 1.10, boost = true  },
    { name = "+15% momentum, instant takeoff",  carry = 1.15, boost = true  },
    { name = "+20% momentum, instant takeoff",  carry = 1.20, boost = true  },
}
----------------------------------------------------------------

local VERSION = "1.0.0"
local UEHelpers = require("UEHelpers")
local TAG = "[SprintJumpMomentum] "
local function log(s) print(TAG .. s .. "\n") end

local MOVE_Walking, MOVE_Custom, CUSTOM_JUMP = 1, 6, 1
local BOOST_WINDOW_TICKS = 5  -- keep the takeoff boost applied for the first ~150 ms

local enabled = true
local levelIdx = math.max(1, math.min(Config.StartLevel, #Levels))

-- Only plain numbers are kept between ticks; game objects are looked up fresh every time.
local lastMode, lastCustom = -1, -1
local groundSpd, peakSpd, jumpTicks = 0, 0, 0
local origCap, raisedCap = nil, nil      -- MaxCustomMovementSpeed before / after we raised it
local origBlockDecel = 0.4               -- game default; updated from the live value when seen (survives Ctrl+R)
local boostTarget = 0

local function playerCmc()
    local pawn = UEHelpers.GetPlayer()
    if not (pawn and pawn:IsValid()) then return nil end
    local cmc = pawn.CharacterMovement
    if not (cmc and cmc:IsValid()) then return nil end
    if cmc:GetClass():GetFName():ToString() ~= "DsPCMovementComponent" then return nil end
    return cmc
end

local function hspeed(v) return math.sqrt(v.X * v.X + v.Y * v.Y) end

local function setHSpeed(cmc, target)
    local v = cmc.Velocity
    local cur = hspeed(v)
    if cur > 1 then cmc.Velocity = { X = v.X * target / cur, Y = v.Y * target / cur, Z = v.Z } end
end

local function restoreCap(cmc)
    if origCap and cmc and raisedCap and math.abs(cmc.MaxCustomMovementSpeed - raisedCap) < 0.5 then
        cmc.MaxCustomMovementSpeed = origCap
    end
    origCap, raisedCap, boostTarget = nil, nil, 0
end

local function restoreAll(cmc)
    restoreCap(cmc)
    if cmc and origBlockDecel and cmc.LaunchCurveBlockDecelerationRate == 0 then
        cmc.LaunchCurveBlockDecelerationRate = origBlockDecel
    end
end

if Config.Debug then
RegisterKeyBind(Key.F6, { ModifierKey.CONTROL }, function()
    ExecuteInGameThread(function()
        pcall(function()
            enabled = not enabled
            if not enabled then restoreAll(playerCmc()) end
            log(enabled and ("ON  - " .. Levels[levelIdx].name) or "OFF - vanilla game behaviour")
        end)
    end)
end)

RegisterKeyBind(Key.F7, { ModifierKey.CONTROL }, function()
    ExecuteInGameThread(function()
        pcall(function()
            levelIdx = levelIdx % #Levels + 1
            log(string.format("level %d/%d: %s%s", levelIdx, #Levels, Levels[levelIdx].name,
                enabled and "" or "  (mod is OFF, Ctrl+F6 to turn on)"))
        end)
    end)
end)
end -- Config.Debug hotkeys

LoopAsync(30, function()
    ExecuteInGameThread(function()
        local ok, err = pcall(function()
            local cmc = playerCmc()
            if not cmc then
                origCap, raisedCap, boostTarget, lastMode, lastCustom, groundSpd = nil, nil, 0, -1, -1, 0
                return
            end

            -- Remember the game's own value the first time we see it (it is per character).
            local bd = cmc.LaunchCurveBlockDecelerationRate
            if bd ~= 0 then origBlockDecel = bd end

            local mode, custom = cmc.MovementMode, cmc.CustomMovementMode
            local v = cmc.Velocity
            local spd = hspeed(v)
            local inJump = (mode == MOVE_Custom and custom == CUSTOM_JUMP)
            local wasJump = (lastMode == MOVE_Custom and lastCustom == CUSTOM_JUMP)

            if enabled then
                if Config.ZeroBlockDecel and bd ~= 0 then cmc.LaunchCurveBlockDecelerationRate = 0.0 end

                if inJump and not wasJump then
                    peakSpd, jumpTicks = spd, 0
                    local L = Levels[levelIdx]
                    local want = groundSpd * L.carry
                    local cap = cmc.MaxCustomMovementSpeed
                    if want > cap + 1 then
                        origCap, raisedCap = cap, want
                        cmc.MaxCustomMovementSpeed = want
                        if L.boost then boostTarget = want; setHSpeed(cmc, want) end
                    end
                    if Config.Debug then
                        log(string.format("JUMP [%d] before=%.0f takeoff=%.0f cap=%.0f%s", levelIdx, groundSpd, spd,
                            cmc.MaxCustomMovementSpeed, boostTarget > 0 and " boosted" or ""))
                    end
                elseif inJump then
                    jumpTicks = jumpTicks + 1
                    if spd > peakSpd then peakSpd = spd end
                    if boostTarget > 0 and jumpTicks <= BOOST_WINDOW_TICKS and spd > 1 and spd < boostTarget - 5 then
                        setHSpeed(cmc, boostTarget)
                    end
                elseif wasJump or raisedCap then
                    restoreCap(cmc)
                end
            elseif inJump and not wasJump then
                peakSpd = spd
                if Config.Debug then log(string.format("JUMP [vanilla] before=%.0f takeoff=%.0f cap=%.0f", groundSpd, spd, cmc.MaxCustomMovementSpeed)) end
            elseif inJump then
                if spd > peakSpd then peakSpd = spd end
            end

            if Config.Debug and wasJump and not inJump then
                log(string.format("LAND peak=%.0f landing=%.0f", peakSpd, spd))
            end

            if mode == MOVE_Walking then groundSpd = spd end
            lastMode, lastCustom = mode, custom
        end)
        if not ok then log("error: " .. tostring(err)) end
    end)
    return false
end)

log(string.format("v%s loaded - level %d: %s%s", VERSION, levelIdx, Levels[levelIdx].name,
    Config.Debug and " | debug: Ctrl+F6 = on/off (vanilla), Ctrl+F7 = momentum level" or ""))
