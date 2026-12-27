local _, ns = ...

local pairs = pairs
local math_max = math.max
local string_format = string.format
local table_sort = table.sort

local CreateFrame = CreateFrame
local UIParent = UIParent

local HUD = {}
ns.HUD = HUD

local frame = nil
local titleFS = nil
local summaryFS = nil
local lureCheck = nil
local rows = {}

local function GetRow(index)
    local fs = rows[index]
    if fs then return fs end
    fs = frame:CreateFontString(nil, "OVERLAY")
    fs:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    fs:SetJustifyH("LEFT")
    fs:SetWidth(220)
    fs:SetWordWrap(false)
    rows[index] = fs
    return fs
end

function HUD.Refresh()
    if not frame then return end
    if not ns.db or not ns.db.enabled or not ns.db.fishingMode then
        frame:Hide()
        return
    end
    frame:Show()

    local zoneKey = ns.GetLocationKey()
    titleFS:SetText("Fishing: " .. zoneKey)

    local rec = ns.db.locations and ns.db.locations[zoneKey]
    if not rec then
        summaryFS:SetText("Time: 0s | Casts: 0 | Caught: 0")
        for i = 1, #rows do rows[i]:Hide() end
        frame:SetHeight(64)
        return
    end

    summaryFS:SetText(string_format(
        "Time: %s | Casts: %d | Caught: %d",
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

    if lureCheck then lureCheck:SetChecked(ns.db.autoLure and true or false) end
    local y = -56
    local limit = #list
    if limit > 8 then limit = 8 end
    for i = 1, limit do
        local it = list[i]
        local pct = (total > 0) and ((it.count / total) * 100) or 0
        local fs = GetRow(i)
        fs:SetTextColor(0.95, 0.95, 0.95, 1)
        fs:SetText(string_format("%s  %d (%.1f%%)", it.name, it.count, pct))
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, y)
        fs:Show()
        y = y - 13
    end
    for i = limit + 1, #rows do
        rows[i]:Hide()
    end
    frame:SetHeight(math_max(64, -y + 6))
end

function HUD.Init()
    if frame or not UIParent then return end
    local db = ns.db or ns.DEFAULTS
    local tmpl = BackdropTemplateMixin and "BackdropTemplate" or nil
    frame = CreateFrame("Frame", "RGFishingHUD", UIParent, tmpl)
    frame:SetSize(236, 56)
    frame:SetPoint(db.hudPoint or "LEFT", UIParent, db.hudRelPoint or "LEFT", db.hudX or 20, db.hudY or 40)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint(1)
        if p and rp and ns.db then
            ns.db.hudPoint = p
            ns.db.hudRelPoint = rp
            ns.db.hudX = x
            ns.db.hudY = y
        end
    end)
    if frame.SetBackdrop then
        frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        -- Mostly clear translucent background so the water shows right through!
        frame:SetBackdropColor(0.03, 0.05, 0.08, 0.35)
        frame:SetBackdropBorderColor(0.30, 0.65, 0.90, 0.35)
    end

    titleFS = frame:CreateFontString(nil, "OVERLAY")
    titleFS:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    titleFS:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -6)
    titleFS:SetTextColor(0.35, 0.78, 1.0, 1)

    summaryFS = frame:CreateFontString(nil, "OVERLAY")
    summaryFS:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    summaryFS:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -21)
    summaryFS:SetTextColor(1.0, 0.88, 0.30, 1)

    lureCheck = CreateFrame("CheckButton", "RGFishingHUDLureCheck", frame, "UICheckButtonTemplate")
    lureCheck:SetSize(18, 18)
    lureCheck:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -34)
    lureCheck:SetChecked(db.autoLure and true or false)
    lureCheck:SetScript("OnClick", function(self)
        if ns.db then
            ns.db.autoLure = self:GetChecked() and true or false
        end
    end)
    local lureLbl = lureCheck:CreateFontString(nil, "OVERLAY")
    lureLbl:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    lureLbl:SetPoint("LEFT", lureCheck, "RIGHT", 2, 0)
    lureLbl:SetTextColor(0.88, 0.94, 1.0, 1)
    lureLbl:SetText("Auto-Lure")

    HUD.Refresh()
end
