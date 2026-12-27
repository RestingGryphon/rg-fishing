local _, ns = ...

local pcall = pcall
local pairs = pairs
local ipairs = ipairs
local type = type
local math_max = math.max
local string_format = string.format
local table_sort = table.sort
local GetTime = GetTime

local CreateFrame = CreateFrame
local UIParent = UIParent
local IsFishingLoot = IsFishingLoot
local GetNumLootItems = GetNumLootItems
local GetLootSlotInfo = GetLootSlotInfo
local C_Spell = C_Spell
local GetSpellInfo = GetSpellInfo

local Stats = {}
ns.Stats = Stats

local channelStart = nil
local lastCastEnd = 0
local lastCastZone = nil
local evFrame = nil

local window = nil
local selectedZone = nil
local rows = {}
local summaryText = nil
local zoneTitleText = nil

local function GetOrCreateLocation(zoneKey)
    if not ns.db then ns.InitDB() end
    local locs = ns.db.locations
    local rec = locs[zoneKey]
    if not rec then
        rec = {
            totalSeconds = 0,
            casts = 0,
            catches = 0,
            items = {}, -- [itemName] = { count = N, icon = tex }
        }
        locs[zoneKey] = rec
    end
    return rec
end

local function GetSpellNameSafe(spellID)
    spellID = ns.SafeNumber(spellID)
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, spellID)
        if ok then return ns.SafeString(n) end
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, spellID)
        if ok then return ns.SafeString(n) end
    end
    return nil
end

local function OnFishingLoot()
    if not ns.db or not ns.db.trackStats then return end
    local isFish = false
    if IsFishingLoot then
        local ok, f = pcall(IsFishingLoot)
        if ok and ns.SafeBool(f) then
            isFish = true
        end
    end
    local now = GetTime and GetTime() or 0
    if not isFish and (now - lastCastEnd) > 3.0 then
        return
    end
    if not GetNumLootItems or not GetLootSlotInfo then return end

    local okN, num = pcall(GetNumLootItems)
    if not okN then return end
    num = ns.SafeNumber(num) or 0
    if num <= 0 then return end

    local zoneKey = lastCastZone or ns.GetLocationKey()
    local loc = GetOrCreateLocation(zoneKey)
    for i = 1, num do
        local okS, icon, itemName, qty = pcall(GetLootSlotInfo, i)
        if okS then
            itemName = ns.SafeString(itemName)
            qty = ns.SafeNumber(qty) or 1
            if itemName and itemName ~= "" then
                local it = loc.items[itemName]
                if not it then
                    it = { count = 0, icon = (not ns.IsSecret(icon)) and icon or nil }
                    loc.items[itemName] = it
                end
                it.count = (it.count or 0) + qty
                loc.catches = (loc.catches or 0) + qty
            end
        end
    end
    if window and window:IsShown() then
        Stats.RefreshWindow()
    end
    if ns.HUD and ns.HUD.Refresh then
        ns.HUD.Refresh()
    end
end

local function GetSortedLocationNames()
    local out = {}
    if ns.db and ns.db.locations then
        for k in pairs(ns.db.locations) do
            out[#out + 1] = k
        end
    end
    table_sort(out)
    return out
end

local function GetRow(index)
    local fs = rows[index]
    if fs then return fs end
    fs = window.scrollChild:CreateFontString(nil, "OVERLAY")
    fs:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    fs:SetJustifyH("LEFT")
    fs:SetWidth(330)
    fs:SetWordWrap(false)
    rows[index] = fs
    return fs
end

function Stats.RefreshWindow()
    if not window or not window:IsShown() then return end
    local zoneKey = selectedZone or ns.GetLocationKey()
    if not (ns.db and ns.db.locations and ns.db.locations[zoneKey]) then
        local cur = ns.GetLocationKey()
        if ns.db and ns.db.locations and ns.db.locations[cur] then
            zoneKey = cur
        end
    end
    selectedZone = zoneKey
    zoneTitleText:SetText(zoneKey)

    local rec = ns.db and ns.db.locations and ns.db.locations[zoneKey]
    if not rec then
        summaryText:SetText("No fishing data recorded for this location yet.")
        for i = 1, #rows do rows[i]:Hide() end
        return
    end

    summaryText:SetText(string_format(
        "Time: %s   |   Casts: %d   |   Caught: %d",
        ns.FormatDuration(rec.totalSeconds or 0),
        rec.casts or 0,
        rec.catches or 0
    ))

    local list = {}
    local total = rec.catches or 0
    for name, info in pairs(rec.items or {}) do
        list[#list + 1] = { name = name, count = info.count or 0 }
    end
    table_sort(list, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)

    local y = -6
    for i = 1, #list do
        local it = list[i]
        local pct = (total > 0) and ((it.count / total) * 100) or 0
        local fs = GetRow(i)
        fs:SetTextColor(0.95, 0.95, 0.95, 1)
        fs:SetText(string_format("%s  —  %d (%.1f%%)", it.name, it.count, pct))
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", window.scrollChild, "TOPLEFT", 6, y)
        fs:Show()
        y = y - 16
    end
    for i = #list + 1, #rows do
        rows[i]:Hide()
    end
    window.scrollChild:SetHeight(math_max(200, -y + 10))
end

local function CycleZone(dir)
    local names = GetSortedLocationNames()
    if #names == 0 then return end
    local curIdx = 1
    for i = 1, #names do
        if names[i] == selectedZone then
            curIdx = i
            break
        end
    end
    curIdx = curIdx + dir
    if curIdx < 1 then curIdx = #names end
    if curIdx > #names then curIdx = 1 end
    selectedZone = names[curIdx]
    Stats.RefreshWindow()
end

function Stats.EnsureWindow()
    if window or not UIParent then return end
    local tmpl = BackdropTemplateMixin and "BackdropTemplate" or nil
    window = CreateFrame("Frame", "RGFishingStatsFrame", UIParent, tmpl)
    window:SetSize(380, 320)
    window:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    if window.SetBackdrop then
        window:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        window:SetBackdropColor(0.05, 0.06, 0.08, 0.92)
        window:SetBackdropBorderColor(0.28, 0.42, 0.56, 0.95)
    end
    window:Hide()

    local title = window:CreateFontString(nil, "OVERLAY")
    title:SetFont("Fonts\\FRIZQT__.TTF", 13, "OUTLINE")
    title:SetPoint("TOPLEFT", window, "TOPLEFT", 12, -10)
    title:SetTextColor(0.30, 0.72, 1.0, 1)
    title:SetText("RG's Simple Fishing — Stats")

    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -2, -2)

    local prevBtn = CreateFrame("Button", nil, window, tmpl)
    prevBtn:SetSize(22, 20)
    prevBtn:SetPoint("TOPLEFT", window, "TOPLEFT", 10, -34)
    if prevBtn.SetBackdrop then
        prevBtn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        prevBtn:SetBackdropColor(0.14, 0.18, 0.24, 0.95)
        prevBtn:SetBackdropBorderColor(0.35, 0.45, 0.58, 0.9)
    end
    local pl = prevBtn:CreateFontString(nil, "OVERLAY")
    pl:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    pl:SetPoint("CENTER")
    pl:SetText("<")
    prevBtn:SetScript("OnClick", function() CycleZone(-1) end)

    local nextBtn = CreateFrame("Button", nil, window, tmpl)
    nextBtn:SetSize(22, 20)
    nextBtn:SetPoint("TOPRIGHT", window, "TOPRIGHT", -10, -34)
    if nextBtn.SetBackdrop then
        nextBtn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        nextBtn:SetBackdropColor(0.14, 0.18, 0.24, 0.95)
        nextBtn:SetBackdropBorderColor(0.35, 0.45, 0.58, 0.9)
    end
    local nl = nextBtn:CreateFontString(nil, "OVERLAY")
    nl:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    nl:SetPoint("CENTER")
    nl:SetText(">")
    nextBtn:SetScript("OnClick", function() CycleZone(1) end)

    zoneTitleText = window:CreateFontString(nil, "OVERLAY")
    zoneTitleText:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
    zoneTitleText:SetPoint("LEFT", prevBtn, "RIGHT", 8, 0)
    zoneTitleText:SetPoint("RIGHT", nextBtn, "LEFT", -8, 0)
    zoneTitleText:SetJustifyH("CENTER")
    zoneTitleText:SetTextColor(1.0, 0.85, 0.25, 1)

    summaryText = window:CreateFontString(nil, "OVERLAY")
    summaryText:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    summaryText:SetPoint("TOPLEFT", window, "TOPLEFT", 12, -60)
    summaryText:SetTextColor(0.80, 0.86, 0.92, 1)

    local scroll = CreateFrame("ScrollFrame", "RGFishingStatsScroll", window, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", window, "TOPLEFT", 10, -82)
    scroll:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -28, 34)

    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(340, 200)
    scroll:SetScrollChild(child)
    window.scrollChild = child

    local resetBtn = CreateFrame("Button", nil, window, tmpl)
    resetBtn:SetSize(130, 20)
    resetBtn:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 10, 8)
    if resetBtn.SetBackdrop then
        resetBtn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        resetBtn:SetBackdropColor(0.24, 0.12, 0.12, 0.95)
        resetBtn:SetBackdropBorderColor(0.65, 0.25, 0.25, 0.9)
    end
    local rl = resetBtn:CreateFontString(nil, "OVERLAY")
    rl:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    rl:SetPoint("CENTER")
    rl:SetText("Reset This Location")
    resetBtn:SetScript("OnClick", function()
        if selectedZone and ns.db and ns.db.locations then
            ns.db.locations[selectedZone] = nil
            Stats.RefreshWindow()
            ns.Print("Cleared stats for " .. selectedZone)
        end
    end)
end

function Stats.ToggleWindow()
    Stats.EnsureWindow()
    if window:IsShown() then
        window:Hide()
    else
        selectedZone = ns.GetLocationKey()
        window:Show()
        Stats.RefreshWindow()
    end
end

function Stats.Init()
    if evFrame then return end
    evFrame = CreateFrame("Frame")
    evFrame:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
    evFrame:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
    evFrame:RegisterEvent("LOOT_READY")
    evFrame:RegisterEvent("LOOT_OPENED")
    evFrame:SetScript("OnEvent", function(_, event, arg1, _, arg3)
        if not ns.db or not ns.db.enabled or not ns.db.trackStats then return end
        if event == "UNIT_SPELLCAST_CHANNEL_START" then
            if ns.SafeString(arg1) ~= "player" then return end
            local spellID = ns.SafeNumber(arg3)
            if ns.IsFishingSpell(spellID, GetSpellNameSafe(spellID)) then
                channelStart = GetTime and GetTime() or nil
                lastCastZone = ns.GetLocationKey()
                local loc = GetOrCreateLocation(lastCastZone)
                loc.casts = (loc.casts or 0) + 1
            end
        elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
            if ns.SafeString(arg1) ~= "player" then return end
            if channelStart then
                local now = GetTime and GetTime() or channelStart
                local elapsed = now - channelStart
                channelStart = nil
                lastCastEnd = now
                if elapsed > 0 and elapsed < 45 then
                    local loc = GetOrCreateLocation(lastCastZone or ns.GetLocationKey())
                    loc.totalSeconds = (loc.totalSeconds or 0) + elapsed
                end
                if window and window:IsShown() then
                    Stats.RefreshWindow()
                end
                if ns.HUD and ns.HUD.Refresh then
                    ns.HUD.Refresh()
                end
            end
        elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
            OnFishingLoot()
        end
    end)
end
