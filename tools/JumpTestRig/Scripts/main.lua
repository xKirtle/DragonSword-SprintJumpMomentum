-- JumpTestRig: repeatable jump tests for recording vanilla vs modded comparisons.
--
--   Alt+F8  save START: your current position, facing and camera direction
--   Alt+F9  save CAMERA: the current camera view becomes the fixed recording camera
--   F8        RESET: stop, teleport to START, face and aim the follow camera along the run, lock the fixed camera
--   F9        release the fixed camera (normal follow camera again)
--
-- While a START is saved, the rig writes your state to %TEMP%\JumpTestRig_state.txt about
-- 60x per second: "<resetCount> <movementMode> <customMode> <distance from start along the
-- start facing> <horizontal speed>". tools/media/jump_rig.py reads it to press jump at a fixed world
-- distance and release the keys on landing.

local UEHelpers = require("UEHelpers")
local TAG = "[JumpTestRig] "
local function log(s) print(TAG .. s .. "\n") end

local TMP = os.getenv("TEMP") or "."
local SPOT_FILE = TMP .. "\\JumpTestRig_spot.txt"
local STATE_FILE = TMP .. "\\JumpTestRig_state.txt"

-- Plain numbers only.
local spot = nil      -- { x, y, z, yaw, cpitch, cyaw }
local cam = nil       -- { x, y, z, pitch, yaw, roll, fov }
local camPath = nil   -- object path of the spawned camera actor
local resets = 0

local function vec(x, y, z) return { X = x, Y = y, Z = z } end
local function rot(p, y, r) return { Pitch = p, Yaw = y, Roll = r } end

local function saveFile()
    local f = io.open(SPOT_FILE, "w")
    if not f then log("could not write " .. SPOT_FILE); return end
    if spot then f:write(string.format("spot %f %f %f %f %f %f\n", spot.x, spot.y, spot.z, spot.yaw, spot.cpitch, spot.cyaw)) end
    if cam then f:write(string.format("cam %f %f %f %f %f %f %f\n", cam.x, cam.y, cam.z, cam.pitch, cam.yaw, cam.roll, cam.fov)) end
    f:close()
end

local function loadFile()
    local f = io.open(SPOT_FILE, "r")
    if not f then return end
    for line in f:lines() do
        local kind, rest = line:match("^(%a+) (.*)$")
        local n = {}
        for v in (rest or ""):gmatch("%S+") do n[#n + 1] = tonumber(v) end
        if kind == "spot" and #n == 6 then spot = { x = n[1], y = n[2], z = n[3], yaw = n[4], cpitch = n[5], cyaw = n[6] } end
        if kind == "cam" and #n == 7 then cam = { x = n[1], y = n[2], z = n[3], pitch = n[4], yaw = n[5], roll = n[6], fov = n[7] } end
    end
    f:close()
    log(string.format("loaded from %s: start=%s camera=%s", SPOT_FILE, spot and "yes" or "no", cam and "yes" or "no"))
end

local function player()
    local pc = UEHelpers.GetPlayerController()
    if not (pc and pc:IsValid()) then return nil end
    local pawn = pc.Pawn
    if not (pawn and pawn:IsValid()) then return nil end
    return pc, pawn
end

local function getRigCamera(pc)
    if camPath then
        local c = StaticFindObject(camPath)
        if c and c:IsValid() then return c end
    end
    local GS = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local cls = StaticFindObject("/Script/Engine.CameraActor")
    local xf = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = vec(cam.x, cam.y, cam.z), Scale3D = vec(1, 1, 1) }
    local a = GS:BeginDeferredActorSpawnFromClass(pc, cls, xf, 1, nil, 1)
    if not (a and a:IsValid()) then error("camera spawn failed") end
    GS:FinishSpawningActor(a, xf, 1)
    camPath = a:GetFullName():match("^%S+ (.+)$")
    log("spawned fixed camera " .. tostring(camPath))
    return a
end

local function onGame(fn)
    ExecuteInGameThread(function()
        local ok, err = pcall(fn)
        if not ok then log("error: " .. tostring(err)) end
    end)
end

RegisterKeyBind(Key.F8, { ModifierKey.ALT }, function() onGame(function()
    local pc, pawn = player(); if not pc then return end
    local l, r, c = pawn:K2_GetActorLocation(), pawn:K2_GetActorRotation(), pc:GetControlRotation()
    spot = { x = l.X, y = l.Y, z = l.Z, yaw = r.Yaw, cpitch = c.Pitch, cyaw = c.Yaw }
    saveFile()
    log(string.format("START saved: (%.0f, %.0f, %.0f) facing %.1f", l.X, l.Y, l.Z, r.Yaw))
end) end)

RegisterKeyBind(Key.F9, { ModifierKey.ALT }, function() onGame(function()
    local pc = player(); if not pc then return end
    local cm = pc.PlayerCameraManager
    local l, r = cm:GetCameraLocation(), cm:GetCameraRotation()
    cam = { x = l.X, y = l.Y, z = l.Z, pitch = r.Pitch, yaw = r.Yaw, roll = r.Roll, fov = cm:GetFOVAngle() }
    saveFile()
    log(string.format("CAMERA saved: (%.0f, %.0f, %.0f) pitch %.1f yaw %.1f fov %.0f", l.X, l.Y, l.Z, r.Pitch, r.Yaw, cam.fov))
end) end)

RegisterKeyBind(Key.F8, function() onGame(function()
    if not spot then log("no START saved (Alt+F8)"); return end
    local pc, pawn = player(); if not pc then return end
    local cmc = pawn.CharacterMovement
    if cmc and cmc:IsValid() then cmc:StopMovementImmediately() end
    pawn:K2_SetActorLocationAndRotation(vec(spot.x, spot.y, spot.z), rot(0, spot.yaw, 0), false, {}, true)
    -- Point the (hidden) follow camera along the run, so W moves along the saved facing
    -- regardless of where the camera was when START was saved. The fixed camera is separate.
    pc:SetControlRotation(rot(0, spot.yaw, 0))
    resets = resets + 1
    if cam then
        local a = getRigCamera(pc)
        a:K2_SetActorLocationAndRotation(vec(cam.x, cam.y, cam.z), rot(cam.pitch, cam.yaw, cam.roll), false, {}, true)
        pcall(function() a.CameraComponent.FieldOfView = cam.fov; a.CameraComponent.bConstrainAspectRatio = false end)
        pc:SetViewTargetWithBlend(a, 0.0, 0, 0.0, false)
    end
    log(string.format("RESET #%d%s", resets, cam and " (fixed camera)" or ""))
end) end)

RegisterKeyBind(Key.F9, function() onGame(function()
    local pc, pawn = player(); if not pc then return end
    pc:SetViewTargetWithBlend(pawn, 0.0, 0, 0.0, false)
    log("camera released")
end) end)

LoopAsync(16, function()
    if not spot then return false end
    ExecuteInGameThread(function()
        pcall(function()
            local pc, pawn = player(); if not pc then return end
            local cmc = pawn.CharacterMovement
            if not (cmc and cmc:IsValid()) then return end
            local l, v = pawn:K2_GetActorLocation(), cmc.Velocity
            local yr = math.rad(spot.yaw)
            local dist = (l.X - spot.x) * math.cos(yr) + (l.Y - spot.y) * math.sin(yr)
            local f = io.open(STATE_FILE, "w")
            if f then
                f:write(string.format("%d %d %d %.1f %.1f\n", resets, cmc.MovementMode, cmc.CustomMovementMode, dist,
                    math.sqrt(v.X * v.X + v.Y * v.Y)))
                f:close()
            end
        end)
    end)
    return false
end)

loadFile()
log("loaded. Alt+F8 save start, Alt+F9 save camera, F8 reset, F9 release camera. State file: " .. STATE_FILE)
