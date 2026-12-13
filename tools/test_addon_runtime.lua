-- Mock WoW runtime test suite for addon/GenshinTouchBar/GenshinTouchBar.lua
-- Runs on standard Lua (5.1~5.5) with zero external dependencies.

local STRATA_RANK = {
    BACKGROUND = 1,
    LOW = 2,
    MEDIUM = 3,
    HIGH = 4,
    DIALOG = 5,
    FULLSCREEN = 6,
    FULLSCREEN_DIALOG = 7,
    TOOLTIP = 8,
}

local function assert_eq(actual, expected, msg)
    if actual ~= expected then
        error(string.format("ASSERT FAILED (%s): expected=%s, actual=%s", msg or "", tostring(expected), tostring(actual)), 2)
    end
end

local function assert_true(cond, msg)
    if not cond then
        error("ASSERT FAILED: " .. tostring(msg), 2)
    end
end

-- Tracking counters
local reloadCount = 0
local cvarCalls = {}
local cvarStore = {
    SoftTargetInteract = "3",
    InputDeviceInterfaceStyle = "0",
    GamePadEnable = "1",
    GamePadFaceMovementMaxAngle = "180",
    GamePadFaceMovementMaxAngleCombat = "180",
    useMaxFPS = "1",
    maxFPS = "45",
    maxFPSBk = "15",
    RenderScale = "0.85",
    shadowMode = "0",
    waterDetail = "0",
    sunShafts = "0",
    SSAOMode = "0",
}
local protectedViolations = {}
local questieHideCalls = 0
local questieUpdateCalls = 0
local navCalls = {}
local navCancelCalls = 0
local combatLockdown = false
local currentForm = 0
local allFrames = {}

-- Mock WoW globals
_G.ReloadUI = function()
    reloadCount = reloadCount + 1
end
_G.C_UI = {
    Reload = function()
        reloadCount = reloadCount + 1
    end,
}
_G.InCombatLockdown = function() return combatLockdown end
local mouselooking, mouselookStops = false, 0
_G.IsMouselooking = function() return mouselooking end
_G.MouselookStop = function() mouselooking = false; mouselookStops = mouselookStops + 1 end
_G.GetShapeshiftForm = function() return currentForm end
_G.GetActionBarPage = function() return 1 end
_G.GetBonusBarOffset = function() return 0 end
_G.GetActionTexture = function(slot) return "Interface\\Icons\\Action_" .. tostring(slot) end
_G.IsUsableAction = function() return true, false end
_G.GetActionCooldown = function() return 0, 0, 1 end
_G.GetActionCount = function() return 0 end
_G.GetCursorInfo = function() return nil end
_G.ClearCursor = function() end
_G.IsShiftKeyDown = function() return false end
_G.ClearOverrideBindings = function() end
_G.SetOverrideBinding = function() end
_G.SetOverrideBindingClick = function() end
_G.GetCVar = function(name) return cvarStore[name] end
_G.SetCVar = function(name, value)
    cvarStore[name] = tostring(value)
    table.insert(cvarCalls, { name = name, value = tostring(value) })
end
_G.C_CVar = { SetCVar = _G.SetCVar, GetCVar = _G.GetCVar }
_G.hooksecurefunc = function(tbl, fnName, hook)
    if type(tbl) == "string" then
        hook = fnName
        fnName = tbl
        tbl = _G
    end
    local orig = tbl[fnName]
    tbl[fnName] = function(...)
        local r = orig and orig(...)
        hook(...)
        return r
    end
end
_G.C_Timer = {
    NewTicker = function(_, fn)
        local t = { cancelled = false }
        function t:Cancel() self.cancelled = true end
        -- Run 1 tick immediately to verify watcher safety
        fn(t)
        return t
    end,
}
_G.C_Spell = {
    GetSpellTexture = function(id)
        if type(id) == "number" then return "Interface\\Icons\\Spell_" .. id end
        return nil -- Simulate cold-cache miss on localized string name!
    end,
    GetSpellCooldown = function() return { startTime = 0, duration = 0, isEnabled = true } end,
    IsSpellUsable = function() return true, false end,
}
_G.Enum = {
    SpellBookSpellBank = { Player = 0 },
    SpellBookItemType = { Spell = 1 },
}
_G.C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 2 } end,
    GetSpellBookItemInfo = function(idx)
        if idx == 1 then return { itemType = 1, isPassive = false, name = "달빛섬광", spellID = 8921 } end
        return { itemType = 1, isPassive = false, name = "칼날 발톱", spellID = 1082 }
    end,
    GetSpellBookItemTexture = function(idx) return "Interface\\Icons\\Book_" .. idx end,
}
_G.C_Map = {
    GetMapInfo = function(mapID) return { name = "타나리스", mapID = mapID } end,
    SetUserWaypoint = function() end,
    ClearUserWaypoint = function() end,
}
_G.SlashCmdList = {}
_G.GameTooltip_SetDefaultAnchor = function(tooltip, parent)
    tooltip._anchorPoint = "BOTTOMRIGHT"
end

-- Mock Frame factory
local function MakeFrame(frameType, name, parent, template)
    local f = {
        _type = frameType,
        _name = name,
        _parent = parent,
        _template = template or "",
        _shown = true,
        _alpha = 1,
        _scale = 1,
        _w = 100,
        _h = 100,
        _x = 800,
        _y = 200,
        _strata = (parent and parent._strata) or "MEDIUM",
        _level = (parent and (parent._level or 1) + 1) or 1,
        _scripts = {},
        _attrs = {},
        _text = "",
        _children = {},
    }
    if parent and parent._children then
        table.insert(parent._children, f)
    end
    function f:GetName() return self._name end
    function f:Show()
        self._shown = true
        if self._scripts.OnShow then self._scripts.OnShow(self) end
    end
    function f:Hide()
        self._shown = false
        if self._scripts.OnHide then self._scripts.OnHide(self) end
    end
    function f:IsShown() return self._shown end
    function f:SetAlpha(a) self._alpha = a end
    function f:SetScale(s) self._scale = s end
    function f:GetEffectiveScale() return self._scale end
    function f:SetSize(w, h) self._w, self._h = w, h end
    function f:SetWidth(w) self._w = w end
    function f:SetHeight(h) self._h = h end
    function f:GetWidth() return self._w end
    function f:GetHeight() return self._h end
    function f:GetCenter() return self._x, self._y end
    function f:GetRight() return 1920 end
    function f:GetBottom() return 0 end
    function f:ClearAllPoints() end
    function f:SetPoint(point, relTo, relPoint, x, y)
        self._point, self._relPoint = point, relPoint
        self._anchorTo = relTo
        if x then self._x = 1920 + x end
        if y then self._y = y end
    end
    function f:SetAllPoints() end
    function f:SetClampedToScreen() end
    function f:SetMovable() end
    function f:EnableMouse(on) self._mouse = on end
    function f:GetChildren() return (table.unpack or unpack)(self._children) end
    function f:RegisterForClicks() end
    function f:RegisterForDrag() end
    function f:SetFrameStrata(s) self._strata = s end
    function f:GetFrameStrata() return self._strata end
    function f:SetFrameLevel(l) self._level = l end
    function f:GetFrameLevel() return self._level end
    function f:SetBackdrop() end
    function f:SetScrollChild() end
    function f:StartMoving() end
    function f:StopMovingOrSizing() end
    function f:SetText(t) self._text = tostring(t or "") end
    function f:GetText() return self._text end
    function f:SetMaxLines() end
    function f:SetAttribute(k, v) self._attrs[k] = v end
    function f:GetAttribute(k) return self._attrs[k] end
    function f:RegisterEvent(ev) self._events = self._events or {}; self._events[ev] = true end
    function f:SetScript(ev, fn) self._scripts[ev] = fn end
    function f:HookScript(ev, fn)
        local prev = self._scripts[ev]
        self._scripts[ev] = function(...)
            if prev then prev(...) end
            fn(...)
        end
    end
    function f:Click(button)
        if self._scripts.PreClick then self._scripts.PreClick(self, button or "LeftButton") end
        if self._scripts.OnClick then self._scripts.OnClick(self, button or "LeftButton") end
    end
    function f:CreateTexture()
        local tex = { _tex = nil }
        function tex:SetAllPoints() end
        function tex:SetPoint() end
        function tex:SetSize() end
        function tex:SetColorTexture() end
        function tex:SetTexture(t) self._tex = t end
        function tex:SetTexCoord() end
        function tex:SetVertexColor() end
        function tex:SetAlpha() end
        function tex:AddMaskTexture() end
        function tex:Show() end
        function tex:Hide() end
        return tex
    end
    function f:CreateMaskTexture() return self:CreateTexture() end
    function f:CreateFontString()
        local fs = { _text = "" }
        function fs:SetPoint() end
        function fs:SetWidth() end
        function fs:SetMaxLines() end
        function fs:SetText(t) self._text = tostring(t or "") end
        function fs:GetText() return self._text end
        return fs
    end
    function f:SetCooldown() end
    function f:SetStatusBarTexture() end
    function f:SetStatusBarColor() end
    function f:SetMinMaxValues(lo, hi) self._min, self._max = lo, hi end
    function f:SetValue(v) self._value = v end
    function f:Clear() end
    function f:SetSwipeTexture() end

    if name then _G[name] = f end
    table.insert(allFrames, f)
    return f
end

_G.CreateFrame = MakeFrame

-- Core Blizzard & third-party frames
_G.UIParent = MakeFrame("Frame", "UIParent", nil)
_G.UIParent:SetSize(1920, 1080)

for i = 1, 6 do
    local ab = MakeFrame("Button", "ActionButton" .. i, _G.UIParent)
    ab.action = i
end

-- Protected MainMenuBar: must NEVER have Show/Hide/SetScale called
_G.MainMenuBar = MakeFrame("Frame", "MainMenuBar", _G.UIParent)
_G.MainMenuBar.Show = function() table.insert(protectedViolations, "MainMenuBar:Show") end
_G.MainMenuBar.Hide = function() table.insert(protectedViolations, "MainMenuBar:Hide") end
_G.MainMenuBar.SetScale = function() table.insert(protectedViolations, "MainMenuBar:SetScale") end
_G.MainMenuBarLeftEndCap = MakeFrame("Frame", "MainMenuBarLeftEndCap", _G.UIParent)
_G.MainMenuBarRightEndCap = MakeFrame("Frame", "MainMenuBarRightEndCap", _G.UIParent)

-- Polestar mock
_G.PolestarGuideFrame = MakeFrame("Frame", "PolestarGuideFrame", _G.UIParent)
_G.PolestarNavArrow = MakeFrame("Frame", "PolestarNavArrow", _G.UIParent)
_G.Polestar = {
    Nav = {
        API = {
            Navigate = function(owner, mapID, x, y, title)
                table.insert(navCalls, { owner = owner, mapID = mapID, x = x, y = y, title = title })
                return true
            end,
            Cancel = function(owner)
                navCancelCalls = navCancelCalls + 1
                return true
            end,
        },
    },
}

-- Questie mock: Disable() triggers ReloadUI just like real Questie!
_G.Questie = { db = { profile = { trackerEnabled = true } } }
_G.Questie_BaseFrame = MakeFrame("Frame", "Questie_BaseFrame", _G.UIParent)
_G.QuestieLoader = {
    ImportModule = function(_, modName)
        if modName == "QuestieTracker" then
            return {
                Disable = function()
                    _G.ReloadUI()
                end,
                Hide = function()
                    questieHideCalls = questieHideCalls + 1
                    _G.Questie_BaseFrame:Hide()
                end,
                Update = function()
                    questieUpdateCalls = questieUpdateCalls + 1
                end,
            }
        end
    end,
}

-- WorldMapFrame mock (FULLSCREEN_DIALOG strata, just like WoW!)
_G.WorldMapFrame = MakeFrame("Frame", "WorldMapFrame", _G.UIParent)
_G.WorldMapFrame:SetFrameStrata("FULLSCREEN_DIALOG")
_G.WorldMapFrame:SetFrameLevel(10)
_G.WorldMapFrame.ScrollContainer = MakeFrame("Frame", "WorldMapScrollContainer", _G.WorldMapFrame)
_G.WorldMapFrame.ScrollContainer:SetFrameStrata("FULLSCREEN_DIALOG")
_G.WorldMapFrame.ScrollContainer:SetFrameLevel(12)
function _G.WorldMapFrame:GetMapID() return 1446 end
function _G.WorldMapFrame:GetNormalizedCursorPosition() return 0.42, 0.68 end

-- Polestar's settings (Polestar.Get/Set): the guide window's width
local polestarSettings = { ["ui.width"] = 260 }
_G.Polestar.Get = function(path) return polestarSettings[path] end
_G.Polestar.Set = function(path, value) polestarSettings[path] = value end

-- A saved landscape guide size from before (0.8) is raised once so the guide reads on a phone
GenshinTouchBarDB = { polestarScale = 0.8 }

-- Load addon
local chunk, loadErr = loadfile("addon/GenshinTouchBar/GenshinTouchBar.lua")
assert_true(chunk ~= nil, "Lua syntax/load error: " .. tostring(loadErr))
chunk("GenshinTouchBar")

-- Find event frame
local eventFrame
for _, f in ipairs(allFrames) do
    if f._events and f._events.ADDON_LOADED then
        eventFrame = f
        break
    end
end
assert_true(eventFrame ~= nil, "Addon event frame not found")

-- 1) ADDON_LOADED + PLAYER_ENTERING_WORLD
eventFrame._scripts.OnEvent(eventFrame, "ADDON_LOADED", "GenshinTouchBar")
eventFrame._scripts.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD")

assert_eq(reloadCount, 0, "ReloadUI must NOT be called during login/init")
assert_eq(cvarStore["GamePadCursorAutoEnable"], "0", "GamePadCursorAutoEnable must be 0 so opening map does not stop autorun")
assert_eq(cvarStore["GamePadCursorCentering"], "0", "GamePadCursorCentering must be 0")
assert_eq(#protectedViolations, 0, "MainMenuBar must NOT be tainted")
assert_true(questieHideCalls >= 1, "QuestieTracker:Hide() should have been called")
assert_eq(_G.Questie.db.profile.trackerEnabled, false, "Questie trackerEnabled should be false")
assert_eq(#GenshinTouchBarDB.landscapeSync, 6, "Default landscape sync should have 6 slots")
assert_eq(GenshinTouchBarDB.sync, nil, "The old single sync list must be dropped")
assert_eq(GenshinTouchBarDB.polestarScale, 1.10, "An old smaller landscape guide size must be raised to 1.10")
assert_eq(GenshinTouchBarDB.polestarScaleRaised, true, "The guide size is raised only once")
assert_eq(_G.PolestarGuideFrame._scale, 1.10, "The guide window must be drawn at the raised size")
assert_eq(polestarSettings["ui.width"], 360, "Landscape must widen Polestar's window so its lines aren't cut short")
-- The guide arrow sits a little above the character at the screen's middle, saved where Polestar re-applies it
assert_eq(_G.PolestarNavArrow._point, "CENTER", "Landscape guide arrow must be anchored at the screen's middle")
assert_eq(_G.PolestarNavArrow._relPoint, "CENTER", "Landscape guide arrow must be anchored to the screen's middle")
assert_eq(_G.PolestarNavArrow._y, 150, "Landscape guide arrow must sit a little above the character")
assert_eq(polestarSettings["nav.arrowPos"].point, "CENTER", "The arrow's spot must be saved in Polestar so its settings refresh keeps it")
assert_eq(polestarSettings["nav.arrowPos"].y, 150, "Polestar must keep the landscape arrow above the character")
assert_eq(_G.PolestarNavArrow._scale, 1, "Landscape guide arrow must use Polestar's own size")

-- 2) Open config window and click '+' on mainSize and extraSlots (must NOT reload or call SetCVar!)
cvarCalls = {}
_G.GenshinTouchBarConfigBtn:Click()
assert_true(_G.GenshinTouchBarConfigFrame and _G.GenshinTouchBarConfigFrame:IsShown(), "Config frame should open")

local plusButtons = {}
for _, child in ipairs(_G.GenshinTouchBarConfigFrame._children) do
    if child._text == "+" then
        table.insert(plusButtons, child)
    end
end
assert_eq(#plusButtons, 6, "Config frame should have 6 '+' rows (main, sub, scale, polestar, extraSlots, uiScale)")

local oldMainSize = GenshinTouchBarDB.mainSize
plusButtons[1]:Click() -- mainSize +
assert_eq(GenshinTouchBarDB.mainSize, oldMainSize + 4, "mainSize should increase by 4")
assert_eq(reloadCount, 0, "Clicking mainSize '+' must NOT trigger ReloadUI")
assert_eq(#cvarCalls, 0, "Clicking mainSize '+' must NOT call SetCVar (no graphics flicker)")

plusButtons[5]:Click() -- extraSlots +1 -> 7 slots
plusButtons[5]:Click() -- extraSlots +2 -> 8 slots
assert_eq(GenshinTouchBarDB.extraSlots, 2, "extraSlots should be 2")
assert_eq(#GenshinTouchBarDB.landscapeSync, 8, "landscapeSync should now have 8 slots")
assert_true(_G.GenshinTouchBarBtn7:IsShown(), "Btn7 should be shown")
assert_true(_G.GenshinTouchBarBtn8:IsShown(), "Btn8 should be shown")
assert_true(not _G.GenshinTouchBarBtn9:IsShown(), "Btn9 should remain hidden")
assert_eq(reloadCount, 0, "Adding extra slots must NOT trigger ReloadUI")

-- 3) Verify Apply/Save button uses SecureActionButtonTemplate + /reload macro
local applyBtn = _G.GenshinTouchBarConfigReloadBtn
assert_true(applyBtn ~= nil, "Config apply/reload button missing")
assert_true(applyBtn._template:find("SecureActionButtonTemplate") ~= nil, "Apply button must inherit SecureActionButtonTemplate")
assert_eq(applyBtn:GetAttribute("type"), "macro", "Apply button type must be macro")
assert_eq(applyBtn:GetAttribute("macrotext"), "/reload", "Apply button macrotext must be /reload")

-- 4) Verify WorldMapFrame Polestar Nav buttons & click flow
local navBtn = _G.GenshinTouchBarMapNavBtn
local clearBtn = _G.GenshinTouchBarMapNavClearBtn
local navOverlay = _G.GenshinTouchBarMapNavOverlay
assert_true(navBtn and clearBtn and navOverlay, "WorldMap nav frames must exist")
_G.WorldMapFrame:Show()

assert_true(
    STRATA_RANK[navBtn:GetFrameStrata()] > STRATA_RANK[_G.WorldMapFrame:GetFrameStrata()],
    "navBtn strata must be strictly above WorldMapFrame"
)
assert_true(
    STRATA_RANK[navOverlay:GetFrameStrata()] > STRATA_RANK[_G.WorldMapFrame:GetFrameStrata()],
    "navOverlay strata must be strictly above WorldMapFrame"
)

assert_true(not navOverlay:IsShown(), "navOverlay should be hidden initially")
navBtn:Click()
assert_true(navOverlay:IsShown(), "navOverlay should show after clicking navBtn")
navOverlay:Click("LeftButton")
assert_true(not navOverlay:IsShown(), "navOverlay should auto-hide after picking destination")
assert_eq(#navCalls, 1, "Polestar.Nav.API.Navigate should have been called once")
assert_eq(navCalls[1].owner, "GenshinTouchBar", "Navigate owner")
assert_eq(navCalls[1].mapID, 1446, "Navigate mapID")
assert_eq(navCalls[1].x, 0.42, "Navigate x (0..1)")
assert_eq(navCalls[1].y, 0.68, "Navigate y (0..1)")

clearBtn:Click()
assert_eq(navCancelCalls, 1, "Polestar.Nav.API.Cancel should have been called once")

-- 5) Combat safety test
combatLockdown = true
eventFrame._scripts.OnEvent(eventFrame, "ACTIONBAR_UPDATE_COOLDOWN")
assert_eq(reloadCount, 0, "Combat event must not reload")
combatLockdown = false

-- 6) Mobile One-Button Config UI & Stand and Hit integration test
_G.SlashCmdList["STANDANDHIT"] = function() end
assert_true(_G.GenshinTouchBarOpenSnhBtn ~= nil, "One-button config button must exist")
_G.GenshinTouchBarOpenSnhBtn:Click()
assert_true(_G.GenshinTouchBarOneBtnFrame and _G.GenshinTouchBarOneBtnFrame:IsShown(), "Mobile one-button config frame should open")

-- Apply feral one-button settings -> must populate both StandAndHitDB.rules AND StandAndHitDB.preparedRules
local oneBtnApply = _G.GenshinTouchBarOneBtnApplyBtn
assert_true(oneBtnApply ~= nil, "One-button apply button must exist")
assert_true(oneBtnApply._template:find("SecureActionButtonTemplate") ~= nil, "One-button apply must be SecureActionButtonTemplate")
assert_eq(oneBtnApply:GetAttribute("macrotext"), "/reload", "One-button apply macrotext must be /reload")
oneBtnApply:Click()
assert_true(_G.GenshinTouchBarOneBtnFrame:IsShown(), "PreClick on reload button must NOT hide parent frame (would cancel secure /reload)")
assert_true(StandAndHitDB and StandAndHitDB.rules and #StandAndHitDB.rules == 4, "StandAndHitDB.rules must have 4 feral rules")
assert_true(StandAndHitDB.preparedRules and #StandAndHitDB.preparedRules == 4, "StandAndHitDB.preparedRules must have 4 feral rules for autoPrepare")
assert_eq(StandAndHitDB.autoPrepare, true, "StandAndHitDB.autoPrepare must be true")
assert_eq(StandAndHitDB.rules[1].skipIfImmune, true, "Rule 1 Rake must have skipIfImmune=true")
assert_true(StandAndHitDB.rules[2].healthConditions ~= nil, "Rule 2 should be execute health threshold priority")
assert_eq(StandAndHitDB.preparationState, nil, "Apply must drop the old talent record so Stand and Hit prepares by itself")

-- Toggle Barkskin + Light of Elune ON, adjust Barkskin HP% -> must produce 6 rules in priority order
assert_true(_G.GenshinTouchBarOneBtnBarkskinBtn ~= nil, "Barkskin toggle button must exist")
assert_true(_G.GenshinTouchBarOneBtnEluneBtn ~= nil, "Light of Elune toggle button must exist")
_G.GenshinTouchBarOneBtnBarkskinBtn:Click()
_G.GenshinTouchBarOneBtnBarkskinPlus:Click() -- 60 -> 65%
_G.GenshinTouchBarOneBtnEluneBtn:Click()
oneBtnApply:Click()
assert_eq(#StandAndHitDB.rules, 6, "Enabling Barkskin and Light of Elune must produce 6 rules")
assert_eq(StandAndHitDB.rules[1].spell, "나무 껍질", "Rule 1 must be Barkskin when enabled")
assert_eq(StandAndHitDB.rules[1].condition, "missing", "Barkskin must use missing aura + skipCooldown")
assert_eq(StandAndHitDB.rules[1].skipCooldown, true, "Barkskin must skip while on cooldown")
assert_eq(StandAndHitDB.rules[1].healthConditions[1].unit, "player", "Barkskin checks player HP")
assert_eq(StandAndHitDB.rules[1].healthConditions[1].percent, 65, "Barkskin HP threshold must reflect +5% click")
assert_eq(StandAndHitDB.rules[4].spell, "엘룬의 빛", "Rule 4 must be Light of Elune right before main Bite")
assert_eq(StandAndHitDB.rules[4].condition, "missing", "Light of Elune must use missing aura + skipCooldown")
assert_eq(StandAndHitDB.rules[4].skipCooldown, true, "Light of Elune must skip while on cooldown")
assert_eq(StandAndHitDB.rules[4].comboPoints.value, 5, "Light of Elune must match main Bite combo requirement")
assert_eq(StandAndHitDB.rules[5].spell, "흉포한 이빨", "Rule 5 must be main Ferocious Bite right after Light of Elune")
-- Toggle both back OFF so subsequent tests keep default state
_G.GenshinTouchBarOneBtnBarkskinBtn:Click()
_G.GenshinTouchBarOneBtnEluneBtn:Click()
oneBtnApply:Click()
assert_eq(#StandAndHitDB.rules, 4, "Disabling Barkskin and Light of Elune must restore 4 rules")

-- A talent change request from Stand and Hit is cleared when it loads, so the one-button prepares again
StandAndHitDB.preparationRequest = { id = "1:3", cause = "talents:abc", reason = "talent changes", dismissed = "1:3" }
StandAndHitDB.preparationState = { talents = "old" }
eventFrame._scripts.OnEvent(eventFrame, "ADDON_LOADED", "StandAndHit")
assert_eq(StandAndHitDB.preparationRequest, nil, "Talent change request must be cleared for the one-button")
assert_eq(StandAndHitDB.preparationState, nil, "Old talent record must be cleared for the one-button")

-- Verify Btn1 macro uses AnyUp LeftButton 0 click + /cancelqueuedspell + /startattack
local macroText = _G.GenshinTouchBarBtn1:GetAttribute("macrotext") or ""
assert_true(macroText:find("/cancelqueuedspell %[stance:3%]") ~= nil, "Btn1 macro must include /cancelqueuedspell")
assert_true(macroText:find("/startattack %[stance:3%]") ~= nil, "Btn1 macro must include /startattack")
assert_true(macroText:find("/click %[stance:3%] HitButton LeftButton 0") ~= nil, "Btn1 macro must send Up-click (LeftButton 0) to HitButton: " .. macroText)

-- Verify ready=false vs ready=true status display & ON/OFF toggle
local mockHitBtn = MakeFrame("Button", "HitButton", _G.UIParent)
mockHitBtn:SetAttribute("ready", false)
currentForm = 3
eventFrame._scripts.OnEvent(eventFrame, "UPDATE_SHAPESHIFT_FORM")
assert_true(_G.GenshinTouchBarBtn1.count:GetText():find("준비필요") ~= nil, "Btn1 should show 준비필요 when HitButton ready=false")

_G.GenshinTouchBarOneBtnFrame.RefreshOneBtnUI()
assert_true(_G.GenshinTouchBarOneBtnFrame.statusLbl:GetText():find("준비 안 됨") ~= nil, "Popup status should show 준비 안 됨")

mockHitBtn:SetAttribute("ready", true)
eventFrame._scripts.OnEvent(eventFrame, "UPDATE_SHAPESHIFT_FORM")
assert_true(_G.GenshinTouchBarBtn1.count:GetText():find("1버튼") ~= nil, "Btn1 should show 1버튼 when HitButton ready=true")
_G.GenshinTouchBarOneBtnFrame.RefreshOneBtnUI()
assert_true(_G.GenshinTouchBarOneBtnFrame.statusLbl:GetText():find("준비됨") ~= nil, "Popup status should show 준비됨")

-- Toggle OFF -> reverts cat form slot 1 to normal 할퀴기 without reload
_G.GenshinTouchBarOneBtnToggleBtn:Click()
assert_true(_G.GenshinTouchBarOneBtnFrame.statusLbl:GetText():find("꺼짐") ~= nil, "Popup status should show 꺼짐 after toggle OFF")
assert_true((_G.GenshinTouchBarBtn1:GetAttribute("macrotext") or ""):find("/cast %[stance:3%] 할퀴기") ~= nil, "Toggle OFF should revert Btn1 to 할퀴기")
assert_eq(reloadCount, 0, "Toggling one-button ON/OFF must not trigger ReloadUI")

-- Toggle ON -> rebinds HitButton
_G.GenshinTouchBarOneBtnToggleBtn:Click()
assert_true((_G.GenshinTouchBarBtn1:GetAttribute("macrotext") or ""):find("/click %[stance:3%] HitButton LeftButton 0") ~= nil, "Toggle ON should rebind HitButton")

-- 7) GameTooltip anchor moved right of PolestarGuideFrame (not covering bottom-right radial skills)
local mockTip = MakeFrame("GameTooltip", "GameTooltip", _G.UIParent)
function mockTip:SetOwner(owner, anchor) self._owner, self._anchor = owner, anchor end
function mockTip:SetPoint(pt, relTo, relPt, x, y) self._pt, self._relTo, self._relPt = pt, relTo, relPt end
_G.PolestarGuideFrame:Show()
_G.GameTooltip_SetDefaultAnchor(mockTip, _G.UIParent)
assert_eq(mockTip._anchor, "ANCHOR_NONE", "Tooltip should use ANCHOR_NONE")
assert_eq(mockTip._pt, "TOPLEFT", "Tooltip should anchor TOPLEFT")
assert_eq(mockTip._relTo, _G.PolestarGuideFrame, "Tooltip should anchor to PolestarGuideFrame")
assert_eq(mockTip._relPt, "TOPRIGHT", "Tooltip should sit to the right of PolestarGuideFrame")

-- 8) PC Mode toggle hides radial buttons via alpha=0 (keeping F7 active) & switches pcUiScale/mobileUiScale
assert_true(_G.GenshinTouchBarPcOnBtn and _G.GenshinTouchBarPcOffBtn, "PC mode trigger buttons must exist")
_G.GenshinTouchBarPcOnBtn:Click()
assert_eq(_G.GenshinTouchBarBtn1._alpha, 0, "PC mode ON should hide radial buttons visually with alpha=0")
assert_eq(cvarStore["uiScale"], "0.95", "PC mode ON should apply pcUiScale")
_G.GenshinTouchBarPcOffBtn:Click()
assert_eq(_G.GenshinTouchBarBtn1._alpha, 1, "PC mode OFF should restore radial buttons alpha=1")
assert_eq(cvarStore["uiScale"], "0.75", "PC mode OFF should restore mobileUiScale")

-- 9) Portrait Mode uses separate portrait profile + custom bottom dock without tainting MainMenuBar
_G.GetScreenWidth = function() return 652 end
_G.GetScreenHeight = function() return 1414 end
_G.MinimapCluster = MakeFrame("Frame", "MinimapCluster", _G.UIParent)
_G.BuffFrame = MakeFrame("Frame", "BuffFrame", _G.UIParent)
_G.PlayerFrame = MakeFrame("Frame", "PlayerFrame", _G.UIParent)
_G.TargetFrame = MakeFrame("Frame", "TargetFrame", _G.UIParent)
_G.ChatFrame1 = MakeFrame("Frame", "ChatFrame1", _G.UIParent)
_G.ToggleWorldMap = function() _G.WorldMapFrame:Show() end
_G.GetBindingKey = function(action) if action == "TOGGLEWORLDMAP" then return "M" end end
local sideBarButtons = {}
for _, bn in ipairs({ "MultiBarRightButton1", "MultiBarLeftButton1" }) do
    local b = MakeFrame("CheckButton", bn, _G.UIParent)
    b._mouse = true
    b.Show = function() table.insert(protectedViolations, bn .. ":Show") end
    b.Hide = function() table.insert(protectedViolations, bn .. ":Hide") end
    b.SetScale = function() table.insert(protectedViolations, bn .. ":SetScale") end
    _G[bn] = b
    table.insert(sideBarButtons, b)
end
local savedLandscapeMain = GenshinTouchBarDB.mainSize
eventFrame._scripts.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD")
assert_eq(polestarSettings["ui.width"], 260, "Portrait must keep Polestar's window narrow")
assert_eq(_G.PolestarNavArrow._point, "CENTER", "Portrait guide arrow must not be pushed to the top edge")
assert_eq(_G.PolestarNavArrow._y, 200, "Portrait guide arrow must sit a little above the character")
assert_eq(polestarSettings["nav.arrowPos"].y, 200, "Polestar must keep the portrait arrow above the character")
assert_eq(_G.PolestarNavArrow._scale, 0.74, "Portrait guide arrow stays smaller")
for _, b in ipairs(sideBarButtons) do
    assert_eq(b._mouse, false, "Portrait mode must disable mouse on faded side action bar buttons (" .. b._name .. ")")
end
assert_eq(cvarStore["uiScale"], "0.64", "Portrait mode should apply portrait uiScale on login")
assert_true(_G.GenshinPortraitDock and _G.GenshinPortraitDock:IsShown(), "Portrait custom bottom dock should be shown")
assert_eq(_G.MainMenuBar._alpha, 0, "Portrait mode should fade MainMenuBar via SetAlpha(0) only")
assert_eq(#protectedViolations, 0, "Portrait mode must NOT call Show/Hide/SetScale on MainMenuBar")
assert_eq(GenshinTouchBarDB.mainSize, savedLandscapeMain, "Landscape mainSize must remain untouched in portrait mode")
assert_eq(#GenshinTouchBarDB.portraitSync, 8, "Portrait mode must record its own touch sync")
assert_eq(#GenshinTouchBarDB.landscapeSync, 8, "Portrait mode must keep the landscape touch sync")

-- 10-a) Hidden Blizzard quest tracker blocks must not catch taps (they open WorldMap via QuestLogOwnerMixin)
_G.ObjectiveTrackerFrame = MakeFrame("Frame", "ObjectiveTrackerFrame", _G.UIParent)
_G.QuestObjectiveTracker = MakeFrame("Frame", "QuestObjectiveTracker", _G.ObjectiveTrackerFrame)
local trackerContents = MakeFrame("Frame", nil, _G.QuestObjectiveTracker)
local questBlock = MakeFrame("Frame", nil, trackerContents)
questBlock._mouse = true
eventFrame._scripts.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD")
assert_eq(questBlock._mouse, false, "Hidden quest tracker blocks must not receive mouse clicks")
combatLockdown = true
local combatBlock = MakeFrame("Frame", nil, trackerContents)
combatBlock._mouse = true
eventFrame._scripts.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD")
assert_eq(combatBlock._mouse, true, "Tracker blocks (may hold secure item buttons) must not be touched in combat")
combatLockdown = false
eventFrame._scripts.OnEvent(eventFrame, "PLAYER_REGEN_ENABLED")
assert_eq(combatBlock._mouse, false, "Tracker blocks created in combat must lose mouse after combat ends")

-- 10) Portrait WorldMap shrink must survive OpenMap, which reverts SetScale to OpenMapDB.worldmap.windowScale
_G.OpenMapDB = { worldmap = { windowScale = 1, window = { "TOPLEFT", "TOPLEFT", 10, -20 } } }
_G.UIParent:SetSize(553, 1200)
_G.WorldMapFrame:SetWidth(1000)
_G.hooksecurefunc(_G.WorldMapFrame, "SetScale", function(self)
    self._scale = _G.OpenMapDB.worldmap.windowScale -- OpenMap Window.lua Hold() -> Apply()
end)
_G.GetMouseFocus = function() return _G.PlayerFrame end
local function CaptureMapOpen(openFn)
    local printed, queued = {}, {}
    local realPrint, realTimer = print, _G.C_Timer
    _G.print = function(...) table.insert(printed, table.concat({ ... }, " ")) end
    _G.C_Timer = { NewTicker = realTimer.NewTicker, After = function(_, fn) table.insert(queued, fn) end }
    openFn()
    for _, fn in ipairs(queued) do fn() end -- next frame: after hooksecurefunc post-hooks ran
    _G.print, _G.C_Timer = realPrint, realTimer
    return table.concat(printed, "\n")
end
local directLog = CaptureMapOpen(function() _G.WorldMapFrame:Show() end)
assert_true(directLog:find("via=no Lua opener", 1, true), "Direct map Show must be logged as having no Lua opener")
assert_true(directLog:find("keys=M,nil focus=PlayerFrame", 1, true), "Map open must log map keybinding and the frame under the mouse")
_G.WorldMapFrame:Hide()
local toggleLog = CaptureMapOpen(function() _G.ToggleWorldMap() end)
assert_true(toggleLog:find("via=ToggleWorldMap <- ", 1, true), "Map opened via ToggleWorldMap must be attributed to it")
local om = _G.OpenMapDB.worldmap
assert_true(om.windowScale < 1, "Portrait must shrink the map through OpenMapDB.worldmap.windowScale")
assert_eq(_G.WorldMapFrame._scale, om.windowScale, "Map scale must stay shrunk after OpenMap re-applies its setting")
assert_true(1000 * _G.WorldMapFrame._scale <= 553, "Portrait map must fit the screen width")
_G.UIParent:SetSize(1920, 1080)

-- Return to Landscape Mode -> hides portrait dock & restores MainMenuBar alpha=1
_G.GetScreenWidth = function() return 1414 end
_G.GetScreenHeight = function() return 652 end
eventFrame._scripts.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD")
assert_true(not _G.GenshinPortraitDock:IsShown(), "Landscape mode must hide portrait custom bottom dock")
assert_eq(_G.MainMenuBar._alpha, 1, "Landscape mode must restore MainMenuBar alpha=1")
for _, b in ipairs(sideBarButtons) do
    assert_eq(b._mouse, true, "Landscape mode must restore mouse on side action bar buttons (" .. b._name .. ")")
end
assert_eq(#protectedViolations, 0, "Side action bars must never get Show/Hide/SetScale")
assert_eq(cvarStore["uiScale"], "0.75", "Landscape mode must restore mobileUiScale")
assert_eq(om.windowScale, 1, "Landscape mode must restore the user's OpenMap map size")
assert_eq(om.window[1], "TOPLEFT", "Landscape mode must restore the user's OpenMap map position")
assert_eq(GenshinTouchBarDB.portraitOpenMapBackup, nil, "OpenMap backup must be cleared after restore")
-- Landscape puts the unit frames back beside the character (portrait had moved them to the screen's edges)
assert_eq(_G.PlayerFrame._relPoint, "CENTER", "Landscape player frame must sit at the screen's middle")
assert_eq(_G.PlayerFrame._point, "RIGHT", "Landscape player frame must end left of the character")
assert_true(_G.PlayerFrame._x < 1920, "Landscape player frame must be left of the middle")
assert_eq(_G.TargetFrame._point, "LEFT", "Landscape target frame must start right of the character")
assert_true(_G.TargetFrame._x > 1920, "Landscape target frame must be right of the middle")
assert_eq(_G.PlayerFrame._scale, 1.0, "Landscape player frame must be bigger than portrait's 0.78")
assert_eq(polestarSettings["ui.width"], 360, "Back in landscape Polestar's window must be wide again")
assert_eq(_G.PolestarNavArrow._y, 150, "Back in landscape the guide arrow must return above the character")
assert_eq(_G.PolestarNavArrow._scale, 1, "Portrait's smaller arrow must not carry into landscape")

-- 11) Runtime rotation: CTRL-NUMPADDIVIDE flips the game window between landscape and portrait
local overrideClicks = {}
_G.SetOverrideBindingClick = function(_, _, key, btnName) overrideClicks[key] = btnName end
eventFrame._scripts.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD")
assert_eq(overrideClicks["CTRL-NUMPADDIVIDE"], "GenshinTouchBarRotateBtn", "CTRL-NUMPADDIVIDE must click the rotate button")
assert_eq(overrideClicks["NUMPADDIVIDE"], "GenshinTouchBarChatOpenBtn", "Plain NUMPADDIVIDE must keep opening chat")
cvarStore["gxWindowedResolution"] = "1414x652"
local winW, winH, sizeCalls, pendingTimers = 1414, 652, {}, {}
_G.GetPhysicalScreenSize = function() return winW, winH end
_G.C_VideoOptions = { SetGameWindowSize = function(w, h) table.insert(sizeCalls, w .. "x" .. h) end }
_G.UpdateWindow = function() end
local realTimer = _G.C_Timer
_G.C_Timer = { NewTicker = realTimer.NewTicker, After = function(_, fn) table.insert(pendingTimers, fn) end }
local function RunTimers()
    while #pendingTimers > 0 do table.remove(pendingTimers, 1)() end
end
_G.GenshinTouchBarRotateBtn:Click()
assert_eq(sizeCalls[1], "652x1414", "Rotate from landscape must ask for a portrait window")
winW, winH = 652, 1414
RunTimers()
assert_eq(#sizeCalls, 1, "A window that landed right must not be resized again")
sizeCalls = {}
_G.GenshinTouchBarRotateBtn:Click()
assert_eq(sizeCalls[1], "1414x652", "Rotate from portrait must ask for a landscape window")
winW, winH = 1414, 694 -- the game landed 42 px off
RunTimers()
assert_eq(sizeCalls[2], "1414x650", "A missed size must step off the size first")
assert_eq(sizeCalls[3], "1414x652", "A missed size must be asked for again")
assert_true(#sizeCalls <= 7, "Size retries must stop")
_G.C_Timer = realTimer
assert_eq(reloadCount, 0, "Rotating must not reload the UI")

-- 12) The app ends a mouselook whose right-button release was lost with CTRL-NUMPADMULTIPLY
assert_eq(overrideClicks["CTRL-NUMPADMULTIPLY"], "GenshinTouchBarMouselookStopBtn", "CTRL-NUMPADMULTIPLY must click the mouselook stop button")
assert_true(overrideClicks["NUMPADMULTIPLY"] ~= "GenshinTouchBarMouselookStopBtn", "Plain NUMPADMULTIPLY must stay with skill 12")
mouselooking, mouselookStops = true, 0
_G.GenshinTouchBarMouselookStopBtn:Click()
assert_eq(mouselookStops, 1, "The stop button must end mouselook")
_G.GenshinTouchBarMouselookStopBtn:Click()
assert_eq(mouselookStops, 1, "The stop button must do nothing when not in mouselook")

-- 12-b) The app saves before it ends the game: CTRL-NUMPADPLUS reloads through a secure macro button
assert_eq(overrideClicks["CTRL-NUMPADPLUS"], "GenshinTouchBarSaveBtn", "CTRL-NUMPADPLUS must click the save button")
assert_eq(overrideClicks["NUMPADPLUS"], "GenshinTouchBarPcOnBtn", "Plain NUMPADPLUS must keep turning PC mode on")
assert_true(_G.GenshinTouchBarSaveBtn._template:find("SecureActionButtonTemplate") ~= nil, "The save button must be a secure action button")
assert_eq(_G.GenshinTouchBarSaveBtn:GetAttribute("macrotext"), "/reload", "The save button must reload the UI")

-- 13) The one-button slot turns into the interact key next to something to interact with
local stateDrivers = {}
_G.RegisterStateDriver = function(frame, state, values) stateDrivers[frame:GetName() .. ":" .. state] = values end
overrideClicks["F7"] = nil
eventFrame._scripts.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD")
local switch = _G.GenshinTouchBarInteractSwitch
assert_true(switch ~= nil, "Interact switch must exist")
local driver = stateDrivers["GenshinTouchBarInteractSwitch:interact"] or ""
local combatAt = driver:find("[combat] skill", 1, true)
local harmAt = driver:find("[harm,nodead] skill", 1, true)
local interactAt = driver:find("[stance:3,@softinteract,exists] interact", 1, true)
assert_true(combatAt and harmAt and interactAt and combatAt < interactAt and harmAt < interactAt,
    "Interact must come only out of combat and without a live enemy target, in the one-button form: " .. driver)
local deadAt = driver:find("[stance:3,@target,dead] interact", 1, true)
assert_true(deadAt and deadAt < combatAt, "A killed mob left targeted must be looted, even in combat: " .. driver)
assert_eq(overrideClicks["F7"], nil, "F7 must belong to the interact switch, not the bar")
local binds = {}
local handle = {
    SetBinding = function(_, priority, key, action) binds[key] = action end,
    SetBindingClick = function(_, priority, key, name, button) binds[key] = "CLICK " .. name .. ":" .. button end,
}
local snippet = assert((loadstring or load)("local self, stateid, newstate = ...\n" .. switch:GetAttribute("_onstate-interact")))
snippet(handle, "interact", "interact")
assert_eq(binds["F7"], "INTERACTTARGET", "Interact state must bind F7 to the interact key")
snippet(handle, "interact", "skill")
assert_eq(binds["F7"], "CLICK GenshinTouchBarBtn1:LeftButton", "Skill state must bind F7 back to the one-button")
switch:SetAttribute("state-interact", "interact")
switch._scripts.OnAttributeChanged(switch, "state-interact", "interact")
assert_eq(_G.GenshinTouchBarBtn1.icon._tex, "Interface\\Cursor\\Interact", "Interact state must show the interact icon")
switch:SetAttribute("state-interact", "skill")
switch._scripts.OnAttributeChanged(switch, "state-interact", "skill")
assert_true(_G.GenshinTouchBarBtn1.icon._tex ~= "Interface\\Cursor\\Interact", "Skill state must show the one-button icon")
_G.GenshinTouchBarOneBtnToggleBtn:Click()
assert_eq(stateDrivers["GenshinTouchBarInteractSwitch:interact"], "skill", "Without a one-button slot 1 must never interact")
_G.GenshinTouchBarOneBtnToggleBtn:Click()
assert_true(stateDrivers["GenshinTouchBarInteractSwitch:interact"]:find("interact", 1, true) ~= nil, "One-button ON must interact again")

-- 14) In combat since 1.60.1.71309 cooldowns and counts are secret values: comparing them is a Lua error,
-- and so is handing secret numbers to SetCooldown from addon code. Duration objects are not secret.
local secret = setmetatable({}, {
    __lt = function() error("attempt to compare a secret number value") end,
    __le = function() error("attempt to compare a secret number value") end,
    __tostring = function() return "SECRET" end,
    __concat = function() return "SECRET TEXT" end,
})
local durationObject = {}
_G.issecretvalue = function(v) return v == secret end
_G.C_ActionBar = {
    GetActionCooldown = function() return { startTime = secret, duration = secret, isEnabled = true, isActive = true, modRate = secret } end,
    GetActionCooldownDuration = function() return durationObject end,
    GetActionDisplayCount = function() return secret end,
}
local btn2 = _G.GenshinTouchBarBtn2
local shownDuration
btn2.cooldown.SetCooldown = function(_, start, duration)
    if start == secret or duration == secret then error("secret cooldown passed to SetCooldown by an addon") end
end
btn2.cooldown.SetCooldownFromDurationObject = function(_, d) shownDuration = d end
local ok, err = pcall(eventFrame._scripts.OnEvent, eventFrame, "ACTIONBAR_UPDATE_COOLDOWN")
assert_true(ok, "Secret cooldowns must not raise Lua errors: " .. tostring(err))
assert_eq(shownDuration, durationObject, "The cooldown must come from the duration object")
assert_eq(btn2.count:GetText(), "SECRET", "A secret count must go to the count text as it is")

-- The druid mana bar takes secret mana as it is and sits right under the player frame's own power bar
local content = MakeFrame("Frame", nil, _G.PlayerFrame)
local manaArea = MakeFrame("Frame", nil, content)
local powerBar = MakeFrame("StatusBar", nil, manaArea)
powerBar:SetSize(124, 10)
manaArea.ManaBar = powerBar
content.ManaBarArea = manaArea
_G.PlayerFrame.PlayerFrameContent = { PlayerFrameContentMain = content }
_G.UnitClass = function() return "드루이드", "DRUID" end
_G.UnitPowerType = function() return 3 end
_G.UnitPower = function() return secret end
_G.UnitPowerMax = function() return secret end
ok, err = pcall(eventFrame._scripts.OnEvent, eventFrame, "UNIT_POWER_UPDATE")
assert_true(ok, "Secret mana must not raise Lua errors: " .. tostring(err))
local manaBar = _G.GenshinDruidManaBar
assert_true(manaBar ~= nil, "Druid mana bar must exist in cat form")
assert_eq(manaBar._anchorTo, powerBar, "Druid mana bar must sit under the player frame's power bar")
assert_eq(manaBar._w, 124, "Druid mana bar must be as wide as the power bar")
assert_eq(manaBar._value, secret, "Secret mana must go to the bar as it is")
assert_eq(manaBar._max, secret, "Secret max mana must go to the bar as it is")
assert_eq(manaBar.text:GetText(), "SECRET TEXT", "Secret mana must go to the text without formatting")

-- Cat form combo points (bubbles) sit big between the character and the guide arrow, and take secret points as they are
local bubbles = _G.GenshinComboBubbles
assert_true(bubbles ~= nil and bubbles:IsShown(), "Combo bubbles must show in cat form")
assert_eq(bubbles._point, "CENTER", "Combo bubbles must be anchored at the screen's middle")
assert_true(bubbles._y > 0 and bubbles._y < _G.PolestarNavArrow._y, "Combo bubbles must sit between the character and the guide arrow")
assert_eq(#bubbles.bubbles, 5, "There must be five combo bubbles")
for i = 1, 5 do
    local b = bubbles.bubbles[i]
    assert_eq(b._min, i - 1, "Each bubble fills over its own point")
    assert_eq(b._max, i, "Each bubble fills over its own point")
    assert_eq(b._value, secret, "Secret combo points must go to each bubble as they are")
end
_G.UnitPowerType = function() return 0 end
ok, err = pcall(eventFrame._scripts.OnEvent, eventFrame, "UPDATE_SHAPESHIFT_FORM")
assert_true(ok, "Leaving cat form must not raise Lua errors: " .. tostring(err))
assert_true(not bubbles:IsShown(), "Combo bubbles must hide out of cat form")

-- In the position edit mode the bubbles show even out of cat form and can be dragged; the spot is saved per screen mode
_G.SlashCmdList["GENSHINTOUCHBAR"]("unlock")
local bubbleHandle = _G.GenshinComboBubblesDragOverlay
assert_true(bubbles:IsShown(), "Combo bubbles must show in the position edit mode to be moved")
assert_true(bubbleHandle:IsShown(), "The bubbles' drag handle must show in the position edit mode")
local ux, uy = _G.UIParent:GetCenter()
bubbles._x, bubbles._y = ux + 40, uy + 30
bubbleHandle._scripts.OnDragStart(bubbleHandle)
bubbleHandle._scripts.OnDragStop(bubbleHandle)
assert_eq(GenshinTouchBarDB.comboBubblePos.x, 40, "The dragged bubbles' spot must be saved from the screen's middle")
assert_eq(GenshinTouchBarDB.comboBubblePos.y, 30, "The dragged bubbles' spot must be saved from the screen's middle")
assert_eq(GenshinTouchBarDB.portraitComboBubblePos, nil, "A landscape drag must not move the portrait bubbles")
assert_eq(bubbles._y, 30, "The bubbles must be anchored at the saved spot")
_G.SlashCmdList["GENSHINTOUCHBAR"]("lock")
assert_true(not bubbles:IsShown(), "Out of cat form the bubbles must hide again once locked")
assert_true(not bubbleHandle:IsShown(), "The drag handle must hide once locked so it doesn't catch touches")
_G.UnitPowerType = function() return 3 end
pcall(eventFrame._scripts.OnEvent, eventFrame, "UPDATE_SHAPESHIFT_FORM")
assert_true(bubbles:IsShown(), "Cat form must show the bubbles again")
assert_eq(bubbles._y, 30, "Cat form must keep the bubbles at the saved spot")
_G.UnitClass, _G.UnitPowerType, _G.UnitPower, _G.UnitPowerMax = nil, nil, nil, nil

_G.issecretvalue, _G.C_ActionBar = nil, nil
btn2.cooldown.SetCooldownFromDurationObject = nil

-- 15) Dedicated hidden gamepad-only skill slots P1~P12 (SHIFT-F1..SHIFT-F12), independent of radial slots
for i = 1, 12 do
    local pbtn = _G["GenshinTouchBarPadBtn" .. i]
    assert_true(pbtn ~= nil, "Pad button P" .. i .. " must exist")
    assert_true(pbtn._template:find("SecureActionButtonTemplate") ~= nil, "Pad button P" .. i .. " must be SecureActionButtonTemplate")
    assert_eq(overrideClicks["SHIFT-F" .. i], "GenshinTouchBarPadBtn" .. i, "SHIFT-F" .. i .. " must bind to GenshinTouchBarPadBtn" .. i)
end

local radialMacroBefore = _G.GenshinTouchBarBtn1:GetAttribute("macrotext")
currentForm = 3
_G.C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 1 } end,
    GetSpellBookItemInfo = function() return { itemType = 1, isPassive = false, name = "칼날 발톱", spellID = 1082 } end,
    GetSpellBookItemTexture = function() return "Interface\\Icons\\Ability_Druid_Disembowel" end,
}
_G.SlashCmdList["GENSHINTOUCHBAR"]("pad")
local pf = _G.GenshinTouchBarPickerFrame
assert_true(pf and pf:IsShown(), "/gtb pad must open the skill picker")
assert_eq(pf.mode, "pad", "Picker must open in pad mode")
assert_eq(pf.slotBtns[1].num:GetText(), "P1", "Pad mode slot 1 label must be P1")
assert_eq(pf.slotBtns[12].num:GetText(), "P12", "Pad mode slot 12 label must be P12")
assert_true(pf.slotBtns[12]:IsShown(), "All 12 pad slots must be visible regardless of radial extraSlots")

-- Click entry 1 (원버튼1) -> assigns to P1 and auto-advances to P2
pf.spellBtns[1]:Click()
local pad1Macro = _G.GenshinTouchBarPadBtn1:GetAttribute("macrotext") or ""
assert_true(pad1Macro:find("/click %[stance:3%] HitButton LeftButton 0") ~= nil, "P1 macro must bind HitButton: " .. pad1Macro)
assert_eq(pf.selectedSlot, 2, "Selecting a skill in pad mode must advance to P2")

-- Click entry 5 (first spellbook spell after 4 one-buttons) -> assigns to P2
pf.spellBtns[5]:Click()
local pad2Macro = _G.GenshinTouchBarPadBtn2:GetAttribute("macrotext") or ""
assert_true(pad2Macro:find("/cast %[stance:3%] 칼날 발톱") ~= nil, "P2 macro must cast 칼날 발톱: " .. pad2Macro)
assert_eq(_G.GenshinTouchBarBtn1:GetAttribute("macrotext"), radialMacroBefore, "Assigning pad slots must not alter radial slot 1")

-- Switch back to radial tab
_G.GenshinTouchBarPickerRadialTab:Click()
assert_eq(pf.mode, "radial", "Clicking radial tab must switch picker back to radial mode")
assert_eq(pf.slotBtns[1].num:GetText(), "1", "Radial mode slot 1 label must be 1")
_G.C_SpellBook = nil

print("ALL MOCK WOW LUA RUNTIME TESTS PASSED (29/29).")
