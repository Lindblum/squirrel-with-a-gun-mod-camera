-- SBS3D: half side-by-side stereo 3D and a 1st person camera for Squirrel With A Gun.
--
-- The rendering is done by the engine's own stereo path, set up by native\swag3d.dll (source:
-- native/ in the mod's repository). This script loads the DLL, feeds it the camera's FOV and the
-- distance to the squirrel every frame, adds "3D" to Options > Graphics, and binds F8. L1 (or F5)
-- switches between the game's camera and a 1st person view.

local UEHelpers = require("UEHelpers")

local MOD = "SBS3D"
local function log(msg) print("[" .. MOD .. "] " .. tostring(msg) .. "\n") end
local function valid(o) return o ~= nil and o.IsValid ~= nil and o:IsValid() end

-- ---------------------------------------------------------------------------------------------
-- Paths and settings

local scriptPath = debug.getinfo(1, "S").source:gsub("^@", "")
local modDir = scriptPath:match("^(.*)[/\\]Scripts[/\\][^/\\]+$") or "."
local settingsPath = modDir .. "\\settings.ini"

local DEFAULTS = {
    Enabled = false,     -- 3D on/off (the Options > Graphics "3D" setting)
    ToggleKey = "F8",    -- keyboard shortcut, any UE4SS Key name, or "None"
    Depth = 0.035,       -- strength: eye separation as a fraction of the convergence distance
    Convergence = 0,     -- distance (cm) that appears at screen depth; 0 = distance to the squirrel
    SwapEyes = false,    -- right image on the left (cross-eyed viewing / inverted depth)
    UIDepth = 0,         -- UI depth: 0 = at the screen, + = in front of it (fraction of half width)
    CameraKey = "V",     -- keyboard key for the camera mode (the gamepad uses L1)
    FirstPersonConvergence = 150, -- 3D in 1st person: distance (cm) that appears at screen depth
}
local ORDER = { "Enabled", "ToggleKey", "Depth", "Convergence", "SwapEyes", "UIDepth", "CameraKey", "FirstPersonConvergence" }
local HELP = {
    Enabled = "3D on/off (also Options > Graphics > 3D, or the toggle key)",
    ToggleKey = "Keyboard key that turns 3D on and off (UE4SS key name, e.g. F8; None to disable)",
    Depth = "Strength of the 3D: eye separation as a fraction of the convergence distance (0.02 - 0.06)",
    Convergence = "Distance in cm that appears at screen depth; 0 = the distance to the squirrel",
    SwapEyes = "true = swap the left and right images (if the depth looks inside out)",
    UIDepth = "Depth of the HUD and menus: 0 = at the screen, 0.005 - 0.02 = slightly in front",
    CameraKey = "Keyboard key that switches between the game's camera and 1st person (gamepad: L1; None to disable)",
    FirstPersonConvergence = "3D in 1st person: distance in cm that appears at screen depth",
}
local S = {}
for k, v in pairs(DEFAULTS) do S[k] = v end

local function parseValue(default, text)
    if type(default) == "boolean" then
        local t = text:lower()
        return t == "true" or t == "1" or t == "on" or t == "yes"
    elseif type(default) == "number" then
        return tonumber(text) or default
    end
    return text
end

local function readFile(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local s = f:read("a"); f:close()
    return s
end

local function loadSettings()
    local text = readFile(settingsPath)
    if not text then return false end
    for line in text:gmatch("[^\r\n]+") do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if k and DEFAULTS[k] ~= nil then S[k] = parseValue(DEFAULTS[k], v) end
    end
    return true
end

local settingsText = nil
local function saveSettings()
    local t = { "; SBS3D settings. Changes are picked up while the game runs.\n" }
    for _, k in ipairs(ORDER) do t[#t + 1] = "\n; " .. HELP[k] .. "\n" .. k .. " = " .. tostring(S[k]) .. "\n" end
    local f = io.open(settingsPath, "w")
    if not f then log("can't write " .. settingsPath) return end
    f:write(table.concat(t)); f:close()
    settingsText = readFile(settingsPath)
end

if not loadSettings() then saveSettings() end
-- 1.1.0 defaulted CameraKey to F5, which the game also binds (a developer key): move it to V
if S.CameraKey == "F5" then S.CameraKey = "V" saveSettings() end
settingsText = readFile(settingsPath)
-- add settings that are new in this version to an existing file
for _, k in ipairs(ORDER) do
    if not settingsText:find("\n" .. k .. " =", 1, true) then saveSettings() break end
end

-- ---------------------------------------------------------------------------------------------
-- Native side

local native = { ok = false }
do
    local dll = modDir .. "\\native\\swag3d.dll"
    local err
    if not (package and package.loadlib) then
        err = "package.loadlib is not available in this UE4SS build"
    else
        local init, e1 = package.loadlib(dll, "swag3d_init")
        local set, e2 = package.loadlib(dll, "swag3d_set")
        local status, e3 = package.loadlib(dll, "swag3d_status")
        if init and set and status then
            native.init, native.set, native.status = init, set, status
        else
            err = "can't load " .. dll .. ": " .. tostring(e1 or e2 or e3)
        end
    end
    if err then log("ERROR: " .. err) end
end

local function initNative()
    if native.ok then return true end
    if not native.init then return false end
    local engine = FindFirstOf("GameEngine")
    if not valid(engine) then return false end
    local ok, res, msg = pcall(native.init, engine:GetAddress())
    native.init = nil   -- one attempt
    if not ok then log("ERROR: native init threw: " .. tostring(res)) return false end
    native.ok = (res == 1)
    log(native.ok and ("3D ready (" .. tostring(msg) .. ")") or ("ERROR: 3D unavailable: " .. tostring(msg)))
    return native.ok
end

-- ---------------------------------------------------------------------------------------------
-- Per-frame camera feed

local cam = { pc = nil, conv = nil, at = os.clock() }
local fp = { on = false, active = false }   -- 1st person camera (see "Camera mode" below)

local function playerController()
    if not valid(cam.pc) then cam.pc = UEHelpers.GetPlayerController() end
    return valid(cam.pc) and cam.pc or nil
end

local function dist(a, b)
    local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function feed()
    local fov, conv = 90, (S.Convergence > 0 and S.Convergence or 300)
    if S.Enabled then
        local pc = playerController()
        local pcm = pc and pc.PlayerCameraManager
        if valid(pcm) then
            fov = pcm:GetFOVAngle()
            if fp.active and fp.convergence then
                conv = fp.convergence(pcm)
                cam.conv = nil
            elseif S.Convergence <= 0 then
                local pawn = pc.Pawn
                if valid(pawn) then
                    local d = dist(pcm:GetCameraLocation(), pawn:K2_GetActorLocation())
                    d = math.max(60, math.min(d, 3000))
                    -- ease towards the new distance (about 0.25 s), so camera cuts don't jolt the depth
                    local now = os.clock()
                    local k = math.min(1, (now - cam.at) / 0.25)
                    cam.at = now
                    cam.conv = cam.conv and (cam.conv + (d - cam.conv) * k) or d
                end
                conv = cam.conv or conv
            end
        end
    end
    native.set(S.Enabled and 1 or 0, fov, conv, S.Depth * conv, S.SwapEyes and 1 or 0, S.UIDepth)
end

-- ---------------------------------------------------------------------------------------------
-- Enabled state

local menuSync -- defined below

local function setEnabled(v, why)
    if S.Enabled == v then return end
    S.Enabled = v
    saveSettings()
    log("3D " .. (v and "on" or "off") .. " (" .. why .. ")")
    if menuSync then menuSync() end
end

-- ---------------------------------------------------------------------------------------------
-- Options > Graphics > 3D
--
-- The game's graphics menu (WBP_SubMenu_GraphicsOptions) is a vertical box of WBP_OptionsSlider
-- rows; its navigation list (MenuButtons) is built from the box's children. A copy of the Depth of
-- Field row (an Off/On slider) labelled "3D" is inserted after it and the list rebuilt, so the row
-- is reached and highlighted like the others. The menu ignores side presses and confirms on rows it
-- doesn't know, so its NavSide / PressedStartOrOkay are hooked to handle ours.

local GFX = "/Game/HUD/PauseMenu/WBP_SubMenu_GraphicsOptions.WBP_SubMenu_GraphicsOptions_C"
local DESCRIPTION = "Half side-by-side stereo 3D for 3D TVs, projectors and VR headsets in SBS mode. "
    .. "F8 turns it on and off anywhere. Depth and other settings: Mods\\SBS3D\\settings.ini."

local menus = {}          -- menu address -> { menu =, row =, selected = }
local hooksDone = false
local wbl = nil

-- On screen: added to the viewport (pause menu) or to a parent menu (title), and not hidden.
local function shown(m)
    return (m:IsInViewport() or valid(m:GetParent())) and m:IsVisible()
end

local function rowOf(m)
    local e = menus[m:GetAddress()]
    return e and valid(e.row) and e or nil
end

local function selectedButton(m)
    local i = m.MenuSelection
    if type(i) ~= "number" or i < 0 or i >= m.MenuButtons:GetArrayNum() then return nil end
    return m.MenuButtons[i + 1]
end

local function rowSelected(m, e)
    local b = selectedButton(m)
    return b ~= nil and valid(b) and b:GetAddress() == e.row.But_Label:GetAddress()
end

local function setRowValue(e)
    e.shown = S.Enabled
    e.row:SetValuePlus(S.Enabled and 1.0 or 0.0)
end

local function descHolder(slider) return slider.TestBG:GetParent():GetParent() end

local function slotSettings(w)
    local s = w.Slot
    local p, z = s.Padding, s.Size
    return {
        pad = { Left = p.Left, Top = p.Top, Right = p.Right, Bottom = p.Bottom },
        size = { SizeRule = z.SizeRule, Value = z.Value },
        h = s.HorizontalAlignment, v = s.VerticalAlignment,
    }
end

local function applySlot(slot, t)
    slot:SetPadding(t.pad); slot:SetSize(t.size)
    slot:SetHorizontalAlignment(t.h); slot:SetVerticalAlignment(t.v)
end

local function inject(m)
    if not valid(m) or rowOf(m) then return end
    local dof, box = m.Slider_DOF, m.VboxOptions
    if not (valid(dof) and valid(box)) then return end
    local at = box:GetChildIndex(dof)
    if at < 0 then return end
    wbl = wbl or StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    local row = wbl:Create(m, dof:GetClass(), m:GetOwningPlayer())
    if not valid(row) then log("can't create the 3D row") return end

    row.Labeltext = FText("3D")
    row.MaxIncrements = dof.MaxIncrements
    row.DisplayQuality = dof.DisplayQuality
    row.CollapseRightmostQualitySection = dof.CollapseRightmostQualitySection
    row.DescriptionBoxWidth = dof.DescriptionBoxWidth
    dof.QualityDisplaysText:ForEach(function(i, t) row.QualityDisplaysText[i] = t:get() end)

    -- Insert after Depth of Field: take the rows below it out, add ours, put them back.
    local tail = {}
    for i = at + 1, box:GetChildrenCount() - 1 do
        local c = box:GetChildAt(i)
        tail[#tail + 1] = { w = c, slot = slotSettings(c) }
    end
    for _, t in ipairs(tail) do box:RemoveChild(t.w) end
    applySlot(box:AddChildToVerticalBox(row), slotSettings(dof))
    for _, t in ipairs(tail) do applySlot(box:AddChildToVerticalBox(t.w), t.slot) end
    descHolder(row):SetWidthOverride(descHolder(dof).WidthOverride)

    -- Rebuild the navigation list in the new order, keeping the current selection.
    local sel = m.MenuSelection
    m.MenuButtons:Empty()
    m:PopulateMenuItems(box)
    m.MenuSelection = sel

    local e = { menu = m, row = row }
    menus[m:GetAddress()] = e
    setRowValue(e)
end

local function hookMenus()
    if hooksDone then return end
    if not valid(StaticFindObject(GFX .. ":NavSide")) then return end   -- not loaded yet
    hooksDone = true
    -- Script hooks run after the function: the menu has done nothing for our row by then.
    RegisterHook(GFX .. ":Construct", function(ctx)
        local ok, err = pcall(inject, ctx:get())
        if not ok then log("menu: " .. tostring(err)) end
    end)
    RegisterHook(GFX .. ":NavSide", function(ctx, dir)
        local m = ctx:get()
        local e = rowOf(m)
        if e and rowSelected(m, e) then
            local d = dir:get()
            if d > 0 then setEnabled(true, "menu") elseif d < 0 then setEnabled(false, "menu") end
            setRowValue(e)
        end
    end)
    RegisterHook(GFX .. ":PressedStartOrOkay", function(ctx)
        local m = ctx:get()
        local e = rowOf(m)
        if e and rowSelected(m, e) then setEnabled(not S.Enabled, "menu"); setRowValue(e) end
    end)
    log("graphics menu hooks registered")
end

-- Called every tick: inject into menus the Construct hook missed, follow mouse drags on the
-- slider, keep the row in step with F8 / the settings file, and show its description.
local scanAt = 0
local function menuTick()
    hookMenus()
    local now = os.clock()
    if now >= scanAt then
        scanAt = now + 0.5
        for _, m in ipairs(FindAllOf("WBP_SubMenu_GraphicsOptions_C") or {}) do
            if valid(m) and shown(m) and not rowOf(m) then
                local ok, err = pcall(inject, m)
                if not ok then log("menu: " .. tostring(err)) end
            end
        end
    end
    for addr, e in pairs(menus) do
        if not (valid(e.menu) and valid(e.row)) then
            menus[addr] = nil
        elseif shown(e.menu) then
            local sel = rowSelected(e.menu, e)
            local v = e.row.Slider:GetValue()
            if e.shown ~= S.Enabled then
                setRowValue(e)
            elseif math.abs(v - (S.Enabled and 1 or 0)) > 0.25 then
                -- The slider moved without going through NavSide: dragged with the mouse, if the
                -- menu is the one in use and the row is selected; otherwise the widget was rebuilt
                -- (menus are re-added to the screen) and is just shown again.
                if sel and e.menu.InputEnabled and e.menu:IsVisible() then setEnabled(v >= 0.5, "mouse") end
                setRowValue(e)
            end
            if sel and not e.selected then e.menu:SetExplainText(DESCRIPTION) end
            e.selected = sel
            -- the menu may resize its rows (language change): follow the row above
            local w = descHolder(e.menu.Slider_DOF).WidthOverride
            local dh = descHolder(e.row)
            if dh.WidthOverride ~= w then dh:SetWidthOverride(w) end
        end
    end
end

menuSync = function()
    for _, e in pairs(menus) do if valid(e.row) then setRowValue(e) end end
end

-- ---------------------------------------------------------------------------------------------
-- UI clipping
--
-- In 3D the DLL paints the UI twice, squeezed into each half. Things the game parks just off
-- screen (hint boxes waiting to slide in) or that overhang the edge would then show in the other
-- eye's half. Clipping each top-level widget to its bounds keeps every copy inside its own half.

local CLIP_TO_BOUNDS = 1
local clipped = {}      -- address -> { w =, orig = }
local clipAt = 0

local function clipTick()
    local now = os.clock()
    if S.Enabled then
        if now < clipAt then return end
        clipAt = now + 0.5
        for _, w in ipairs(FindAllOf("UserWidget") or {}) do
            if valid(w) and w:IsInViewport() then
                local a = w:GetAddress()
                if not clipped[a] then
                    clipped[a] = { w = w, orig = w.Clipping }
                    if w.Clipping == 0 then w:SetClipping(CLIP_TO_BOUNDS) end
                end
            end
        end
    elseif next(clipped) then
        for _, c in pairs(clipped) do
            if valid(c.w) and c.w.Clipping == CLIP_TO_BOUNDS and c.orig ~= CLIP_TO_BOUNDS then c.w:SetClipping(c.orig) end
        end
        clipped = {}
    end
end

-- ---------------------------------------------------------------------------------------------
-- Camera mode: the game's camera or 1st person
--
-- The squirrel's camera component is placed by its camera helper (SC_CamHelper) every tick. In
-- 1st person the helper's tick is hooked and the camera moved to the squirrel's eyes, looking along
-- the control rotation, so aiming, movement and the HUD work as usual. The squirrel's body is
-- hidden from its own camera (it still casts a shadow); held items stay visible.
-- Vehicles (car, boat, drone, tank) carry the squirrel, which stays the player with the same
-- camera, so 1st person works in them too: the view is from the driver's seat.
-- Cutscenes, other views and the sniper scope use the game's camera; 1st person comes back
-- afterwards.

local CAMHELPER = "/Game/Camera/SC_CamHelper.SC_CamHelper_C"
local BASECHAR = "/Game/Characters/BP_BaseChar.BP_BaseChar_C"
local EYE_L, EYE_R = FName("eye_L0_eye_jnt"), FName("eye_R0_eye_jnt")
local FP_FORWARD = 2        -- cm in front of the eyes
-- The eyes follow the capsule (or the vehicle) directly; their offset from it (posture, climbing,
-- the run cycle's bob) is smoothed, more strongly in height.
local FP_SMOOTH = 0.1       -- s
local FP_SMOOTH_Z = 0.35    -- s
local FP_VEHICLE_LEARN_SPEED = 60   -- cm/s
-- Up close (climbing a tree or a person) the camera must stay out of what the squirrel holds on
-- to: the near clip plane goes down from the game's 4 cm, and a small sphere swept from the
-- squirrel's centre to its eyes stops the camera at the first surface.
local FP_NEAR_CLIP = 1      -- cm
local FP_RADIUS = 2         -- cm
local TG_POST_PHYSICS = 4   -- ETickingGroup
local BODY = { CharacterMesh0 = true, Groom = true, CardFur = true, SK_ClothesTop = true, SK_Accessory = true, SM_Accesory = true }

fp.hooks = false
fp.lastPress = -1
fp.hidden = {}          -- component address -> { c =, noSee =, hiddenShadow = }
fp.off = nil            -- smoothed eye offset from the anchor (capsule or vehicle), in its frame
fp.anchor = nil         -- address of the anchor the offset is relative to
fp.at = 0
fp.helper = nil         -- address of the player's camera helper
fp.pawn = nil
fp.vehicle = nil        -- vehicle being driven, if any
fp.ignore = {}          -- actors the collision sweep ignores

local function vec(x, y, z) return { X = x, Y = y, Z = z } end
local function dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end

local kslObj = nil
local function ksl()
    if not valid(kslObj) then kslObj = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end
    return kslObj
end
local NO_COLOR = { R = 0, G = 0, B = 0, A = 0 }

-- Sphere (radius > 0) or line sweep on the Visibility channel: the hit, or nil, and whether the
-- sweep started inside something (a climbing squirrel is inside the simplified collision of what
-- it climbs).
local function sweep(world, from, to, radius, ignore)
    local hit = {}
    local ok, blocked
    if radius > 0 then
        ok, blocked = pcall(function() return ksl():SphereTraceSingle(world, from, to, radius, 0, false, ignore, 0, hit, true, NO_COLOR, NO_COLOR, 0) end)
    else
        ok, blocked = pcall(function() return ksl():LineTraceSingle(world, from, to, 0, false, ignore, 0, hit, true, NO_COLOR, NO_COLOR, 0) end)
    end
    if not (ok and blocked) then return nil, false end
    if hit.bStartPenetrating then return nil, true end
    return hit, false
end

local function playerPawn()
    local pc = playerController()
    local p = pc and pc.Pawn
    return valid(p) and p or nil, pc
end

local baseCharCache = {}   -- pawn address -> bool
local function isBaseChar(p)
    local a = p:GetAddress()
    if baseCharCache[a] == nil then
        local c, yes = p:GetClass(), false
        while valid(c) do
            if c:GetFName():ToString() == "BP_BaseChar_C" then yes = true break end
            c = c:GetSuperStruct()
        end
        baseCharCache[a] = yes
    end
    return baseCharCache[a]
end

local primClass = nil
local function hideBody(pawn, hide)
    if hide then
        primClass = primClass or StaticFindObject("/Script/Engine.PrimitiveComponent")
        local comps = pawn:K2_GetComponentsByClass(primClass)
        for i = 1, #comps do
            local c = comps[i]
            if c.get then c = c:get() end
            if valid(c) and BODY[c:GetFName():ToString()] then
                local a = c:GetAddress()
                if not fp.hidden[a] then
                    fp.hidden[a] = { c = c, noSee = c.bOwnerNoSee, hiddenShadow = c.bCastHiddenShadow }
                    c:SetOwnerNoSee(true)
                    c:SetCastHiddenShadow(true)
                end
            end
        end
    else
        for _, h in pairs(fp.hidden) do
            if valid(h.c) then
                h.c:SetOwnerNoSee(h.noSee)
                h.c:SetCastHiddenShadow(h.hiddenShadow)
            end
        end
        fp.hidden = {}
    end
end

-- The vehicle the squirrel is driving, or nil.
local function drivenVehicle(pawn)
    if not pawn.IsDrivingVehicle then return nil end
    local out = {}
    local ok = pcall(function() pawn:IsDrivingVehicle(out, {}) end)
    if not (ok and out.IsDriving == true) then return nil end
    local cv = pawn.AC_CharVehicle
    local v = cv and valid(cv) and cv.VehicleActor
    return (v and valid(v)) and v or nil
end

-- Whether 1st person can be used now: the player's squirrel is the view target with its own
-- camera, and the game's own 1st person (sniper scope) camera is not in use.
local function fpUsable(pawn, pc)
    if not (pawn and isBaseChar(pawn)) then return false end
    local pcm = pc.PlayerCameraManager
    if not valid(pcm) then return false end
    local vt = pcm.ViewTarget.Target
    if not (valid(vt) and vt:GetAddress() == pawn:GetAddress()) then return false end
    local camc, helper = pawn.Camera, pawn.SC_CamHelper
    if not (valid(camc) and valid(helper)) then return false end
    local parent = camc:GetAttachParent()
    if not (valid(parent) and parent:GetAddress() == helper:GetAddress()) then return false end
    return true
end

-- After the camera helper has placed the camera: move it to the eyes.
local function placeCamera(helper)
    local pawn = fp.pawn
    if not valid(pawn) then return end
    local pc = playerController()
    if not pc then return end
    -- The offset is kept in the anchor's frame: the world's on foot, the vehicle's when driving
    -- (the squirrel turns and tilts with it).
    local anchor = (fp.vehicle and valid(fp.vehicle)) and fp.vehicle or pawn
    local base = anchor:K2_GetActorLocation()
    local ax, ay, az
    if anchor ~= pawn then
        ax, ay, az = anchor:GetActorForwardVector(), anchor:GetActorRightVector(), anchor:GetActorUpVector()
    else
        ax, ay, az = vec(1, 0, 0), vec(0, 1, 0), vec(0, 0, 1)
    end
    local mesh = pawn.Mesh
    local l, r = mesh:GetSocketLocation(EYE_L), mesh:GetSocketLocation(EYE_R)
    local d = vec((l.X + r.X) / 2 - base.X, (l.Y + r.Y) / 2 - base.Y, (l.Z + r.Z) / 2 - base.Z)
    local ox, oy, oz = dot(d, ax), dot(d, ay), dot(d, az)
    local now = os.clock()
    local a = anchor:GetAddress()
    -- In a vehicle the squirrel's pose trails the vehicle by a frame (about 10 cm at speed), so
    -- the seat position is learned while the vehicle is slow and then held.
    local hold = false
    if anchor ~= pawn and fp.off and fp.anchor == a then
        local v = anchor:GetVelocity()
        hold = v.X * v.X + v.Y * v.Y + v.Z * v.Z > FP_VEHICLE_LEARN_SPEED * FP_VEHICLE_LEARN_SPEED
    end
    if hold then
        -- keep fp.off
    elseif fp.off and fp.anchor == a then
        local dt = now - fp.at
        local k, kz = math.min(1, dt / FP_SMOOTH), math.min(1, dt / FP_SMOOTH_Z)
        local o = fp.off
        o.X, o.Y, o.Z = o.X + (ox - o.X) * k, o.Y + (oy - o.Y) * k, o.Z + (oz - o.Z) * kz
    else
        fp.off, fp.anchor = { X = ox, Y = oy, Z = oz }, a
    end
    fp.at = now
    local rot = pc:GetControlRotation()
    local p, y = math.rad(rot.Pitch), math.rad(rot.Yaw)
    local fx, fy, fz = math.cos(p) * math.cos(y), math.cos(p) * math.sin(y), math.sin(p)
    local o = fp.off
    local loc = vec(base.X + ax.X * o.X + ay.X * o.Y + az.X * o.Z + fx * FP_FORWARD,
                    base.Y + ax.Y * o.X + ay.Y * o.Y + az.Y * o.Z + fy * FP_FORWARD,
                    base.Z + ax.Z * o.X + ay.Z * o.Y + az.Z * o.Z + fz * FP_FORWARD)
    -- Stay on the squirrel's side of whatever it is climbing or pressed against.
    local hit = sweep(pawn, pawn:K2_GetActorLocation(), loc, FP_RADIUS, fp.ignore)
    if hit then loc = hit.Location end
    pawn.Camera:K2_SetWorldLocationAndRotation(loc, { Pitch = rot.Pitch, Yaw = rot.Yaw, Roll = 0 }, false, {}, false)
end

local function hookCamera()
    if fp.hooks then return end
    if not valid(StaticFindObject(CAMHELPER .. ":ReceiveTick")) then return end   -- not loaded yet
    local bc = StaticFindObject(BASECHAR)
    if not valid(bc) then return end
    fp.hooks = true
    RegisterHook(CAMHELPER .. ":ReceiveTick", function(ctx)
        if not fp.active then return end
        local h = ctx:get()
        if h:GetAddress() ~= fp.helper then return end
        local ok, err = pcall(placeCamera, h)
        if not ok then log("camera: " .. tostring(err)) end
    end)
    -- L1: the squirrel's IA_BumperL events (pressed / held / released; unused by the game). A
    -- press is the first event after a pause in them.
    local n = 0
    bc:ForEachFunction(function(f)
        local name = f:GetFName():ToString()
        if name:find("^InpActEvt_IA_BumperL_") then
            n = n + 1
            RegisterHook(BASECHAR .. ":" .. name, function(ctx)
                local now = os.clock()
                local pressed = now - fp.lastPress > 0.15
                fp.lastPress = now
                if pressed then
                    local pawn = playerPawn()
                    if pawn and ctx:get():GetAddress() == pawn:GetAddress() then fp.request = true end
                end
            end)
        end
    end)
    log("camera hooks registered (" .. n .. " L1 events)")
end

-- The game limits looking up to 20 degrees (enough for its chase camera); 1st person needs more.
local FP_PITCH_MAX = 80
local function pitchLimit(pc, on)
    local pcm = pc and pc.PlayerCameraManager
    if not valid(pcm) then fp.pitch = nil return end
    if on then
        if not (fp.pitch and fp.pitch.addr == pcm:GetAddress()) then
            fp.pitch = { addr = pcm:GetAddress(), pcm = pcm, max = pcm.ViewPitchMax }
        end
        if pcm.ViewPitchMax ~= FP_PITCH_MAX then pcm.ViewPitchMax = FP_PITCH_MAX end
    elseif fp.pitch then
        if valid(fp.pitch.pcm) and fp.pitch.pcm.ViewPitchMax == FP_PITCH_MAX then
            fp.pitch.pcm.ViewPitchMax = fp.pitch.max
            -- don't leave the game's camera looking up further than it allows; the camera helper
            -- keeps the pitch and copies it to the controller
            local r = pc:GetControlRotation()
            local p = r.Pitch > 180 and r.Pitch - 360 or r.Pitch
            if p > fp.pitch.max then
                local rot = { Pitch = fp.pitch.max, Yaw = r.Yaw, Roll = r.Roll }
                local pawn = pc.Pawn
                local helper = valid(pawn) and pawn.SC_CamHelper
                if helper and valid(helper) then helper:K2_SetRelativeRotation(rot, false, {}, false) end
                pc:SetControlRotation(rot)
            end
        end
        fp.pitch = nil
    end
end

-- Near clip plane (engine-wide; the game's value comes back when 1st person ends).
local function nearClip(pc, on)
    if (fp.nearOn or false) == on then return end
    if not fp.nearDefault then
        local e = FindFirstOf("GameEngine")
        fp.nearDefault = (valid(e) and e.NearClipPlane and e.NearClipPlane > 0) and e.NearClipPlane or 10
    end
    local v = on and FP_NEAR_CLIP or fp.nearDefault
    local ok = pcall(function() ksl():ExecuteConsoleCommand(pc, "r.SetNearClipPlane " .. tostring(v), pc) end)
    if ok then fp.nearOn = on end
end

-- Run the camera helper after physics while in 1st person, so the camera sits where the squirrel
-- (and its vehicle) is drawn this frame instead of a frame behind.
local function tickLate(helper, on)
    if on then
        if fp.tickGroup == nil then
            local ok, g = pcall(function() return helper.PrimaryComponentTick.TickGroup end)
            if ok and type(g) == "number" then
                fp.tickGroup, fp.tickHelper = g, helper
                helper:SetTickGroup(TG_POST_PHYSICS)
            else
                fp.tickGroup = false
            end
        end
    else
        if fp.tickGroup and valid(fp.tickHelper) then fp.tickHelper:SetTickGroup(fp.tickGroup) end
        fp.tickGroup, fp.tickHelper = nil, nil
    end
end

local function refreshIgnore(pawn)
    local t = { pawn }
    if fp.vehicle and valid(fp.vehicle) then t[#t + 1] = fp.vehicle end
    for _, k in ipairs({ "HeldWeapon", "HeldItem" }) do
        local ok, a = pcall(function() return pawn[k] end)
        if ok and a and valid(a) then t[#t + 1] = a end
    end
    fp.ignore = t
end

local function deactivate(pc)
    fp.active = false
    if valid(fp.pawn) then hideBody(fp.pawn, false) end
    tickLate(nil, false)
    if pc then nearClip(pc, false) end
    fp.pawn, fp.helper, fp.vehicle, fp.off = nil, nil, nil, nil
end

local function cameraTick()
    hookCamera()
    if fp.request then
        fp.request = false
        local pawn = playerPawn()
        if pawn and isBaseChar(pawn) then
            fp.on = not fp.on
            log("camera: " .. (fp.on and "1st person" or "game"))
        end
    end
    local pawn, pc = playerPawn()
    local usable = fp.on and fpUsable(pawn, pc)
    if usable or fp.pitch then pitchLimit(pc, usable) end
    if usable and (not fp.active or not valid(fp.pawn) or fp.pawn:GetAddress() ~= pawn:GetAddress()) then
        if fp.active then deactivate(pc) end
        fp.pawn = pawn
        fp.helper = pawn.SC_CamHelper:GetAddress()
        fp.off = nil
        fp.vehicle = drivenVehicle(pawn)
        refreshIgnore(pawn)
        fp.active = true
        hideBody(pawn, true)
        tickLate(pawn.SC_CamHelper, true)
        nearClip(pc, true)
    elseif not usable and fp.active then
        deactivate(pc)
    elseif fp.active and os.clock() >= (fp.rehideAt or 0) then
        fp.rehideAt = os.clock() + 0.25
        hideBody(pawn, true)   -- outfit changes add new meshes
        fp.vehicle = drivenVehicle(pawn)
        refreshIgnore(pawn)
    end
    if not fp.active and fp.nearOn and pc then nearClip(pc, false) end
end

-- 3D in 1st person: what's straight ahead within FirstPersonConvergence sits at screen depth, so
-- a tree trunk in front of the squirrel's nose isn't doubled.
function fp.convergence(pcm)
    local far = math.max(20, S.FirstPersonConvergence)
    local target = far
    local loc, rot = pcm:GetCameraLocation(), pcm:GetCameraRotation()
    local p, y = math.rad(rot.Pitch), math.rad(rot.Yaw)
    local to = vec(loc.X + math.cos(p) * math.cos(y) * far, loc.Y + math.cos(p) * math.sin(y) * far, loc.Z + math.sin(p) * far)
    if valid(fp.pawn) then
        local hit, inside = sweep(fp.pawn, loc, to, 0, fp.ignore)
        if hit then target = math.max(8, hit.Distance) elseif inside then target = 12 end
    end
    local now = os.clock()
    local k = math.min(1, (now - (fp.convAt or now)) / 0.2)
    fp.convAt = now
    fp.conv = fp.conv and (fp.conv + (target - fp.conv) * k) or target
    return fp.conv
end

-- ---------------------------------------------------------------------------------------------
-- Toggle key and settings file

local keyRequest = false
if S.ToggleKey ~= "None" and S.ToggleKey ~= "" then
    local k = Key[S.ToggleKey]
    if k then RegisterKeyBind(k, function() keyRequest = true end)
    else log("unknown ToggleKey " .. tostring(S.ToggleKey)) end
end
if S.CameraKey ~= "None" and S.CameraKey ~= "" then
    local k = Key[S.CameraKey]
    if k then RegisterKeyBind(k, function() fp.request = true end)
    else log("unknown CameraKey " .. tostring(S.CameraKey)) end
end

local settingsCheckAt = 0
local function checkSettingsFile()
    local now = os.clock()
    if now < settingsCheckAt then return end
    settingsCheckAt = now + 1.0
    local text = readFile(settingsPath)
    if text and text ~= settingsText then
        settingsText = text
        local was = S.Enabled
        loadSettings()
        log("settings reloaded")
        if was ~= S.Enabled and menuSync then menuSync() end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Development: run Mods\SBS3D\dev.lua once when it appears (output in dev_out.txt).

local DEV = false
local devAt = os.clock() + 5
local function devRepl()
    local path = modDir .. "\\dev.lua"
    local src = readFile(path)
    if not src then return end
    os.remove(path)
    local out = {}
    local env = setmetatable({
        print = function(...)
            local t = {}
            for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
            out[#out + 1] = table.concat(t, "\t")
        end,
        S = S, native = native, modDir = modDir, valid = valid, UEHelpers = UEHelpers,
        setEnabled = setEnabled, menus = menus, inject = inject, log = log, fp = fp,
    }, { __index = _G })
    local chunk, err = load(src, "dev.lua", "t", env)
    if chunk then
        local ok, e = pcall(chunk)
        if not ok then out[#out + 1] = "ERROR: " .. tostring(e) end
    else
        out[#out + 1] = "COMPILE ERROR: " .. tostring(err)
    end
    local o = io.open(modDir .. "\\dev_out.txt", "w")
    if o then o:write(table.concat(out, "\n")); o:close() end
end

-- ---------------------------------------------------------------------------------------------
-- Main loop (game thread)

local statusAt = 0
local function tick()
    cameraTick()
    if not initNative() then return end
    if keyRequest then keyRequest = false; setEnabled(not S.Enabled, "key") end
    checkSettingsFile()
    feed()
    menuTick()
    clipTick()
    local now = os.clock()
    if DEV and now >= devAt then devAt = now + 0.3; devRepl() end
    if DEV and S.Enabled and now >= statusAt then
        statusAt = now + 10
        local q, eyes, w, h, ui = native.status()
        log(string.format("status: queries %d, stereo frames %d, view %dx%d, ui paints %d", q, eyes, w, h, ui))
    end
end

local ticking = false
local function guardedTick()
    if ticking then return end
    ticking = true
    local ok, err = pcall(tick)
    ticking = false
    if not ok then log("tick error: " .. tostring(err)) end
end

if LoopInGameThreadWithDelay then
    LoopInGameThreadWithDelay(16, guardedTick)
else
    local queued = false
    LoopAsync(16, function()
        if not queued then
            queued = true
            ExecuteInGameThread(function() queued = false guardedTick() end)
        end
        return false
    end)
end

log("loaded, 3D " .. (S.Enabled and "on" or "off") .. ", toggle key " .. tostring(S.ToggleKey))
