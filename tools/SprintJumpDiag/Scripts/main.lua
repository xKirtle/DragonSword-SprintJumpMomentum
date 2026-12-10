-- SprintJumpDiag v2: inspects the game's custom jump/sprint implementation.
local UEHelpers = require("UEHelpers")
local TAG = "[SprintJumpDiag] "
local function log(s) print(TAG .. s .. "\n") end

-- Engine classes whose properties we already know; stop dumping when reaching them.
local STOP = { Object = true, ActorComponent = true, Actor = true, Pawn = true, Character = true,
               MovementComponent = true, NavMovementComponent = true, PawnMovementComponent = true,
               CharacterMovementComponent = true, DataAsset = true, PrimaryDataAsset = true }

local function fmtVal(obj, n, p)
    local ok, val = pcall(function() return obj[n] end)
    local pt = p:GetClass():GetFName():ToString()
    if not ok then return "<" .. pt .. " unreadable>" end
    local t = type(val)
    if t == "number" or t == "boolean" or t == "string" then return tostring(val) end
    if pt == "ObjectProperty" or pt == "ClassProperty" then
        local ok2, nm = pcall(function() return val:IsValid() and val:GetFullName() or "None" end)
        return ok2 and nm or "<obj>"
    end
    if pt == "ArrayProperty" then
        local ok2, num = pcall(function() return val:GetArrayNum() end)
        return "<Array n=" .. (ok2 and tostring(num) or "?") .. ">"
    end
    if pt == "NameProperty" then local ok2, s = pcall(function() return val:ToString() end); return ok2 and s or "<name>" end
    return "<" .. pt .. ">"
end

local function dumpAll(obj, label)
    log("==== " .. label .. " = " .. obj:GetFullName())
    local s = obj:GetClass()
    while s and s:IsValid() do
        local sname = s:GetFName():ToString()
        if STOP[sname] then break end
        s:ForEachProperty(function(p)
            local n = p:GetFName():ToString()
            log(string.format("  P %s.%s = %s", sname, n, fmtVal(obj, n, p)))
        end)
        s:ForEachFunction(function(f)
            log(string.format("  F %s:%s", sname, f:GetFName():ToString()))
        end)
        s = s:GetSuperStruct()
    end
end

local dumpedClasses = {}
local function dumpOnce(obj, label)
    if not (obj and obj:IsValid()) then return end
    local cn = obj:GetClass():GetFullName()
    if dumpedClasses[cn] then return end
    dumpedClasses[cn] = true
    local ok, err = pcall(dumpAll, obj, label)
    if not ok then log("dump error: " .. tostring(err)) end
end

local lastPawn, lastMode, lastCustom, tick = nil, -1, -1, 0
local prevLine = ""

LoopAsync(16, function()
    ExecuteInGameThread(function()
        local ok, err = pcall(function()
            local pawn = UEHelpers.GetPlayer()
            if not (pawn and pawn:IsValid()) then return end
            local cmc = pawn.CharacterMovement
            if not (cmc and cmc:IsValid()) then return end
            local pname = pawn:GetFName():ToString()
            if pname ~= lastPawn then
                log("PAWN -> " .. pname .. " (" .. pawn:GetClass():GetFName():ToString() .. ")")
                lastPawn, lastMode, lastCustom = pname, -1, -1
                dumpOnce(pawn, "Pawn")
                dumpOnce(cmc, "MoveComp")
                pcall(function() dumpOnce(pawn.ChangeSpeedDataAsset, "ChangeSpeedDataAsset") end)
            end
            local mode, custom = cmc.MovementMode, cmc.CustomMovementMode
            local v = cmc.Velocity
            local spd = math.sqrt(v.X * v.X + v.Y * v.Y)
            local line = string.format("mode=%d/%d spd=%.0f vz=%.0f MaxWalk=%.0f MaxCustom=%.0f ActionSpeed=%.2f AirCtrl=%.2f",
                mode, custom, spd, v.Z, cmc.MaxWalkSpeed, cmc.MaxCustomMovementSpeed, cmc.ActionSpeed or -1, cmc.AirControl)
            tick = tick + 1
            if mode ~= lastMode or custom ~= lastCustom then
                log("  before | " .. prevLine)
                log("CHANGE   | " .. line)
                lastMode, lastCustom = mode, custom
            elseif mode ~= 1 and mode ~= 0 then
                log("air      | " .. line)                -- ~60 Hz while not walking
            elseif spd > 1 and tick % 30 == 0 then
                log("ground   | " .. line)                -- ~2 Hz while walking
            end
            prevLine = line
        end)
        if not ok then log("error: " .. tostring(err)) end
    end)
    return false
end)

log("v2 loaded")
