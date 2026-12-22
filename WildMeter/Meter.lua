local ADDON_NAME, WM = ...
local T = WM.THEME

-- WildMeter main damage meter window and spell details window.
-- All live refreshes follow one rule: secret values only go into widget setters
-- (SetText, SetValue, SetMinMaxValues, SetStatusBarColor with plain colors).
-- Sorting, percentages and other math run only on plain values.

WM.Meter = {
    rows = {},
    offset = 0,
    sources = {},
    count = 0,
    dirty = false,
}

local function IsRateType(meterType)
    return meterType == WM.TYPE_DPS or meterType == WM.TYPE_HPS
end

local function SuppressIcon(meterType)
    return meterType == WM.TYPE_ENEMY_DAMAGE_TAKEN
end

local function SuppressPerSecond(meterType)
    return meterType == WM.TYPE_INTERRUPTS or meterType == WM.TYPE_DISPELS
end

local function AlwaysShowsPlayer(meterType)
    return meterType ~= WM.TYPE_DEATHS and meterType ~= WM.TYPE_ENEMY_DAMAGE_TAKEN
end

local function GetSession(db)
    if db.sessionKind == "id" and db.sessionID then
        return C_DamageMeter.GetCombatSessionFromID(db.sessionID, db.type)
    elseif db.sessionKind == "overall" then
        return C_DamageMeter.GetCombatSessionFromType(WM.SESSION_OVERALL, db.type)
    end
    return C_DamageMeter.GetCombatSessionFromType(WM.SESSION_CURRENT, db.type)
end

local function GetSourceValueText(source, session, meterType)
    local total = source.totalAmount
    local perSec = source.amountPerSecond
    local primary, secondary
    if IsRateType(meterType) then
        primary = perSec
        secondary = total
    else
        primary = total
        secondary = perSec
    end
    if SuppressPerSecond(meterType) then
        secondary = nil
    end

    local primaryText = WM.FormatAmount(primary)
    local hasSecondary = type(secondary) ~= "nil"

    local pctText
    local sessionTotal = session.totalAmount
    if not WM.IsSecret(total) and not WM.IsSecret(sessionTotal) then
        if type(total) == "number" and type(sessionTotal) == "number" and sessionTotal > 0 then
            pctText = string.format("%.1f%%", total * 100 / sessionTotal)
        end
    end

    if hasSecondary then
        if pctText ~= nil then
            return primaryText .. " (" .. WM.FormatAmount(secondary) .. ", " .. pctText .. ")"
        end
        return primaryText .. " (" .. WM.FormatAmount(secondary) .. ")"
    elseif pctText ~= nil then
        return primaryText .. " (" .. pctText .. ")"
    end
    return primaryText
end

local function GetDeathTimeText(source)
    local t = source.deathTimeSeconds
    if type(t) == "nil" then
        return ""
    end
    if not WM.IsSecret(t) then
        if t == -1 then
            return ""
        end
        return WM.FormatDuration(t)
    end
    return string.format("%.0f", t) .. "s"
end

function WM.Meter:FillRow(row, rank, source, session, meterType, maxAmount)
    local classFile = source.classFilename
    local showIcon = not SuppressIcon(meterType)
    if showIcon then
        row.icon:Show()
        WM.SetClassIcon(row.icon, classFile)
        row.bar:ClearAllPoints()
        row.bar:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 0, 0)
        row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    else
        row.icon:Hide()
        row.bar:ClearAllPoints()
        row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    end

    local r, g, b = WM.GetClassColor(classFile)
    row.bar:SetStatusBarColor(r, g, b, 1)

    local deathID = source.deathRecapID
    local isDeath = (type(deathID) == "number" and deathID ~= 0)

    local name = source.name
    if type(name) == "nil" then
        name = "Unknown"
    end
    if isDeath then
        row.name:SetText(name)
    else
        row.name:SetText(rank .. ". " .. name)
    end

    if isDeath then
        row.value:SetText(GetDeathTimeText(source))
        row.bar:SetMinMaxValues(0, 1)
        row.bar:SetValue(1)
    else
        row.value:SetText(GetSourceValueText(source, session, meterType))
        local barMax = maxAmount
        if not WM.IsSecret(barMax) and (type(barMax) ~= "number" or barMax <= 0) then
            barMax = 1
        end
        row.bar:SetMinMaxValues(0, barMax)
        local barValue = source.totalAmount
        if type(barValue) == "nil" then
            barValue = 0
        end
        row.bar:SetValue(barValue)
    end

    row.source = source
    row.rank = rank
end

function WM.Meter:Layout()
    local self = WM.Meter
    local win = self.win
    local db = win.db
    local bodyHeight = db.height - T.headerHeight - 3
    local step = T.rowHeight + T.rowSpacing
    local visible = math.floor((bodyHeight + T.rowSpacing) / step)
    if visible < 1 then
        visible = 1
    end

    local playerIndex = self.playerIndex
    local needPin = false
    if type(playerIndex) == "number" and AlwaysShowsPlayer(db.type) then
        if playerIndex > self.offset + visible then
            needPin = true
        end
    end
    local listSlots = visible
    if needPin then
        listSlots = visible - 1
    end
    if listSlots < 1 then
        listSlots = 1
    end

    self.visibleCount = listSlots
    self.needPin = needPin

    while #self.rows < listSlots do
        local row = WM.CreateRow(win.body, true)
        row:SetScript("OnClick", function(clicked)
            self:RowClicked(clicked)
        end)
        table.insert(self.rows, row)
    end
    for i = 1, #self.rows do
        local row = self.rows[i]
        if i <= listSlots then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", win.body, "TOPLEFT", 0, -(i - 1) * step)
            row:SetPoint("TOPRIGHT", win.body, "TOPRIGHT", 0, -(i - 1) * step)
            row:SetHeight(T.rowHeight)
        else
            row:Hide()
        end
    end

    if self.pinRow then
        if needPin then
            local slot = visible
            self.pinRow:ClearAllPoints()
            self.pinRow:SetPoint("TOPLEFT", win.body, "TOPLEFT", 0, -(slot - 1) * step)
            self.pinRow:SetPoint("TOPRIGHT", win.body, "TOPRIGHT", 0, -(slot - 1) * step)
            self.pinRow:SetHeight(T.rowHeight)
        end
    end
end

function WM.Meter:Render()
    local self = WM.Meter
    local win = self.win
    local db = win.db
    local session = self.session
    local sources = self.sources
    local count = self.count or 0
    local maxAmount = nil
    if session then
        maxAmount = session.maxAmount
    end

    local shownRows = 0
    for i = 1, #self.rows do
        local row = self.rows[i]
        local idx = self.offset + i
        if i <= self.visibleCount and idx <= count and session then
            self:FillRow(row, idx, sources[idx], session, db.type, maxAmount)
            row:Show()
            shownRows = shownRows + 1
        else
            row:Hide()
        end
    end

    if self.pinRow then
        local playerIndex = self.playerIndex
        if self.needPin and type(playerIndex) == "number" and playerIndex <= count and session then
            self:FillRow(self.pinRow, playerIndex, sources[playerIndex], session, db.type, maxAmount)
            self.pinRow:Show()
            shownRows = shownRows + 1
        else
            self.pinRow:Hide()
        end
    end

    if shownRows == 0 then
        win:ShowStatus(self.statusText or "No data yet.")
    else
        win:HideStatus()
    end
end

function WM.Meter:Refresh()
    local self = WM.Meter
    local win = self.win
    if not win or not win.frame:IsShown() then
        return
    end
    local db = win.db
    self:UpdateHeader()

    local ok, reason = WM.IsDamageMeterAvailable()
    if not ok then
        self.session = nil
        self.sources = {}
        self.count = 0
        self.playerIndex = nil
        self.statusText = reason or "Damage meter is not available."
        self:Layout()
        self:Render()
        return
    end

    local session
    if type(C_DamageMeter) == "table" and type(C_DamageMeter.GetCombatSessionFromType) == "function" then
        session = GetSession(db)
    end
    self.session = session

    local sources = {}
    local count = 0
    if session and session.combatSources then
        for i, source in ipairs(session.combatSources) do
            sources[i] = source
            count = i
        end
    end
    self.sources = sources
    self.count = count

    local playerIndex
    for i = 1, count do
        if sources[i].isLocalPlayer then
            playerIndex = i
            break
        end
    end
    self.playerIndex = playerIndex

    if count > 0 then
        local maxOffset = count - 1
        if self.offset > maxOffset then
            self.offset = maxOffset
        end
        if self.offset < 0 then
            self.offset = 0
        end
    else
        self.offset = 0
    end
    if count == 0 then
        self.statusText = "No data yet."
    else
        self.statusText = nil
    end

    self:Layout()
    self:Render()
end

function WM.Meter:UpdateHeader()
    local win = self.win
    local db = win.db
    win.title:SetText("WildMeter")
    win.info:SetText(WM.GetTypeName(db.type) .. " - " .. WM.GetSessionLabel())
end

function WM.Meter:UpdateTimer()
    local self = WM.Meter
    local win = self.win
    local db = win.db
    local text = ""
    if type(C_DamageMeter) == "table" and type(C_DamageMeter.GetSessionDurationSeconds) == "function" then
        local duration
        if db.sessionKind == "overall" then
            duration = C_DamageMeter.GetSessionDurationSeconds(WM.SESSION_OVERALL)
        elseif db.sessionKind == "current" then
            duration = C_DamageMeter.GetSessionDurationSeconds(WM.SESSION_CURRENT)
        elseif self.session then
            duration = self.session.durationSeconds
        end
        if type(duration) == "number" and not WM.IsSecret(duration) then
            text = WM.FormatDuration(duration)
        end
    end
    win.timer:SetText(text)
end

function WM.Meter:UpdateVisibility()
    local self = WM.Meter
    local win = self.win
    local db = win.db
    if db.show then
        win.frame:SetSize(db.width, db.height)
        if not win.frame:IsShown() then
            win.frame:Show()
        end
        self:UpdateHeader()
        self:UpdateTimer()
        self:Layout()
        self.dirty = true
        self.tick = 0
    else
        win.frame:Hide()
    end
end

function WM.Meter:ShowTypeMenu(anchor)
    local db = self.win.db
    local items = {}
    for i = 1, #WM.TYPES do
        local t = WM.TYPES[i]
        items[i] = {
            text = t.name,
            checked = (db.type == t.value),
            onClick = function()
                db.type = t.value
                self:SetTypeChanged()
            end,
        }
    end
    WM.ShowMenu(anchor, items, 190)
end

function WM.Meter:ShowSessionMenu(anchor)
    local db = self.win.db
    local items = {
        {
            text = "Current",
            checked = (db.sessionKind == "current"),
            onClick = function()
                db.sessionKind = "current"
                db.sessionID = nil
                self:SessionChanged()
            end,
        },
        {
            text = "Overall",
            checked = (db.sessionKind == "overall"),
            onClick = function()
                db.sessionKind = "overall"
                db.sessionID = nil
                self:SessionChanged()
            end,
        },
    }
    if type(C_DamageMeter) == "table" and type(C_DamageMeter.GetAvailableCombatSessions) == "function" then
        local sessions = C_DamageMeter.GetAvailableCombatSessions()
        if type(sessions) == "table" then
            local added = 0
            for i = 1, #sessions do
                local s = sessions[i]
                if type(s) == "table" and type(s.sessionID) == "number" and added < 8 then
                    added = added + 1
                    local label = tostring(s.name or "Session")
                    if type(s.durationSeconds) == "number" and not WM.IsSecret(s.durationSeconds) then
                        label = label .. " (" .. WM.FormatDuration(s.durationSeconds) .. ")"
                    end
                    local sessionID = s.sessionID
                    items[#items + 1] = {
                        text = label,
                        checked = (db.sessionKind == "id" and db.sessionID == sessionID),
                        onClick = function()
                            db.sessionKind = "id"
                            db.sessionID = sessionID
                            self:SessionChanged()
                        end,
                    }
                end
            end
        end
    end
    WM.ShowMenu(anchor, items, 220)
end

function WM.Meter:SessionChanged()
    self.offset = 0
    if WM.Breakdown then
        WM.Breakdown:Close()
    end
    self.tick = 0
    self.dirty = false
    self:UpdateHeader()
    self:Refresh()
end

function WM.Meter:SetTypeChanged()
    self.offset = 0
    if WM.Breakdown then
        WM.Breakdown:Close()
    end
    self.dirty = false
    self:UpdateHeader()
    self:Refresh()
end

function WM.Meter:ResetSessions()
    if type(C_DamageMeter) == "table" and type(C_DamageMeter.ResetAllCombatSessions) == "function" then
        C_DamageMeter.ResetAllCombatSessions()
        WM.Print("All combat sessions reset.")
    else
        WM.Print("Damage meter API is not available.")
    end
end

function WM.Meter:OnMouseWheel(delta)
    local count = self.count or 0
    if count <= 1 then
        return
    end
    local maxOffset = count - 1
    local newOffset = self.offset - delta
    if newOffset < 0 then
        newOffset = 0
    end
    if newOffset > maxOffset then
        newOffset = maxOffset
    end
    if newOffset ~= self.offset then
        self.offset = newOffset
        self:Layout()
        self:Render()
    end
end

function WM.Meter:OpenDeathRecap(recapID)
    if type(OpenDeathRecapUI) == "function" then
        local ok = pcall(OpenDeathRecapUI, recapID)
        if ok then
            return
        end
    end
    local link
    if type(C_DeathRecap) == "table" and type(C_DeathRecap.GetRecapLink) == "function" then
        link = C_DeathRecap.GetRecapLink(recapID)
    end
    if type(link) == "string" and not WM.IsSecret(link) then
        print("|cff00ff96WildMeter:|r " .. link)
    else
        WM.Print("Death recap is not available for this row.")
    end
end

function WM.Meter:RowClicked(row)
    local source = row.source
    if not source then
        return
    end
    local deathID = source.deathRecapID
    if type(deathID) == "number" and deathID ~= 0 and not WM.IsSecret(deathID) then
        self:OpenDeathRecap(deathID)
        return
    end
    if WM.Breakdown then
        WM.Breakdown:Open(row.rank, source)
    end
end

function WM.Meter:OnEvent(event, ...)
    local self = WM.Meter
    if not self.win then
        return
    end
    if event == "DAMAGE_METER_COMBAT_SESSION_UPDATED"
        or event == "DAMAGE_METER_CURRENT_SESSION_UPDATED"
        or event == "DAMAGE_METER_RESET"
        or event == "PLAYER_REGEN_ENABLED"
        or event == "PLAYER_REGEN_DISABLED"
    then
        if self.win.frame:IsShown() then
            self.dirty = true
        end
    elseif event == "PLAYER_LOGIN" then
        self:UpdateVisibility()
    end
end

-------------------------------------------------------------------------------
-- Spell details window
-------------------------------------------------------------------------------

WM.Breakdown = {
    rows = {},
    offset = 0,
    spells = {},
    spellCount = 0,
}

local function GetSourceFromSession(session, index)
    if not session or not session.combatSources then
        return nil
    end
    local sources = session.combatSources
    local found
    for i, src in ipairs(sources) do
        if i == index then
            found = src
            break
        end
    end
    return found
end

local function GetSourceDetails(kind, sessionID, meterType, source)
    if type(C_DamageMeter) ~= "table" then
        return nil, false
    end
    local guid = source.sourceGUID
    local creatureID = source.sourceCreatureID
    if WM.IsSecret(guid) or WM.IsSecret(creatureID) then
        return nil, true
    end
    local data
    if kind == "id" and sessionID then
        if type(C_DamageMeter.GetCombatSessionSourceFromID) ~= "function" then
            return nil, false
        end
        data = C_DamageMeter.GetCombatSessionSourceFromID(sessionID, meterType, guid, creatureID)
    elseif kind == "overall" then
        if type(C_DamageMeter.GetCombatSessionSourceFromType) ~= "function" then
            return nil, false
        end
        data = C_DamageMeter.GetCombatSessionSourceFromType(WM.SESSION_OVERALL, meterType, guid, creatureID)
    else
        if type(C_DamageMeter.GetCombatSessionSourceFromType) ~= "function" then
            return nil, false
        end
        data = C_DamageMeter.GetCombatSessionSourceFromType(WM.SESSION_CURRENT, meterType, guid, creatureID)
    end
    return data, false
end

local function GetSpellValueText(spell, data, meterType)
    local total = spell.totalAmount
    local perSec = spell.amountPerSecond
    local primary, secondary
    if IsRateType(meterType) then
        primary = perSec
        secondary = total
    else
        primary = total
        secondary = perSec
    end

    local primaryText = WM.FormatAmount(primary)
    local hasSecondary = type(secondary) ~= "nil"

    local pctText
    local totalAll = data.totalAmount
    if not WM.IsSecret(total) and not WM.IsSecret(totalAll) then
        if type(total) == "number" and type(totalAll) == "number" and totalAll > 0 then
            pctText = string.format("%.1f%%", total * 100 / totalAll)
        end
    end

    if hasSecondary then
        if pctText ~= nil then
            return primaryText .. " (" .. WM.FormatAmount(secondary) .. ", " .. pctText .. ")"
        end
        return primaryText .. " (" .. WM.FormatAmount(secondary) .. ")"
    elseif pctText ~= nil then
        return primaryText .. " (" .. pctText .. ")"
    end
    return primaryText
end

function WM.Breakdown:UpdateTitle()
    local name = self.titleName
    if type(name) == "nil" then
        name = ""
    end
    self.win.title:SetText("Spells - " .. name)
end

local function GetSpellIcon(spellID)
    if type(C_Spell) == "table" and type(C_Spell.GetSpellTexture) == "function" then
        return C_Spell.GetSpellTexture(spellID)
    end
    if type(GetSpellTexture) == "function" then
        return GetSpellTexture(spellID)
    end
    return nil
end

local function GetSpellNameSafe(spellID)
    if type(C_Spell) == "table" and type(C_Spell.GetSpellName) == "function" then
        return C_Spell.GetSpellName(spellID)
    end
    if type(GetSpellInfo) == "function" then
        return GetSpellInfo(spellID)
    end
    return nil
end

function WM.Breakdown:FillRow(row, rank, spell, data, meterType)
    local spellID = spell.spellID
    if type(spellID) == "number" then
        local icon = GetSpellIcon(spellID)
        if icon then
            row.icon:SetTexture(icon)
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        else
            row.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
    else
        row.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    row.icon:Show()
    row.bar:ClearAllPoints()
    row.bar:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 0, 0)
    row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)

    local r, g, b = WM.GetClassColor(self.classFile)
    row.bar:SetStatusBarColor(r, g, b, 1)

    local spellName = ""
    if type(spellID) == "number" then
        spellName = GetSpellNameSafe(spellID) or ""
        if type(spellName) ~= "string" then
            spellName = ""
        end
    end

    local unitName
    if type(spell.combatSpellDetails) == "table" then
        local un = spell.combatSpellDetails.unitName
        if not WM.IsSecret(un) and type(un) == "string" and un ~= "" then
            unitName = un
        end
    end
    local label = rank .. ". " .. spellName
    if unitName then
        label = label .. " - " .. unitName
    end
    row.name:SetText(label)
    row.value:SetText(GetSpellValueText(spell, data, meterType))

    local barMax = data.maxAmount
    if not WM.IsSecret(barMax) and (type(barMax) ~= "number" or barMax <= 0) then
        barMax = 1
    end
    row.bar:SetMinMaxValues(0, barMax)
    local barValue = spell.totalAmount
    if type(barValue) == "nil" then
        barValue = 0
    end
    row.bar:SetValue(barValue)

    row.spellID = spellID
end

function WM.Breakdown:Layout()
    local self = WM.Breakdown
    local win = self.win
    local db = win.db
    local bodyHeight = db.height - T.headerHeight - 3
    local step = T.rowHeight + T.rowSpacing
    local visible = math.floor((bodyHeight + T.rowSpacing) / step)
    if visible < 1 then
        visible = 1
    end
    self.visibleCount = visible

    while #self.rows < visible do
        local row = WM.CreateRow(win.body, true)
        row:SetScript("OnClick", function() end)
        row:SetScript("OnEnter", function(r)
            r.highlight:Show()
            if type(r.spellID) == "number" and GameTooltip then
                GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
                GameTooltip:ClearLines()
                if type(GameTooltip.SetSpellByID) == "function" then
                    GameTooltip:SetSpellByID(r.spellID, false)
                elseif type(GameTooltip.SetHyperlink) == "function" then
                    GameTooltip:SetHyperlink("spell:" .. r.spellID)
                else
                    GameTooltip:AddLine(GetSpellNameSafe(r.spellID) or ("Spell " .. r.spellID))
                end
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function(r)
            r.highlight:Hide()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        table.insert(self.rows, row)
    end
    for i = 1, #self.rows do
        local row = self.rows[i]
        if i <= visible then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", win.body, "TOPLEFT", 0, -(i - 1) * step)
            row:SetPoint("TOPRIGHT", win.body, "TOPRIGHT", 0, -(i - 1) * step)
            row:SetHeight(T.rowHeight)
        else
            row:Hide()
        end
    end
end

function WM.Breakdown:Render()
    local self = WM.Breakdown
    local win = self.win
    local data = self.sourceData
    local spells = self.spells
    local count = self.spellCount or 0
    local shown = 0
    for i = 1, #self.rows do
        local row = self.rows[i]
        local idx = self.offset + i
        if i <= self.visibleCount and idx <= count and data then
            self:FillRow(row, idx, spells[idx], data, self.meterType)
            row:Show()
            shown = shown + 1
        else
            row:Hide()
        end
    end
    if shown == 0 then
        win:ShowStatus(self.status or "No spell details.")
    else
        win:HideStatus()
    end
end

function WM.Breakdown:Load()
    local self = WM.Breakdown
    self.spells = {}
    self.spellCount = 0
    self.sourceData = nil
    local source = self.source
    if not source then
        self.status = "No data."
        self:Layout()
        self:Render()
        return
    end

    local data, isPending = GetSourceDetails(self.sessionKind, self.sessionID, self.meterType, source)
    if isPending then
        self.pending = true
        self.status = "Spell details open when combat ends."
        self:Layout()
        self:Render()
        return
    end
    self.pending = false
    if not data then
        self.status = "No spell details."
        self:Layout()
        self:Render()
        return
    end

    self.sourceData = data
    local spells = {}
    local count = 0
    if data.combatSpells then
        for i, spell in ipairs(data.combatSpells) do
            spells[i] = spell
            count = i
        end
    end
    self.spells = spells
    self.spellCount = count
    if count == 0 then
        self.status = "No spell details."
    else
        self.status = nil
    end

    if count > 0 then
        local maxOffset = count - 1
        if self.offset > maxOffset then
            self.offset = maxOffset
        end
        if self.offset < 0 then
            self.offset = 0
        end
    else
        self.offset = 0
    end
    self:Layout()
    self:Render()
end

function WM.Breakdown:Refresh()
    local self = WM.Breakdown
    if not self.win or not self.win.frame:IsShown() then
        return
    end
    if not self.source then
        return
    end
    local db = WM.db.meter
    self.meterType = db.type
    self.sessionKind = db.sessionKind
    self.sessionID = db.sessionID

    local session
    if type(C_DamageMeter) == "table" then
        if self.sessionKind == "id" and self.sessionID and type(C_DamageMeter.GetCombatSessionFromID) == "function" then
            session = C_DamageMeter.GetCombatSessionFromID(self.sessionID, self.meterType)
        elseif self.sessionKind == "overall" and type(C_DamageMeter.GetCombatSessionFromType) == "function" then
            session = C_DamageMeter.GetCombatSessionFromType(WM.SESSION_OVERALL, self.meterType)
        elseif type(C_DamageMeter.GetCombatSessionFromType) == "function" then
            session = C_DamageMeter.GetCombatSessionFromType(WM.SESSION_CURRENT, self.meterType)
        end
    end
    local fresh = GetSourceFromSession(session, self.index)
    if not fresh then
        self.sourceData = nil
        self.status = "No spell details."
        self:Layout()
        self:Render()
        return
    end
    self.source = fresh
    self.classFile = fresh.classFilename
    self.titleName = fresh.name
    self:UpdateTitle()
    self:Load()
end

function WM.Breakdown:Open(index, source)
    if not self.win then
        return
    end
    local db = WM.db.meter
    self.index = index
    self.source = source
    self.classFile = source.classFilename
    self.titleName = source.name
    self.meterType = db.type
    self.sessionKind = db.sessionKind
    self.sessionID = db.sessionID
    self.pending = false
    self.offset = 0
    self.win.frame:SetSize(self.win.db.width, self.win.db.height)
    self.win.frame:Show()
    self:UpdateTitle()
    self:Load()
end

function WM.Breakdown:Close()
    if self.win then
        self.win.frame:Hide()
    end
    self.pending = false
end

function WM.Breakdown:OnMouseWheel(delta)
    local count = self.spellCount or 0
    if count <= 1 then
        return
    end
    local maxOffset = count - 1
    local newOffset = self.offset - delta
    if newOffset < 0 then
        newOffset = 0
    end
    if newOffset > maxOffset then
        newOffset = maxOffset
    end
    if newOffset ~= self.offset then
        self.offset = newOffset
        self:Layout()
        self:Render()
    end
end

function WM.Breakdown:OnEvent(event, ...)
    local self = WM.Breakdown
    if not self.win then
        return
    end
    if event == "DAMAGE_METER_COMBAT_SESSION_UPDATED"
        or event == "DAMAGE_METER_CURRENT_SESSION_UPDATED"
        or event == "DAMAGE_METER_RESET"
        or event == "PLAYER_REGEN_ENABLED"
    then
        if self.win.frame:IsShown() then
            self.dirty = true
            self.tick = 0
        end
    end
end

-------------------------------------------------------------------------------
-- Init
-------------------------------------------------------------------------------

function WM.InitMeter()
    local db = WM.db.meter
    local self = WM.Meter
    local win = WM.CreateWindow("WildMeterFrame", db, "WildMeter")
    self.win = win
    win.frame:EnableMouseWheel(true)

    local typeBtn = WM.CreateIconButton(win.header, WM.MEDIA.iconType, 16)
    typeBtn:SetPoint("LEFT", win.header, "LEFT", 4, 0)
    typeBtn.tooltip = "Meter type"
    typeBtn:SetScript("OnClick", function()
        self:ShowTypeMenu(typeBtn)
    end)

    local sessionBtn = WM.CreateIconButton(win.header, WM.MEDIA.iconSession, 16)
    sessionBtn:SetPoint("LEFT", typeBtn, "RIGHT", 2, 0)
    sessionBtn.tooltip = "Session (Current, Overall, history)"
    sessionBtn:SetScript("OnClick", function()
        self:ShowSessionMenu(sessionBtn)
    end)

    local resetBtn = WM.CreateIconButton(win.header, WM.MEDIA.iconReset, 16)
    resetBtn:SetPoint("LEFT", sessionBtn, "RIGHT", 2, 0)
    resetBtn.tooltip = "Reset all sessions"
    resetBtn:SetScript("OnClick", function()
        self:ResetSessions()
    end)

    self.typeBtn, self.sessionBtn, self.resetBtn = typeBtn, sessionBtn, resetBtn

    win.title:ClearAllPoints()
    win.title:SetPoint("LEFT", resetBtn, "RIGHT", 8, 0)
    win.title:SetText("WildMeter")
    win.timer:ClearAllPoints()
    win.timer:SetPoint("LEFT", win.title, "RIGHT", 8, 0)

    win.closeBtn.tooltip = "Hide WildMeter (/wm to show)"
    win.closeBtn:SetScript("OnClick", function()
        db.show = false
        self:UpdateVisibility()
    end)

    win.frame:SetScript("OnMouseWheel", function(frame, delta)
        self:OnMouseWheel(delta)
    end)
    win.OnResize = function()
        self:Layout()
        self:Render()
    end

    self.pinRow = WM.CreateRow(win.body, true)
    self.pinRow:SetScript("OnClick", function(clicked)
        self:RowClicked(clicked)
    end)

    win.frame:SetScript("OnUpdate", function(frame, elapsed)
        self.tick = (self.tick or 0) - elapsed
        self.timerTick = (self.timerTick or 0) - elapsed
        if self.dirty and self.tick <= 0 then
            self.tick = 0.1
            self.dirty = false
            self:Refresh()
        end
        if self.timerTick <= 0 then
            self.timerTick = 0.5
            self:UpdateTimer()
        end
    end)

    self:UpdateVisibility()
end

function WM.InitBreakdown()
    local db = WM.db.breakdown
    local self = WM.Breakdown
    local win = WM.CreateWindow("WildMeterBreakdownFrame", db, "WildMeter - Spells")
    self.win = win
    win.frame:EnableMouseWheel(true)
    win.title:SetPoint("RIGHT", win.closeBtn, "LEFT", -6, 0)
    win.info:SetText("")
    win.timer:SetText("")

    win.closeBtn.tooltip = "Close spell details"
    win.closeBtn:SetScript("OnClick", function()
        self:Close()
    end)

    win.frame:SetScript("OnMouseWheel", function(frame, delta)
        self:OnMouseWheel(delta)
    end)
    win.OnResize = function()
        self:Layout()
        self:Render()
    end
    win.frame:SetScript("OnUpdate", function(frame, elapsed)
        self.tick = (self.tick or 0) - elapsed
        if self.dirty and self.tick <= 0 then
            self.tick = 0.1
            self.dirty = false
            self:Refresh()
        end
    end)
end
