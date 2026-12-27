local ADDON_NAME, ns = ...

local pcall = pcall
local pairs = pairs
local type = type
local tostring = tostring
local math_floor = math.floor
local string_format = string.format
local string_lower = string.lower
local string_match = string.match

local CreateFrame = CreateFrame
local UnitName = UnitName
local GetRealmName = GetRealmName
local GetRealZoneText = GetRealZoneText
local GetZoneText = GetZoneText
local GetSubZoneText = GetSubZoneText
local DEFAULT_CHAT_FRAME = DEFAULT_CHAT_FRAME
local issecretvalue = issecretvalue

ns.ADDON_NAME = ADDON_NAME
ns.VERSION = "0.3.0"
ns.PRINT_PREFIX = "|cff4db8ff[RG's Simple Fishing]|r "

ns.DEFAULTS = {
    enabled = true,
    doubleClickCast = true,
    doubleClickWindow = 0.35,
    autoEquip = true,
    autoRestore = true,
    autoLure = false,
    trackStats = true,
    fishingMode = false,
    minimapAngle = 248,
    hudPoint = "LEFT",
    hudRelPoint = "LEFT",
    hudX = 20,
    hudY = 40,
}

ns.FISHING_SPELL_IDS = {
    [7620] = true,
    [7731] = true,
    [7732] = true,
    [18248] = true,
    [33095] = true,
    [51294] = true,
    [88868] = true,
    [110410] = true,
    [131474] = true,
    [131490] = true,
    [158743] = true,
    [271616] = true,
}

function ns.IsSecret(value)
    return value ~= nil and issecretvalue and issecretvalue(value) or false
end

function ns.SafeString(v)
    if v == nil or ns.IsSecret(v) or type(v) ~= "string" then return nil end
    return v
end

function ns.SafeNumber(v)
    if v == nil or ns.IsSecret(v) or type(v) ~= "number" then return nil end
    return v
end

function ns.SafeBool(v)
    if v == nil or ns.IsSecret(v) or type(v) ~= "boolean" then return nil end
    return v
end

function ns.Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(ns.PRINT_PREFIX .. tostring(msg))
    end
end

function ns.GetCharKey()
    local name = ns.SafeString(UnitName and UnitName("player")) or "Unknown"
    local realm = ns.SafeString(GetRealmName and GetRealmName())
    if realm and realm ~= "" then
        return name .. "-" .. realm
    end
    return name
end

function ns.GetLocationKey()
    local zone = nil
    if GetRealZoneText then
        local ok, z = pcall(GetRealZoneText)
        if ok then zone = ns.SafeString(z) end
    end
    if (not zone or zone == "") and GetZoneText then
        local ok, z = pcall(GetZoneText)
        if ok then zone = ns.SafeString(z) end
    end
    zone = (zone and zone ~= "") and zone or "Unknown Zone"

    local sub = nil
    if GetSubZoneText then
        local ok, s = pcall(GetSubZoneText)
        if ok then sub = ns.SafeString(s) end
    end
    if sub and sub ~= "" and string_lower(sub) ~= string_lower(zone) then
        return zone .. " - " .. sub
    end
    return zone
end

function ns.FormatDuration(sec)
    sec = math_floor((ns.SafeNumber(sec) or 0) + 0.5)
    if sec < 60 then
        return string_format("%ds", sec)
    elseif sec < 3600 then
        return string_format("%dm %ds", math_floor(sec / 60), sec % 60)
    else
        local h = math_floor(sec / 3600)
        local m = math_floor((sec % 3600) / 60)
        return string_format("%dh %dm", h, m)
    end
end

function ns.IsFishingSpell(spellID, spellName)
    local id = ns.SafeNumber(spellID)
    if id and ns.FISHING_SPELL_IDS[id] then
        return true
    end
    local nm = ns.SafeString(spellName)
    if nm and string_lower(nm) == "fishing" then
        return true
    end
    return false
end

function ns.InitDB()
    if type(RGFishingDB) ~= "table" then
        RGFishingDB = {}
    end
    for k, v in pairs(ns.DEFAULTS) do
        if RGFishingDB[k] == nil then
            RGFishingDB[k] = v
        end
    end
    if type(RGFishingDB.locations) ~= "table" then
        RGFishingDB.locations = {}
    end
    if type(RGFishingDB.savedGear) ~= "table" then
        RGFishingDB.savedGear = {}
    end
    ns.db = RGFishingDB
end

function ns.SetFishingMode(on)
    if not ns.db then ns.InitDB() end
    local want = on and true or false
    if want then
        ns.db.fishingMode = true
        if ns.db.autoEquip and ns.Equip and ns.Equip.EquipFishingGear then
            ns.Equip.EquipFishingGear()
        end
        ns.Print("Fishing Mode ON — double right-click water to cast.")
        if ns.MinimapButton and ns.MinimapButton.Refresh then ns.MinimapButton.Refresh() end
        if ns.HUD and ns.HUD.Refresh then ns.HUD.Refresh() end
    else
        ns.db.fishingMode = false
        if ns.db.autoRestore and ns.Equip and ns.Equip.RestoreGear then
            ns.Equip.RestoreGear()
        end
        ns.Print("Fishing Mode OFF.")
        if ns.MinimapButton and ns.MinimapButton.Refresh then ns.MinimapButton.Refresh() end
        if ns.HUD and ns.HUD.Refresh then ns.HUD.Refresh() end
    end
end

SLASH_RGFISHING1 = "/rf"
SLASH_RGFISHING2 = "/rgfishing"
SlashCmdList["RGFISHING"] = function(msg)
    if not ns.db then ns.InitDB() end
    local cmd = string_lower(string_match(msg or "", "^%s*(%S*)") or "")
    if cmd == "stats" then
        if ns.Stats and ns.Stats.ToggleWindow then
            ns.Stats.ToggleWindow()
        end
    elseif cmd == "on" or cmd == "equip" then
        ns.SetFishingMode(true)
    elseif cmd == "off" or cmd == "restore" then
        ns.SetFishingMode(false)
    elseif cmd == "toggle" or cmd == "" then
        ns.SetFishingMode(not ns.db.fishingMode)
    elseif cmd == "options" or cmd == "config" then
        if ns.Options and ns.Options.Open then
            ns.Options.Open()
        end
    elseif cmd == "debug" then
        local eq = ns.Equip and ns.Equip.IsPoleEquipped and ns.Equip.IsPoleEquipped() or false
        local bid, blink = ns.Equip and ns.Equip.FindPoleInBags and ns.Equip.FindPoleInBags()
        ns.Print(string_format("v%s | poleEquipped=%s | poleInBags=%s | fishingMode=%s", ns.VERSION, tostring(eq), tostring(blink or bid or "none"), tostring(ns.db.fishingMode)))
    else
        ns.Print("Commands: /rf (toggle fishing mode + gear), /rf on, /rf off, /rf stats, /rf options, /rf debug")
    end
end

local evFrame = CreateFrame("Frame")
evFrame:RegisterEvent("ADDON_LOADED")
evFrame:RegisterEvent("PLAYER_LOGIN")
evFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if ns.SafeString(arg1) == ADDON_NAME then
            ns.InitDB()
        end
    elseif event == "PLAYER_LOGIN" then
        if not ns.db then ns.InitDB() end
        if ns.Equip and ns.Equip.Init then ns.Equip.Init() end
        if ns.DoubleClick and ns.DoubleClick.Init then ns.DoubleClick.Init() end
        if ns.Stats and ns.Stats.Init then ns.Stats.Init() end
        if ns.HUD and ns.HUD.Init then ns.HUD.Init() end
        if ns.MinimapButton and ns.MinimapButton.Init then ns.MinimapButton.Init() end
        if ns.Options and ns.Options.Init then ns.Options.Init() end
    end
end)
