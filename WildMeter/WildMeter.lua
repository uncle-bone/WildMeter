-- WildMeter: configurable presentation for Blizzard's live damage meter.
-- Design and data-category mapping adapted from Details! Damage Meter's Forever parser
-- (core/parser_nocleu.lua), used with permission from the user, who reports author authorization.
-- Details! source: https://github.com/Tercioo/Details-Damage-Meter
-- Upstream LICENSE states "All rights reserved"; this adaptation does not change that notice.
-- WildMeter keeps C_DamageMeter enabled and delegates secret combat values to Blizzard's UI.

local ADDON_NAME = "WildMeter"
local ADDON_COLOR = "|cff66ccffWildMeter|r"

local DAMAGE_METER
local API = _G.C_DamageMeter
local ENUM = _G.Enum and Enum.DamageMeterType
local STYLE = _G.Enum and Enum.DamageMeterStyle
local NUMBERS = _G.Enum and Enum.DamageMeterNumbers
local SESSION = _G.Enum and Enum.DamageMeterSessionType

-- Forever declares damage-meter specIconID fields as secret values. Its stock
-- entry getters compare those fields to 0 without an issecretvalue guard.
-- Guard only those getters; keep Blizzard's native entries and live data.
local function alreadyGuarded(target)
    return target.__wildMeterSecretIconGuard or target.__wildSparkSecretIconGuard
end

local function installSecretSafeIconGetters()
    local issecretvalue = _G.issecretvalue
    local base = _G.DamageMeterEntryMixin
    local source = _G.DamageMeterSourceEntryMixin
    local spell = _G.DamageMeterSpellEntryMixin
    if type(issecretvalue) ~= "function" or not base or not source or not spell then
        return false
    end

    if not alreadyGuarded(base) then
        base.GetIconTexture = function(self)
            local specIconID = self.specIconID
            if issecretvalue(specIconID) then
                return nil
            end
            if specIconID == 0 then
                return nil
            end
            return specIconID
        end
        base.__wildMeterSecretIconGuard = true
    end

    if not alreadyGuarded(source) then
        source.GetIconAtlasElement = function(self)
            local specIconID = self.specIconID
            if not issecretvalue(specIconID) and specIconID and specIconID ~= 0 then
                return nil
            end
            local classFilename = self.classFilename
            if not classFilename or issecretvalue(classFilename) or #classFilename == 0 then
                return nil
            end
            if not _G.GetClassAtlas then
                return nil
            end
            return GetClassAtlas(classFilename)
        end
        source.__wildMeterSecretIconGuard = true
    end

    if not alreadyGuarded(spell) then
        spell.GetIconAtlasElement = function(self)
            local specIconID = self.specIconID
            if not issecretvalue(specIconID) and specIconID and specIconID ~= 0 then
                return nil
            end
            local classFilename = self.unitClassFilename
            if not classFilename or issecretvalue(classFilename) or #classFilename == 0 then
                return nil
            end
            if not _G.GetClassAtlas then
                return nil
            end
            return GetClassAtlas(classFilename)
        end
        spell.GetIconTexture = function(self)
            local specIconID = self.specIconID
            if not issecretvalue(specIconID) and specIconID and specIconID ~= 0 then
                return specIconID
            end
            if not self.spellID then
                return nil
            end
            if not (C_Spell and C_Spell.GetSpellTexture) then
                return nil
            end
            return C_Spell.GetSpellTexture(self.spellID)
        end
        spell.__wildMeterSecretIconGuard = true
    end

    return true
end

-- Categories correspond to the Forever C_DamageMeter types used by Details' no-combat-log parser.
local METRICS = {
    { key = "DamageDone", enum = "DamageDone" },
    { key = "Dps", enum = "Dps" },
    { key = "DamageTaken", enum = "DamageTaken" },
    { key = "EnemyDamageTaken", enum = "EnemyDamageTaken" },
    { key = "AvoidableDamageTaken", enum = "AvoidableDamageTaken" },
    { key = "HealingDone", enum = "HealingDone" },
    { key = "Hps", enum = "Hps" },
    { key = "Absorbs", enum = "Absorbs" },
    { key = "Interrupts", enum = "Interrupts" },
    { key = "Dispels", enum = "Dispels" },
}

local METRIC_LABELS = {
    DamageDone = "Damage done",
    Dps = "Damage per second",
    DamageTaken = "Damage taken",
    EnemyDamageTaken = "Enemy damage taken",
    AvoidableDamageTaken = "Avoidable damage taken",
    HealingDone = "Healing done",
    Hps = "Healing per second",
    Absorbs = "Absorbs",
    Interrupts = "Interrupts",
    Dispels = "Dispels",
}

local function defaultSettings()
    return {
        style = "Default",
        numbers = "Compact",
        barHeight = 18,
        barSpacing = 2,
        textScale = 1,
        windowAlpha = 1,
        backgroundAlpha = 0.85,
        classColor = true,
        icons = true,
        session = "Current",
        metric = "DamageDone",
    }
end

local function db()
    if type(_G.WildMeterDB) ~= "table" then
        _G.WildMeterDB = defaultSettings()
    end
    local value = _G.WildMeterDB
    for key, default in pairs(defaultSettings()) do
        if value[key] == nil then
            value[key] = default
        end
    end
    return value
end

local function apiReady()
    DAMAGE_METER = DAMAGE_METER or _G.DamageMeter
    local iconGuardReady = installSecretSafeIconGetters()
    return API and DAMAGE_METER and ENUM and STYLE and NUMBERS and SESSION and iconGuardReady
        and type(API.IsDamageMeterAvailable) == "function"
        and type(DAMAGE_METER.SetStyle) == "function"
end

local function getMetrics()
    local result = {}
    if not ENUM then
        return result
    end
    for _, item in ipairs(METRICS) do
        local id = ENUM[item.enum]
        if type(id) == "number" then
            result[#result + 1] = { key = item.key, id = id }
        end
    end
    return result
end

local function metricID(key)
    if not ENUM then
        return nil
    end
    for _, item in ipairs(METRICS) do
        if item.key == key then
            return ENUM[item.enum]
        end
    end
end

local function metricLabel(key)
    return METRIC_LABELS[key] or tostring(key)
end

local function apply()
    if not apiReady() then
        return false
    end
    local value = db()
    local style = STYLE[value.style]
    local numbers = NUMBERS[value.numbers]
    if style ~= nil then
        DAMAGE_METER:SetStyle(style)
    end
    if numbers ~= nil then
        DAMAGE_METER:SetNumberDisplayType(numbers)
    end
    DAMAGE_METER:SetUseClassColor(value.classColor == true)
    DAMAGE_METER:SetShowBarIcons(value.icons == true)
    DAMAGE_METER:SetBarHeight(value.barHeight)
    DAMAGE_METER:SetBarSpacing(value.barSpacing)
    DAMAGE_METER:SetTextScale(value.textScale)
    DAMAGE_METER:SetWindowAlpha(value.windowAlpha)
    DAMAGE_METER:SetBackgroundAlpha(value.backgroundAlpha)
    return true
end

-- A secondary native session window is a true popout. The native collector remains enabled;
-- no combat-log parsing, sorting, or arithmetic on secret combat values is performed here.
local function openPopout()
    if not apiReady() then
        return false
    end
    local value = db()
    local metric = metricID(value.metric or "DamageDone")
    if not metric or type(DAMAGE_METER.ShowNewSecondarySessionWindow) ~= "function" then
        return false
    end

    local before = {}
    local windows = DAMAGE_METER.GetWindowDataList and DAMAGE_METER:GetWindowDataList() or {}
    for index, data in pairs(windows) do
        if data and data.sessionWindow and data.sessionWindow:IsShown() then
            before[index] = true
        end
    end

    DAMAGE_METER:ShowNewSecondarySessionWindow()
    local created
    for index, data in pairs(windows) do
        if index ~= 1 and data and data.sessionWindow and data.sessionWindow:IsShown() and not before[index] then
            created = data.sessionWindow
            break
        end
    end
    if not created then
        return false
    end

    local session = value.session == "Overall" and SESSION.Overall or SESSION.Current
    local owner = created.GetDamageMeterOwner and created:GetDamageMeterOwner() or DAMAGE_METER
    if owner.SetSessionWindowDamageMeterType then
        owner:SetSessionWindowDamageMeterType(created, metric)
    else
        created:SetDamageMeterType(metric)
    end
    if owner.SetSessionWindowSessionID then
        owner:SetSessionWindowSessionID(created, session, nil)
    else
        created:SetSession(session, nil)
    end
    if created.RefreshLayout then
        created:RefreshLayout()
    end
    return true
end

local function openMeter()
    if not apiReady() then
        return false
    end
    if DAMAGE_METER:IsShown() then
        DAMAGE_METER:Hide()
    else
        DAMAGE_METER:Show()
    end
    return true
end

local frame
local statusText
local metricButton
local sessionButton
local popoutButton
local showButton

local function refreshUI()
    if not frame then
        return
    end
    local value = db()
    if apiReady() then
        statusText:SetText("Blizzard's damage-meter API is available. WildMeter does not switch off its collection setting.")
        statusText:SetTextColor(0.6, 0.9, 0.6)
    else
        statusText:SetText("Blizzard's damage-meter API is not available in this client session. WildMeter cannot produce live readings without it.")
        statusText:SetTextColor(0.95, 0.7, 0.4)
    end
    metricButton:SetText("Metric for the next popout: " .. metricLabel(value.metric))
    sessionButton:SetText("Session for the next popout: " .. (value.session == "Overall" and "Overall session" or "Current session"))
    if apiReady() then
        popoutButton:Enable()
        showButton:Enable()
    else
        popoutButton:Disable()
        showButton:Disable()
    end
end

local function createFrame()
    if frame then
        return frame
    end
    frame = CreateFrame("Frame", "WildMeterFrame", UIParent)
    frame:SetSize(440, 380)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    frame:Hide()

    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.06, 0.08, 0.94)

    local accent = frame:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT", 0, 0)
    accent:SetPoint("TOPRIGHT", 0, 0)
    accent:SetHeight(2)
    accent:SetColorTexture(0.25, 0.65, 0.9, 0.9)

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("WildMeter")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 4, 4)

    statusText = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", 16, -44)
    statusText:SetWidth(408)
    statusText:SetJustifyH("LEFT")
    statusText:SetWordWrap(true)

    local note = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", 16, -92)
    note:SetWidth(408)
    note:SetJustifyH("LEFT")
    note:SetWordWrap(true)
    note:SetTextColor(0.8, 0.8, 0.8)
    note:SetText("WildMeter customizes the presentation of Blizzard's live damage meter without replacing its data collection. Click a source row for Blizzard's spell breakdown where available. Blizzard renders the protected combat values.")

    local function newButton(text, y, width)
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(width, 24)
        button:SetPoint("TOPLEFT", 16, y)
        button:SetText(text)
        return button
    end

    metricButton = newButton("", -160, 408)
    metricButton:SetScript("OnClick", function()
        local value = db()
        local metrics = getMetrics()
        if #metrics == 0 then
            return
        end
        local index = 1
        for i, item in ipairs(metrics) do
            if item.key == value.metric then
                index = i
                break
            end
        end
        index = index % #metrics + 1
        value.metric = metrics[index].key
        refreshUI()
    end)

    sessionButton = newButton("", -192, 408)
    sessionButton:SetScript("OnClick", function()
        local value = db()
        value.session = value.session == "Overall" and "Current" or "Overall"
        refreshUI()
    end)

    popoutButton = newButton("Open selected popout", -232, 198)
    popoutButton:SetScript("OnClick", function()
        if not openPopout() then
            print(ADDON_COLOR .. ": no free Blizzard meter popout is available.")
        end
    end)

    showButton = newButton("Show or hide Blizzard meter", -232, 198)
    showButton:ClearAllPoints()
    showButton:SetPoint("TOPLEFT", 226, -232)
    showButton:SetScript("OnClick", function()
        if not openMeter() then
            print(ADDON_COLOR .. ": Blizzard's damage-meter API is not available.")
        end
    end)

    local resetButton = newButton("Reset settings", -264, 198)
    resetButton:SetScript("OnClick", function()
        _G.WildMeterDB = defaultSettings()
        apply()
        refreshUI()
        print(ADDON_COLOR .. ": settings reset to defaults.")
    end)

    local help = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    help:SetPoint("TOPLEFT", 16, -300)
    help:SetWidth(408)
    help:SetJustifyH("LEFT")
    help:SetWordWrap(true)
    help:SetTextColor(0.65, 0.65, 0.65)
    help:SetText("/wm opens or closes this window. /wm popout opens a second Blizzard meter window. /wm show shows or hides the Blizzard meter. /wm reset restores the default settings.")

    frame:SetScript("OnShow", refreshUI)
    return frame
end

local function toggleFrame()
    local window = createFrame()
    if window:IsShown() then
        window:Hide()
    else
        refreshUI()
        window:Show()
    end
end

SLASH_WILDMETER1 = "/wm"
SLASH_WILDMETER2 = "/wildmeter"
SlashCmdList["WILDMETER"] = function(message)
    message = string.lower((message or ""):match("^%s*(.-)%s*$") or "")
    if message == "popout" then
        if not openPopout() then
            print(ADDON_COLOR .. ": no free Blizzard meter popout is available.")
        end
    elseif message == "show" then
        if not openMeter() then
            print(ADDON_COLOR .. ": Blizzard's damage-meter API is not available.")
        end
    elseif message == "reset" then
        _G.WildMeterDB = defaultSettings()
        apply()
        refreshUI()
        print(ADDON_COLOR .. ": settings reset to defaults.")
    elseif message == "help" then
        print(ADDON_COLOR .. ": /wm opens or closes this window. /wm popout opens a second Blizzard meter window. /wm show shows or hides the Blizzard meter. /wm reset restores the default settings.")
    else
        toggleFrame()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("DAMAGE_METER_COMBAT_SESSION_UPDATED")
events:RegisterEvent("DAMAGE_METER_CURRENT_SESSION_UPDATED")
events:RegisterEvent("DAMAGE_METER_RESET")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            db()
            if C_Timer and C_Timer.After then
                C_Timer.After(0, apply)
            else
                apply()
            end
        end
    elseif event == "PLAYER_LOGIN" then
        db()
        if C_Timer and C_Timer.After then
            C_Timer.After(1, apply)
        else
            apply()
        end
        print(ADDON_COLOR .. ": loaded. Type /wm to open WildMeter.")
    elseif apiReady() then
        -- The native window refreshes itself. Re-apply only presentation settings, never data state.
        apply()
    end
end)
