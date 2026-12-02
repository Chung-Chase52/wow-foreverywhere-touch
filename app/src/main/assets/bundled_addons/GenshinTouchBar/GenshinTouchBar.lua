-- GenshinTouchBar: WoWForeverywhere 원신식 원형 스킬바 (개별 자유 드래그 + 드루이드 변신 실시간 동기화)

local ADDON_NAME = ...
local DB_VERSION = 3

local DEFAULTS = {
    version = DB_VERSION,
    mainSize = 96,
    subSize = 72,
    scale = 1.0,
    centerBarScale = 0.78,
    polestarScale = 0.72,
    hideDefaultBar = false,
    moveQuestLeft = true,
}

-- 기본 부채꼴 초기 좌표 (BOTTOMRIGHT 기준, 이후 각 버튼을 자유롭게 드래그해 개별 저장)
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
    return pos
end

local SLOTS = {
    { index = 1, key = "1", isMain = true  },
    { index = 2, key = "2", isMain = false },
    { index = 3, key = "3", isMain = false },
    { index = 4, key = "4", isMain = false },
    { index = 5, key = "5", isMain = false },
    { index = 6, key = "6", isMain = false },
}

local db
local buttons = {}
local dragOverlays = {}
local setCycleBtn
local configToggleBtn
local configFrame
local pendingLayout = false
local unlocked = false

local bindingOwner = CreateFrame("Frame", "GenshinTouchBarOwner", UIParent)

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
        for i = 1, 6 do
            if type(GenshinTouchBarDB.positions[i]) ~= "table" then
                GenshinTouchBarDB.positions[i] = defPos[i]
            end
        end
    end
    db = GenshinTouchBarDB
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

local function UpdateButtonVisual(btn)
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

    local start, duration, enable = GetActionCooldown(action)
    if start and duration and duration > 0 and enable == 1 then
        btn.cooldown:SetCooldown(start, duration)
    else
        btn.cooldown:Clear()
    end

    local count = GetActionCount(action)
    if count and count > 0 then
        btn.count:SetText(tostring(count))
    else
        btn.count:SetText("")
    end
end

local function UpdateAllVisuals()
    for _, btn in ipairs(buttons) do
        UpdateButtonVisual(btn)
    end
    if configToggleBtn and configToggleBtn.label then
        configToggleBtn.label:SetText(unlocked and "고정하기" or ("SET " .. CurrentPage() .. " ⚙"))
    end
end

local function SetUnlocked(state)
    if InCombatLockdown() then
        print("|cff38bdf8[GenshinTouchBar]|r 전투 중에는 위치 수정 모드를 바꿀 수 없습니다.")
        return
    end
    unlocked = state
    for i = 1, 6 do
        local ov = dragOverlays[i]
        if ov then
            if unlocked then ov:Show() else ov:Hide() end
        end
    end
    UpdateAllVisuals()
end

local hookedQuestFrames = {}

local function SuppressQuestFrame(frame)
    if not frame then return end
    if frame.Hide then pcall(frame.Hide, frame) end
    if frame.SetAlpha then pcall(frame.SetAlpha, frame, 0) end
    if frame.EnableMouse then pcall(frame.EnableMouse, frame, false) end
    -- Questie가 퀘스트 갱신마다 스스로 Show()를 다시 호출해도 즉시 재숨김
    if not hookedQuestFrames[frame] and hooksecurefunc and frame.Show then
        hookedQuestFrames[frame] = true
        hooksecurefunc(frame, "Show", function(self)
            if db and db.moveQuestLeft and _G["PolestarGuideFrame"] then
                if not InCombatLockdown() then
                    pcall(self.Hide, self)
                end
                if self.SetAlpha then pcall(self.SetAlpha, self, 0) end
                if self.EnableMouse then pcall(self.EnableMouse, self, false) end
            end
        end)
    end
end

local function ApplyQuestAndPolestarLayout()
    if not db or not db.moveQuestLeft or InCombatLockdown() then return end

    local polestar = _G["PolestarGuideFrame"]
    if polestar and polestar.ClearAllPoints then
        -- Polestar가 설치되어 있으면 기존 퀘스트 목록은 재표시까지 영구 차단
        for _, qName in ipairs({ "Questie_BaseFrame", "ObjectiveTrackerFrame", "QuestWatchFrame" }) do
            SuppressQuestFrame(_G[qName])
        end
        local ps = db.polestarScale or 0.72
        if polestar.SetScale then
            pcall(polestar.SetScale, polestar, ps)
        end
        polestar:ClearAllPoints()
        polestar:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 12, -14)
        return
    end

    -- Polestar가 없을 때만 기존 퀘스트 추적기를 좌측 상단으로 이동
    local qf = _G["Questie_BaseFrame"]
    if qf and qf.ClearAllPoints then
        qf:ClearAllPoints()
        qf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 18, -110)
    end
    local otf = _G["ObjectiveTrackerFrame"] or _G["QuestWatchFrame"]
    if otf and otf.ClearAllPoints then
        otf:ClearAllPoints()
        otf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 18, -110)
    end
end

local function ApplyDefaultBarVisibility()
    if InCombatLockdown() then
        pendingLayout = true
        return
    end
    local bar = MainMenuBar or MainActionBar
    if not bar then return end
    if db.hideDefaultBar then
        bar:Hide()
    else
        bar:Show()
        -- 하단 PC 액션바를 중앙 안쪽으로 컴팩트하게 모아 좌측 조이스틱·우측 부채꼴과 겹치지 않게 한다.
        local s = db.centerBarScale or 0.78
        pcall(bar.SetScale, bar, s)
        for _, name in ipairs({
            "MultiBarBottomLeft",
            "MultiBarBottomRight",
            "StanceBarFrame",
            "StanceBar",
            "PetActionBarFrame",
            "PetActionBar",
        }) do
            local f = _G[name]
            if f and f.SetScale then
                pcall(f.SetScale, f, s)
            end
        end
        -- 좌우 장식 독수리(그리핀) 숨김으로 여유 공간 확보
        for _, capName in ipairs({ "MainMenuBarLeftEndCap", "MainMenuBarRightEndCap" }) do
            local cap = _G[capName]
            if cap and cap.Hide then cap:Hide() end
        end
    end
end

-- Android 오버레이가 1:1 자동 맞춤할 수 있도록 각 버튼의 정규화 화면 비율 좌표(0.0~1.0)를 기록한다.
-- 형식: "<index>:<centerX_from_left_ratio>,<centerY_from_bottom_ratio>,<diameter_over_screenH>"
local function UpdateNormalizedSync()
    if not db then return end
    local uiW = UIParent:GetWidth() or 0
    local uiH = UIParent:GetHeight() or 0
    local uiScale = UIParent:GetEffectiveScale() or 1
    if uiW <= 0 or uiH <= 0 or uiScale <= 0 then return end
    local screenW = uiW * uiScale
    local screenH = uiH * uiScale

    local sync = {}
    for i = 1, 6 do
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
    db.sync = sync
end

local function ApplyLayoutAndBindings()
    if InCombatLockdown() then
        pendingLayout = true
        return
    end
    pendingLayout = false

    ClearOverrideBindings(bindingOwner)

    for i, spec in ipairs(SLOTS) do
        local btn = buttons[i]
        local size = spec.isMain and db.mainSize or db.subSize
        local p = db.positions[i]
        btn:SetScale(db.scale)
        btn:SetSize(size, size)
        btn:ClearAllPoints()
        btn:SetPoint("CENTER", UIParent, "BOTTOMRIGHT", p.x, p.y)

        -- Android 오버레이가 숫자 1~6(WoW 기본 ACTIONBUTTON1~6)을 직접 전송하므로
        -- 사용자의 기존 F1~F5 보조바 단축키를 덮어쓰지 않는다.
    end

    if setCycleBtn then
        SetOverrideBindingClick(bindingOwner, true, "F7", setCycleBtn:GetName(), "LeftButton")
    end

    SetOverrideBinding(bindingOwner, false, "F", "INTERACTTARGET")
    if SetCVar then
        pcall(SetCVar, "SoftTargetInteract", "3")
        pcall(SetCVar, "InputDeviceInterfaceStyle", "0")
        pcall(SetCVar, "GamePadEnable", "1")
        pcall(SetCVar, "GamePadFaceMovementMaxAngle", "180")
        pcall(SetCVar, "GamePadFaceMovementMaxAngleCombat", "180")
    end

    ApplyDefaultBarVisibility()
    ApplyQuestAndPolestarLayout()
    if C_Timer and C_Timer.After then
        C_Timer.After(1.5, ApplyQuestAndPolestarLayout)
        C_Timer.After(3.5, ApplyQuestAndPolestarLayout)
    end
    UpdateAllVisuals()
    UpdateNormalizedSync()
end

-- 인게임 터치 친화적 위치/크기 설정 팝업창
local function ToggleConfigFrame()
    if InCombatLockdown() then
        print("|cff38bdf8[GenshinTouchBar]|r 전투 중에는 설정창을 열 수 없습니다.")
        return
    end
    if not configFrame then
        local f = CreateFrame("Frame", "GenshinTouchBarConfigFrame", UIParent, "BackdropTemplate")
        f:SetSize(280, 308)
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
            valueTexts.mainSize:SetText("메인 크기: " .. db.mainSize)
            valueTexts.subSize:SetText("서브 크기: " .. db.subSize)
            valueTexts.scale:SetText(string.format("전체 스케일: %.2f", db.scale))
            valueTexts.centerBarScale:SetText(string.format("하단바 크기: %.2f", db.centerBarScale or 0.78))
            valueTexts.polestarScale:SetText(string.format("폴스타 크기: %.2f", db.polestarScale or 0.72))
            if f.lockBtn then
                f.lockBtn:SetText(unlocked and "고정 모드로 전환" or "위치 수정 모드 (버튼 드래그)")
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
                db[key] = math.max(minVal, math.floor((db[key] - delta) * 100 + 0.5) / 100)
                ApplyLayoutAndBindings()
                RefreshLabels()
            end)

            local plus = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            plus:SetSize(44, 26)
            plus:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, yOff + 5)
            plus:SetText("+")
            plus:SetScript("OnClick", function()
                db[key] = math.min(maxVal, math.floor((db[key] + delta) * 100 + 0.5) / 100)
                ApplyLayoutAndBindings()
                RefreshLabels()
            end)
        end

        AddAdjustRow(-48,  "mainSize",       4,    56,   140)
        AddAdjustRow(-82,  "subSize",        4,    40,   110)
        AddAdjustRow(-116, "scale",          0.05, 0.6,  1.8)
        AddAdjustRow(-150, "centerBarScale", 0.04, 0.50, 1.0)
        AddAdjustRow(-184, "polestarScale",  0.04, 0.45, 1.2)

        -- 위치 수정 모드 / 고정 모드 토글
        local lockBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        lockBtn:SetSize(244, 30)
        lockBtn:SetPoint("TOP", f, "TOP", 0, -220)
        lockBtn:SetScript("OnClick", function()
            SetUnlocked(not unlocked)
            RefreshLabels()
        end)
        f.lockBtn = lockBtn

        local resetBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        resetBtn:SetSize(74, 28)
        resetBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 14)
        resetBtn:SetText("초기화")
        resetBtn:SetScript("OnClick", function()
            for k, v in pairs(DEFAULTS) do db[k] = v end
            db.positions = DefaultButtonPositions()
            SetUnlocked(false)
            ApplyLayoutAndBindings()
            RefreshLabels()
        end)

        local saveSyncBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        saveSyncBtn:SetSize(102, 28)
        saveSyncBtn:SetPoint("BOTTOM", f, "BOTTOM", 10, 14)
        saveSyncBtn:SetText("저장·맞춤")
        saveSyncBtn:SetScript("OnClick", function()
            SetUnlocked(false)
            UpdateNormalizedSync()
            f:Hide()
            if ReloadUI then ReloadUI() end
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

        btn:SetScript("OnReceiveDrag", function(self)
            if not InCombatLockdown() then
                PlaceAction(ResolveActionSlot(self.baseIndex))
                UpdateButtonVisual(self)
            end
        end)
        btn:SetScript("OnDragStart", function(self)
            if not InCombatLockdown() and IsShiftKeyDown() then
                PickupAction(ResolveActionSlot(self.baseIndex))
                UpdateButtonVisual(self)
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
        hotkey:SetText(spec.key)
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
        ovLbl:SetText(spec.key)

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
                db.positions[i] = {
                    x = math.floor(rx / db.scale + 0.5),
                    y = math.floor(ry / db.scale + 0.5),
                }
                btn:ClearAllPoints()
                btn:SetPoint("CENTER", UIParent, "BOTTOMRIGHT", db.positions[i].x, db.positions[i].y)
                UpdateNormalizedSync()
            end
        end)
        ov:Hide()

        dragOverlays[i] = ov
        buttons[i] = btn
    end

    -- 메인 버튼 아래 터치 가능한 배지: 누르면 설정창(위치 수정/고정/크기 조절) 열림
    configToggleBtn = CreateFrame("Button", "GenshinTouchBarConfigBtn", buttons[1])
    configToggleBtn:SetSize(74, 22)
    configToggleBtn:SetPoint("TOP", buttons[1], "BOTTOM", 0, -2)
    local cbg = configToggleBtn:CreateTexture(nil, "BACKGROUND")
    cbg:SetAllPoints(configToggleBtn)
    cbg:SetColorTexture(0.05, 0.09, 0.16, 0.78)
    local clbl = configToggleBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    clbl:SetPoint("CENTER")
    clbl:SetText("SET 1 ⚙")
    configToggleBtn.label = clbl
    configToggleBtn:SetScript("OnClick", ToggleConfigFrame)

    -- 전투 중에도 ActionBar 페이지 1 -> 2 -> 3 -> 1 순환하는 숨겨진 보안 버튼 (F7 바인딩)
    setCycleBtn = CreateFrame("Button", "GenshinTouchBarSetCycleBtn", bindingOwner, "SecureActionButtonTemplate")
    setCycleBtn:SetAttribute("type", "macro")
    setCycleBtn:SetAttribute("macrotext", "/changeactionbar [actionbar:1] 2; [actionbar:2] 3; 1")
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

local function EnsureGamepadEnabled()
    if C_CVar and C_CVar.SetCVar then
        pcall(C_CVar.SetCVar, "GamePadEnable", "1")
    elseif SetCVar then
        pcall(SetCVar, "GamePadEnable", "1")
    end
end

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        ApplyDefaults()
        EnsureGamepadEnabled()
        CreateRadialButtons()
        ApplyLayoutAndBindings()
    elseif event == "PLAYER_ENTERING_WORLD" then
        EnsureGamepadEnabled()
        ApplyLayoutAndBindings()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingLayout then
            ApplyLayoutAndBindings()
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
    elseif cmd == "reset" then
        for k, v in pairs(DEFAULTS) do db[k] = v end
        db.positions = DefaultButtonPositions()
        SetUnlocked(false)
        ApplyLayoutAndBindings()
        print("|cff38bdf8[GenshinTouchBar]|r 기본값으로 초기화되었습니다.")
    else
        print("|cff38bdf8[GenshinTouchBar]|r 명령어: /gtb (설정창) | unlock | lock | hidebar | quest | reset")
    end
end
