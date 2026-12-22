local ADDON_NAME, WM = ...
local T = WM.THEME

-- Threat window, modeled on Details! Tiny Threat.
-- UnitDetailedThreatSituation can return secret values in combat.
-- Then WildMeter keeps a fixed unit order (player first) and sends the values
-- straight to the widgets. Sorting and pull bars run only with plain values.

WM.Threat = {
    rows = {},
    units = nil,
    entries = {},
    count = 0,
    offset = 0,
    inCombat = false,
    rosterDirty = true,
}

local ROLE_COORDS = {
    TANK = { 0, 0.28125, 0.328125, 0.625 },
    HEALER = { 0.3125, 0.59375, 0, 0.296875 },
    DAMAGER = { 0.3125, 0.59375, 0.328125, 0.625 },
    NONE = { 0.3125, 0.59375, 0.328125, 0.625 },
}

local function SafeUnitRole(unit)
    if type(UnitGroupRolesAssigned) == "function" then
        local role = UnitGroupRolesAssigned(unit)
        if not WM.IsSecret(role) and type(role) == "string" and ROLE_COORDS[role] then
            return role
        end
    end
    return "DAMAGER"
end

local function SafeUnitClass(unit)
    if type(UnitClass) == "function" then
        local _, classFile = UnitClass(unit)
        if not WM.IsSecret(classFile) and type(classFile) == "string" and classFile ~= "" then
            return classFile
        end
    end
    return ""
end

local function UnitIsPlayerUnit(unit)
    if type(UnitIsUnit) == "function" then
        local same = UnitIsUnit(unit, "player")
        if not WM.IsSecret(same) then
            return same and true or false
        end
    end
    return false
end

local function GetTargetUnit(db)
    if db.useFocus and type(UnitExists) == "function" and UnitExists("focus") then
        return "focus"
    end
    return "target"
end

local function ThreatColor(value)
    if value < 0 then value = 0 end
    if value > 100 then value = 100 end
    local r, g
    if value < 50 then
        r = 255
    else
        r = math.floor(255 - (value * 2 - 100) * 255 / 100)
    end
    if value > 50 then
        g = 255
    else
        g = math.floor((value * 2) * 255 / 100)
    end
    return g / 255, r / 255, 0
end

function WM.Threat:BuildUnits()
    local self = WM.Threat
    local oldByUnit = {}
    if type(self.units) == "table" then
        for i = 1, #self.units do
            local old = self.units[i]
            oldByUnit[old.unit] = old
        end
    end

    local function makeUnit(unit)
        local old = oldByUnit[unit]
        local role = old and old.role or "DAMAGER"
        local class = old and old.class or ""
        if not self.inCombat then
            local freshRole = SafeUnitRole(unit)
            local freshClass = SafeUnitClass(unit)
            if freshRole then
                role = freshRole
            end
            if freshClass and freshClass ~= "" then
                class = freshClass
            end
        elseif class == "" then
            local freshClass = SafeUnitClass(unit)
            if freshClass and freshClass ~= "" then
                class = freshClass
            end
        end
        return { unit = unit, role = role, class = class }
    end

    local units = {}
    units[1] = makeUnit("player")

    local inRaid = type(IsInRaid) == "function" and IsInRaid() or false
    local inGroup = type(IsInGroup) == "function" and IsInGroup() or false
    local num = type(GetNumGroupMembers) == "function" and GetNumGroupMembers() or 0
    num = type(num) == "number" and num or 0

    if inRaid then
        for i = 1, num do
            local unit = "raid" .. i
            if not UnitIsPlayerUnit(unit) then
                units[#units + 1] = makeUnit(unit)
            end
        end
    elseif inGroup then
        for i = 1, num - 1 do
            units[#units + 1] = makeUnit("party" .. i)
        end
    elseif type(UnitExists) == "function" and UnitExists("pet") then
        units[#units + 1] = makeUnit("pet")
    end

    self.units = units
    self.rosterDirty = false
end

function WM.Threat:FillRow(row, rank, entry, db, hasSecret)
    local name = entry.name
    if type(name) == "nil" then
        name = "?"
    end
    row.name:SetText(rank .. ". " .. name)

    local unitData = entry.data
    local role = unitData and unitData.role or "DAMAGER"
    local coords = ROLE_COORDS[role] or ROLE_COORDS.DAMAGER
    row.icon:Show()
    row.icon:SetTexture("Interface\\LFGFrame\\UI-LFG-Icon-PortraitRoles")
    row.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    row.bar:ClearAllPoints()
    row.bar:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 0, 0)
    row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)

    local barValue
    local barMax
    if entry.isPull then
        barValue = entry.barPct
        barMax = entry.barMax
        row.bar:SetStatusBarColor(entry.color[1], entry.color[2], entry.color[3], 1)
        row.value:SetText(WM.FormatAmount(entry.value) .. " (" .. string.format("%.1f%%", entry.pct) .. ")")
    else
        local pct
        if db.absoluteMode then
            pct = entry.rawPct
        else
            pct = entry.pct
        end
        if type(pct) == "nil" then
            pct = entry.pct
        end
        if type(pct) == "nil" then
            pct = 0
        end
        barValue = pct
        barMax = 130
        if not db.absoluteMode then
            barMax = 100
        end

        local hasValue = type(entry.value) ~= "nil"
        local pctText = string.format("%.1f%%", pct)
        if hasValue then
            row.value:SetText(WM.FormatAmount(entry.value) .. " (" .. pctText .. ")")
        else
            row.value:SetText(pctText)
        end

        local classFile = unitData and unitData.class or ""
        local useClassColor = db.useClassColors or hasSecret or WM.IsSecret(pct)
        if useClassColor then
            local r, g, b = WM.GetClassColor(classFile)
            row.bar:SetStatusBarColor(r, g, b, 1)
        else
            if type(pct) == "number" and not WM.IsSecret(pct) then
                local r, g, b = ThreatColor(pct)
                row.bar:SetStatusBarColor(r, g, b, 1)
            else
                local r, g, b = WM.GetClassColor(classFile)
                row.bar:SetStatusBarColor(r, g, b, 1)
            end
        end
    end

    if type(barValue) == "nil" then
        barValue = 0
    end
    row.bar:SetMinMaxValues(0, barMax)
    row.bar:SetValue(barValue)
end

function WM.Threat:Layout()
    local self = WM.Threat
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
        local row = WM.CreateRow(win.body, false)
        row:SetScript("OnEnter", nil)
        row:SetScript("OnLeave", nil)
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

function WM.Threat:Render(statusText)
    local self = WM.Threat
    local win = self.win
    local db = win.db
    local entries = self.entries
    local count = self.count or 0
    local shown = 0
    for i = 1, #self.rows do
        local row = self.rows[i]
        local idx = self.offset + i
        if i <= self.visibleCount and idx <= count then
            self:FillRow(row, idx, entries[idx], db, self.hasSecret)
            row:Show()
            shown = shown + 1
        else
            row:Hide()
        end
    end
    if shown == 0 then
        win:ShowStatus(statusText or "No threat yet.")
    else
        win:HideStatus()
    end
end

function WM.Threat:Refresh()
    local self = WM.Threat
    local win = self.win
    if not win or not win.frame:IsShown() then
        return
    end
    local db = win.db

    if type(UnitDetailedThreatSituation) ~= "function" then
        win.title:SetText("Threat")
        win.info:SetText("")
        self.entries = {}
        self.count = 0
        self:Layout()
        self:Render("Threat API is not available in this client.")
        return
    end

    local targetUnit = GetTargetUnit(db)
    local targetExists = type(UnitExists) == "function" and UnitExists(targetUnit) or false
    if self.rosterDirty or type(self.units) ~= "table" then
        self:BuildUnits()
    end

    local targetName = ""
    local hasTargetName = false
    if targetExists and type(UnitName) == "function" then
        local name = UnitName(targetUnit)
        if type(name) == "string" then
            targetName = name
            hasTargetName = true
        end
    end
    win.title:SetText("Threat")
    if hasTargetName then
        win.info:SetText("Target: " .. targetName)
    else
        win.info:SetText("")
    end

    if type(C_DamageMeter) == "table" then
        -- Nothing to do; threat uses the unit threat API only.
    end

    if not targetExists then
        self.entries = {}
        self.count = 0
        self.hasSecret = false
        self.offset = 0
        self:Layout()
        self:Render("No target.")
        return
    end

    local entries = {}
    local count = 0
    local hasSecret = false
    local useAbsolute = db.absoluteMode and true or false
    local units = self.units or {}
    for i = 1, #units do
        local unitData = units[i]
        local isTanking, status, pct, rawPct, value = UnitDetailedThreatSituation(unitData.unit, targetUnit)
        if type(status) ~= "nil" then
            local name
            if type(UnitName) == "function" then
                name = UnitName(unitData.unit)
            end
            if type(name) ~= "string" then
                name = unitData.unit
            end
            count = count + 1
            entries[count] = {
                unit = unitData.unit,
                name = name,
                pct = pct,
                rawPct = rawPct,
                value = value,
                status = status,
                isTanking = isTanking,
                data = unitData,
            }
            if WM.IsSecret(pct) or WM.IsSecret(rawPct) or WM.IsSecret(value) or WM.IsSecret(status) then
                hasSecret = true
            end
        end
    end

    local display = {}
    local displayCount = 0
    for i = 1, count do
        displayCount = displayCount + 1
        display[displayCount] = entries[i]
    end

    if not hasSecret and count > 0 then
        -- Pull bars (plain values only): relative to current tank threat.
        if useAbsolute and not db.hidePullBar then
            local top = entries[1]
            local topValue = top.value
            local topRaw = top.rawPct
            if type(topValue) == "number" and topValue > 0 then
                local base = topValue
                if type(topRaw) == "number" and topRaw > 0 then
                    base = topValue / (topRaw / 100)
                end
                displayCount = displayCount + 1
                display[displayCount] = {
                    isPull = true,
                    name = "Melee pull at",
                    value = base * 1.1,
                    pct = 110,
                    barPct = 110,
                    barMax = 130,
                    color = { 1, 0, 0 },
                }
                displayCount = displayCount + 1
                display[displayCount] = {
                    isPull = true,
                    name = "Ranged pull at",
                    value = base * 1.3,
                    pct = 130,
                    barPct = 130,
                    barMax = 130,
                    color = { 1, 0, 0 },
                }
            end
        end

        table.sort(display, function(a, b)
            local av, bv
            if a.isPull then
                av = a.pct
            else
                av = (useAbsolute and a.rawPct or a.pct) or 0
            end
            if b.isPull then
                bv = b.pct
            else
                bv = (useAbsolute and b.rawPct or b.pct) or 0
            end
            if av == bv then
                return (a.unit or a.name or "") < (b.unit or b.name or "")
            end
            return av > bv
        end)
    end

    self.entries = display
    self.count = displayCount
    self.hasSecret = hasSecret

    if displayCount > 0 then
        local maxOffset = displayCount - 1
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
    self:Render("No threat yet.")
end

function WM.Threat:UpdateVisibility()
    local self = WM.Threat
    local win = self.win
    if not win then
        return
    end
    local db = win.db
    local inCombat = false
    if type(InCombatLockdown) == "function" then
        local v = InCombatLockdown()
        if not WM.IsSecret(v) then
            inCombat = v and true or false
        end
    elseif type(UnitAffectingCombat) == "function" then
        local v = UnitAffectingCombat("player")
        if not WM.IsSecret(v) then
            inCombat = v and true or false
        end
    end
    self.inCombat = inCombat

    local show = db.enabled and true or false
    if show and db.onlyInCombat and not inCombat then
        show = false
    end
    if show then
        win.frame:SetSize(db.width, db.height)
        if not win.frame:IsShown() then
            win.frame:Show()
        end
        self:Layout()
        self:Refresh()
    else
        win.frame:Hide()
    end
end

function WM.Threat:OnMouseWheel(delta)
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

function WM.Threat:OnEvent(event, ...)
    local self = WM.Threat
    if not self.win then
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        self.inCombat = true
        self.tick = 0
        self:UpdateVisibility()
    elseif event == "PLAYER_REGEN_ENABLED" then
        self.inCombat = false
        self.rosterDirty = true
        self:UpdateVisibility()
    elseif event == "PLAYER_IN_COMBAT_CHANGED" then
        self:UpdateVisibility()
    elseif event == "GROUP_ROSTER_UPDATE" then
        self.rosterDirty = true
        if self.win.frame:IsShown() then
            self.tick = 0
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        self.offset = 0
        self:UpdateVisibility()
    elseif event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_THREAT_SITUATION_UPDATE" then
        if self.win.frame:IsShown() then
            self.tick = 0
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        self.rosterDirty = true
        self.inCombat = false
        self:UpdateVisibility()
    elseif event == "PLAYER_LOGIN" then
        self:UpdateVisibility()
    end
end

function WM.InitThreat()
    local db = WM.db.threat
    local self = WM.Threat
    local win = WM.CreateWindow("WildMeterThreatFrame", db, "Threat")
    self.win = win
    win.frame:EnableMouseWheel(true)

    win.closeBtn.tooltip = "Hide the threat meter (/wm threat to show)"
    win.closeBtn:SetScript("OnClick", function()
        db.enabled = false
        self:UpdateVisibility()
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
        local speed = db.updateSpeed or 0.3
        if speed < 0.1 then
            speed = 0.1
        end
        if self.tick <= 0 then
            self.tick = speed
            self:Refresh()
        end
    end)

    self:UpdateVisibility()
end
