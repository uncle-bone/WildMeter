local ADDON_NAME, WM = ...
_G.WildMeter = WM

WM.VERSION = "1.0.1"

-- Values from Enum.DamageMeterType (Forever 1.60.1). The fallback numbers match the docs.
local DMType = (Enum and Enum.DamageMeterType) or {}
WM.TYPE_DAMAGE_DONE = DMType.DamageDone or 0
WM.TYPE_DPS = DMType.Dps or 1
WM.TYPE_HEALING_DONE = DMType.HealingDone or 2
WM.TYPE_HPS = DMType.Hps or 3
WM.TYPE_ABSORBS = DMType.Absorbs or 4
WM.TYPE_INTERRUPTS = DMType.Interrupts or 5
WM.TYPE_DISPELS = DMType.Dispels or 6
WM.TYPE_DAMAGE_TAKEN = DMType.DamageTaken or 7
WM.TYPE_AVOIDABLE = DMType.AvoidableDamageTaken or 8
WM.TYPE_DEATHS = DMType.Deaths or 9
WM.TYPE_ENEMY_DAMAGE_TAKEN = DMType.EnemyDamageTaken or 10

local DMSession = (Enum and Enum.DamageMeterSessionType) or {}
WM.SESSION_OVERALL = DMSession.Overall or 0
WM.SESSION_CURRENT = DMSession.Current or 1

WM.TYPES = {
    { value = WM.TYPE_DAMAGE_DONE, key = "damage", name = "Damage Done" },
    { value = WM.TYPE_DPS, key = "dps", name = "DPS" },
    { value = WM.TYPE_HEALING_DONE, key = "healing", name = "Healing Done" },
    { value = WM.TYPE_HPS, key = "hps", name = "HPS" },
    { value = WM.TYPE_ABSORBS, key = "absorbs", name = "Absorbs" },
    { value = WM.TYPE_INTERRUPTS, key = "interrupts", name = "Interrupts" },
    { value = WM.TYPE_DISPELS, key = "dispels", name = "Dispels" },
    { value = WM.TYPE_DAMAGE_TAKEN, key = "damagetaken", name = "Damage Taken" },
    { value = WM.TYPE_AVOIDABLE, key = "avoidable", name = "Avoidable Damage Taken" },
    { value = WM.TYPE_DEATHS, key = "deaths", name = "Deaths" },
    { value = WM.TYPE_ENEMY_DAMAGE_TAKEN, key = "enemydamagetaken", name = "Enemy Damage Taken" },
}

function WM.GetTypeName(value)
    for i = 1, #WM.TYPES do
        if WM.TYPES[i].value == value then
            return WM.TYPES[i].name
        end
    end
    return "Unknown"
end

-- Theme and media. The look follows Details! Damage Meter, but all textures are WildMeter's own.
WM.THEME = {
    rowHeight = 21,
    rowSpacing = 1,
    headerHeight = 24,
    font = "Fonts\\ARIALN.TTF",
    fontRow = 15,
    fontHeader = 13,
    bg = { 0.243, 0.2352, 0.2588, 0.6901 },
    headerBg = { 0.165, 0.16, 0.178, 0.85 },
    border = { 1, 1, 1, 0.16 },
    white = "Interface\\Buttons\\WHITE8X8",
    highlight = "Interface\\FriendsFrame\\UI-FriendsList-Highlight",
}

WM.MEDIA = {
    bar = "Interface\\AddOns\\WildMeter\\Media\\bar.tga",
    rowbg = "Interface\\AddOns\\WildMeter\\Media\\rowbg.tga",
    iconType = "Interface\\AddOns\\WildMeter\\Media\\icon_type.tga",
    iconSession = "Interface\\AddOns\\WildMeter\\Media\\icon_session.tga",
    iconReset = "Interface\\AddOns\\WildMeter\\Media\\icon_reset.tga",
    iconClose = "Interface\\AddOns\\WildMeter\\Media\\icon_close.tga",
}

-------------------------------------------------------------------------------
-- Secret-value helpers (WoW Forever 1.60.1)
-------------------------------------------------------------------------------

local issecretvalue = _G.issecretvalue

-- Safe on secret values and on nil.
function WM.IsSecret(value)
    if issecretvalue then
        return issecretvalue(value) and true or false
    end
    return false
end

-- Returns a plain string, or a secret string when the input is secret.
function WM.FormatAmount(value)
    if type(value) == "nil" then
        return "0"
    end
    if type(AbbreviateLargeNumbers) == "function" then
        return AbbreviateLargeNumbers(value)
    end
    return "0"
end

-- Use only with plain numbers.
function WM.FormatDuration(seconds)
    if type(seconds) ~= "number" or seconds < 0 then
        return ""
    end
    local m = math.floor(seconds / 60)
    local s = math.floor(seconds % 60)
    return string.format("%d:%02d", m, s)
end

function WM.Print(message)
    print("|cff00ff96WildMeter:|r " .. tostring(message))
end

function WM.IsDamageMeterAvailable()
    if type(C_DamageMeter) ~= "table" then
        return false, "The Blizzard damage meter API is not in this game client."
    end
    if type(C_DamageMeter.IsDamageMeterAvailable) == "function" then
        local ok, reason = C_DamageMeter.IsDamageMeterAvailable()
        if ok then
            return true
        end
        return false, reason or "Damage meter is not available."
    end
    return true
end

-------------------------------------------------------------------------------
-- Class colors and icons
-------------------------------------------------------------------------------

local FALLBACK_CLASS_COLORS = {
    WARRIOR = { 0.78, 0.61, 0.43 },
    PALADIN = { 0.96, 0.55, 0.73 },
    HUNTER = { 0.67, 0.83, 0.45 },
    ROGUE = { 1.00, 0.96, 0.41 },
    PRIEST = { 1.00, 1.00, 1.00 },
    DEATHKNIGHT = { 0.77, 0.12, 0.23 },
    SHAMAN = { 0.00, 0.44, 0.87 },
    MAGE = { 0.25, 0.78, 0.92 },
    WARLOCK = { 0.53, 0.53, 0.93 },
    MONK = { 0.00, 1.00, 0.59 },
    DRUID = { 1.00, 0.49, 0.04 },
    DEMONHUNTER = { 0.64, 0.19, 0.79 },
    EVOKER = { 0.20, 0.58, 0.50 },
}

function WM.GetClassColor(classFile)
    if WM.IsSecret(classFile) or type(classFile) ~= "string" or classFile == "" then
        return 1, 1, 1
    end
    local colors = _G.RAID_CLASS_COLORS
    if type(colors) == "table" then
        local c = colors[classFile]
        if type(c) == "table" then
            return c.r or c[1] or 1, c.g or c[2] or 1, c.b or c[3] or 1
        end
    end
    local f = FALLBACK_CLASS_COLORS[classFile]
    if f then
        return f[1], f[2], f[3]
    end
    return 1, 1, 1
end

local QUESTION_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

function WM.SetClassIcon(texture, classFile)
    if not WM.IsSecret(classFile) and type(classFile) == "string" and classFile ~= "" then
        if type(GetClassAtlas) == "function" and type(texture.SetAtlas) == "function" then
            local atlas = GetClassAtlas(classFile)
            if atlas then
                texture:SetAtlas(atlas)
                return
            end
        end
    end
    texture:SetTexture(QUESTION_ICON)
    texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

-------------------------------------------------------------------------------
-- Window building blocks (Details! style)
-------------------------------------------------------------------------------

local function ApplyFont(fontString, size)
    fontString:SetFont(WM.THEME.font, size)
    if type(fontString.SetShadowColor) == "function" then
        fontString:SetShadowColor(0, 0, 0, 0.9)
    end
    if type(fontString.SetShadowOffset) == "function" then
        fontString:SetShadowOffset(1, -1)
    end
end

local function NoWrap(fontString)
    if type(fontString.SetWordWrap) == "function" then
        fontString:SetWordWrap(false)
    end
end

-- Uses the native backdrop when the client has it, else plain textures.
function WM.ApplyWindowBackdrop(frame, r, g, b, a, br, bg, bb, ba)
    if type(frame.SetBackdrop) == "function" then
        frame:SetBackdrop({ bgFile = WM.THEME.white, edgeFile = WM.THEME.white, edgeSize = 1 })
        if type(frame.SetBackdropColor) == "function" then
            frame:SetBackdropColor(r, g, b, a)
        end
        if type(frame.SetBackdropBorderColor) == "function" then
            frame:SetBackdropBorderColor(br or 1, bg or 1, bb or 1, ba or 0.16)
        end
        return
    end
    local er, eg, eb, ea = br or 1, bg or 1, bb or 1, ba or 0.16
    local bgTex = frame:CreateTexture(nil, "BACKGROUND")
    bgTex:SetAllPoints()
    bgTex:SetTexture(WM.THEME.white)
    bgTex:SetVertexColor(r, g, b, a)
    local top = frame:CreateTexture(nil, "BORDER")
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    top:SetHeight(1)
    top:SetTexture(WM.THEME.white)
    top:SetVertexColor(er, eg, eb, ea)
    local bottom = frame:CreateTexture(nil, "BORDER")
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(1)
    bottom:SetTexture(WM.THEME.white)
    bottom:SetVertexColor(er, eg, eb, ea)
    local left = frame:CreateTexture(nil, "BORDER")
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    left:SetWidth(1)
    left:SetTexture(WM.THEME.white)
    left:SetVertexColor(er, eg, eb, ea)
    local right = frame:CreateTexture(nil, "BORDER")
    right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    right:SetWidth(1)
    right:SetTexture(WM.THEME.white)
    right:SetVertexColor(er, eg, eb, ea)
end

function WM.CreateIconButton(parent, texturePath, size)
    local s = size or 16
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(s, s)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture(texturePath)
    icon:SetVertexColor(1, 1, 1, 0.85)
    button.icon = icon
    local highlight = button:CreateTexture(nil, "OVERLAY")
    highlight:SetAllPoints()
    highlight:SetTexture(WM.THEME.white)
    highlight:SetVertexColor(1, 1, 1, 0.22)
    highlight:Hide()
    button:SetScript("OnEnter", function(self)
        icon:SetVertexColor(1, 1, 1, 1)
        highlight:Show()
        if self.tooltip and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(self.tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    button:SetScript("OnLeave", function(self)
        icon:SetVertexColor(1, 1, 1, 0.85)
        highlight:Hide()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    return button
end

function WM.RestorePosition(frame, db)
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", db.left or 0, db.bottom or 0)
end

function WM.SavePosition(frame, db)
    local left = frame:GetLeft()
    local bottom = frame:GetBottom()
    if type(left) ~= "number" or type(bottom) ~= "number" then
        return
    end
    local uleft = UIParent:GetLeft() or 0
    local ubottom = UIParent:GetBottom() or 0
    db.left = math.floor(left - uleft + 0.5)
    db.bottom = math.floor(bottom - ubottom + 0.5)
end

function WM.CreateWindow(name, db, titleText)
    local frame = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    frame:SetSize(db.width, db.height)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    if type(frame.SetResizable) == "function" then
        frame:SetResizable(true)
    end
    if type(frame.SetResizeBounds) == "function" then
        frame:SetResizeBounds(220, 120, 720, 800)
    else
        if type(frame.SetMinResize) == "function" then
            frame:SetMinResize(220, 120)
        end
        if type(frame.SetMaxResize) == "function" then
            frame:SetMaxResize(720, 800)
        end
    end
    WM.ApplyWindowBackdrop(frame, WM.THEME.bg[1], WM.THEME.bg[2], WM.THEME.bg[3], WM.THEME.bg[4], WM.THEME.border[1], WM.THEME.border[2], WM.THEME.border[3], WM.THEME.border[4])
    frame:EnableMouse(true)
    frame:Hide()

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    header:SetHeight(WM.THEME.headerHeight)
    header:SetFrameLevel(frame:GetFrameLevel() + 3)
    header:EnableMouse(true)
    header:SetMovable(true)

    local headerBg = header:CreateTexture(nil, "BACKGROUND")
    headerBg:SetAllPoints()
    headerBg:SetTexture(WM.THEME.white)
    headerBg:SetVertexColor(WM.THEME.headerBg[1], WM.THEME.headerBg[2], WM.THEME.headerBg[3], WM.THEME.headerBg[4])

    local headerLine = header:CreateTexture(nil, "ARTWORK")
    headerLine:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    headerLine:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    headerLine:SetHeight(1)
    headerLine:SetTexture(WM.THEME.white)
    headerLine:SetVertexColor(1, 1, 1, 0.12)

    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -1)
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    body:SetFrameLevel(frame:GetFrameLevel() + 1)

    local title = header:CreateFontString(nil, "OVERLAY")
    ApplyFont(title, WM.THEME.fontHeader)
    title:SetTextColor(1, 1, 1, 1)
    title:SetText(titleText or "")
    title:SetJustifyH("LEFT")
    title:SetPoint("LEFT", header, "LEFT", 8, 0)
    NoWrap(title)

    local info = header:CreateFontString(nil, "OVERLAY")
    ApplyFont(info, WM.THEME.fontHeader)
    info:SetTextColor(1, 0.82, 0, 1)
    info:SetJustifyH("RIGHT")
    NoWrap(info)

    local timer = header:CreateFontString(nil, "OVERLAY")
    ApplyFont(timer, WM.THEME.fontHeader)
    timer:SetTextColor(0.85, 0.85, 0.85, 1)
    timer:SetPoint("LEFT", title, "RIGHT", 8, 0)

    local closeBtn = WM.CreateIconButton(header, WM.MEDIA.iconClose, 16)
    closeBtn:SetPoint("RIGHT", header, "RIGHT", -4, 0)
    info:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)

    local status = body:CreateFontString(nil, "OVERLAY")
    ApplyFont(status, WM.THEME.fontRow)
    status:SetTextColor(0.85, 0.85, 0.85, 1)
    status:SetPoint("CENTER", body, "CENTER", 0, 0)
    status:SetJustifyH("CENTER")
    status:Hide()

    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetFrameLevel(frame:GetFrameLevel() + 5)

    local win = {
        frame = frame,
        header = header,
        body = body,
        title = title,
        info = info,
        timer = timer,
        status = status,
        closeBtn = closeBtn,
        grip = grip,
        db = db,
    }

    header:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" and not db.locked then
            frame:StartMoving()
        end
    end)
    header:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" then
            frame:StopMovingOrSizing()
            WM.SavePosition(frame, db)
        end
    end)
    grip:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" and not db.locked then
            frame:StartSizing("BOTTOMRIGHT")
        end
    end)
    grip:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" then
            frame:StopMovingOrSizing()
            db.width = math.floor(frame:GetWidth() + 0.5)
            db.height = math.floor(frame:GetHeight() + 0.5)
            WM.SavePosition(frame, db)
            if win.OnResize then
                win:OnResize()
            end
        end
    end)

    function win:UpdateLock()
        if db.locked then
            grip:Hide()
        else
            grip:Show()
        end
    end
    function win:ShowStatus(text)
        status:SetText(text or "")
        status:Show()
    end
    function win:HideStatus()
        status:SetText("")
        status:Hide()
    end

    WM.RestorePosition(frame, db)
    win:UpdateLock()
    return win
end

-- Creates one list row: background, hover highlight, icon, status bar, name and value text.
function WM.CreateRow(parent, withMouse)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(WM.THEME.rowHeight)
    row:RegisterForClicks("LeftButtonUp")
    if withMouse then
        row:EnableMouse(true)
    else
        row:EnableMouse(false)
    end

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(WM.MEDIA.rowbg)
    row.bg = bg

    local highlight = row:CreateTexture(nil, "OVERLAY")
    highlight:SetAllPoints()
    highlight:SetTexture(WM.THEME.highlight)
    highlight:SetBlendMode("ADD")
    highlight:SetAlpha(0.25)
    highlight:Hide()
    row.highlight = highlight

    row:SetScript("OnEnter", function(self)
        if self:IsMouseEnabled() then
            highlight:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        highlight:Hide()
    end)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(WM.THEME.rowHeight, WM.THEME.rowHeight)
    icon:SetPoint("LEFT", row, "LEFT", 0, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local bar = CreateFrame("StatusBar", nil, row)
    bar:SetStatusBarTexture(WM.MEDIA.bar)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:SetPoint("TOPLEFT", row, "TOPLEFT", WM.THEME.rowHeight, 0)
    bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.bar = bar

    local name = bar:CreateFontString(nil, "OVERLAY")
    ApplyFont(name, WM.THEME.fontRow)
    name:SetTextColor(1, 1, 1, 1)
    name:SetJustifyH("LEFT")
    NoWrap(name)
    name:SetPoint("LEFT", bar, "LEFT", 4, 0)
    row.name = name

    local value = bar:CreateFontString(nil, "OVERLAY")
    ApplyFont(value, WM.THEME.fontRow)
    value:SetTextColor(1, 1, 1, 1)
    value:SetJustifyH("RIGHT")
    NoWrap(value)
    value:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    row.value = value

    name:SetPoint("RIGHT", value, "LEFT", -6, 0)

    return row
end

-------------------------------------------------------------------------------
-- Dropdown menu
-------------------------------------------------------------------------------

local menu

function WM.HideMenu()
    if WM.menu then
        WM.menu:Hide()
    end
    if WM.menuCatcher then
        WM.menuCatcher:Hide()
    end
end

function WM.ShowMenu(anchor, items, width)
    WM.HideMenu()
    if not WM.menu then
        menu = CreateFrame("Frame", "WildMeterMenu", UIParent, "BackdropTemplate")
        menu:SetFrameStrata("DIALOG")
        menu:SetFrameLevel(50)
        WM.ApplyWindowBackdrop(menu, 0.10, 0.10, 0.11, 0.96, 1, 1, 1, 0.2)
        menu.rows = {}
        menu:Hide()
        WM.menu = menu

        local catcher = CreateFrame("Frame", nil, UIParent)
        catcher:SetAllPoints(UIParent)
        catcher:SetFrameStrata("DIALOG")
        catcher:SetFrameLevel(1)
        catcher:EnableMouse(true)
        catcher:Hide()
        catcher:SetScript("OnMouseDown", function()
            WM.HideMenu()
        end)
        WM.menuCatcher = catcher
    end

    local menuFrame = WM.menu
    local rowHeight = 20
    local total = #items
    if total < 1 then
        return
    end
    menuFrame:SetWidth(width or 200)
    menuFrame:SetHeight(total * rowHeight + 8)
    menuFrame:ClearAllPoints()
    menuFrame:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)

    for i = 1, total do
        local row = menuFrame.rows[i]
        if not row then
            row = CreateFrame("Button", nil, menuFrame)
            row:SetHeight(rowHeight)
            row.text = row:CreateFontString(nil, "OVERLAY")
            ApplyFont(row.text, WM.THEME.fontHeader)
            row.text:SetPoint("LEFT", row, "LEFT", 4, 0)
            row.text:SetPoint("RIGHT", row, "RIGHT", -4, 0)
            row.text:SetJustifyH("LEFT")
            row.hl = row:CreateTexture(nil, "OVERLAY")
            row.hl:SetAllPoints()
            row.hl:SetTexture(WM.THEME.white)
            row.hl:SetVertexColor(1, 1, 1, 0.14)
            row.hl:Hide()
            row:SetScript("OnEnter", function(self) self.hl:Show() end)
            row:SetScript("OnLeave", function(self) self.hl:Hide() end)
            menuFrame.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", menuFrame, "TOPLEFT", 4, -(i - 1) * rowHeight - 4)
        row:SetPoint("TOPRIGHT", menuFrame, "TOPRIGHT", -4, -(i - 1) * rowHeight - 4)
        local item = items[i]
        row.text:SetText(item.text or "")
        if item.checked then
            row.text:SetTextColor(1, 0.82, 0, 1)
        else
            row.text:SetTextColor(1, 1, 1, 0.92)
        end
        row:SetScript("OnClick", function()
            WM.HideMenu()
            if item.onClick then
                item.onClick()
            end
        end)
        row:Show()
    end
    for i = total + 1, #menuFrame.rows do
        menuFrame.rows[i]:Hide()
    end

    menuFrame:Show()
    local bottom = menuFrame:GetBottom()
    if type(bottom) == "number" and bottom < 0 then
        menuFrame:ClearAllPoints()
        menuFrame:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 2)
    end
    WM.menuCatcher:Show()
end

-------------------------------------------------------------------------------
-- Saved settings
-------------------------------------------------------------------------------

local DB_DEFAULTS = {
    meter = {
        width = 320,
        height = 250,
        type = WM.TYPE_DAMAGE_DONE,
        sessionKind = "current",
        locked = false,
        show = true,
    },
    threat = {
        width = 300,
        height = 200,
        locked = false,
        enabled = true,
        onlyInCombat = true,
        useFocus = false,
        hidePullBar = false,
        absoluteMode = false,
        useClassColors = false,
        updateSpeed = 0.3,
    },
    breakdown = {
        width = 320,
        height = 260,
        locked = false,
    },
}

function WM.InitDB()
    local db = _G.WildMeterDB
    if type(db) ~= "table" then
        db = {}
        _G.WildMeterDB = db
    end
    WM.db = db
    for section, defaults in pairs(DB_DEFAULTS) do
        local t = db[section]
        if type(t) ~= "table" then
            t = {}
            db[section] = t
        end
        for k, v in pairs(defaults) do
            if t[k] == nil then
                t[k] = v
            end
        end
    end
    local meter = db.meter
    if type(meter.sessionKind) ~= "string" then
        meter.sessionKind = "current"
    end
    if type(meter.width) ~= "number" then meter.width = 320 end
    if type(meter.height) ~= "number" then meter.height = 250 end
    if type(meter.left) ~= "number" or type(meter.bottom) ~= "number" then
        meter.left = math.floor((UIParent:GetWidth() - meter.width) / 2) - 180
        meter.bottom = math.floor((UIParent:GetHeight() - meter.height) / 2)
    end
    local threat = db.threat
    if type(threat.width) ~= "number" then threat.width = 300 end
    if type(threat.height) ~= "number" then threat.height = 200 end
    if type(threat.left) ~= "number" or type(threat.bottom) ~= "number" then
        threat.left = meter.left + meter.width + 20
        threat.bottom = meter.bottom
    end
    local breakdown = db.breakdown
    if type(breakdown.width) ~= "number" then breakdown.width = 320 end
    if type(breakdown.height) ~= "number" then breakdown.height = 260 end
    if type(breakdown.left) ~= "number" or type(breakdown.bottom) ~= "number" then
        breakdown.left = meter.left + meter.width + 20
        breakdown.bottom = meter.bottom
    end
end

function WM.GetSessionLabel()
    local m = WM.db.meter
    if m.sessionKind == "overall" then
        return "Overall"
    elseif m.sessionKind == "id" and m.sessionID then
        return "Session #" .. tostring(m.sessionID)
    end
    return "Current"
end

-------------------------------------------------------------------------------
-- Slash commands
-------------------------------------------------------------------------------

local THREAT_HELP = "Threat commands: /wm threat, /wm threat always, /wm threat focus, /wm threat class, /wm threat absolute, /wm threat pull, /wm threat speed <0.1-3>, /wm threat lock, /wm threat unlock"

local function RefreshMeter()
    if WM.Meter then
        WM.Meter:UpdateVisibility()
        WM.Meter:Refresh()
    end
end

local function RefreshThreat()
    if WM.Threat then
        WM.Threat:UpdateVisibility()
        if WM.Threat.win.frame:IsShown() then
            WM.Threat:Refresh()
        end
    end
end

function WM.HandleSlash(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd and cmd:lower() or ""
    rest = rest or ""
    local db = WM.db

    if cmd == "" or cmd == "toggle" then
        db.meter.show = not db.meter.show
        RefreshMeter()
        WM.Print("Damage meter " .. (db.meter.show and "shown." or "hidden."))

    elseif cmd == "show" then
        db.meter.show = true
        RefreshMeter()

    elseif cmd == "hide" then
        db.meter.show = false
        RefreshMeter()

    elseif cmd == "reset" then
        if type(C_DamageMeter) == "table" and type(C_DamageMeter.ResetAllCombatSessions) == "function" then
            C_DamageMeter.ResetAllCombatSessions()
            WM.Print("All combat sessions reset.")
        else
            WM.Print("Damage meter API is not available.")
        end

    elseif cmd == "lock" or cmd == "unlock" then
        local locked = (cmd == "lock")
        db.meter.locked = locked
        db.threat.locked = locked
        if WM.Meter and WM.Meter.win then WM.Meter.win:UpdateLock() end
        if WM.Threat and WM.Threat.win then WM.Threat.win:UpdateLock() end
        WM.Print(locked and "Windows locked." or "Windows unlocked. Drag a title bar to move a window.")

    elseif cmd == "type" then
        local key = rest:lower()
        for i = 1, #WM.TYPES do
            local t = WM.TYPES[i]
            if t.key == key or t.name:lower() == key then
                db.meter.type = t.value
                if WM.Meter then WM.Meter:SetTypeChanged() end
                WM.Print("Meter type: " .. t.name)
                return
            end
        end
        WM.Print("Unknown type. Types: damage, dps, healing, hps, absorbs, interrupts, dispels, damagetaken, avoidable, deaths, enemydamagetaken")

    elseif cmd == "session" then
        local kind = rest:lower()
        if kind == "overall" then
            db.meter.sessionKind = "overall"
            db.meter.sessionID = nil
        elseif kind == "current" then
            db.meter.sessionKind = "current"
            db.meter.sessionID = nil
        else
            WM.Print("Usage: /wm session overall|current")
            return
        end
        if WM.Meter then WM.Meter:SessionChanged() end
        WM.Print("Session: " .. WM.GetSessionLabel())

    elseif cmd == "threat" then
        local sub, subArg = rest:match("^%s*(%S*)%s*(.-)%s*$")
        sub = sub and sub:lower() or ""
        subArg = subArg or ""
        if sub == "" then
            db.threat.enabled = not db.threat.enabled
            RefreshThreat()
            WM.Print("Threat meter " .. (db.threat.enabled and "on." or "off."))
        elseif sub == "always" then
            db.threat.onlyInCombat = not db.threat.onlyInCombat
            RefreshThreat()
            WM.Print("Threat meter always visible: " .. (db.threat.onlyInCombat and "no." or "yes."))
        elseif sub == "focus" then
            db.threat.useFocus = not db.threat.useFocus
            RefreshThreat()
            WM.Print("Threat tracks focus target: " .. (db.threat.useFocus and "yes." or "no."))
        elseif sub == "class" then
            db.threat.useClassColors = not db.threat.useClassColors
            RefreshThreat()
            WM.Print("Threat uses class colors: " .. (db.threat.useClassColors and "yes." or "no."))
        elseif sub == "absolute" then
            db.threat.absoluteMode = not db.threat.absoluteMode
            RefreshThreat()
            WM.Print("Threat shows absolute percentages: " .. (db.threat.absoluteMode and "yes." or "no."))
        elseif sub == "pull" then
            db.threat.hidePullBar = not db.threat.hidePullBar
            RefreshThreat()
            WM.Print("Threat pull bars: " .. (db.threat.hidePullBar and "off." or "on."))
        elseif sub == "speed" then
            local value = tonumber(subArg)
            if value then
                if value < 0.1 then value = 0.1 end
                if value > 3 then value = 3 end
                db.threat.updateSpeed = value
                WM.Print("Threat update speed: " .. tostring(value) .. " seconds.")
            else
                WM.Print("Threat update speed: " .. tostring(db.threat.updateSpeed) .. " seconds.")
            end
        elseif sub == "lock" or sub == "unlock" then
            db.threat.locked = (sub == "lock")
            if WM.Threat and WM.Threat.win then WM.Threat.win:UpdateLock() end
            WM.Print("Threat window " .. (db.threat.locked and "locked." or "unlocked."))
        else
            WM.Print(THREAT_HELP)
        end

    elseif cmd == "status" then
        local ok, reason = WM.IsDamageMeterAvailable()
        WM.Print("Meter: " .. (db.meter.show and "shown" or "hidden") .. ", " .. WM.GetTypeName(db.meter.type) .. ", " .. WM.GetSessionLabel())
        if ok then
            WM.Print("Damage meter API: available.")
        else
            WM.Print("Damage meter API: not available. " .. tostring(reason or ""))
        end
        WM.Print("Threat: " .. (db.threat.enabled and "on" or "off") .. ", combat only: " .. (db.threat.onlyInCombat and "yes" or "no") .. ", focus: " .. (db.threat.useFocus and "yes" or "no"))

    elseif cmd == "help" then
        WM.Print("/wm or /wildmeter - show or hide the damage meter")
        WM.Print("/wm reset - reset all combat sessions")
        WM.Print("/wm type <damage|dps|healing|hps|absorbs|interrupts|dispels|damagetaken|avoidable|deaths|enemydamagetaken>")
        WM.Print("/wm session <overall|current>")
        WM.Print("/wm lock, /wm unlock - lock or unlock window move and resize")
        WM.Print(THREAT_HELP)

    else
        WM.Print("Unknown command. Type /wm help.")
    end
end

function WM.InitSlash()
    SLASH_WILDMETER1 = "/wm"
    SLASH_WILDMETER2 = "/wildmeter"
    SlashCmdList["WILDMETER"] = function(msg)
        WM.HandleSlash(msg)
    end
end

-------------------------------------------------------------------------------
-- Event dispatch
-------------------------------------------------------------------------------

function WM.Dispatch(event, ...)
    if WM.Meter and WM.Meter.OnEvent then
        WM.Meter:OnEvent(event, ...)
    end
    if WM.Breakdown and WM.Breakdown.OnEvent then
        WM.Breakdown:OnEvent(event, ...)
    end
    if WM.Threat and WM.Threat.OnEvent then
        WM.Threat:OnEvent(event, ...)
    end
end

local CORE_EVENTS = {
    "DAMAGE_METER_COMBAT_SESSION_UPDATED",
    "DAMAGE_METER_CURRENT_SESSION_UPDATED",
    "DAMAGE_METER_RESET",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_IN_COMBAT_CHANGED",
    "GROUP_ROSTER_UPDATE",
    "PLAYER_TARGET_CHANGED",
    "UNIT_THREAT_LIST_UPDATE",
    "UNIT_THREAT_SITUATION_UPDATE",
    "PLAYER_ENTERING_WORLD",
}

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local addonName = ...
        if addonName == ADDON_NAME then
            WM.InitDB()
        end
    elseif event == "PLAYER_LOGIN" then
        WM.InitDB()
        if WM.InitMeter then
            WM.InitMeter()
        end
        if WM.InitBreakdown then
            WM.InitBreakdown()
        end
        if WM.InitThreat then
            WM.InitThreat()
        end
        WM.InitSlash()
        for i = 1, #CORE_EVENTS do
            pcall(eventFrame.RegisterEvent, eventFrame, CORE_EVENTS[i])
        end
        WM.Dispatch("PLAYER_LOGIN")
    else
        WM.Dispatch(event, ...)
    end
end)
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
