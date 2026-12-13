-- GenshinTouchBar: WoWForeverywhere 원신식 원형 스킬바 (개별 자유 드래그 + 드루이드 변신 실시간 동기화)

local ADDON_NAME = ...
local DB_VERSION = 3

local DEFAULTS = {
    version = DB_VERSION,
    mainSize = 96,
    subSize = 72,
    scale = 1.0,
    centerBarScale = 0.78,
    polestarScale = 1.10,
    -- Polestar's own window width (ui.width): wide enough in landscape that its lines aren't cut short
    polestarWidth = 360,
    mobileUiScale = 0.75,
    pcUiScale = 0.95,
    -- 세로 풀스크린 전용 별도 프로필 (가로 모드 설정과 완전 분리)
    portraitMainSize = 86,
    portraitSubSize = 62,
    portraitScale = 1.0,
    portraitPolestarScale = 0.70,
    portraitPolestarWidth = 260,
    portraitMobileUiScale = 0.64,
    portraitPcUiScale = 0.64,
    extraSlots = 0,
    maxFps = 45,
    renderScale = 0.85,
    hideDefaultBar = false,
    moveQuestLeft = true,
}

local function IsPortraitMode()
    local w = (GetScreenWidth and GetScreenWidth()) or (UIParent and UIParent:GetWidth()) or 1
    local h = (GetScreenHeight and GetScreenHeight()) or (UIParent and UIParent:GetHeight()) or 0
    return h > w
end

local PORTRAIT_KEY_MAP = {
    mainSize = "portraitMainSize",
    subSize = "portraitSubSize",
    scale = "portraitScale",
    polestarScale = "portraitPolestarScale",
    polestarWidth = "portraitPolestarWidth",
    positions = "portraitPositions",
    mobileUiScale = "portraitMobileUiScale",
    pcUiScale = "portraitPcUiScale",
    comboBubblePos = "portraitComboBubblePos",
}

local function ModeKey(key)
    if IsPortraitMode() and PORTRAIT_KEY_MAP[key] then
        return PORTRAIT_KEY_MAP[key]
    end
    return key
end

local function DefaultPortraitButtonPositions()
    -- 통합 세로 하단 도크(스킬 2줄 + 변신/메뉴 + 보조 1줄 = 0~156) 바로 위 우측 엄지 영역에 넉넉한 크기로 배치
    local ax, ay, r = -72, 248, 114
    local angles = { 0, 6, 28, 50, 72, 94 }
    local pos = {}
    for i = 1, 6 do
        if i == 1 then
            pos[i] = { x = ax, y = ay }
        else
            local rad = math.rad(angles[i])
            pos[i] = {
                x = math.floor(ax - r * math.cos(rad) + 0.5),
                y = math.floor(ay + r * math.sin(rad) + 0.5),
            }
        end
    end
    local r2 = 166
    local extraAngles = { 8, 26, 44, 62, 80, 98 }
    for j = 1, 6 do
        local rad = math.rad(extraAngles[j])
        pos[6 + j] = {
            x = math.floor(ax - r2 * math.cos(rad) + 0.5),
            y = math.floor(ay + r2 * math.sin(rad) + 0.5),
        }
    end
    return pos
end

-- 기본 부채꼴 1~6 + 추가 자유 슬롯 7~12 초기 좌표 (BOTTOMRIGHT 기준, 각 버튼 개별 자유 드래그 저장)
local function DefaultButtonPositions()
    local ax, ay, r = -96, 82, 166
    local angles = { 0, 6, 28, 50, 72, 94 }
    local pos = {}
    for i = 1, 6 do
        if i == 1 then
            pos[i] = { x = ax, y = ay }
        else
            local rad = math.rad(angles[i])
            pos[i] = {
                x = math.floor(ax - r * math.cos(rad) + 0.5),
                y = math.floor(ay + r * math.sin(rad) + 0.5),
            }
        end
    end
    -- 추가 7~12번: 부채꼴 바깥쪽 2열 호 형태 (초기 겹침 없이 배치 후 자유 드래그)
    local r2 = 248
    local extraAngles = { 8, 26, 44, 62, 80, 98 }
    for j = 1, 6 do
        local rad = math.rad(extraAngles[j])
        pos[6 + j] = {
            x = math.floor(ax - r2 * math.cos(rad) + 0.5),
            y = math.floor(ay + r2 * math.sin(rad) + 0.5),
        }
    end
    return pos
end

local MAX_SLOTS = 12
local PAD_MAX_SLOTS = 12

local SLOTS = {
    { index = 1,  key = "F7",             label = "1",  isMain = true  },
    { index = 2,  key = "F8",             label = "2",  isMain = false },
    { index = 3,  key = "F9",             label = "3",  isMain = false },
    { index = 4,  key = "F10",            label = "4",  isMain = false },
    { index = 5,  key = "F11",            label = "5",  isMain = false },
    { index = 6,  key = "F12",            label = "6",  isMain = false },
    { index = 7,  key = "HOME",           label = "7",  isMain = false, isExtra = true },
    { index = 8,  key = "END",            label = "8",  isMain = false, isExtra = true },
    { index = 9,  key = "PAGEUP",         label = "9",  isMain = false, isExtra = true },
    { index = 10, key = "PAGEDOWN",       label = "10", isMain = false, isExtra = true },
    { index = 11, key = "DELETE",         label = "11", isMain = false, isExtra = true },
    { index = 12, key = "NUMPADMULTIPLY", label = "12", isMain = false, isExtra = true },
}

-- 물리 게임패드 전용 숨겨진 슬롯 P1~P12 (터치 부채꼴과 완전 독립, SHIFT-F1~SHIFT-F12)
local PAD_SLOTS = {
    { index = 1,  key = "SHIFT-F1",  label = "P1"  },
    { index = 2,  key = "SHIFT-F2",  label = "P2"  },
    { index = 3,  key = "SHIFT-F3",  label = "P3"  },
    { index = 4,  key = "SHIFT-F4",  label = "P4"  },
    { index = 5,  key = "SHIFT-F5",  label = "P5"  },
    { index = 6,  key = "SHIFT-F6",  label = "P6"  },
    { index = 7,  key = "SHIFT-F7",  label = "P7"  },
    { index = 8,  key = "SHIFT-F8",  label = "P8"  },
    { index = 9,  key = "SHIFT-F9",  label = "P9"  },
    { index = 10, key = "SHIFT-F10", label = "P10" },
    { index = 11, key = "SHIFT-F11", label = "P11" },
    { index = 12, key = "SHIFT-F12", label = "P12" },
}

local db
local charDb
local buttons = {}
local padButtons = {}
-- One-button slot 1: a secure state driver turns its key into the interact key next to something to interact with
local interactSwitch
local UpdateInteractSwitch
local dragOverlays = {}
local configToggleBtn
local pcOnTriggerBtn
local pcOffTriggerBtn
local chatOpenTriggerBtn
-- Runtime rotation: the app sends CTRL-NUMPADDIVIDE when the phone and the game window face different ways.
local rotateTriggerBtn
local rotateLong, rotateShort
-- A camera drag over a window turn can lose the right button's release, leaving the game in mouselook: the
-- cursor stays hidden and taps do nothing. The app sees no button held and sends CTRL-NUMPADMULTIPLY to end it.
local mouselookStopBtn
-- The game writes SavedVariables only on logout, quit or reload, and the app ends the game by killing it:
-- before that it sends CTRL-NUMPADPLUS, and this button reloads the UI so every addon's progress is saved.
local saveTriggerBtn

local function CaptureRotateSize()
    local res = GetCVar and GetCVar("gxWindowedResolution")
    local w, h = tostring(res or ""):match("^(%d+)x(%d+)$")
    w, h = tonumber(w), tonumber(h)
    if w and h and w > 0 and h > 0 then
        rotateLong, rotateShort = math.max(w, h), math.min(w, h)
    end
end

-- The game sometimes lands a few pixels off (seen: 1414x694 for 1414x652 after portrait) and skips a size it thinks
-- it already has, so a miss is fixed by stepping off the size and back.
local function ApplyWindowSize(w, h, attempt)
    C_VideoOptions.SetGameWindowSize(w, h)
    UpdateWindow()
    attempt = attempt or 0
    if attempt >= 2 or not (C_Timer and C_Timer.After) then return end
    C_Timer.After(0.5, function()
        local pw, ph = GetPhysicalScreenSize()
        if pw == w and ph == h then return end
        C_VideoOptions.SetGameWindowSize(w, h - 2)
        UpdateWindow()
        C_Timer.After(0.3, function() ApplyWindowSize(w, h, attempt + 1) end)
    end)
end

local function ToggleWindowOrientation()
    if not rotateLong then CaptureRotateSize() end
    if not rotateLong or not (C_VideoOptions and C_VideoOptions.SetGameWindowSize) or not UpdateWindow then return end
    local pw, ph = GetPhysicalScreenSize()
    if (pw or 0) >= (ph or 0) then
        ApplyWindowSize(rotateShort, rotateLong)
    else
        ApplyWindowSize(rotateLong, rotateShort)
    end
end
local configFrame
local pickerFrame
local pendingLayout = false
local unlocked = false
local pcMode = false

local bindingOwner = CreateFrame("Frame", "GenshinTouchBarOwner", UIParent)

local function CurrentFormIndex()
    return (GetShapeshiftForm and GetShapeshiftForm()) or 0
end

local function ActiveSlotCount()
    local extra = (db and db.extraSlots) or 0
    if extra < 0 then extra = 0 elseif extra > 6 then extra = 6 end
    return 6 + extra
end

local function ApplyDefaults()
    if type(GenshinTouchBarDB) ~= "table" or (GenshinTouchBarDB.version or 1) < DB_VERSION then
        GenshinTouchBarDB = {}
    end
    for k, v in pairs(DEFAULTS) do
        if GenshinTouchBarDB[k] == nil then
            GenshinTouchBarDB[k] = v
        end
    end
    if type(GenshinTouchBarDB.positions) ~= "table" then
        GenshinTouchBarDB.positions = DefaultButtonPositions()
    else
        local defPos = DefaultButtonPositions()
        for i = 1, MAX_SLOTS do
            if type(GenshinTouchBarDB.positions[i]) ~= "table" then
                GenshinTouchBarDB.positions[i] = defPos[i]
            end
        end
    end
    if GenshinTouchBarDB.portraitPolestarScale == 0.56 then
        GenshinTouchBarDB.portraitPolestarScale = 0.70
    end
    -- The guide was too small to read on a phone in landscape: raise an old smaller size once (it can still be lowered)
    if not GenshinTouchBarDB.polestarScaleRaised then
        GenshinTouchBarDB.polestarScaleRaised = true
        if (tonumber(GenshinTouchBarDB.polestarScale) or 0) < 1.10 then
            GenshinTouchBarDB.polestarScale = 1.10
        end
    end
    if GenshinTouchBarDB.portraitMainSize == 54 or GenshinTouchBarDB.portraitMainSize == 58 then
        GenshinTouchBarDB.portraitMainSize = 86
        GenshinTouchBarDB.portraitSubSize = 62
    end
    if type(GenshinTouchBarDB.portraitPositions) ~= "table"
        or (type(GenshinTouchBarDB.portraitPositions[1]) == "table"
            and (GenshinTouchBarDB.portraitPositions[1].y == 52
                or GenshinTouchBarDB.portraitPositions[1].y == 148
                or GenshinTouchBarDB.portraitPositions[1].y == 152
                or GenshinTouchBarDB.portraitPositions[1].y == 215)) then
        GenshinTouchBarDB.portraitPositions = DefaultPortraitButtonPositions()
    else
        local defPPos = DefaultPortraitButtonPositions()
        for i = 1, MAX_SLOTS do
            if type(GenshinTouchBarDB.portraitPositions[i]) ~= "table" then
                GenshinTouchBarDB.portraitPositions[i] = defPPos[i]
            end
        end
    end
    db = GenshinTouchBarDB

    if type(GenshinTouchBarCharDB) ~= "table" then
        GenshinTouchBarCharDB = {}
    end
    if type(GenshinTouchBarCharDB.customSlots) ~= "table" then
        GenshinTouchBarCharDB.customSlots = {}
    end
    if type(GenshinTouchBarCharDB.portraitCustomSlots) ~= "table" then
        GenshinTouchBarCharDB.portraitCustomSlots = {}
    end
    if type(GenshinTouchBarCharDB.padSlots) ~= "table" then
        GenshinTouchBarCharDB.padSlots = {}
    end
    charDb = GenshinTouchBarCharDB
end

local function GetCustomEntry(form, index)
    if not charDb or not charDb.customSlots then return nil end
    local ft = charDb.customSlots[form]
    if type(ft) ~= "table" then return nil end
    return ft[index]
end

local function SetCustomEntry(form, index, entry)
    if not charDb then return end
    if type(charDb.customSlots[form]) ~= "table" then
        charDb.customSlots[form] = {}
    end
    charDb.customSlots[form][index] = entry
end

local function GetPadEntry(form, index)
    if not charDb or not charDb.padSlots then return nil end
    local ft = charDb.padSlots[form]
    if type(ft) ~= "table" then return nil end
    return ft[index]
end

local function SetPadEntry(form, index, entry)
    if not charDb then return end
    if type(charDb.padSlots) ~= "table" then
        charDb.padSlots = {}
    end
    if type(charDb.padSlots[form]) ~= "table" then
        charDb.padSlots[form] = {}
    end
    charDb.padSlots[form][index] = entry
end

-- 패드 전용 숨겨진 슬롯(P1~P12, SHIFT-F1~SHIFT-F12) 폼별 매크로 컴파일
local function RebuildPadButtonSecureAction(btn)
    if not btn then return end
    if InCombatLockdown() then
        pendingLayout = true
        return
    end
    local idx = btn.baseIndex
    local lines = {}
    for form = 0, 6 do
        local entry = GetPadEntry(form, idx)
        if entry and entry.kind and entry.value then
            local cond = "[stance:" .. form .. "]"
            if entry.kind == "spell" then
                table.insert(lines, "/cast " .. cond .. " " .. entry.value)
            elseif entry.kind == "item" then
                table.insert(lines, "/use " .. cond .. " " .. entry.value)
            elseif entry.kind == "click" then
                table.insert(lines, "/cancelqueuedspell " .. cond)
                table.insert(lines, "/startattack " .. cond)
                table.insert(lines, "/click " .. cond .. " " .. entry.value .. " LeftButton 0")
            end
        end
    end
    if #lines == 0 then
        btn:SetAttribute("type", nil)
        btn:SetAttribute("clickbutton", nil)
        btn:SetAttribute("macrotext", nil)
    else
        btn:SetAttribute("type", "macro")
        btn:SetAttribute("clickbutton", nil)
        btn:SetAttribute("macrotext", table.concat(lines, "\n"))
    end
end

-- 모바일 전용 독립 스킬(폼별) + 미등록 폼은 ActionButton1~6 자동 폴백 매크로 컴파일
-- 전투 중에 표범/곰/인간 변신을 해도 InCombatLockdown 없이 100% 정확한 스킬이 시전된다.
local function RebuildButtonSecureAction(btn)
    if InCombatLockdown() then
        pendingLayout = true
        return
    end
    local idx = btn.baseIndex
    local lines = {}
    local customForms = {}

    for form = 0, 6 do
        local entry = GetCustomEntry(form, idx)
        if entry and entry.kind and entry.value then
            table.insert(customForms, form)
            local cond = "[stance:" .. form .. "]"
            if entry.kind == "spell" then
                table.insert(lines, "/cast " .. cond .. " " .. entry.value)
            elseif entry.kind == "item" then
                table.insert(lines, "/use " .. cond .. " " .. entry.value)
            elseif entry.kind == "click" then
                -- Stand and Hit HitButton은 RegisterForClicks("AnyUp") + useOnKeyDown=false이므로
                -- LeftButton 0 (Up 클릭) + /cancelqueuedspell + /startattack으로 공식 매크로와 동일하게 호출한다.
                table.insert(lines, "/cancelqueuedspell " .. cond)
                table.insert(lines, "/startattack " .. cond)
                table.insert(lines, "/click " .. cond .. " " .. entry.value .. " LeftButton 0")
            end
        end
    end

    if #customForms == 0 then
        if idx > 6 then
            btn:SetAttribute("type", nil)
            btn:SetAttribute("clickbutton", nil)
            btn:SetAttribute("macrotext", nil)
        else
            local actionBtn = _G["ActionButton" .. idx]
            if actionBtn then
                btn:SetAttribute("type", "click")
                btn:SetAttribute("clickbutton", actionBtn)
                btn:SetAttribute("macrotext", nil)
            else
                btn:SetAttribute("type", "macro")
                btn:SetAttribute("clickbutton", nil)
                btn:SetAttribute("macrotext", "/click ActionButton" .. idx)
            end
        end
    else
        if idx <= 6 then
            local nostances = {}
            for _, f in ipairs(customForms) do
                table.insert(nostances, "nostance:" .. f)
            end
            table.insert(lines, "/click [" .. table.concat(nostances, ",") .. "] ActionButton" .. idx)
        end
        btn:SetAttribute("type", "macro")
        btn:SetAttribute("clickbutton", nil)
        btn:SetAttribute("macrotext", table.concat(lines, "\n"))
    end
    if idx == 1 and UpdateInteractSwitch then UpdateInteractSwitch() end
end

local function CurrentPage()
    local page = GetActionBarPage and GetActionBarPage() or 1
    if page < 1 then page = 1 end
    return page
end

-- 드루이드 변신(표범/곰/은신/탈것) 및 ActionBarPage 전환 시 하단 ActionButton1~6의 실제 슬롯을 그대로 따라간다.
local function ResolveActionSlot(index)
    local ab = _G["ActionButton" .. index]
    if ab then
        if ActionButton_CalculateAction then
            local ok, calculated = pcall(ActionButton_CalculateAction, ab)
            if ok and type(calculated) == "number" and calculated > 0 then
                return calculated
            end
        end
        if type(ab.action) == "number" and ab.action > 0 then
            return ab.action
        end
    end
    local page = CurrentPage()
    if page == 1 and GetBonusBarOffset then
        local bonus = GetBonusBarOffset() or 0
        if bonus > 0 then
            return (6 + bonus - 1) * 12 + index
        end
    end
    return (page - 1) * 12 + index
end

-- 1.60.1.71309부터 전투 중 쿨다운·개수가 비밀 값(secret value)이라 애드온 코드에서 비교하면 매번 Lua 오류가 난다
-- (분당 수백 건, 오류 처리와 로그 기록으로 게임이 느려짐). 비밀 숫자는 애드온이 SetCooldown에 넘겨도 오류라,
-- 비밀이 아닌 기간 객체(Get*CooldownDuration)를 SetCooldownFromDurationObject로 넘긴다. 개수는 SetText가 받는다.
local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

-- For clients without duration objects, whose cooldowns are plain numbers.
-- info: SpellCooldownInfo, or { startTime, duration, isEnabled }
local function ApplyCooldown(cooldown, info)
    local active = info and info.isActive
    if active == nil and info and not IsSecret(info.duration) then
        active = (info.duration or 0) > 0 and info.isEnabled ~= false and info.isEnabled ~= 0
    end
    if active then
        cooldown:SetCooldown(info.startTime, info.duration, info.modRate)
    else
        cooldown:Clear()
    end
end

local function PlainCooldownInfo(start, duration, enable)
    return { startTime = start, duration = duration, isEnabled = enable == 1 or enable == true }
end

local function ApplyActionCooldown(cooldown, action)
    if C_ActionBar and C_ActionBar.GetActionCooldownDuration and cooldown.SetCooldownFromDurationObject then
        cooldown:SetCooldownFromDurationObject(C_ActionBar.GetActionCooldownDuration(action))
        return
    end
    ApplyCooldown(cooldown, GetActionCooldown and PlainCooldownInfo(GetActionCooldown(action)))
end

local function ApplySpellCooldown(cooldown, spell, otherName)
    if C_Spell and C_Spell.GetSpellCooldownDuration and cooldown.SetCooldownFromDurationObject then
        local duration = C_Spell.GetSpellCooldownDuration(spell) or (otherName and C_Spell.GetSpellCooldownDuration(otherName))
        if duration then cooldown:SetCooldownFromDurationObject(duration) else cooldown:Clear() end
        return
    end
    local info
    if C_Spell and C_Spell.GetSpellCooldown then
        info = C_Spell.GetSpellCooldown(spell) or (otherName and C_Spell.GetSpellCooldown(otherName))
    elseif GetSpellCooldown then
        info = PlainCooldownInfo(GetSpellCooldown(spell))
    end
    ApplyCooldown(cooldown, info)
end

-- Blizzard's action buttons put the display count straight into the text, secret or not
local function SetActionCountText(fontString, action)
    if C_ActionBar and C_ActionBar.GetActionDisplayCount then
        fontString:SetText(C_ActionBar.GetActionDisplayCount(action))
        return
    end
    local count = GetActionCount and GetActionCount(action)
    fontString:SetText((count and not IsSecret(count) and count > 1) and tostring(count) or "")
end

local function UpdateButtonVisual(btn)
    local form = CurrentFormIndex()
    local custom = GetCustomEntry(form, btn.baseIndex)
    if custom and custom.kind and custom.value then
        local tex, cooldownInfo, cooldownSpell, usable, noMana, count
        if custom.kind == "spell" then
            local spellRef = custom.spellId or custom.value
            tex = (C_Spell and C_Spell.GetSpellTexture and (C_Spell.GetSpellTexture(spellRef) or C_Spell.GetSpellTexture(custom.value)))
                or (GetSpellTexture and (GetSpellTexture(spellRef) or GetSpellTexture(custom.value)))
            cooldownSpell = spellRef
            if C_Spell and C_Spell.IsSpellUsable then
                usable, noMana = C_Spell.IsSpellUsable(spellRef)
            elseif IsUsableSpell then
                usable, noMana = IsUsableSpell(spellRef)
            else
                usable = true
            end
            count = (GetSpellCount and GetSpellCount(spellRef)) or 0
            if IsSecret(count) then count = 0 end
        elseif custom.kind == "item" then
            tex = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(custom.itemId or custom.value))
                or (GetItemIcon and GetItemIcon(custom.itemId or custom.value))
            if custom.itemId and GetItemCooldown then
                cooldownInfo = PlainCooldownInfo(GetItemCooldown(custom.itemId))
            end
            usable = true
            count = (GetItemCount and GetItemCount(custom.itemId or custom.value)) or 0
        elseif custom.kind == "click" then
            tex = custom.icon or "Interface\\Icons\\INV_Misc_Gear_01"
            if btn.baseIndex == 1 and interactSwitch and interactSwitch:GetAttribute("state-interact") == "interact" then
                tex = "Interface\\Cursor\\Interact"
            end
            usable = true
            count = 0
        end

        if tex then
            btn.icon:SetTexture(tex)
            if usable then
                btn.icon:SetVertexColor(1, 1, 1)
                btn.icon:SetAlpha(1)
            elseif noMana then
                btn.icon:SetVertexColor(0.35, 0.55, 1.0)
                btn.icon:SetAlpha(1)
            else
                btn.icon:SetVertexColor(0.45, 0.45, 0.45)
                btn.icon:SetAlpha(1)
            end
        else
            btn.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            btn.icon:SetAlpha(0.5)
        end
        btn.icon:Show()

        if cooldownSpell then
            ApplySpellCooldown(btn.cooldown, cooldownSpell, custom.value)
        else
            ApplyCooldown(btn.cooldown, cooldownInfo)
        end
        if custom.kind == "click" then
            local hb = _G[custom.value]
            if hb and hb.GetAttribute and hb:GetAttribute("ready") == true then
                btn.count:SetText("|cff4ade80" .. (custom.label or "1버튼") .. "|r")
            else
                btn.count:SetText("|cfffbbf24준비필요|r")
            end
        else
            btn.count:SetText((count and count > 0) and tostring(count) or "")
        end
        return
    end

    -- 7~12번 추가 슬롯은 미등록 시 빈 슬롯 표시
    if btn.baseIndex > 6 then
        btn.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        btn.icon:SetVertexColor(0.7, 0.7, 0.7)
        btn.icon:SetAlpha(0.35)
        btn.icon:Show()
        btn.cooldown:Clear()
        btn.count:SetText("")
        return
    end

    -- 1~6번 커스텀 미등록 슬롯은 기존 ActionButton1~6 실시간 미러링
    local action = ResolveActionSlot(btn.baseIndex)
    local texture = GetActionTexture(action)
    if texture then
        btn.icon:SetTexture(texture)
        local isUsable, notEnoughMana = IsUsableAction(action)
        if isUsable then
            btn.icon:SetVertexColor(1, 1, 1)
            btn.icon:SetAlpha(1)
        elseif notEnoughMana then
            btn.icon:SetVertexColor(0.35, 0.55, 1.0)
            btn.icon:SetAlpha(1)
        else
            btn.icon:SetVertexColor(0.4, 0.4, 0.4)
            btn.icon:SetAlpha(1)
        end
    else
        btn.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        btn.icon:SetVertexColor(0.7, 0.7, 0.7)
        btn.icon:SetAlpha(0.35)
    end
    btn.icon:Show()

    ApplyActionCooldown(btn.cooldown, action)
    SetActionCountText(btn.count, action)
end

-- 원버튼(1번 슬롯) 폼에서 죽은 대상을 잡고 있거나, 전투 밖이고 살아 있는 적을 잡지 않았을 때 상호작용 대상(NPC·채집물·시체)이 있으면
-- F7을 상호작용키(INTERACTTARGET)로 바꾸고 아이콘도 상호작용으로 보인다. 키 교체는 보안 상태 드라이버가 해서 전투 중에도 안전하다.
UpdateInteractSwitch = function()
    if InCombatLockdown() or not RegisterStateDriver then return end
    local clauses, deadTarget = {}, {}
    for form = 0, 6 do
        local entry = GetCustomEntry(form, 1)
        if entry and entry.kind == "click" then
            table.insert(clauses, "[stance:" .. form .. ",@softinteract,exists]")
            table.insert(deadTarget, "[stance:" .. form .. ",@target,dead]")
        end
    end
    if not interactSwitch then
        interactSwitch = CreateFrame("Frame", "GenshinTouchBarInteractSwitch", UIParent, "SecureHandlerStateTemplate")
        interactSwitch:SetAttribute("_onstate-interact", string.format([[
            if newstate == "interact" then
                self:SetBinding(true, %q, "INTERACTTARGET")
            else
                self:SetBindingClick(true, %q, "GenshinTouchBarBtn1", "LeftButton")
            end
        ]], SLOTS[1].key, SLOTS[1].key))
        interactSwitch:HookScript("OnAttributeChanged", function(_, name)
            if name == "state-interact" and buttons[1] then UpdateButtonVisual(buttons[1]) end
        end)
    end
    local driver = "skill"
    if #clauses > 0 then
        -- A killed mob stays targeted and is not the soft interact unit: the one-button only errors on it, so loot it even in combat
        driver = table.concat(deadTarget) .. " interact; [combat] skill; [harm,nodead] skill; "
            .. table.concat(clauses) .. " interact; skill"
    end
    RegisterStateDriver(interactSwitch, "interact", driver)
end

local UpdatePortraitBottomDock
local UpdateDruidManaBar
local UpdateComboBubbles

local function UpdateAllVisuals()
    for _, btn in ipairs(buttons) do
        UpdateButtonVisual(btn)
    end
    if configToggleBtn and configToggleBtn.label then
        configToggleBtn.label:SetText(unlocked and "고정하기" or ("SET " .. CurrentPage() .. " ⚙"))
    end
    if UpdatePortraitBottomDock then
        UpdatePortraitBottomDock()
    end
    if UpdateDruidManaBar then
        pcall(UpdateDruidManaBar)
    end
    if UpdateComboBubbles then
        pcall(UpdateComboBubbles)
    end
end

local function SetUnlocked(state)
    if InCombatLockdown() then
        print("|cff38bdf8[GenshinTouchBar]|r 전투 중에는 위치 수정 모드를 바꿀 수 없습니다.")
        return
    end
    unlocked = state
    local activeCount = ActiveSlotCount()
    for i = 1, MAX_SLOTS do
        local ov = dragOverlays[i]
        if ov then
            if unlocked and i <= activeCount then ov:Show() else ov:Hide() end
        end
    end
    UpdateAllVisuals()
end

local hookedQuestFrames = {}
local questWatcherTicker = nil

local function DisableQuestieTrackerOfficially()
    -- 주의: QuestieTracker:Disable()은 내부에서 무조건 ReloadUI()를 호출하므로 절대 호출하지 않는다.
    -- 대신 trackerEnabled = false + QuestieTracker:Hide() / Update()로 리로드 없이 트래커만 즉시 끈다.
    local q = _G["Questie"]
    if q and q.db and q.db.profile then
        q.db.profile.trackerEnabled = false
    end
    local ql = _G["QuestieLoader"]
    if ql and ql.ImportModule then
        local ok, qt = pcall(ql.ImportModule, ql, "QuestieTracker")
        if ok and qt then
            if qt.Hide then pcall(qt.Hide, qt) end
            if qt.Update then pcall(qt.Update, qt) end
        end
    end
end

local function SuppressQuestFrame(frame, allowHide)
    if not frame then return end
    if allowHide and frame.Hide and not InCombatLockdown() then
        pcall(frame.Hide, frame)
    end
    if frame.SetAlpha then pcall(frame.SetAlpha, frame, 0) end
    if frame.EnableMouse then pcall(frame.EnableMouse, frame, false) end
    if not hookedQuestFrames[frame] and hooksecurefunc and frame.Show then
        hookedQuestFrames[frame] = true
        hooksecurefunc(frame, "Show", function(self)
            if db and db.moveQuestLeft and _G["PolestarGuideFrame"] then
                if allowHide and not InCombatLockdown() then
                    pcall(self.Hide, self)
                end
                if self.SetAlpha then pcall(self.SetAlpha, self, 0) end
                if self.EnableMouse then pcall(self.EnableMouse, self, false) end
            end
        end)
    end
end

-- 투명 처리한 블리자드 추적기의 퀘스트 항목(블록)은 부모의 EnableMouse(false)와 별개로 클릭을 받는다.
-- 빈 화면 탭이 보이지 않는 항목에 닿으면 QuestLogOwnerMixin이 지도+퀘스트 로그를 연다 → 자식까지 마우스를 끈다.
-- (블록 안 퀘스트 아이템 버튼은 보호 프레임이므로 전투 중에는 호출하지 않는다)
local function DisableTrackerMouse(frame, depth)
    if not frame or depth > 6 or InCombatLockdown() then return end
    if frame.EnableMouse then pcall(frame.EnableMouse, frame, false) end
    if frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do
            DisableTrackerMouse(child, depth + 1)
        end
    end
end

local trackerSuppressPending = false

local function SuppressBlizzardTrackerClicks()
    if not db or not db.moveQuestLeft or not _G["PolestarGuideFrame"] then return end
    for _, qName in ipairs({ "ObjectiveTrackerFrame", "QuestObjectiveTracker", "QuestWatchFrame" }) do
        DisableTrackerMouse(_G[qName], 0)
    end
end

local function ApplyQuestAndPolestarLayout()
    if not db or not db.moveQuestLeft or InCombatLockdown() then return end

    local polestar = _G["PolestarGuideFrame"]
    if polestar and polestar.ClearAllPoints then
        -- 1) Questie 공식 API로 트래커 비활성화 + Questie_BaseFrame 강제 숨김
        DisableQuestieTrackerOfficially()
        local qbf = _G["Questie_BaseFrame"]
        if qbf then
            SuppressQuestFrame(qbf, true)
        end
        -- 2) 블리자드 기본 추적기는 Taint 경고를 피하기 위해 Hide 대신 투명+마우스 통과 처리
        for _, qName in ipairs({ "ObjectiveTrackerFrame", "QuestWatchFrame" }) do
            SuppressQuestFrame(_G[qName], false)
        end
        SuppressBlizzardTrackerClicks()
        local ps = db[ModeKey("polestarScale")] or (IsPortraitMode() and 0.70 or 1.10)
        if polestar.SetScale then
            pcall(polestar.SetScale, polestar, ps)
        end
        -- One Polestar width for both orientations would be cut short in landscape or too wide in portrait:
        -- set its own setting (Polestar.Get/Set, Core/Init.lua) to this orientation's width
        local width = db[ModeKey("polestarWidth")]
        local P = _G["Polestar"]
        if width and type(P) == "table" and type(P.Get) == "function" and type(P.Set) == "function"
            and P.Get("ui.width") ~= width then
            pcall(P.Set, "ui.width", width)
        end
        polestar:ClearAllPoints()
        if IsPortraitMode() then
            polestar:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 6, -8)
            -- 폴스타 가이드 배경만 반투명 처리 (글자는 선명하게 유지)
            if polestar.SetBackdropColor then
                pcall(polestar.SetBackdropColor, polestar, 0.05, 0.07, 0.12, 0.48)
            end
            if polestar.GetRegions then
                for _, region in ipairs({ polestar:GetRegions() }) do
                    if region and region.GetObjectType and region:GetObjectType() == "Texture" and region.GetDrawLayer then
                        local layer = region:GetDrawLayer()
                        if layer == "BACKGROUND" and region.SetAlpha then
                            pcall(region.SetAlpha, region, 0.45)
                        end
                    end
                end
            end
        else
            polestar:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 12, -14)
        end
        return
    end

    -- Polestar가 없을 때만 기존 퀘스트 추적기를 좌측 상단으로 이동
    local qf = _G["Questie_BaseFrame"]
    if qf and qf.ClearAllPoints then
        qf:ClearAllPoints()
        qf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 18, -110)
    end
end

local buffAnchorHooked = false
local portraitDockFrame = nil
local portraitFormButtons = {}
local portraitActionButtons = {}
local portraitPanelsHooked = {}
local druidManaBar = nil

UpdateDruidManaBar = function()
    if not UnitClass or not UnitPower or not UnitPowerMax or not UnitPowerType then return end
    local _, classToken = UnitClass("player")
    if classToken ~= "DRUID" then
        if druidManaBar then druidManaBar:Hide() end
        return
    end
    local pf = _G["PlayerFrame"]
    if not pf then return end
    if not druidManaBar then
        local bar = CreateFrame("StatusBar", "GenshinDruidManaBar", pf)
        -- Right under the frame's own power bar, where Blizzard puts its alternate mana bar (124x9, 2 px below)
        local content = pf.PlayerFrameContent and pf.PlayerFrameContent.PlayerFrameContentMain
        local powerBar = content and content.ManaBarArea and content.ManaBarArea.ManaBar
        if powerBar then
            bar:SetSize(powerBar:GetWidth(), 9)
            bar:SetPoint("TOPLEFT", powerBar, "BOTTOMLEFT", 0, -2)
        else
            bar:SetSize(118, 11)
            bar:SetPoint("TOPLEFT", pf, "BOTTOMLEFT", 106, 22)
        end
        bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        bar:SetStatusBarColor(0.15, 0.48, 0.98, 0.95)

        local bg = bar:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(bar)
        bg:SetColorTexture(0.04, 0.06, 0.12, 0.85)

        local border = bar:CreateTexture(nil, "BORDER")
        border:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1)
        border:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
        border:SetColorTexture(0.75, 0.62, 0.30, 0.75)

        local txt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("CENTER", bar, "CENTER", 0, 0)
        bar.text = txt
        bar:Hide()
        druidManaBar = bar
    end

    local powerType = UnitPowerType("player")
    -- 표범(기력=3) / 곰(분노=1) 등 마나(0)가 아닌 변신 폼일 때만 기력/분노 아래에 마나바 표시
    if powerType ~= 0 then
        -- Mana can be a secret value in combat: bars and text take it as it is, but it must not be compared or formatted
        local curMana = UnitPower("player", 0) or 0
        local maxMana = UnitPowerMax("player", 0) or 1
        if not IsSecret(maxMana) and maxMana <= 0 then maxMana = 1 end
        druidManaBar:SetMinMaxValues(0, maxMana)
        druidManaBar:SetValue(curMana)
        if druidManaBar.text then
            druidManaBar.text:SetText(curMana .. " / " .. maxMana)
        end
        druidManaBar:Show()
    else
        druidManaBar:Hide()
    end
end

-- 표범 폼 콤보 포인트(버블)를 캐릭터와 길안내 화살표(가로 y=150, 세로 y=200) 사이에 크게 띄운다.
-- 콤보 포인트는 보스전 등에서 비밀 값이라 비교할 수 없어, 버블마다 (i-1 ~ i) 범위의 StatusBar에 값을 그대로 넘겨 채운다.
-- 위치 수정 모드에서는 표범 폼이 아니어도 보이고 끌어서 옮길 수 있다. 위치는 가로/세로 따로 화면 중앙 기준으로 저장한다.
local COMBO_BUBBLE_Y = { landscape = 85, portrait = 115 }
local COMBO_BUBBLE_COUNT = 5
local COMBO_BUBBLE_SIZE = 30
local COMBO_BUBBLE_GAP = 8
local comboBubbleFrame = nil
local comboBubbleAnchor = nil

local function ComboBubbleOffset()
    local pos = db and db[ModeKey("comboBubblePos")]
    if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
        return pos.x, pos.y
    end
    return 0, IsPortraitMode() and COMBO_BUBBLE_Y.portrait or COMBO_BUBBLE_Y.landscape
end

UpdateComboBubbles = function()
    if not UnitClass or not UnitPower or not UnitPowerType then return end
    local _, classToken = UnitClass("player")
    local inCatForm = classToken == "DRUID" and UnitPowerType("player") == 3
    if not inCatForm and not unlocked then
        if comboBubbleFrame then
            comboBubbleFrame.dragOverlay:Hide()
            comboBubbleFrame:Hide()
        end
        return
    end
    if not comboBubbleFrame then
        local f = CreateFrame("Frame", "GenshinComboBubbles", UIParent)
        f:SetSize(COMBO_BUBBLE_COUNT * COMBO_BUBBLE_SIZE + (COMBO_BUBBLE_COUNT - 1) * COMBO_BUBBLE_GAP, COMBO_BUBBLE_SIZE)
        f:SetFrameStrata("MEDIUM")
        f:EnableMouse(false)
        f:SetMovable(true)
        f:SetClampedToScreen(true)
        f.bubbles = {}

        -- 위치 수정 모드 전용 드래그 손잡이 (고정 모드에서는 숨겨져 터치를 막지 않음)
        local ov = CreateFrame("Frame", "GenshinComboBubblesDragOverlay", f)
        ov:SetPoint("TOPLEFT", f, "TOPLEFT", -6, 22)
        ov:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 6, -6)
        ov:SetFrameStrata("HIGH")
        ov:EnableMouse(true)
        ov:RegisterForDrag("LeftButton")
        local ovBg = ov:CreateTexture(nil, "BACKGROUND")
        ovBg:SetAllPoints(ov)
        ovBg:SetColorTexture(0.95, 0.62, 0.05, 0.35)
        local ovLbl = ov:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        ovLbl:SetPoint("TOP", ov, "TOP", 0, -3)
        ovLbl:SetText("콤보 버블")
        ov:SetScript("OnDragStart", function()
            if unlocked then f:StartMoving() end
        end)
        ov:SetScript("OnDragStop", function()
            f:StopMovingOrSizing()
            local cx, cy = f:GetCenter()
            local ux, uy = UIParent:GetCenter()
            if cx and cy and ux and uy and db then
                db[ModeKey("comboBubblePos")] = {
                    x = math.floor(cx - ux + 0.5),
                    y = math.floor(cy - uy + 0.5),
                }
            end
            comboBubbleAnchor = nil
            UpdateComboBubbles()
        end)
        ov:Hide()
        f.dragOverlay = ov
        for i = 1, COMBO_BUBBLE_COUNT do
            local bar = CreateFrame("StatusBar", nil, f)
            bar:SetSize(COMBO_BUBBLE_SIZE, COMBO_BUBBLE_SIZE)
            bar:SetPoint("LEFT", f, "LEFT", (i - 1) * (COMBO_BUBBLE_SIZE + COMBO_BUBBLE_GAP), 0)
            bar:SetMinMaxValues(i - 1, i)
            bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            bar:SetStatusBarColor(1, 0.55, 0.1, 1)

            local mask = bar:CreateMaskTexture()
            mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(bar)

            local ring = bar:CreateTexture(nil, "BACKGROUND", nil, -2)
            ring:SetPoint("TOPLEFT", bar, "TOPLEFT", -2, 2)
            ring:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 2, -2)
            ring:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
            ring:SetVertexColor(1, 0.85, 0.35, 0.95)

            local bg = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
            bg:SetAllPoints(bar)
            bg:SetColorTexture(0.08, 0.05, 0.03, 0.8)
            bg:AddMaskTexture(mask)

            local fill = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
            if fill then fill:AddMaskTexture(mask) end
            f.bubbles[i] = bar
        end
        comboBubbleFrame = f
    end

    local x, y = ComboBubbleOffset()
    local anchor = x .. "," .. y
    if comboBubbleAnchor ~= anchor then
        comboBubbleFrame:ClearAllPoints()
        comboBubbleFrame:SetPoint("CENTER", UIParent, "CENTER", x, y)
        comboBubbleAnchor = anchor
    end
    if unlocked then comboBubbleFrame.dragOverlay:Show() else comboBubbleFrame.dragOverlay:Hide() end

    -- Combo points can be a secret value: hand it to every bar as it is, never compare it
    local points = UnitPower("player", 4) or 0
    for i = 1, COMBO_BUBBLE_COUNT do
        comboBubbleFrame.bubbles[i]:SetValue(points)
    end
    comboBubbleFrame:Show()
end

-- OpenMap(Map/Window.lua)은 창 모드 지도의 SetScale/SetPoint/SetSize에 훅을 걸어
-- 자기 설정(OpenMapDB.worldmap.windowScale / window)으로 즉시 되돌린다. 최대화 상태는 스케일 1로 고정한다.
-- 그래서 지도는 직접 SetScale 하지 않고 OpenMap 설정값을 바꿔 OpenMap이 적용하게 한다.
local function GetOpenMapSettings()
    local omdb = _G["OpenMapDB"]
    local om = type(omdb) == "table" and omdb.worldmap
    if type(om) == "table" then return om end
    return nil
end

local function FitPanelToPortrait(frame)
    if not IsPortraitMode() or not frame or InCombatLockdown() then return end
    local uiW = (UIParent and UIParent:GetWidth()) or 553
    local fw = (frame.GetWidth and frame:GetWidth()) or 0
    if frame == _G["WorldMapFrame"] then
        -- 최대화 지도는 OpenMap이 스케일 1 + 화면 폭 채우기로 맞추므로 건드리지 않는다
        if frame.IsMaximized and frame:IsMaximized() then return end
        if fw <= 0 then return end
        local mapScale = math.min(1, (uiW * 0.96) / fw)
        if mapScale < 0.35 then mapScale = 0.35 end
        local om = GetOpenMapSettings()
        if om then
            -- 가로 모드 복귀 시 되돌릴 사용자 원래 값 (세로 진입 시 1회 보관)
            if db and not db.portraitOpenMapBackup then
                db.portraitOpenMapBackup = { windowScale = om.windowScale or 1, window = om.window or false }
            end
            om.windowScale = mapScale
            om.window = { "CENTER", "CENTER", 0, 50 }
        end
        if frame.SetScale then pcall(frame.SetScale, frame, mapScale) end
    elseif fw > 0 then
        local targetScale = math.min(0.86, (uiW * 0.94) / fw)
        if targetScale < 0.35 then targetScale = 0.35 end
        if frame.SetScale then pcall(frame.SetScale, frame, targetScale) end
    end
    if frame.ClearAllPoints and frame.SetPoint then
        pcall(frame.ClearAllPoints, frame)
        pcall(frame.SetPoint, frame, "CENTER", UIParent, "CENTER", 0, 50)
    end
end

local worldMapSyncHooked = false

-- 진단(임시): 세로 모드에서 화면 탭 중 지도가 의도치 않게 열리는 원인 추적용.
-- 지도가 열릴 때 어떤 API로 열렸는지, 지도 단축키, 마우스 아래 프레임을 채팅창에 남긴다. 원인 확인 후 제거한다.
-- (v1.4.55 진단: 스택이 전부 [C]로 나와 Lua 애드온 호출이 아닌 것으로 보여 키 입력/엔진 경로를 추가로 확인)
local mapOpenDiagHooked = false
local mapOpenVia = nil
local function HookMapOpenDiagnostics()
    local wm = _G["WorldMapFrame"]
    if mapOpenDiagHooked or not wm or not wm.HookScript then return end
    mapOpenDiagHooked = true
    local function FirstLuaCaller()
        local stack = (debugstack and debugstack(3, 6, 0)) or ""
        for line in string.gmatch(stack, "[^\n]+") do
            if not line:find("^%[C%]") then return line end
        end
        return "[C]"
    end
    local function Now() return (GetTime and GetTime()) or 0 end
    -- hooksecurefunc는 원 함수가 끝난 뒤 호출되므로 OnShow보다 늦다: 같은 프레임(GetTime 동일)의 기록만 사용.
    -- 안쪽(ShowUIPanel)이 먼저 끝나므로 마지막 기록이 가장 바깥 호출이다.
    local function Record(text)
        mapOpenVia = { text = text, t = Now() }
    end
    if hooksecurefunc then
        for _, fnName in ipairs({ "ToggleWorldMap", "OpenWorldMap" }) do
            if _G[fnName] then
                pcall(hooksecurefunc, fnName, function()
                    Record(fnName .. " <- " .. FirstLuaCaller())
                end)
            end
        end
        if _G["ShowUIPanel"] then
            pcall(hooksecurefunc, "ShowUIPanel", function(frame)
                if frame == wm then Record("ShowUIPanel <- " .. FirstLuaCaller()) end
            end)
        end
    end
    wm:HookScript("OnShow", function()
        if not IsPortraitMode() then return end
        local openedAt = Now()
        local focus
        if GetMouseFoci then
            local foci = GetMouseFoci()
            focus = foci and foci[1]
        elseif GetMouseFocus then
            focus = GetMouseFocus()
        end
        local chain = {}
        local f = focus
        while f and #chain < 3 do
            chain[#chain + 1] = (f.GetDebugName and f:GetDebugName()) or (f.GetName and f:GetName())
                or ((f.GetObjectType and f:GetObjectType() or "?") .. "#noname")
            f = f.GetParent and f:GetParent()
        end
        local keys = "-"
        if GetBindingKey then
            local k1, k2 = GetBindingKey("TOGGLEWORLDMAP")
            keys = tostring(k1) .. "," .. tostring(k2)
        end
        local focusText = #chain > 0 and table.concat(chain, " < ") or "nil"
        local function Report()
            local via = (mapOpenVia and mapOpenVia.t == openedAt) and mapOpenVia.text or "no Lua opener"
            mapOpenVia = nil
            print("|cff38bdf8[GTB]|r MapOpen via=" .. via)
            print("|cff38bdf8[GTB]|r keys=" .. keys .. " focus=" .. focusText)
        end
        if C_Timer and C_Timer.After then C_Timer.After(0, Report) else Report() end
    end)
end

local function EnsurePortraitPanelHooks()
    if not IsPortraitMode() then return end
    local wm = _G["WorldMapFrame"]
    if wm and not worldMapSyncHooked and hooksecurefunc and wm.SynchronizeDisplayState then
        worldMapSyncHooked = true
        pcall(hooksecurefunc, wm, "SynchronizeDisplayState", function()
            if IsPortraitMode() and wm:IsShown() then
                FitPanelToPortrait(wm)
            end
        end)
    end
    local panelNames = {
        "CharacterFrame",
        "QuestLogFrame",
        "WorldMapFrame",
        "SpellBookFrame",
        "PlayerSpellsFrame",
        "TalentFrame",
        "GossipFrame",
        "QuestFrame",
        "MerchantFrame",
        "FriendsFrame",
        "GameMenuFrame",
    }
    for _, name in ipairs(panelNames) do
        local f = _G[name]
        if f and not portraitPanelsHooked[name] and f.HookScript then
            portraitPanelsHooked[name] = true
            pcall(f.HookScript, f, "OnShow", function(self)
                FitPanelToPortrait(self)
                -- WorldMapFrame 등 SynchronizeDisplayState가 OnShow 직후 스케일을 1.0으로 되돌리는 창 재보정
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.05, function()
                        if self and self.IsShown and self:IsShown() then
                            FitPanelToPortrait(self)
                        end
                    end)
                end
            end)
        end
    end
end

local function PositionPortraitBuffs()
    if not IsPortraitMode() or InCombatLockdown() then return end
    local bf = _G["BuffFrame"]
    if bf and bf.ClearAllPoints then
        if bf.SetScale then pcall(bf.SetScale, bf, 0.72) end
        pcall(bf.ClearAllPoints, bf)
        -- 버프창을 우측 최상단에 배치 (그 아래에 접이식 드랍박스 버튼과 미니맵 배치)
        pcall(bf.SetPoint, bf, "TOPRIGHT", UIParent, "TOPRIGHT", -6, -8)
    end
    -- 디버프 / 추가 경험치(DebuffFrame / DebuffButton1 / TemporaryEnchantFrame)는 미니맵 좌표 옆으로 이동
    local mm = _G["MinimapCluster"]
    for _, dfName in ipairs({ "DebuffFrame", "DebuffButton1", "TemporaryEnchantFrame" }) do
        local df = _G[dfName]
        if df and df.ClearAllPoints then
            if df.SetScale then pcall(df.SetScale, df, 0.72) end
            pcall(df.ClearAllPoints, df)
            if mm then
                pcall(df.SetPoint, df, "RIGHT", mm, "BOTTOMLEFT", -6, 6)
            else
                pcall(df.SetPoint, df, "TOPRIGHT", UIParent, "TOPRIGHT", -145, -240)
            end
        end
    end
end

local function ResolveSpellNameAndIcon(spellId)
    if not spellId then return nil, nil end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spellId)
        if info then
            return info.name, info.iconID
        end
    end
    if GetSpellInfo then
        local name, _, icon = GetSpellInfo(spellId)
        return name, icon
    end
    return nil, nil
end

UpdatePortraitBottomDock = function()
    if not portraitDockFrame then return end
    if not IsPortraitMode() then
        portraitDockFrame:Hide()
        return
    end
    -- PC 모드에서는 상단 터치 보조바가 숨겨지므로 도크 높이를 딱 맞게(132px) 줄여 빈 여백 제거,
    -- 모바일 터치 모드에서는 상단 보조바 도킹 공간 포함 160px 유지
    portraitDockFrame:SetHeight(pcMode and 132 or 160)
    portraitDockFrame:Show()

    -- 1) 변신 / 태세 4칸 동기화 (WoW 1.60 C_Spell.GetSpellInfo + 구버전 GetSpellInfo + StanceButton 폴백)
    local numForms = (GetNumShapeshiftForms and GetNumShapeshiftForms()) or 0
    for i = 1, 4 do
        local fb = portraitFormButtons[i]
        if fb then
            if i <= numForms and GetShapeshiftFormInfo then
                local icon, active, _, spellId = GetShapeshiftFormInfo(i)
                if icon and fb.icon then
                    fb.icon:SetTexture(icon)
                end
                if fb.activeBorder then
                    if active then fb.activeBorder:Show() else fb.activeBorder:Hide() end
                end
                if not InCombatLockdown() then
                    local spellName = ResolveSpellNameAndIcon(spellId)
                    if spellName then
                        fb:SetAttribute("type", "macro")
                        fb:SetAttribute("type1", "macro")
                        fb:SetAttribute("macrotext", "/cast " .. spellName)
                        fb:SetAttribute("macrotext1", "/cast " .. spellName)
                    elseif _G["StanceButton" .. i] then
                        fb:SetAttribute("type", "click")
                        fb:SetAttribute("type1", "click")
                        fb:SetAttribute("clickbutton", _G["StanceButton" .. i])
                    end
                    fb:Show()
                end
            else
                if not InCombatLockdown() then fb:Hide() end
            end
        end
    end

    -- 2) 2줄 24칸 세로 전용 스킬바 동기화 (하이브리드: 커스텀 지정 칸은 세로 전용, 미지정 칸은 PC 액션바 연동)
    local page = CurrentPage()
    local pCustom = charDb and charDb.portraitCustomSlots
    for idx = 1, 24 do
        local ab = portraitActionButtons[idx]
        if ab then
            local custom = pCustom and pCustom[idx]
            if custom and custom.kind then
                if not InCombatLockdown() then
                    if custom.kind == "spell" then
                        ab:SetAttribute("type", "spell")
                        ab:SetAttribute("spell", custom.name)
                    elseif custom.kind == "item" then
                        ab:SetAttribute("type", "item")
                        ab:SetAttribute("item", custom.name)
                    elseif custom.kind == "macro" then
                        ab:SetAttribute("type", "macro")
                        ab:SetAttribute("macro", custom.name)
                    end
                end
                local tex = custom.icon
                if not tex and custom.kind == "spell" and GetSpellTexture then
                    tex = GetSpellTexture(custom.name)
                elseif not tex and custom.kind == "item" and GetItemIcon then
                    tex = GetItemIcon(custom.id or custom.name)
                elseif not tex and custom.kind == "macro" and GetMacroInfo then
                    local _, mTex = GetMacroInfo(custom.name)
                    tex = mTex
                end
                if tex then
                    ab.icon:SetTexture(tex)
                    ab.icon:SetVertexColor(1, 1, 1)
                    ab.icon:Show()
                else
                    ab.icon:Hide()
                end
                if ab.count then
                    if custom.kind == "item" and GetItemCount then
                        local cnt = GetItemCount(custom.id or custom.name) or 0
                        ab.count:SetText(cnt > 1 and tostring(cnt) or "")
                    else
                        ab.count:SetText("")
                    end
                end
                if ab.cooldown then
                    if custom.kind == "spell" then
                        ApplySpellCooldown(ab.cooldown, custom.name)
                    elseif custom.kind == "item" and custom.id and GetItemCooldown then
                        ApplyCooldown(ab.cooldown, PlainCooldownInfo(GetItemCooldown(custom.id)))
                    else
                        ApplyCooldown(ab.cooldown, nil)
                    end
                end
            else
                local slotId = (idx <= 12) and ResolveActionSlot(idx) or (60 + (idx - 12))
                if not InCombatLockdown() then
                    ab:SetAttribute("type", "action")
                    ab:SetAttribute("action", slotId)
                end
                local tex = GetActionTexture and GetActionTexture(slotId)
                if tex then
                    ab.icon:SetTexture(tex)
                    ab.icon:Show()
                    local usable, notEnoughMana = true, false
                    if IsUsableAction then
                        usable, notEnoughMana = IsUsableAction(slotId)
                    end
                    if notEnoughMana then
                        ab.icon:SetVertexColor(0.45, 0.55, 1.0)
                    elseif usable then
                        ab.icon:SetVertexColor(1, 1, 1)
                    else
                        ab.icon:SetVertexColor(0.42, 0.42, 0.42)
                    end
                else
                    ab.icon:Hide()
                end
                if ab.count then
                    SetActionCountText(ab.count, slotId)
                end
                if ab.cooldown then
                    ApplyActionCooldown(ab.cooldown, slotId)
                end
            end
        end
    end
end

local function EnsurePortraitBottomDock()
    if portraitDockFrame then return portraitDockFrame end
    -- 통합 세로 하단 도크 (아래→위): 스킬 1줄(4~46) + 스킬 2줄(49~91) + 변신/메뉴 줄(95~127) + [터치모드 전용 보조바 슬롯(130~158)]
    local dock = CreateFrame("Frame", "GenshinPortraitDock", UIParent)
    dock:SetHeight(pcMode and 132 or 160)
    dock:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 4, 4)
    dock:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -4, 4)
    dock:SetFrameStrata("HIGH")
    dock:SetFrameLevel(30)
    -- 도크 배경·버튼 사이 틈새 클릭이 아래 숨겨진 블리자드 바(지도/퀘스트 마이크로 버튼 등)로 통과되지 않도록 차단
    dock:EnableMouse(true)

    local dockBg = dock:CreateTexture(nil, "BACKGROUND")
    dockBg:SetAllPoints(dock)
    dockBg:SetColorTexture(0.04, 0.06, 0.11, 0.88)

    local topLine = dock:CreateTexture(nil, "BORDER")
    topLine:SetPoint("TOPLEFT", dock, "TOPLEFT", 0, 0)
    topLine:SetPoint("BOTTOMRIGHT", dock, "TOPRIGHT", 0, -2)
    topLine:SetColorTexture(0.85, 0.70, 0.35, 0.85)

    -- 하단 2줄 커스텀 스킬바 (각 12칸, 42x42로 세로 폭 꽉 차게 확대)
    -- 1~12: 메인 액션바(드루이드 변신 폼 자동 연동, 맨 아래 y=4), 13~24: 하단 좌측바(61~72, y=49)
    local btnSize = 42
    local gap = 3
    local rowWidth = 12 * btnSize + 11 * gap
    local startX = -rowWidth / 2 + btnSize / 2
    for idx = 1, 24 do
        local isRow2 = idx > 12
        local col = isRow2 and (idx - 12) or idx
        local xOff = startX + (col - 1) * (btnSize + gap)
        local yOff = isRow2 and 49 or 4

        local ab = CreateFrame("Button", "GenshinPortraitActionBtn" .. idx, dock, "SecureActionButtonTemplate")
        ab:SetSize(btnSize, btnSize)
        ab:SetPoint("BOTTOM", dock, "BOTTOM", xOff, yOff)
        ab:RegisterForClicks("AnyDown", "AnyUp")

        local slotBg = ab:CreateTexture(nil, "BACKGROUND")
        slotBg:SetAllPoints(ab)
        slotBg:SetColorTexture(0.10, 0.13, 0.20, 0.92)

        local tex = ab:CreateTexture(nil, "ARTWORK")
        tex:SetPoint("TOPLEFT", ab, "TOPLEFT", 2, -2)
        tex:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -2, 2)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        tex:Hide()
        ab.icon = tex

        local cd = CreateFrame("Cooldown", nil, ab, "CooldownFrameTemplate")
        cd:SetAllPoints(tex)
        ab.cooldown = cd

        local cnt = ab:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        cnt:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -2, 2)
        ab.count = cnt

        -- 하이브리드 드래그 앤 드롭: 마법책/가방/매크로에서 끌어다 놓으면 이 칸만 세로 전용으로 저장 (PC 액션바 무영향)
        local slotIdx = idx
        local function AcceptCursorDrop()
            if InCombatLockdown() or not GetCursorInfo or not charDb then return false end
            local kind, a, b, c = GetCursorInfo()
            if not kind then return false end
            charDb.portraitCustomSlots = charDb.portraitCustomSlots or {}
            if kind == "spell" then
                local spellId = c or a
                local sName, sIcon = ResolveSpellNameAndIcon(spellId)
                if not sName and GetSpellBookItemName and b then
                    sName = GetSpellBookItemName(a, b)
                    sIcon = GetSpellBookItemTexture and GetSpellBookItemTexture(a, b)
                end
                if sName then
                    charDb.portraitCustomSlots[slotIdx] = { kind = "spell", name = sName, id = spellId, icon = sIcon }
                    if ClearCursor then ClearCursor() end
                    UpdatePortraitBottomDock()
                    print(string.format("|cff38bdf8[GenshinTouchBar]|r 세로 %d번 칸에 [%s] 저장됨 (PC 바 유지)", slotIdx, sName))
                    return true
                end
            elseif kind == "item" then
                local itemId = a
                local iName, _, _, _, _, _, _, _, _, iIcon
                if itemId and GetItemInfo then
                    iName, _, _, _, _, _, _, _, _, iIcon = GetItemInfo(itemId)
                end
                if not iName and b then iName = b end
                if iName then
                    charDb.portraitCustomSlots[slotIdx] = { kind = "item", name = iName, id = itemId, icon = iIcon or (GetItemIcon and GetItemIcon(itemId)) }
                    if ClearCursor then ClearCursor() end
                    UpdatePortraitBottomDock()
                    print(string.format("|cff38bdf8[GenshinTouchBar]|r 세로 %d번 칸에 [%s] 저장됨 (PC 바 유지)", slotIdx, iName))
                    return true
                end
            elseif kind == "macro" then
                local mName, mIcon = GetMacroInfo and GetMacroInfo(a)
                if mName then
                    charDb.portraitCustomSlots[slotIdx] = { kind = "macro", name = mName, icon = mIcon }
                    if ClearCursor then ClearCursor() end
                    UpdatePortraitBottomDock()
                    print(string.format("|cff38bdf8[GenshinTouchBar]|r 세로 %d번 칸에 매크로 [%s] 저장됨", slotIdx, mName))
                    return true
                end
            end
            return false
        end
        ab:SetScript("OnReceiveDrag", AcceptCursorDrop)
        ab:SetScript("PreClick", function(_, mouseBtn)
            if AcceptCursorDrop() then return end
            if mouseBtn == "RightButton" and IsShiftKeyDown and IsShiftKeyDown() and not InCombatLockdown() and charDb and charDb.portraitCustomSlots then
                if charDb.portraitCustomSlots[slotIdx] then
                    charDb.portraitCustomSlots[slotIdx] = nil
                    UpdatePortraitBottomDock()
                    print(string.format("|cff38bdf8[GenshinTouchBar]|r 세로 %d번 칸 초기화 (PC 액션바 기본 연동 복원)", slotIdx))
                end
            end
        end)

        portraitActionButtons[idx] = ab
    end

    -- 스킬바 바로 위(y=95): 좌측 변신/태세 4칸 (32x32) + 우측 핵심 메뉴 5칸 (가방·캐릭·스킬·지도·메뉴)
    for i = 1, 4 do
        local fb = CreateFrame("Button", "GenshinPortraitFormBtn" .. i, dock, "SecureActionButtonTemplate")
        fb:SetSize(32, 32)
        fb:SetPoint("BOTTOMLEFT", dock, "BOTTOMLEFT", 8 + (i - 1) * 36, 95)
        fb:RegisterForClicks("AnyDown", "AnyUp")

        local bg = fb:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(fb)
        bg:SetColorTexture(0.12, 0.16, 0.24, 0.95)

        local tex = fb:CreateTexture(nil, "ARTWORK")
        tex:SetPoint("TOPLEFT", fb, "TOPLEFT", 2, -2)
        tex:SetPoint("BOTTOMRIGHT", fb, "BOTTOMRIGHT", -2, 2)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        fb.icon = tex

        local activeBorder = fb:CreateTexture(nil, "OVERLAY")
        activeBorder:SetAllPoints(fb)
        activeBorder:SetColorTexture(0.22, 0.74, 0.97, 0.45)
        activeBorder:Hide()
        fb.activeBorder = activeBorder

        fb:Hide()
        portraitFormButtons[i] = fb
    end

    -- 스킬바 위 우측: 모바일 MMORPG 5개 핵심 메뉴 (가방 · 캐릭 · 스킬 · 퀘스트 · 메뉴)
    -- 스킬/퀘스트는 WoW 1.60 보호 UI 호환을 위해 SecureActionButtonTemplate으로 블리자드 마이크로 버튼을 직접 클릭한다.
    local sysButtons = {
        { label = "메뉴", fn = function()
            if ToggleGameMenu then ToggleGameMenu() end
            FitPanelToPortrait(_G["GameMenuFrame"])
        end },
        { label = "지도", fn = function()
            if ToggleWorldMap then ToggleWorldMap() end
            FitPanelToPortrait(_G["WorldMapFrame"])
        end },
        { label = "스킬", secureMacro = "/click PlayerSpellsMicroButton\n/click SpellbookMicroButton", postFn = function()
            FitPanelToPortrait(_G["PlayerSpellsFrame"])
            FitPanelToPortrait(_G["SpellBookFrame"])
        end },
        { label = "캐릭", fn = function()
            if ToggleCharacter then ToggleCharacter("PaperDollFrame") end
            FitPanelToPortrait(_G["CharacterFrame"])
        end },
        { label = "가방", fn = function()
            if ToggleAllBags then ToggleAllBags() elseif OpenAllBags then OpenAllBags() end
        end },
    }
    for idx, item in ipairs(sysButtons) do
        local tmpl = item.secureMacro and "UIPanelButtonTemplate, SecureActionButtonTemplate" or "UIPanelButtonTemplate"
        local sb = CreateFrame("Button", "GenshinPortraitSysBtn" .. idx, dock, tmpl)
        sb:SetSize(52, 28)
        sb:SetPoint("BOTTOMRIGHT", dock, "BOTTOMRIGHT", -8 - (idx - 1) * 56, 97)
        sb:SetText(item.label)
        if item.secureMacro then
            sb:RegisterForClicks("AnyDown", "AnyUp")
            sb:SetAttribute("type", "macro")
            sb:SetAttribute("type1", "macro")
            sb:SetAttribute("macrotext", item.secureMacro)
            sb:SetAttribute("macrotext1", item.secureMacro)
            if item.postFn then
                sb:SetScript("PostClick", item.postFn)
            end
        else
            sb:SetScript("OnClick", item.fn)
        end
    end

    dock:Hide()
    portraitDockFrame = dock
    return dock
end

-- 세로 풀스크린 전용 HUD 배치 (가로 모드에서는 절대 호출하지 않아 기존 배치 100% 유지)
-- 주의: MainMenuBar / MultiBarBottomLeft 등 보호 프레임은 절대 Show/Hide/SetScale 하지 않음.
-- Landscape: the player's frame just left of the character at the screen's middle, the target's just right.
-- Placed every time, as portrait moves both to the screen's edges and the game keeps a user-placed position.
local function PlaceLandscapeUnitFrames()
    if InCombatLockdown() then return end
    for _, f in ipairs({
        { _G["PlayerFrame"], "RIGHT", -110 },
        { _G["TargetFrame"], "LEFT", 110 },
    }) do
        local frame, point, x = f[1], f[2], f[3]
        if frame and frame.ClearAllPoints then
            if frame.SetScale then pcall(frame.SetScale, frame, 1.0) end
            if frame.SetUserPlaced then pcall(frame.SetUserPlaced, frame, true) end
            pcall(frame.ClearAllPoints, frame)
            pcall(frame.SetPoint, frame, point, UIParent, "CENTER", x, 20)
        end
    end
end

-- Polestar's guide arrow a little above the character at the screen's middle, in both orientations.
-- Polestar re-applies its saved spot (nav.arrowPos) and scale (nav.arrowScale) on every settings
-- change, so the spot is written there too; portrait's smaller arrow must not carry into landscape.
local NAV_ARROW_Y = { landscape = 150, portrait = 200 }
local function PlaceNavArrow()
    if InCombatLockdown() then return end
    local navArrow = _G["PolestarNavArrow"]
    if not (navArrow and navArrow.ClearAllPoints) then return end
    local portrait = IsPortraitMode()
    local y = portrait and NAV_ARROW_Y.portrait or NAV_ARROW_Y.landscape
    local scale = 0.74
    local P = _G["Polestar"]
    if type(P) == "table" and type(P.Get) == "function" and type(P.Set) == "function" then
        local pos = P.Get("nav.arrowPos")
        if type(pos) ~= "table" or pos.point ~= "CENTER" or pos.relPoint ~= "CENTER" or pos.x ~= 0 or pos.y ~= y then
            pcall(P.Set, "nav.arrowPos", { point = "CENTER", relPoint = "CENTER", x = 0, y = y })
        end
        if not portrait then scale = tonumber(P.Get("nav.arrowScale")) or 1 end
    elseif not portrait then
        scale = 1
    end
    if navArrow.SetScale then pcall(navArrow.SetScale, navArrow, scale) end
    pcall(navArrow.ClearAllPoints, navArrow)
    pcall(navArrow.SetPoint, navArrow, "CENTER", UIParent, "CENTER", 0, y)
end

local function ApplyPortraitHudLayout()
    if not IsPortraitMode() then
        pcall(PlaceLandscapeUnitFrames)
        pcall(PlaceNavArrow)
        if portraitDockFrame then portraitDockFrame:Hide() end
        -- 가로 모드 복귀 시 OpenMap 원래 크기·위치 복원
        local om = GetOpenMapSettings()
        if om and db and db.portraitOpenMapBackup then
            om.windowScale = db.portraitOpenMapBackup.windowScale or 1
            om.window = db.portraitOpenMapBackup.window or false
            db.portraitOpenMapBackup = nil
        end
        return
    end
    if InCombatLockdown() then return end

    pcall(EnsurePortraitBottomDock)
    pcall(UpdatePortraitBottomDock)
    pcall(EnsurePortraitPanelHooks)
    pcall(HookMapOpenDiagnostics)

    local minimap = _G["MinimapCluster"]
    if minimap and minimap.ClearAllPoints then
        if minimap.SetScale then pcall(minimap.SetScale, minimap, 0.66) end
        pcall(minimap.ClearAllPoints, minimap)
        -- 우측 최상단 버프창(-8) + 드랍박스 칩(-56) 바로 아래에 원형 미니맵만 깔끔하게 배치
        pcall(minimap.SetPoint, minimap, "TOPRIGHT", UIParent, "TOPRIGHT", -4, -118)
    end
    -- 미니맵 상단 구역명/나침반/시계 장식 제거 (깔끔한 원형 지도만 유지)
    for _, mmDeco in ipairs({
        "MinimapBorderTop",
        "MinimapZoneTextButton",
        "MinimapNorthTag",
        "MiniMapWorldMapButton",
        "GameTimeFrame",
        "MinimapToggleButton",
    }) do
        local d = _G[mmDeco]
        if d and d.SetAlpha then pcall(d.SetAlpha, d, 0) end
    end

    pcall(PositionPortraitBuffs)
    if not buffAnchorHooked and hooksecurefunc and _G["BuffFrame_UpdateAllBuffAnchors"] then
        buffAnchorHooked = true
        hooksecurefunc("BuffFrame_UpdateAllBuffAnchors", PositionPortraitBuffs)
    end

    pcall(PlaceNavArrow)

    -- 플레이어·대상 스테이터스바를 캐릭터 양옆 중앙 높이로 이동
    local playerFrame = _G["PlayerFrame"]
    if playerFrame and playerFrame.ClearAllPoints then
        if playerFrame.SetScale then pcall(playerFrame.SetScale, playerFrame, 0.78) end
        if playerFrame.SetUserPlaced then pcall(playerFrame.SetUserPlaced, playerFrame, true) end
        pcall(playerFrame.ClearAllPoints, playerFrame)
        pcall(playerFrame.SetPoint, playerFrame, "LEFT", UIParent, "LEFT", 4, -50)
    end

    local targetFrame = _G["TargetFrame"]
    if targetFrame and targetFrame.ClearAllPoints then
        if targetFrame.SetScale then pcall(targetFrame.SetScale, targetFrame, 0.78) end
        if targetFrame.SetUserPlaced then pcall(targetFrame.SetUserPlaced, targetFrame, true) end
        pcall(targetFrame.ClearAllPoints, targetFrame)
        pcall(targetFrame.SetPoint, targetFrame, "RIGHT", UIParent, "RIGHT", -4, -50)
    end

    pcall(UpdateDruidManaBar)

    -- 채팅창: 폴스타 가이드 바로 아래에 폴스타와 동일한 가로 폭으로 배치
    local chat1 = _G["ChatFrame1"]
    local polestar = _G["PolestarGuideFrame"]
    if chat1 and chat1.ClearAllPoints then
        if chat1.SetUserPlaced then pcall(chat1.SetUserPlaced, chat1, true) end
        local psScale = db[ModeKey("polestarScale")] or 0.70
        local chatW = 195
        if polestar and polestar.GetWidth and (polestar:GetWidth() or 0) > 50 then
            chatW = math.floor(polestar:GetWidth() * psScale + 0.5)
        end
        if chat1.SetSize then pcall(chat1.SetSize, chat1, chatW, 110) end
        -- 세로 모드에서 투명한 채팅창 영역이 마우스 우클릭 카메라 회전을 가로채지 않도록 마우스 통과 처리
        if chat1.EnableMouse then pcall(chat1.EnableMouse, chat1, false) end
        pcall(chat1.ClearAllPoints, chat1)
        if polestar and polestar.IsShown and polestar:IsShown() then
            pcall(chat1.SetPoint, chat1, "TOPLEFT", polestar, "BOTTOMLEFT", 0, -24)
        else
            pcall(chat1.SetPoint, chat1, "TOPLEFT", UIParent, "TOPLEFT", 6, -340)
        end
    end
end

-- Questie DB 초기화가 로그인 후 5~15초 뒤에 끝나며 Questie_BaseFrame이 늦게 생성되므로
-- 초기 24초간 2초 간격으로 감시해 생성되는 즉시 완벽하게 비활성화한다.
local function StartQuestieSuppressionWatcher()
    if questWatcherTicker and questWatcherTicker.Cancel then
        questWatcherTicker:Cancel()
    end
    if not (C_Timer and C_Timer.NewTicker) then return end
    local ticks = 0
    questWatcherTicker = C_Timer.NewTicker(2.0, function(ticker)
        ticks = ticks + 1
        ApplyQuestAndPolestarLayout()
        ApplyPortraitHudLayout()
        local qbf = _G["Questie_BaseFrame"]
        if (qbf and not qbf:IsShown() and hookedQuestFrames[qbf]) or ticks >= 12 then
            ticker:Cancel()
            questWatcherTicker = nil
        end
    end)
end

local function ApplyDefaultBarVisibility()
    -- MainMenuBar / MultiBarBottomLeft 등은 블리자드 보안(Protected) 프레임이므로
    -- 애드온에서 Show()/Hide()/SetScale()을 직접 호출하면 전투 진입 시 Taint로 하단 바가 사라진다.
    -- 순수 장식 텍스처(그리핀)만 투명 처리해 Taint를 0%로 유지한다.
    for _, capName in ipairs({ "MainMenuBarLeftEndCap", "MainMenuBarRightEndCap" }) do
        local cap = _G[capName]
        if cap and cap.SetAlpha then pcall(cap.SetAlpha, cap, 0) end
    end
    -- 세로 모드에서는 1024px 가로형 블리자드 하단 바가 화면을 넘치므로 SetAlpha(0)으로만 투명 처리하고
    -- 커스텀 세로 하단 도크(GenshinPortraitDock)를 사용한다. 가로 모드에서는 alpha=1로 100% 복원한다.
    local barAlpha = IsPortraitMode() and 0 or 1
    for _, barName in ipairs({
        "MainMenuBar",
        "MainMenuBarArtFrame",
        "MainMenuBarArtFrameBackground",
        "MainMenuExpBar",
        "ReputationWatchBar",
        "StatusTrackingBarManager",
        "MainStatusTrackingBarContainer",
        "MultiBarBottomLeft",
        "MultiBarBottomRight",
        "MultiBarRight",
        "MultiBarLeft",
        "StanceBar",
        "StanceBarFrame",
        "MicroButtonAndBagsBar",
        "MainMenuBarBackpackButton",
        "CharacterBag0Slot",
        "CharacterBag1Slot",
        "CharacterBag2Slot",
        "CharacterBag3Slot",
        "KeyRingButton",
        "QuickJoinToastButton",
    }) do
        local bar = _G[barName]
        if bar and bar.SetAlpha then pcall(bar.SetAlpha, bar, barAlpha) end
    end
    -- 우측 추가 바는 하단 도크가 덮지 않아 투명 상태로도 탭을 받아 스킬/아이템이 몰래 사용된다.
    -- 세로 모드에서는 마우스를 끄고 가로 모드에서 복원한다 (보호 프레임이라 전투 중에는 전투 후로 미룬다).
    local sideBarMouse = not IsPortraitMode()
    if InCombatLockdown() then pendingLayout = true end
    for i = 1, 12 do
        local ab = _G["ActionButton" .. i]
        if ab and ab.SetAlpha then pcall(ab.SetAlpha, ab, barAlpha) end
        for _, prefix in ipairs({ "MultiBarRightButton", "MultiBarLeftButton" }) do
            local sb = _G[prefix .. i]
            if sb and sb.SetAlpha then pcall(sb.SetAlpha, sb, barAlpha) end
            if sb and sb.EnableMouse and not InCombatLockdown() then pcall(sb.EnableMouse, sb, sideBarMouse) end
        end
    end
    for i = 1, 6 do
        local sb = _G["StanceButton" .. i]
        if sb and sb.SetAlpha then pcall(sb.SetAlpha, sb, barAlpha) end
    end
end

-- Android 오버레이가 1:1 자동 맞춤할 수 있도록 각 버튼의 정규화 화면 비율 좌표(0.0~1.0)를 기록한다.
-- 형식: "<index>:<centerX_from_left_ratio>,<centerY_from_bottom_ratio>,<diameter_over_screenH>"
-- The game turns between portrait and landscape while running, so each keeps its own copy
-- (landscapeSync / portraitSync) and the overlay reads the one for the way the phone faces.
local function UpdateNormalizedSync()
    if not db then return end
    local uiW = UIParent:GetWidth() or 0
    local uiH = UIParent:GetHeight() or 0
    local uiScale = UIParent:GetEffectiveScale() or 1
    if uiW <= 0 or uiH <= 0 or uiScale <= 0 then return end
    local screenW = uiW * uiScale
    local screenH = uiH * uiScale

    local sync = {}
    local activeCount = ActiveSlotCount()
    for i = 1, activeCount do
        local btn = buttons[i]
        if btn then
            local cx, cy = btn:GetCenter()
            local bw = btn:GetWidth() or 0
            local bScale = btn:GetEffectiveScale() or uiScale
            if cx and cy and bw > 0 then
                local nx = (cx * bScale) / screenW
                local ny = (cy * bScale) / screenH
                local nd = (bw * bScale) / screenH
                sync[i] = string.format("%d:%.5f,%.5f,%.5f", i, nx, ny, nd)
            end
        end
    end
    if IsPortraitMode() then
        db.portraitSync = sync
    else
        db.landscapeSync = sync
    end
    db.sync = nil
end

local function SetCVarIfChanged(name, value)
    if not SetCVar then return end
    local strVal = tostring(value)
    local cur = GetCVar and GetCVar(name)
    if cur == strVal then return end
    pcall(SetCVar, name, strVal)
end

-- 그래픽 CVar(RenderScale/shadowMode 등)는 호출할 때마다 화면이 깜빡이며 재초기화되므로
-- 값이 실제로 다를 때만, 그리고 로그인 1회 또는 '적용·저장' 버튼을 눌렀을 때만 실행한다.
local function ApplyGameplayAndGraphicsCVars()
    if not SetCVar or not db then return end
    SetCVarIfChanged("SoftTargetInteract", "3")
    SetCVarIfChanged("InputDeviceInterfaceStyle", "0")
    SetCVarIfChanged("GamePadEnable", "1")
    SetCVarIfChanged("GamePadCursorAutoEnable", "0")
    SetCVarIfChanged("GamePadCursorCentering", "0")
    SetCVarIfChanged("GamePadFaceMovementMaxAngle", "180")
    SetCVarIfChanged("GamePadFaceMovementMaxAngleCombat", "180")
    SetCVarIfChanged("useMaxFPS", "1")
    SetCVarIfChanged("maxFPS", tostring(db.maxFps or 45))
    SetCVarIfChanged("maxFPSBk", "15")
    SetCVarIfChanged("RenderScale", string.format("%.2f", db.renderScale or 0.85))
    SetCVarIfChanged("shadowMode", "0")
    SetCVarIfChanged("waterDetail", "0")
    SetCVarIfChanged("sunShafts", "0")
    SetCVarIfChanged("SSAOMode", "0")
end

local function ApplyModeUiScale()
    if not db then return end
    local uiKey = ModeKey(pcMode and "pcUiScale" or "mobileUiScale")
    local fallback = IsPortraitMode() and 0.64 or (pcMode and 0.95 or 0.75)
    local targetScale = db[uiKey] or fallback
    SetCVarIfChanged("useUiScale", "1")
    SetCVarIfChanged("uiScale", string.format("%.2f", targetScale))
end

local function SetPcMode(enabled)
    pcMode = enabled == true
    for i = 1, MAX_SLOTS do
        local btn = buttons[i]
        if btn then
            if pcMode then
                btn:SetAlpha(0)
                btn:EnableMouse(false)
                if dragOverlays[i] then dragOverlays[i]:Hide() end
            else
                btn:SetAlpha(1)
                btn:EnableMouse(true)
            end
        end
    end
    ApplyModeUiScale()
    if UpdatePortraitBottomDock then UpdatePortraitBottomDock() end
    if configFrame and configFrame:IsShown() and configFrame.RefreshLabels then
        configFrame:RefreshLabels()
    end
end

local function ApplyLayoutAndBindings()
    if InCombatLockdown() then
        pendingLayout = true
        return
    end
    pendingLayout = false

    ClearOverrideBindings(bindingOwner)

    local activeCount = ActiveSlotCount()
    local curMainSize = db[ModeKey("mainSize")]
    local curSubSize = db[ModeKey("subSize")]
    local curScale = db[ModeKey("scale")]
    local curPositions = db[ModeKey("positions")]
    for i, spec in ipairs(SLOTS) do
        local btn = buttons[i]
        local size = spec.isMain and curMainSize or curSubSize
        local p = curPositions[i]
        btn:SetScale(curScale)
        btn:SetSize(size, size)
        btn:ClearAllPoints()
        btn:SetPoint("CENTER", UIParent, "BOTTOMRIGHT", p.x, p.y)

        if i <= activeCount then
            btn:Show()
            RebuildButtonSecureAction(btn)
            -- Android 오버레이 전용 키(1~6: F7~F12, 7~12: HOME/END/PAGEUP/PAGEDOWN/DELETE/NUMPADMULTIPLY)
            -- Slot 1's key belongs to the interact switch when there is one
            if not (i == 1 and interactSwitch) then
                SetOverrideBindingClick(bindingOwner, true, spec.key, btn:GetName(), "LeftButton")
            end
            if dragOverlays[i] then
                if unlocked then dragOverlays[i]:Show() else dragOverlays[i]:Hide() end
            end
        else
            btn:Hide()
            if dragOverlays[i] then dragOverlays[i]:Hide() end
        end
    end

    for i, spec in ipairs(PAD_SLOTS) do
        local pbtn = padButtons[i]
        if pbtn then
            RebuildPadButtonSecureAction(pbtn)
            SetOverrideBindingClick(bindingOwner, true, spec.key, pbtn:GetName(), "LeftButton")
        end
    end

    SetOverrideBinding(bindingOwner, false, "F", "INTERACTTARGET")
    SetOverrideBinding(bindingOwner, false, "F6", "TOGGLEAUTORUN")
    if configToggleBtn then
        SetOverrideBindingClick(bindingOwner, true, "INSERT", configToggleBtn:GetName(), "LeftButton")
    end
    if pcOnTriggerBtn then
        SetOverrideBindingClick(bindingOwner, true, "NUMPADPLUS", pcOnTriggerBtn:GetName(), "LeftButton")
    end
    if pcOffTriggerBtn then
        SetOverrideBindingClick(bindingOwner, true, "NUMPADMINUS", pcOffTriggerBtn:GetName(), "LeftButton")
    end
    if chatOpenTriggerBtn then
        SetOverrideBindingClick(bindingOwner, true, "NUMPADDIVIDE", chatOpenTriggerBtn:GetName(), "LeftButton")
    end
    if rotateTriggerBtn then
        SetOverrideBindingClick(bindingOwner, true, "CTRL-NUMPADDIVIDE", rotateTriggerBtn:GetName(), "LeftButton")
    end
    if mouselookStopBtn then
        SetOverrideBindingClick(bindingOwner, true, "CTRL-NUMPADMULTIPLY", mouselookStopBtn:GetName(), "LeftButton")
    end
    if saveTriggerBtn then
        SetOverrideBindingClick(bindingOwner, true, "CTRL-NUMPADPLUS", saveTriggerBtn:GetName(), "LeftButton")
    end

    ApplyDefaultBarVisibility()
    ApplyQuestAndPolestarLayout()
    ApplyPortraitHudLayout()
    UpdateAllVisuals()
    UpdateNormalizedSync()
end

-- 현재 캐릭터가 배운 액티브 스킬 목록을 마법책에서 스캔 (C_SpellBook 신버전 + 구버전 폴백)
local function CollectKnownActiveSpells()
    local list = {}
    local seen = {}

    local function AddSpell(name, spellId, tex)
        if not name or not tex then return end
        local existing = seen[name]
        if existing then
            existing.spellId = spellId
            existing.texture = tex
        else
            local item = { name = name, spellId = spellId, texture = tex }
            seen[name] = item
            table.insert(list, item)
        end
    end

    -- 1) 최신 WoW / WoW Forever (C_SpellBook API)
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        local spellEnum = (Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell) or 1
        local numLines = C_SpellBook.GetNumSpellBookSkillLines() or 0
        for line = 1, numLines do
            local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if info and info.itemIndexOffset and info.numSpellBookItems then
                for s = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                    local itemInfo = C_SpellBook.GetSpellBookItemInfo and C_SpellBook.GetSpellBookItemInfo(s, bank)
                    if itemInfo and itemInfo.itemType == spellEnum and not itemInfo.isPassive then
                        local name = itemInfo.name
                            or (C_SpellBook.GetSpellBookItemName and C_SpellBook.GetSpellBookItemName(s, bank))
                        local spellId = itemInfo.spellID or itemInfo.actionID
                        local tex = (C_SpellBook.GetSpellBookItemTexture and C_SpellBook.GetSpellBookItemTexture(s, bank))
                            or (spellId and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spellId))
                        AddSpell(name, spellId, tex)
                    end
                end
            end
        end
        if #list > 0 then
            return list
        end
    end

    -- 2) 구버전 Classic API 폴백
    local numTabs = (GetNumSpellTabs and GetNumSpellTabs()) or 0
    for tab = 1, numTabs do
        local _, _, offset, numSlots = GetSpellTabInfo(tab)
        if offset and numSlots then
            for s = offset + 1, offset + numSlots do
                local sType, spellId = GetSpellBookItemInfo(s, "spell")
                if sType == "SPELL" then
                    local isPassive = IsPassiveSpell and IsPassiveSpell(s, "spell")
                    if not isPassive then
                        local name = GetSpellBookItemName and GetSpellBookItemName(s, "spell")
                        local tex = GetSpellBookItemTexture and GetSpellBookItemTexture(s, "spell")
                        AddSpell(name, spellId, tex)
                    end
                end
            end
        end
    end
    return list
end

-- 드래그 없이 탭 2번(슬롯 선택 -> 스킬 탭)으로 모바일/패드 전용 스킬을 등록하는 인게임 피커
local function OpenSkillPicker(initialMode)
    if InCombatLockdown() then
        print("|cff38bdf8[GenshinTouchBar]|r 전투 중에는 스킬 변경창을 열 수 없습니다.")
        return
    end
    if configFrame and configFrame:IsShown() then
        SetUnlocked(false)
        configFrame:Hide()
    end

    if not pickerFrame then
        local pf = CreateFrame("Frame", "GenshinTouchBarPickerFrame", UIParent, "BackdropTemplate")
        pf:SetSize(440, 404)
        pf:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        pf:SetFrameStrata("DIALOG")
        pf:SetMovable(true)
        pf:EnableMouse(true)
        pf:RegisterForDrag("LeftButton")
        pf:SetScript("OnDragStart", pf.StartMoving)
        pf:SetScript("OnDragStop", pf.StopMovingOrSizing)
        if pf.SetBackdrop then
            pf:SetBackdrop({
                bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                tile = true, tileSize = 16, edgeSize = 16,
                insets = { left = 4, right = 4, top = 4, bottom = 4 },
            })
        else
            local bg = pf:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(pf)
            bg:SetColorTexture(0.05, 0.08, 0.14, 0.94)
        end

        pf.selectedSlot = 1
        pf.mode = "radial"

        local title = pf:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", pf, "TOPLEFT", 16, -12)
        pf.title = title

        local hint = pf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hint:SetPoint("TOPRIGHT", pf, "TOPRIGHT", -16, -15)
        hint:SetText("슬롯 선택 → 아래 스킬 탭")

        -- 모드 전환 탭: 터치 부채꼴 (1~12) vs 패드 전용 숨김 슬롯 (P1~P12)
        local radialTabBtn = CreateFrame("Button", "GenshinTouchBarPickerRadialTab", pf, "UIPanelButtonTemplate")
        radialTabBtn:SetSize(198, 24)
        radialTabBtn:SetPoint("TOPLEFT", pf, "TOPLEFT", 18, -36)
        radialTabBtn:SetScript("OnClick", function()
            pf.mode = "radial"
            pf.selectedSlot = 1
            pf:RefreshSlots()
        end)
        pf.radialTabBtn = radialTabBtn

        local padTabBtn = CreateFrame("Button", "GenshinTouchBarPickerPadTab", pf, "UIPanelButtonTemplate")
        padTabBtn:SetSize(198, 24)
        padTabBtn:SetPoint("TOPRIGHT", pf, "TOPRIGHT", -16, -36)
        padTabBtn:SetScript("OnClick", function()
            pf.mode = "pad"
            pf.selectedSlot = 1
            pf:RefreshSlots()
        end)
        pf.padTabBtn = padTabBtn

        -- 상단 1~12번 슬롯 선택 버튼 (1~6: 1줄, 7~12: 2줄 - 추가 칸 또는 패드 모드에서 표시)
        pf.slotBtns = {}
        for i = 1, MAX_SLOTS do
            local sb = CreateFrame("Button", nil, pf)
            sb:SetSize(46, 46)
            local row = math.floor((i - 1) / 6)
            local col = (i - 1) % 6
            sb:SetPoint("TOPLEFT", pf, "TOPLEFT", 18 + col * 56, -68 - row * 52)

            local bg = sb:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(sb)
            bg:SetColorTexture(0.08, 0.12, 0.20, 0.9)

            local ic = sb:CreateTexture(nil, "ARTWORK")
            ic:SetPoint("TOPLEFT", sb, "TOPLEFT", 3, -3)
            ic:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", -3, 3)
            ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            sb.icon = ic

            local hi = sb:CreateTexture(nil, "OVERLAY")
            hi:SetAllPoints(sb)
            hi:SetColorTexture(1.0, 0.8, 0.1, 0.35)
            hi:Hide()
            sb.highlight = hi

            local num = sb:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
            num:SetPoint("TOPLEFT", sb, "TOPLEFT", 4, -3)
            num:SetText(tostring(i))
            sb.num = num

            sb:SetScript("OnClick", function()
                pf.selectedSlot = i
                pf:RefreshSlots()
            end)
            pf.slotBtns[i] = sb
        end

        -- 현재 선택 슬롯을 기본 상태(터치 1~6: PC연동 / 터치 7~12·패드 P1~P12: 비움)로 되돌리는 버튼
        local clearSlotBtn = CreateFrame("Button", nil, pf, "UIPanelButtonTemplate")
        clearSlotBtn:SetSize(72, 36)
        clearSlotBtn:SetPoint("TOPRIGHT", pf, "TOPRIGHT", -16, -73)
        clearSlotBtn:SetText("비우기")
        clearSlotBtn:SetScript("OnClick", function()
            if InCombatLockdown() then return end
            local form = CurrentFormIndex()
            local idx = pf.selectedSlot
            if pf.mode == "pad" then
                SetPadEntry(form, idx, nil)
                RebuildPadButtonSecureAction(padButtons[idx])
            else
                SetCustomEntry(form, idx, nil)
                RebuildButtonSecureAction(buttons[idx])
                UpdateButtonVisual(buttons[idx])
            end
            pf:RefreshSlots()
        end)

        -- 중단 스크롤 스킬 그리드
        local scroll = CreateFrame("ScrollFrame", "GenshinTouchBarPickerScroll", pf, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", pf, "TOPLEFT", 16, -124)
        scroll:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -34, 48)
        pf.scroll = scroll

        local content = CreateFrame("Frame", nil, scroll)
        content:SetSize(384, 300)
        scroll:SetScrollChild(content)
        pf.scrollContent = content
        pf.spellBtns = {}

        -- 하단 닫기 / 적용·저장 (/reload) — SecureActionButtonTemplate + macrotext="/reload"로 보호 함수 차단 방지
        local saveCloseBtn = CreateFrame("Button", "GenshinTouchBarPickerReloadBtn", pf, "UIPanelButtonTemplate, SecureActionButtonTemplate")
        saveCloseBtn:SetSize(140, 28)
        saveCloseBtn:SetPoint("BOTTOMLEFT", pf, "BOTTOMLEFT", 16, 12)
        saveCloseBtn:SetText("적용·저장 (/reload)")
        saveCloseBtn:RegisterForClicks("AnyDown", "AnyUp")
        saveCloseBtn:SetAttribute("type", "macro")
        saveCloseBtn:SetAttribute("type1", "macro")
        saveCloseBtn:SetAttribute("macrotext", "/reload")
        saveCloseBtn:SetAttribute("macrotext1", "/reload")
        saveCloseBtn:SetScript("PreClick", function()
            ApplyGameplayAndGraphicsCVars()
            UpdateNormalizedSync()
        end)

        local closeBtn = CreateFrame("Button", nil, pf, "UIPanelButtonTemplate")
        closeBtn:SetSize(96, 28)
        closeBtn:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -16, 12)
        closeBtn:SetText("닫기")
        closeBtn:SetScript("OnClick", function()
            pf:Hide()
        end)

        function pf:RefreshSlots()
            local form = CurrentFormIndex()
            local isPad = (pf.mode == "pad")
            local activeCount = isPad and PAD_MAX_SLOTS or ActiveSlotCount()
            if pf.selectedSlot > activeCount then pf.selectedSlot = 1 end
            if isPad then
                pf.title:SetText(string.format("패드 전용 스킬 (폼 %d · P1~P12)", form))
                pf.radialTabBtn:SetText("터치 부채꼴")
                pf.padTabBtn:SetText("|cffffd100[패드 전용 P1~P12]|r")
            else
                pf.title:SetText(string.format("터치 부채꼴 스킬 (폼 %d · %d칸)", form, activeCount))
                pf.radialTabBtn:SetText("|cffffd100[터치 부채꼴]|r")
                pf.padTabBtn:SetText("패드 전용 P1~P12")
            end
            if pf.scroll then
                pf.scroll:ClearAllPoints()
                pf.scroll:SetPoint("TOPLEFT", pf, "TOPLEFT", 16, activeCount > 6 and -174 or -124)
                pf.scroll:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -34, 48)
            end
            for i = 1, MAX_SLOTS do
                local sb = pf.slotBtns[i]
                if i <= activeCount then
                    sb:Show()
                    if sb.num then
                        sb.num:SetText(isPad and ("P" .. i) or tostring(i))
                    end
                    local custom = isPad and GetPadEntry(form, i) or GetCustomEntry(form, i)
                    local tex = nil
                    if custom and custom.kind == "spell" then
                        local spellRef = custom.spellId or custom.value
                        tex = (C_Spell and C_Spell.GetSpellTexture and (C_Spell.GetSpellTexture(spellRef) or C_Spell.GetSpellTexture(custom.value)))
                            or (GetSpellTexture and (GetSpellTexture(spellRef) or GetSpellTexture(custom.value)))
                    elseif custom and custom.kind == "item" then
                        tex = GetItemIcon and GetItemIcon(custom.itemId or custom.value)
                    elseif custom and custom.kind == "click" then
                        tex = custom.icon or "Interface\\Icons\\INV_Misc_Gear_01"
                    elseif not isPad and i <= 6 then
                        tex = GetActionTexture(ResolveActionSlot(i))
                    end
                    sb.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
                    if i == pf.selectedSlot then
                        sb.highlight:Show()
                    else
                        sb.highlight:Hide()
                    end
                else
                    sb:Hide()
                end
            end
        end

        function pf:RefreshSpellGrid()
            local entries = {}
            -- Stand and Hit 애드온이 설치되어 있으면 원버튼(HitButton 1~4)을 피커 최상단에 표시
            if SlashCmdList and SlashCmdList["STANDANDHIT"] then
                local hitButtons = {
                    { name = "원버튼1", target = "HitButton",  icon = "Interface\\Icons\\INV_Misc_Gear_01" },
                    { name = "원버튼2", target = "HitButton2", icon = "Interface\\Icons\\Ability_Warrior_BattleShout" },
                    { name = "원버튼3", target = "HitButton3", icon = "Interface\\Icons\\Spell_Nature_StarFall" },
                    { name = "원버튼4", target = "HitButton4", icon = "Interface\\Icons\\Spell_Nature_HealingTouch" },
                }
                for _, hb in ipairs(hitButtons) do
                    table.insert(entries, { kind = "click", name = hb.name, target = hb.target, texture = hb.icon })
                end
            end
            local spells = CollectKnownActiveSpells()
            for _, sp in ipairs(spells) do
                table.insert(entries, { kind = "spell", name = sp.name, spellId = sp.spellId, texture = sp.texture })
            end

            local cols = 6
            local cellW, cellH = 62, 62
            for idx, sp in ipairs(entries) do
                local b = pf.spellBtns[idx]
                if not b then
                    b = CreateFrame("Button", nil, pf.scrollContent)
                    b:SetSize(56, 56)
                    local ic = b:CreateTexture(nil, "ARTWORK")
                    ic:SetPoint("TOP", b, "TOP", 0, -2)
                    ic:SetSize(38, 38)
                    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    b.icon = ic
                    local lb = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    lb:SetPoint("TOP", ic, "BOTTOM", 0, -2)
                    lb:SetWidth(56)
                    lb:SetMaxLines(1)
                    b.label = lb
                    pf.spellBtns[idx] = b
                end
                local col = (idx - 1) % cols
                local row = math.floor((idx - 1) / cols)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", pf.scrollContent, "TOPLEFT", col * cellW, -row * cellH)
                b.icon:SetTexture(sp.texture)
                b.label:SetText(sp.name)
                b:SetScript("OnClick", function()
                    if InCombatLockdown() then return end
                    local form = CurrentFormIndex()
                    local slotIdx = pf.selectedSlot
                    local entry
                    if sp.kind == "click" then
                        entry = { kind = "click", value = sp.target, label = sp.name, icon = sp.texture }
                    else
                        entry = { kind = "spell", value = sp.name, spellId = sp.spellId }
                    end
                    if pf.mode == "pad" then
                        SetPadEntry(form, slotIdx, entry)
                        RebuildPadButtonSecureAction(padButtons[slotIdx])
                        if pf.selectedSlot < PAD_MAX_SLOTS then
                            pf.selectedSlot = pf.selectedSlot + 1
                        end
                    else
                        SetCustomEntry(form, slotIdx, entry)
                        RebuildButtonSecureAction(buttons[slotIdx])
                        UpdateButtonVisual(buttons[slotIdx])
                        -- 다음 슬롯으로 자동 이동해 연속 세팅이 편하도록 처리
                        if pf.selectedSlot < ActiveSlotCount() then
                            pf.selectedSlot = pf.selectedSlot + 1
                        end
                    end
                    pf:RefreshSlots()
                end)
                b:Show()
            end
            for idx = #entries + 1, #pf.spellBtns do
                pf.spellBtns[idx]:Hide()
            end
            local totalRows = math.max(1, math.ceil(#entries / cols))
            pf.scrollContent:SetHeight(totalRows * cellH + 8)
        end

        pickerFrame = pf
    end

    if initialMode == "pad" or initialMode == "radial" then
        pickerFrame.mode = initialMode
        pickerFrame.selectedSlot = 1
    end
    pickerFrame:RefreshSlots()
    pickerFrame:RefreshSpellGrid()
    pickerFrame:Show()
end

local oneBtnFrame

-- 모바일 전용 초간단 원버튼(야드) 컨트롤 팝업:
-- 거대한 PC용 /snh 창 대신 핵심 옵션(처형 체력%, 마무리 버블, 면역 스킵)만 직관적으로 조절하고
-- StandAndHitDB.rules + preparedRules를 함께 저장해 /reload 즉시 자동 Prepare되게 한다.
local function BuildFeralOneButtonRules(execPct, maxCombo, skipImmune, useBarkskin, barkskinPct, useElune)
    local rules = {}
    if useBarkskin == true then
        rules[#rules + 1] = {
            spell = "나무 껍질",
            condition = "missing",
            auraSource = "tracker",
            aura = "나무 껍질",
            unit = "player",
            skipCooldown = true,
            healthConditions = {
                { unit = "player", operator = "lt", percent = barkskinPct or 60 },
            },
        }
    end
    rules[#rules + 1] = {
        spell = "갈퀴 발톱",
        condition = "missing",
        auraSource = "target",
        aura = "갈퀴 발톱",
        unit = "target",
        skipIfImmune = skipImmune == true,
    }
    rules[#rules + 1] = {
        spell = "흉포한 이빨",
        condition = "always",
        unit = "target",
        comboPoints = { operator = "ge", value = 1 },
        healthConditions = {
            { unit = "target", operator = "lt", percent = execPct },
        },
    }
    if useElune == true then
        rules[#rules + 1] = {
            spell = "엘룬의 빛",
            condition = "missing",
            auraSource = "tracker",
            aura = "엘룬의 빛",
            unit = "player",
            skipCooldown = true,
            comboPoints = { operator = "ge", value = maxCombo },
        }
    end
    rules[#rules + 1] = {
        spell = "흉포한 이빨",
        condition = "always",
        unit = "target",
        comboPoints = { operator = "ge", value = maxCombo },
    }
    rules[#rules + 1] = {
        spell = "할퀴기",
        condition = "always",
        unit = "target",
    }
    return rules
end

local function ApplyFeralRulesToStandAndHit(execPct, maxCombo, skipImmune, useBarkskin, barkskinPct, useElune)
    if type(StandAndHitDB) ~= "table" then
        StandAndHitDB = {}
    end
    local rules = BuildFeralOneButtonRules(execPct, maxCombo, skipImmune, useBarkskin, barkskinPct, useElune)
    local prepared = BuildFeralOneButtonRules(execPct, maxCombo, skipImmune, useBarkskin, barkskinPct, useElune)
    StandAndHitDB.enabled = true
    StandAndHitDB.autoPrepare = true
    StandAndHitDB.macroStartAttack = true
    StandAndHitDB.preparedMacroStartAttack = true
    StandAndHitDB.preventClipping = true
    StandAndHitDB.preparedPreventClipping = true
    StandAndHitDB.showButton = false
    StandAndHitDB.hideUIErrors = true
    StandAndHitDB.manualPrepareFailed = nil
    StandAndHitDB.preparationRequest = nil
    -- Stand and Hit compares this record with the current talents at login and asks for Prepare again when they
    -- differ, which keeps the button not ready. Without it, it records the current ones and prepares itself.
    StandAndHitDB.preparationState = nil
    StandAndHitDB.rules = rules
    StandAndHitDB.preparedRules = prepared
end

local function OpenOneButtonConfig()
    if InCombatLockdown() then
        print("|cff38bdf8[GenshinTouchBar]|r 전투 중에는 원버튼 설정창을 열 수 없습니다.")
        return
    end
    if configFrame and configFrame:IsShown() then
        SetUnlocked(false)
        configFrame:Hide()
    end

    if not oneBtnFrame then
        local of = CreateFrame("Frame", "GenshinTouchBarOneBtnFrame", UIParent, "BackdropTemplate")
        of:SetSize(316, 486)
        of:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
        of:SetFrameStrata("DIALOG")
        of:SetMovable(true)
        of:EnableMouse(true)
        of:RegisterForDrag("LeftButton")
        of:SetScript("OnDragStart", of.StartMoving)
        of:SetScript("OnDragStop", of.StopMovingOrSizing)
        if of.SetBackdrop then
            of:SetBackdrop({
                bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                tile = true, tileSize = 16, edgeSize = 16,
                insets = { left = 4, right = 4, top = 4, bottom = 4 },
            })
        else
            local bg = of:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(of)
            bg:SetColorTexture(0.05, 0.08, 0.14, 0.94)
        end

        local title = of:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", of, "TOP", 0, -14)
        title:SetText("야드 원버튼 컨트롤")

        local statusLbl = of:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        statusLbl:SetPoint("TOP", of, "TOP", 0, -38)
        of.statusLbl = statusLbl

        of.execPct = (db and db.feralExecPct) or 30
        of.maxCombo = (db and db.feralMaxCombo) or 5
        of.skipImmune = (db and db.feralSkipImmune) ~= false
        of.useBarkskin = (db and db.feralUseBarkskin) == true
        of.barkskinPct = (db and db.feralBarkskinPct) or 60
        of.useElune = (db and db.feralUseElune) == true

        local enableBtn = CreateFrame("Button", "GenshinTouchBarOneBtnToggleBtn", of, "UIPanelButtonTemplate")
        enableBtn:SetSize(280, 30)
        enableBtn:SetPoint("TOP", of, "TOP", 0, -60)
        of.enableBtn = enableBtn

        local execLbl = of:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        execLbl:SetPoint("TOPLEFT", of, "TOPLEFT", 18, -104)

        local execMinus = CreateFrame("Button", nil, of, "UIPanelButtonTemplate")
        execMinus:SetSize(44, 28)
        execMinus:SetPoint("TOPRIGHT", of, "TOPRIGHT", -66, -98)
        execMinus:SetText("-")

        local execPlus = CreateFrame("Button", nil, of, "UIPanelButtonTemplate")
        execPlus:SetSize(44, 28)
        execPlus:SetPoint("TOPRIGHT", of, "TOPRIGHT", -16, -98)
        execPlus:SetText("+")

        local comboLbl = of:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        comboLbl:SetPoint("TOPLEFT", of, "TOPLEFT", 18, -140)

        local comboMinus = CreateFrame("Button", nil, of, "UIPanelButtonTemplate")
        comboMinus:SetSize(44, 28)
        comboMinus:SetPoint("TOPRIGHT", of, "TOPRIGHT", -66, -134)
        comboMinus:SetText("-")

        local comboPlus = CreateFrame("Button", nil, of, "UIPanelButtonTemplate")
        comboPlus:SetSize(44, 28)
        comboPlus:SetPoint("TOPRIGHT", of, "TOPRIGHT", -16, -134)
        comboPlus:SetText("+")

        local immuneBtn = CreateFrame("Button", nil, of, "UIPanelButtonTemplate")
        immuneBtn:SetSize(280, 30)
        immuneBtn:SetPoint("TOP", of, "TOP", 0, -174)

        local barkskinBtn = CreateFrame("Button", "GenshinTouchBarOneBtnBarkskinBtn", of, "UIPanelButtonTemplate")
        barkskinBtn:SetSize(182, 28)
        barkskinBtn:SetPoint("TOPLEFT", of, "TOPLEFT", 18, -210)

        local barkskinMinus = CreateFrame("Button", "GenshinTouchBarOneBtnBarkskinMinus", of, "UIPanelButtonTemplate")
        barkskinMinus:SetSize(44, 28)
        barkskinMinus:SetPoint("TOPRIGHT", of, "TOPRIGHT", -66, -210)
        barkskinMinus:SetText("-")

        local barkskinPlus = CreateFrame("Button", "GenshinTouchBarOneBtnBarkskinPlus", of, "UIPanelButtonTemplate")
        barkskinPlus:SetSize(44, 28)
        barkskinPlus:SetPoint("TOPRIGHT", of, "TOPRIGHT", -16, -210)
        barkskinPlus:SetText("+")

        local eluneBtn = CreateFrame("Button", "GenshinTouchBarOneBtnEluneBtn", of, "UIPanelButtonTemplate")
        eluneBtn:SetSize(280, 28)
        eluneBtn:SetPoint("TOP", of, "TOP", 0, -244)

        local summary = of:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        summary:SetPoint("TOPLEFT", of, "TOPLEFT", 20, -280)
        summary:SetWidth(276)
        if summary.SetJustifyH then summary:SetJustifyH("LEFT") end

        local function IsOneButtonEnabledOnCat()
            local e = GetCustomEntry(3, 1)
            return e and e.kind == "click" and e.value == "HitButton"
        end

        local function RefreshOneBtnUI()
            local enabledOnCat = IsOneButtonEnabledOnCat()
            local hb = _G["HitButton"]
            if not enabledOnCat then
                statusLbl:SetText("|cff94a3b8상태: 꺼짐 (1번 = 일반 할퀴기)|r")
            elseif not hb then
                statusLbl:SetText("|cffff6b6b상태: Stand and Hit 꺼짐/미설치|r")
            elseif hb.GetAttribute and hb:GetAttribute("ready") == true then
                statusLbl:SetText("|cff4ade80상태: 준비됨 (즉시 사용 가능)|r")
            else
                statusLbl:SetText("|cfffbbf24상태: 준비 안 됨 → [적용·저장] 클릭|r")
            end

            enableBtn:SetText(enabledOnCat
                and "원버튼 사용: |cff4ade80켜짐|r (누르면 일반 할퀴기로 전환)"
                or "원버튼 사용: |cffff6b6b꺼짐|r (누르면 원버튼 켜기)")
            execLbl:SetText(string.format("처형 체력: %d%% 미만 → 이빨", of.execPct))
            comboLbl:SetText(string.format("마무리 버블: %d버블 → 이빨", of.maxCombo))
            immuneBtn:SetText("출혈 면역 몹 갈퀴 스킵: " .. (of.skipImmune and "|cff38bdf8켜짐|r" or "꺼짐"))
            barkskinBtn:SetText(string.format("나무 껍질 (%d%%↓): %s", of.barkskinPct, of.useBarkskin and "|cff4ade80켜짐|r" or "꺼짐"))
            eluneBtn:SetText("엘룬의 빛 (이빨 직전): " .. (of.useElune and "|cff4ade80켜짐|r" or "꺼짐"))
            local lines = { "|cff94a3b8[현재 1번 버튼 동작 순서]|r" }
            local step = 1
            if of.useBarkskin then
                lines[#lines + 1] = string.format("%d. 나무 껍질 (내 체력 %d%% 미만 · 쿨 완료)", step, of.barkskinPct)
                step = step + 1
            end
            lines[#lines + 1] = string.format("%d. 갈퀴 발톱 (없을 때%s)", step, of.skipImmune and " · 면역 자동스킵" or "")
            step = step + 1
            lines[#lines + 1] = string.format("%d. 흉포한 이빨 (몹 체력 %d%% 미만 · 1버블+)", step, of.execPct)
            step = step + 1
            if of.useElune then
                lines[#lines + 1] = string.format("%d. 엘룬의 빛 (%d버블+ · 쿨 완료)", step, of.maxCombo)
                step = step + 1
            end
            lines[#lines + 1] = string.format("%d. 흉포한 이빨 (%d버블 이상)", step, of.maxCombo)
            step = step + 1
            lines[#lines + 1] = string.format("%d. 할퀴기 (0버블 / 기본)", step)
            summary:SetText(table.concat(lines, "\n"))
        end

        enableBtn:SetScript("OnClick", function()
            if InCombatLockdown() then return end
            if IsOneButtonEnabledOnCat() then
                -- 이슈가 있을 때 즉시 일반 할퀴기(수동)로 복귀
                SetCustomEntry(3, 1, { kind = "spell", value = "할퀴기", spellId = 5201 })
                print("|cff38bdf8[GenshinTouchBar]|r 야드 원버튼 OFF → 1번 버튼이 일반 할퀴기로 전환되었습니다.")
            else
                SetCustomEntry(3, 1, {
                    kind = "click",
                    value = "HitButton",
                    label = "1버튼",
                    icon = "Interface\\Icons\\INV_Misc_Gear_01",
                })
                print("|cff38bdf8[GenshinTouchBar]|r 야드 원버튼 ON → 1번 버튼에 원버튼이 연결되었습니다.")
            end
            RebuildButtonSecureAction(buttons[1])
            UpdateButtonVisual(buttons[1])
            RefreshOneBtnUI()
        end)

        execMinus:SetScript("OnClick", function()
            of.execPct = math.max(10, of.execPct - 5)
            RefreshOneBtnUI()
        end)
        execPlus:SetScript("OnClick", function()
            of.execPct = math.min(60, of.execPct + 5)
            RefreshOneBtnUI()
        end)
        comboMinus:SetScript("OnClick", function()
            of.maxCombo = math.max(3, of.maxCombo - 1)
            RefreshOneBtnUI()
        end)
        comboPlus:SetScript("OnClick", function()
            of.maxCombo = math.min(5, of.maxCombo + 1)
            RefreshOneBtnUI()
        end)
        immuneBtn:SetScript("OnClick", function()
            of.skipImmune = not of.skipImmune
            RefreshOneBtnUI()
        end)
        barkskinBtn:SetScript("OnClick", function()
            of.useBarkskin = not of.useBarkskin
            RefreshOneBtnUI()
        end)
        barkskinMinus:SetScript("OnClick", function()
            of.barkskinPct = math.max(5, of.barkskinPct - 5)
            RefreshOneBtnUI()
        end)
        barkskinPlus:SetScript("OnClick", function()
            of.barkskinPct = math.min(100, of.barkskinPct + 5)
            RefreshOneBtnUI()
        end)
        eluneBtn:SetScript("OnClick", function()
            of.useElune = not of.useElune
            RefreshOneBtnUI()
        end)

        local applyBtn = CreateFrame("Button", "GenshinTouchBarOneBtnApplyBtn", of, "UIPanelButtonTemplate, SecureActionButtonTemplate")
        applyBtn:SetSize(164, 32)
        applyBtn:SetPoint("BOTTOMLEFT", of, "BOTTOMLEFT", 18, 16)
        applyBtn:SetText("적용·저장 (/reload)")
        applyBtn:RegisterForClicks("AnyDown", "AnyUp")
        applyBtn:SetAttribute("type", "macro")
        applyBtn:SetAttribute("type1", "macro")
        applyBtn:SetAttribute("macrotext", "/reload")
        applyBtn:SetAttribute("macrotext1", "/reload")
        applyBtn:SetScript("PreClick", function()
            if db then
                db.feralExecPct = of.execPct
                db.feralMaxCombo = of.maxCombo
                db.feralSkipImmune = of.skipImmune
                db.feralUseBarkskin = of.useBarkskin
                db.feralBarkskinPct = of.barkskinPct
                db.feralUseElune = of.useElune
            end
            ApplyFeralRulesToStandAndHit(of.execPct, of.maxCombo, of.skipImmune, of.useBarkskin, of.barkskinPct, of.useElune)
            -- 표범 폼(3) 1번 메인 버튼에 원버튼1(HitButton) 자동 연결
            SetCustomEntry(3, 1, {
                kind = "click",
                value = "HitButton",
                label = "1버튼",
                icon = "Interface\\Icons\\INV_Misc_Gear_01",
            })
            RebuildButtonSecureAction(buttons[1])
            UpdateButtonVisual(buttons[1])
            UpdateNormalizedSync()
        end)

        local closeBtn = CreateFrame("Button", "GenshinTouchBarOneBtnCloseBtn", of, "UIPanelButtonTemplate")
        closeBtn:SetSize(102, 32)
        closeBtn:SetPoint("BOTTOMRIGHT", of, "BOTTOMRIGHT", -18, 16)
        closeBtn:SetText("닫기")
        closeBtn:SetScript("OnClick", function()
            of:Hide()
        end)

        of.RefreshOneBtnUI = RefreshOneBtnUI
        of:Hide()
        oneBtnFrame = of
    end

    oneBtnFrame.RefreshOneBtnUI()
    oneBtnFrame:Show()
end

-- 인게임 터치 친화적 위치/크기 설정 팝업창
local function ToggleConfigFrame()
    if InCombatLockdown() then
        print("|cff38bdf8[GenshinTouchBar]|r 전투 중에는 설정창을 열 수 없습니다.")
        return
    end
    if not configFrame then
        local f = CreateFrame("Frame", "GenshinTouchBarConfigFrame", UIParent, "BackdropTemplate")
        f:SetSize(280, 456)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 50)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        if f.SetBackdrop then
            f:SetBackdrop({
                bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                tile = true, tileSize = 16, edgeSize = 16,
                insets = { left = 4, right = 4, top = 4, bottom = 4 },
            })
        else
            local bg = f:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(f)
            bg:SetColorTexture(0.06, 0.09, 0.16, 0.92)
        end

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", f, "TOP", 0, -12)
        title:SetText("스킬 버튼 위치 · 크기")

        local valueTexts = {}

        local function RefreshLabels()
            local prefix = IsPortraitMode() and "[세로] " or ""
            valueTexts.mainSize:SetText(prefix .. "메인 크기: " .. db[ModeKey("mainSize")])
            valueTexts.subSize:SetText(prefix .. "서브 크기: " .. db[ModeKey("subSize")])
            valueTexts.scale:SetText(string.format("%s전체 스케일: %.2f", prefix, db[ModeKey("scale")]))
            valueTexts.polestarScale:SetText(string.format("%s폴스타 크기: %.2f", prefix, db[ModeKey("polestarScale")] or (IsPortraitMode() and 0.70 or 1.10)))
            valueTexts.extraSlots:SetText(string.format("추가 칸 수: +%d (총 %d칸)", db.extraSlots or 0, ActiveSlotCount()))
            local curUiKey = ModeKey(pcMode and "pcUiScale" or "mobileUiScale")
            local curUiScale = db[curUiKey] or (IsPortraitMode() and 0.64 or (pcMode and 0.95 or 0.75))
            valueTexts.uiScale:SetText(string.format("%s%s UI 크기: %.2f", prefix, pcMode and "PC" or "모바일", curUiScale))
            if f.lockBtn then
                f.lockBtn:SetText(unlocked and "고정 모드로 전환" or "위치 수정 모드 (버튼 드래그)")
            end
            if f.perfBtn then
                f.perfBtn:SetText(string.format("발열·절전: %d FPS / 해상도 %d%%", db.maxFps or 45, math.floor((db.renderScale or 0.85) * 100 + 0.5)))
            end
        end

        local function AddAdjustRow(yOff, key, delta, minVal, maxVal)
            local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            lbl:SetPoint("TOPLEFT", f, "TOPLEFT", 18, yOff)
            valueTexts[key] = lbl

            local minus = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            minus:SetSize(44, 26)
            minus:SetPoint("TOPRIGHT", f, "TOPRIGHT", -66, yOff + 5)
            minus:SetText("-")
            minus:SetScript("OnClick", function()
                local k = ModeKey(key)
                db[k] = math.max(minVal, math.floor((db[k] - delta) * 100 + 0.5) / 100)
                ApplyLayoutAndBindings()
                RefreshLabels()
            end)

            local plus = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            plus:SetSize(44, 26)
            plus:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, yOff + 5)
            plus:SetText("+")
            plus:SetScript("OnClick", function()
                local k = ModeKey(key)
                db[k] = math.min(maxVal, math.floor((db[k] + delta) * 100 + 0.5) / 100)
                ApplyLayoutAndBindings()
                RefreshLabels()
            end)
        end

        AddAdjustRow(-48,  "mainSize",       4,    40,   140)
        AddAdjustRow(-82,  "subSize",        4,    30,   110)
        AddAdjustRow(-116, "scale",          0.05, 0.6,  1.8)
        AddAdjustRow(-150, "polestarScale",  0.04, 0.40, 2.0)
        AddAdjustRow(-184, "extraSlots",     1,    0,    6)

        -- 현재 모드(PC / 모바일) 전용 UI 전체 크기 (하단 스킬바 포함, Taint 0% 공식 uiScale CVar)
        local uiScaleLbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        uiScaleLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -218)
        valueTexts.uiScale = uiScaleLbl

        local uiScaleMinus = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        uiScaleMinus:SetSize(44, 26)
        uiScaleMinus:SetPoint("TOPRIGHT", f, "TOPRIGHT", -66, -213)
        uiScaleMinus:SetText("-")
        uiScaleMinus:SetScript("OnClick", function()
            local key = ModeKey(pcMode and "pcUiScale" or "mobileUiScale")
            db[key] = math.max(0.60, math.floor(((db[key] or 0.85) - 0.05) * 100 + 0.5) / 100)
            ApplyModeUiScale()
            RefreshLabels()
        end)

        local uiScalePlus = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        uiScalePlus:SetSize(44, 26)
        uiScalePlus:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -213)
        uiScalePlus:SetText("+")
        uiScalePlus:SetScript("OnClick", function()
            local key = ModeKey(pcMode and "pcUiScale" or "mobileUiScale")
            db[key] = math.min(1.15, math.floor(((db[key] or 0.85) + 0.05) * 100 + 0.5) / 100)
            ApplyModeUiScale()
            RefreshLabels()
        end)

        -- 위치 수정 모드 / 고정 모드 토글
        local lockBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        lockBtn:SetSize(244, 30)
        lockBtn:SetPoint("TOP", f, "TOP", 0, -254)
        lockBtn:SetScript("OnClick", function()
            SetUnlocked(not unlocked)
            RefreshLabels()
        end)
        f.lockBtn = lockBtn

        -- 드래그 없이 탭 2번으로 모바일/패드 전용 스킬 고르는 피커 열기
        local skillPickerBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        skillPickerBtn:SetSize(244, 30)
        skillPickerBtn:SetPoint("TOP", f, "TOP", 0, -290)
        skillPickerBtn:SetText("스킬 변경 (터치 / 패드 전용)")
        skillPickerBtn:SetScript("OnClick", function() OpenSkillPicker("radial") end)

        -- 모바일 전용 직관적 원버튼 컨트롤 팝업 열기 (거대한 PC /snh 창 대신)
        local snhBtn = CreateFrame("Button", "GenshinTouchBarOpenSnhBtn", f, "UIPanelButtonTemplate")
        snhBtn:SetSize(244, 30)
        snhBtn:SetPoint("TOP", f, "TOP", 0, -326)
        snhBtn:SetText("원버튼 설정 (야드 컨트롤)")
        snhBtn:SetScript("OnClick", OpenOneButtonConfig)

        -- 발열·배터리 절전 프리셋 순환 (30FPS/70% -> 45FPS/85% -> 60FPS/100%, '적용·저장' 클릭 시 반영)
        local perfBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        perfBtn:SetSize(244, 30)
        perfBtn:SetPoint("TOP", f, "TOP", 0, -362)
        perfBtn:SetScript("OnClick", function()
            local cur = db.maxFps or 45
            if cur <= 30 then
                db.maxFps = 45
                db.renderScale = 0.85
            elseif cur <= 45 then
                db.maxFps = 60
                db.renderScale = 1.0
            else
                db.maxFps = 30
                db.renderScale = 0.70
            end
            RefreshLabels()
        end)
        f.perfBtn = perfBtn

        local resetBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        resetBtn:SetSize(74, 28)
        resetBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 14)
        resetBtn:SetText("초기화")
        resetBtn:SetScript("OnClick", function()
            for k, v in pairs(DEFAULTS) do db[k] = v end
            if IsPortraitMode() then
                db.portraitPositions = DefaultPortraitButtonPositions()
            else
                db.positions = DefaultButtonPositions()
            end
            db[ModeKey("comboBubblePos")] = nil
            SetUnlocked(false)
            ApplyLayoutAndBindings()
            RefreshLabels()
        end)

        local saveSyncBtn = CreateFrame("Button", "GenshinTouchBarConfigReloadBtn", f, "UIPanelButtonTemplate, SecureActionButtonTemplate")
        saveSyncBtn:SetSize(112, 28)
        saveSyncBtn:SetPoint("BOTTOM", f, "BOTTOM", 10, 14)
        saveSyncBtn:SetText("적용·저장")
        saveSyncBtn:RegisterForClicks("AnyDown", "AnyUp")
        saveSyncBtn:SetAttribute("type", "macro")
        saveSyncBtn:SetAttribute("type1", "macro")
        saveSyncBtn:SetAttribute("macrotext", "/reload")
        saveSyncBtn:SetAttribute("macrotext1", "/reload")
        saveSyncBtn:SetScript("PreClick", function()
            SetUnlocked(false)
            ApplyGameplayAndGraphicsCVars()
            UpdateNormalizedSync()
        end)

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeBtn:SetSize(64, 28)
        closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 14)
        closeBtn:SetText("닫기")
        closeBtn:SetScript("OnClick", function()
            SetUnlocked(false)
            UpdateNormalizedSync()
            f:Hide()
        end)

        f.RefreshLabels = RefreshLabels
        f:Hide()
        configFrame = f
    end

    if configFrame:IsShown() then
        SetUnlocked(false)
        configFrame:Hide()
    else
        configFrame:RefreshLabels()
        configFrame:Show()
    end
end

local function CreateRadialButtons()
    for i, spec in ipairs(SLOTS) do
        local name = "GenshinTouchBarBtn" .. i
        local btn = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
        btn.baseIndex = spec.index
        btn:SetClampedToScreen(true)
        btn:SetMovable(true)
        btn:SetFrameStrata("MEDIUM")
        btn:RegisterForClicks("AnyDown", "AnyUp")
        btn:RegisterForDrag("LeftButton")
        -- Lua 버튼 자체가 고정 action(1~6 = 인간 폼)을 절대 시전하지 않도록
        -- 하단 동적 ActionButton1~6을 직접 대리 클릭(type="click")하게 연결한다.
        local actionBtn = _G["ActionButton" .. spec.index]
        if actionBtn then
            btn:SetAttribute("type", "click")
            btn:SetAttribute("clickbutton", actionBtn)
        else
            btn:SetAttribute("type", "macro")
            btn:SetAttribute("macrotext", "/click ActionButton" .. spec.index)
        end

        -- 마법책/가방에서 원형 버튼으로 끌어다 놓으면 PC 액션바는 건드리지 않고
        -- 현재 변신 폼의 모바일 전용 독립 슬롯에만 저장된다.
        local function AcceptCursorDrop(self)
            if InCombatLockdown() then return end
            local cType, info1, info2, info3 = GetCursorInfo()
            if not cType then return end
            local form = CurrentFormIndex()
            if cType == "spell" then
                local spellId = info3
                local name = (spellId and GetSpellInfo and GetSpellInfo(spellId))
                    or (info1 and info2 and GetSpellBookItemName and GetSpellBookItemName(info1, info2))
                if name then
                    SetCustomEntry(form, self.baseIndex, { kind = "spell", value = name, spellId = spellId })
                    ClearCursor()
                    RebuildButtonSecureAction(self)
                    UpdateButtonVisual(self)
                    print(string.format("|cff38bdf8[GenshinTouchBar]|r 폼%d 슬롯%d 등록: %s (PC 바 미변경)", form, self.baseIndex, name))
                end
            elseif cType == "item" then
                local itemId = info1
                local name = itemId and GetItemInfo and GetItemInfo(itemId)
                if name then
                    SetCustomEntry(form, self.baseIndex, { kind = "item", value = name, itemId = itemId })
                    ClearCursor()
                    RebuildButtonSecureAction(self)
                    UpdateButtonVisual(self)
                    print(string.format("|cff38bdf8[GenshinTouchBar]|r 폼%d 슬롯%d 등록: %s (PC 바 미변경)", form, self.baseIndex, name))
                end
            end
        end

        btn:SetScript("OnReceiveDrag", AcceptCursorDrop)
        btn:HookScript("OnMouseUp", function(self)
            if GetCursorInfo() then
                AcceptCursorDrop(self)
            end
        end)
        btn:SetScript("OnDragStart", function(self)
            if not InCombatLockdown() and IsShiftKeyDown() then
                local form = CurrentFormIndex()
                if GetCustomEntry(form, self.baseIndex) then
                    SetCustomEntry(form, self.baseIndex, nil)
                    RebuildButtonSecureAction(self)
                    UpdateButtonVisual(self)
                    print(string.format("|cff38bdf8[GenshinTouchBar]|r 폼%d 슬롯%d 커스텀 해제 (PC 1~6 연동 복원)", form, self.baseIndex))
                end
            end
        end)

        -- 원형 마스크 (스킬 아이콘과 배경을 완전히 동그랗게 깎음)
        local mask = nil
        if btn.CreateMaskTexture then
            mask = btn:CreateMaskTexture()
            mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetPoint("TOPLEFT", btn, "TOPLEFT", 4, -4)
            mask:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -4, 4)
        end

        -- 원형 어두운 배경
        local bg = btn:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(btn)
        bg:SetColorTexture(0.04, 0.06, 0.11, 0.72)
        if mask then bg:AddMaskTexture(mask) end

        -- 원형 스킬 아이콘
        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 4, -4)
        icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -4, 4)
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        if mask then icon:AddMaskTexture(mask) end
        btn.icon = icon

        -- 원형 쿨타임 스파이럴
        local cd = CreateFrame("Cooldown", name .. "Cooldown", btn, "CooldownFrameTemplate")
        cd:SetAllPoints(icon)
        if cd.SetSwipeTexture then
            cd:SetSwipeTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
        end
        btn.cooldown = cd

        -- 원형 테두리 링
        local ring = btn:CreateTexture(nil, "OVERLAY")
        ring:SetPoint("TOPLEFT", btn, "TOPLEFT", -3, 3)
        ring:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 3, -3)
        ring:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
        ring:SetVertexColor(0.85, 0.78, 0.55, 0.35)
        -- 안쪽만 뚫린 깔끔한 미니맵 원형 링 사용
        ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        ring:SetTexCoord(0.0, 0.62, 0.0, 0.62)
        ring:SetPoint("TOPLEFT", btn, "TOPLEFT", -6, 6)
        ring:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 10, -10)
        ring:SetAlpha(0.85)

        local hotkey = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
        hotkey:SetPoint("TOP", btn, "TOP", 0, -6)
        hotkey:SetText(spec.label)
        btn.hotkey = hotkey

        local count = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        count:SetPoint("BOTTOM", btn, "BOTTOM", 0, 6)
        btn.count = count

        -- 위치 수정 모드 전용 드래그 오버레이 (고정 모드에서는 숨겨져 스킬 시전에 간섭 없음)
        local ov = CreateFrame("Frame", name .. "DragOverlay", btn)
        ov:SetAllPoints(btn)
        ov:SetFrameStrata("HIGH")
        ov:EnableMouse(true)
        ov:RegisterForDrag("LeftButton")

        local ovBg = ov:CreateTexture(nil, "BACKGROUND")
        ovBg:SetAllPoints(ov)
        ovBg:SetColorTexture(0.95, 0.62, 0.05, 0.55)
        if mask then ovBg:AddMaskTexture(mask) end

        local ovLbl = ov:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        ovLbl:SetPoint("CENTER")
        ovLbl:SetText(spec.label)

        ov:SetScript("OnDragStart", function()
            if unlocked and not InCombatLockdown() then
                btn:StartMoving()
            end
        end)
        ov:SetScript("OnDragStop", function()
            btn:StopMovingOrSizing()
            local cx, cy = btn:GetCenter()
            local pr = UIParent:GetRight() or 0
            local pb = UIParent:GetBottom() or 0
            if cx and cy then
                local sc = btn:GetEffectiveScale() / UIParent:GetEffectiveScale()
                local rx = (cx * sc) - pr
                local ry = (cy * sc) - pb
                local posTable = db[ModeKey("positions")]
                local curScale = db[ModeKey("scale")]
                posTable[i] = {
                    x = math.floor(rx / curScale + 0.5),
                    y = math.floor(ry / curScale + 0.5),
                }
                btn:ClearAllPoints()
                btn:SetPoint("CENTER", UIParent, "BOTTOMRIGHT", posTable[i].x, posTable[i].y)
                UpdateNormalizedSync()
            end
        end)
        ov:Hide()

        dragOverlays[i] = ov
        buttons[i] = btn
    end

    -- 패드 전용 숨겨진 보안 버튼 P1~P12 (화면에는 보이지 않고 SHIFT-F1~SHIFT-F12로만 발동)
    for i, spec in ipairs(PAD_SLOTS) do
        local pbtn = CreateFrame("Button", "GenshinTouchBarPadBtn" .. i, UIParent, "SecureActionButtonTemplate")
        pbtn.baseIndex = spec.index
        pbtn:SetSize(1, 1)
        pbtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
        pbtn:RegisterForClicks("AnyDown", "AnyUp")
        padButtons[i] = pbtn
    end

    -- 상단 Android '스킬 설정' 칩(INSERT 키)으로만 여는 숨겨진 설정 트리거 버튼 (우측 하단 배지 제거)
    configToggleBtn = CreateFrame("Button", "GenshinTouchBarConfigBtn", UIParent)
    configToggleBtn:SetSize(1, 1)
    configToggleBtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
    configToggleBtn:SetScript("OnClick", ToggleConfigFrame)

    -- Android 마우스 연결 감지(PC 모드 자동 전환)용 숨겨진 트리거 버튼 (NUMPADPLUS=ON, NUMPADMINUS=OFF)
    pcOnTriggerBtn = CreateFrame("Button", "GenshinTouchBarPcOnBtn", UIParent)
    pcOnTriggerBtn:SetSize(1, 1)
    pcOnTriggerBtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
    pcOnTriggerBtn:SetScript("OnClick", function() SetPcMode(true) end)

    pcOffTriggerBtn = CreateFrame("Button", "GenshinTouchBarPcOffBtn", UIParent)
    pcOffTriggerBtn:SetSize(1, 1)
    pcOffTriggerBtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
    pcOffTriggerBtn:SetScript("OnClick", function() SetPcMode(false) end)

    rotateTriggerBtn = CreateFrame("Button", "GenshinTouchBarRotateBtn", UIParent)
    rotateTriggerBtn:SetSize(1, 1)
    rotateTriggerBtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
    rotateTriggerBtn:SetScript("OnClick", ToggleWindowOrientation)

    mouselookStopBtn = CreateFrame("Button", "GenshinTouchBarMouselookStopBtn", UIParent)
    mouselookStopBtn:SetSize(1, 1)
    mouselookStopBtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
    mouselookStopBtn:SetScript("OnClick", function()
        if MouselookStop and IsMouselooking and IsMouselooking() then MouselookStop() end
    end)

    -- /reload needs a secure macro button (a plain OnClick may not reload)
    saveTriggerBtn = CreateFrame("Button", "GenshinTouchBarSaveBtn", UIParent, "SecureActionButtonTemplate")
    saveTriggerBtn:SetSize(1, 1)
    saveTriggerBtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
    saveTriggerBtn:RegisterForClicks("AnyDown", "AnyUp")
    saveTriggerBtn:SetAttribute("type", "macro")
    saveTriggerBtn:SetAttribute("macrotext", "/reload")

    chatOpenTriggerBtn = CreateFrame("Button", "GenshinTouchBarChatOpenBtn", UIParent)
    chatOpenTriggerBtn:SetSize(1, 1)
    chatOpenTriggerBtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
    chatOpenTriggerBtn:SetScript("OnClick", function()
        if ChatFrame_OpenChat then
            ChatFrame_OpenChat("")
        end
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
events:RegisterEvent("ACTIONBAR_UPDATE_STATE")
events:RegisterEvent("ACTIONBAR_UPDATE_USABLE")
events:RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN")
events:RegisterEvent("SPELL_UPDATE_COOLDOWN")
events:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
events:RegisterEvent("UPDATE_BONUS_ACTIONBAR")
events:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
events:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
events:RegisterEvent("UPDATE_OVERRIDE_ACTIONBAR")
events:RegisterEvent("UPDATE_VEHICLE_ACTIONBAR")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("UNIT_POWER_UPDATE")
events:RegisterEvent("UNIT_MAXPOWER")
events:RegisterEvent("QUEST_LOG_UPDATE")
events:RegisterEvent("QUEST_WATCH_LIST_CHANGED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")

local function EnsureGamepadEnabled()
    if C_CVar and C_CVar.SetCVar then
        pcall(C_CVar.SetCVar, "GamePadEnable", "1")
    elseif SetCVar then
        pcall(SetCVar, "GamePadEnable", "1")
    end
end

local mapNavHooked = false
local mapNavActive = false

-- 지도(WorldMapFrame)에 '네비 찍기' / '네비 해제' 버튼을 추가해
-- Ctrl/Alt/Shift 키 없이 터치만으로 Polestar 길안내(Nav API)를 바로 설정한다.
local function SetupWorldMapNavButtons()
    if mapNavHooked then return end
    local wmf = _G["WorldMapFrame"]
    if not wmf then return end
    mapNavHooked = true

    local container = wmf.ScrollContainer or wmf

    local navOverlay = CreateFrame("Button", "GenshinTouchBarMapNavOverlay", container)
    navOverlay:SetAllPoints(container)
    navOverlay:EnableMouse(true)
    navOverlay:RegisterForClicks("AnyUp")

    local tint = navOverlay:CreateTexture(nil, "BACKGROUND")
    tint:SetAllPoints(navOverlay)
    tint:SetColorTexture(0.05, 0.45, 0.85, 0.14)

    local bannerBg = navOverlay:CreateTexture(nil, "ARTWORK")
    bannerBg:SetSize(260, 30)
    bannerBg:SetPoint("TOP", navOverlay, "TOP", 0, -10)
    bannerBg:SetColorTexture(0.05, 0.12, 0.24, 0.92)

    local bannerTxt = navOverlay:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bannerTxt:SetPoint("CENTER", bannerBg, "CENTER", 0, 0)
    bannerTxt:SetText("|cff38bdf8지도에서 목적지를 터치하세요|r")
    navOverlay:Hide()

    local navBtn = CreateFrame("Button", "GenshinTouchBarMapNavBtn", wmf, "UIPanelButtonTemplate")
    navBtn:SetSize(102, 28)
    navBtn:SetPoint("TOPRIGHT", wmf, "TOPRIGHT", -56, -28)
    navBtn:SetText("네비 찍기")

    local clearBtn = CreateFrame("Button", "GenshinTouchBarMapNavClearBtn", wmf, "UIPanelButtonTemplate")
    clearBtn:SetSize(78, 28)
    clearBtn:SetPoint("RIGHT", navBtn, "LEFT", -6, 0)
    clearBtn:SetText("네비 해제")

    -- WorldMapFrame(FULLSCREEN_DIALOG) 및 Questie/Polestar 고레벨 핀보다 항상 위에서 클릭을 받도록 TOOLTIP Strata 사용
    local function SyncMapNavStrata()
        navOverlay:SetFrameStrata("TOOLTIP")
        navOverlay:SetFrameLevel(100)
        navBtn:SetFrameStrata("TOOLTIP")
        navBtn:SetFrameLevel(120)
        clearBtn:SetFrameStrata("TOOLTIP")
        clearBtn:SetFrameLevel(120)
    end
    SyncMapNavStrata()

    local function SetMapNavMode(enabled)
        mapNavActive = enabled
        SyncMapNavStrata()
        if enabled then
            navOverlay:Show()
            navBtn:SetText("|cff38bdf8찍는 중...|r")
        else
            navOverlay:Hide()
            navBtn:SetText("네비 찍기")
        end
    end

    wmf:HookScript("OnShow", function()
        SyncMapNavStrata()
    end)

    navBtn:SetScript("OnClick", function()
        SetMapNavMode(not mapNavActive)
    end)

    clearBtn:SetScript("OnClick", function()
        SetMapNavMode(false)
        local ps = _G["Polestar"]
        if ps and ps.Nav and ps.Nav.API and ps.Nav.API.Cancel then
            pcall(ps.Nav.API.Cancel, "GenshinTouchBar")
        end
        if C_Map and C_Map.ClearUserWaypoint then
            pcall(C_Map.ClearUserWaypoint)
        end
        print("|cff38bdf8[GenshinTouchBar]|r 길안내 목적지를 해제했습니다.")
    end)

    navOverlay:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            SetMapNavMode(false)
            return
        end
        local mapID = wmf.GetMapID and wmf:GetMapID()
        local x, y
        if wmf.GetNormalizedCursorPosition then
            x, y = wmf:GetNormalizedCursorPosition()
        end
        if (not x or not y) and container.GetNormalizedCursorPosition then
            x, y = container:GetNormalizedCursorPosition()
        end
        if not mapID or not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then
            print("|cff38bdf8[GenshinTouchBar]|r 지도 영역 안쪽을 터치해 주세요.")
            return
        end

        local mapInfo = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
        local zoneName = (mapInfo and mapInfo.name) or "목적지"
        local label = string.format("%s (%.1f, %.1f)", zoneName, x * 100, y * 100)

        local navigated = false
        local ps = _G["Polestar"]
        if ps and ps.Nav and ps.Nav.API and ps.Nav.API.Navigate then
            local ok, res = pcall(ps.Nav.API.Navigate, "GenshinTouchBar", mapID, x, y, label)
            if ok and res then
                navigated = true
            end
        end
        if not navigated and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
            local pt = UiMapPoint.CreateFromCoordinates(mapID, x, y)
            if pt then
                pcall(C_Map.SetUserWaypoint, pt)
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                    pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
                end
                navigated = true
            end
        end

        SetMapNavMode(false)
        if navigated then
            print("|cff38bdf8[GenshinTouchBar]|r 네비 설정 완료: " .. label)
        else
            print("|cff38bdf8[GenshinTouchBar]|r 이 지역은 길안내를 찍을 수 없습니다. (지역 지도로 들어가서 찍어주세요)")
        end
    end)

    wmf:HookScript("OnHide", function()
        SetMapNavMode(false)
    end)
end

local tooltipHooked = false

-- 우측 하단 스킬 부채꼴을 가리는 기본 GameTooltip(몹/퀘스트 진행도/스킬 설명)을
-- 좌측 상단 PolestarGuideFrame 바로 오른쪽 빈 공간으로 이동한다.
local function SetupTooltipAnchor()
    if tooltipHooked then return end
    if not (hooksecurefunc and _G["GameTooltip_SetDefaultAnchor"]) then return end
    tooltipHooked = true
    hooksecurefunc("GameTooltip_SetDefaultAnchor", function(tooltip, parent)
        if not tooltip or not tooltip.ClearAllPoints then return end
        tooltip:SetOwner(parent or UIParent, "ANCHOR_NONE")
        tooltip:ClearAllPoints()
        local polestar = _G["PolestarGuideFrame"]
        if polestar and polestar.IsShown and polestar:IsShown() then
            tooltip:SetPoint("TOPLEFT", polestar, "TOPRIGHT", 12, 0)
        else
            tooltip:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 220, -14)
        end
    end)
end

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        CaptureRotateSize()
        ApplyDefaults()
        EnsureGamepadEnabled()
        CreateRadialButtons()
        ApplyLayoutAndBindings()
        SetupWorldMapNavButtons()
        SetupTooltipAnchor()
    elseif event == "ADDON_LOADED" and arg1 == "StandAndHit" then
        -- A talent or spell change makes Stand and Hit wait for a manual Prepare, and closing its notice dismisses
        -- that, so the one-button stays "준비필요". Our rules use the highest learned rank, so it can prepare again.
        local entry = GetCustomEntry(3, 1)
        local request = type(StandAndHitDB) == "table" and StandAndHitDB.preparationRequest
        if entry and entry.kind == "click" and entry.value == "HitButton" and type(request) == "table"
            and type(request.cause) == "string" and (request.cause:find("^talents:") or request.cause:find("^spells:")) then
            StandAndHitDB.preparationRequest = nil
            StandAndHitDB.preparationState = nil
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        EnsureGamepadEnabled()
        ApplyGameplayAndGraphicsCVars()
        ApplyModeUiScale()
        ApplyLayoutAndBindings()
        StartQuestieSuppressionWatcher()
        SetupWorldMapNavButtons()
        SetupTooltipAnchor()
    elseif event == "DISPLAY_SIZE_CHANGED" then
        if C_Timer and C_Timer.After then
            C_Timer.After(0.2, function()
                ApplyModeUiScale()
                ApplyLayoutAndBindings()
            end)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingLayout then
            ApplyLayoutAndBindings()
        end
        SuppressBlizzardTrackerClicks()
    elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_WATCH_LIST_CHANGED" then
        -- 추적기가 같은 이벤트로 새 블록을 만든 뒤에 처리되도록 잠시 미뤄 한 번만 실행
        if not trackerSuppressPending and C_Timer and C_Timer.After then
            trackerSuppressPending = true
            C_Timer.After(0.3, function()
                trackerSuppressPending = false
                SuppressBlizzardTrackerClicks()
            end)
        end
    else
        UpdateAllVisuals()
    end
end)

SLASH_GENSHINTOUCHBAR1 = "/gtb"
SlashCmdList["GENSHINTOUCHBAR"] = function(msg)
    local cmd = (msg:match("^(%S*)") or ""):lower()

    if cmd == "" or cmd == "config" then
        ToggleConfigFrame()
    elseif cmd == "pad" then
        OpenSkillPicker("pad")
    elseif cmd == "unlock" then
        SetUnlocked(true)
    elseif cmd == "lock" then
        SetUnlocked(false)
    elseif cmd == "hidebar" then
        db.hideDefaultBar = not db.hideDefaultBar
        ApplyDefaultBarVisibility()
        print("|cff38bdf8[GenshinTouchBar]|r 기본 액션바 숨김 = " .. tostring(db.hideDefaultBar))
    elseif cmd == "quest" then
        db.moveQuestLeft = not db.moveQuestLeft
        if db.moveQuestLeft then
            ApplyQuestAndPolestarLayout()
        end
        print("|cff38bdf8[GenshinTouchBar]|r 퀘스트/폴스타 좌측 상단 자동 배치 = " .. tostring(db.moveQuestLeft))
    elseif cmd == "clearform" then
        local form = CurrentFormIndex()
        if charDb and charDb.customSlots then
            charDb.customSlots[form] = nil
        end
        ApplyLayoutAndBindings()
        print(string.format("|cff38bdf8[GenshinTouchBar]|r 폼%d 커스텀 스킬 초기화 완료 (PC 1~6 연동 복원)", form))
    elseif cmd == "reset" then
        for k, v in pairs(DEFAULTS) do db[k] = v end
        db.positions = DefaultButtonPositions()
        db.portraitPositions = DefaultPortraitButtonPositions()
        db.comboBubblePos, db.portraitComboBubblePos = nil, nil
        SetUnlocked(false)
        ApplyLayoutAndBindings()
        print("|cff38bdf8[GenshinTouchBar]|r 기본값으로 초기화되었습니다.")
    else
        print("|cff38bdf8[GenshinTouchBar]|r 명령어: /gtb (설정창) | unlock | lock | hidebar | quest | reset")
    end
end
