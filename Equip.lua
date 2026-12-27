local _, ns = ...

local pcall = pcall
local type = type
local tonumber = tonumber
local string_find = string.find
local string_lower = string.lower

local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local GetInventoryItemID = GetInventoryItemID
local GetInventoryItemLink = GetInventoryItemLink
local EquipItemByName = EquipItemByName
local C_Container = C_Container
local C_Item = C_Item
local GetItemInfoInstant = GetItemInfoInstant
local GetItemInfo = GetItemInfo

local Equip = {}
ns.Equip = Equip

local SLOT_MAINHAND = 16
local SLOT_OFFHAND = 17
local SLOT_HEAD = 1

local pendingAction = nil
local evFrame = nil

local function GetContainerNumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then
        local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
        return ok and (ns.SafeNumber(n) or 0) or 0
    end
    return 0
end

local function GetContainerItemLink(bag, slot)
    if C_Container and C_Container.GetContainerItemLink then
        local ok, l = pcall(C_Container.GetContainerItemLink, bag, slot)
        return ok and ns.SafeString(l) or nil
    end
    return nil
end

local function GetContainerItemID(bag, slot)
    if C_Container and C_Container.GetContainerItemID then
        local ok, id = pcall(C_Container.GetContainerItemID, bag, slot)
        return ok and ns.SafeNumber(id) or nil
    end
    return nil
end

function Equip.IsFishingPole(itemIDOrLink)
    if not itemIDOrLink then return false end
    local instantFn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if instantFn then
        local ok, _, _, itemSubType, _, _, classID, subClassID = pcall(instantFn, itemIDOrLink)
        if ok then
            classID = ns.SafeNumber(classID)
            subClassID = ns.SafeNumber(subClassID)
            -- Weapon (2) / Fishing Pole (20)
            if classID == 2 and subClassID == 20 then
                return true
            end
            local sub = string_lower(ns.SafeString(itemSubType) or "")
            if string_find(sub, "fishing pole", 1, true) then
                return true
            end
        end
    end
    local infoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if infoFn then
        local ok, name, _, _, _, _, _, itemSubType = pcall(infoFn, itemIDOrLink)
        if ok then
            local sub = string_lower(ns.SafeString(itemSubType) or "")
            local nm = string_lower(ns.SafeString(name) or "")
            if string_find(sub, "fishing pole", 1, true) or string_find(nm, "fishing pole", 1, true) or string_find(nm, "nat pagle", 1, true) then
                return true
            end
        end
    end
    if type(itemIDOrLink) == "string" then
        local low = string_lower(itemIDOrLink)
        if string_find(low, "fishing pole", 1, true) or string_find(low, "nat pagle", 1, true) then
            return true
        end
    end
    return false
end

function Equip.IsPoleEquipped()
    if GetInventoryItemLink then
        local okL, link = pcall(GetInventoryItemLink, "player", SLOT_MAINHAND)
        if okL then
            link = ns.SafeString(link)
            if link and Equip.IsFishingPole(link) then
                return true
            end
        end
    end
    if GetInventoryItemID then
        local ok, id = pcall(GetInventoryItemID, "player", SLOT_MAINHAND)
        if ok then
            id = ns.SafeNumber(id)
            if id and Equip.IsFishingPole(id) then
                return true
            end
        end
    end
    return false
end

function Equip.FindPoleInBags()
    return nil, nil
end

local function FindFishingPoleInBags()
    local bestID, bestLink = nil, nil
    for bag = 0, 4 do
        local slots = GetContainerNumSlots(bag)
        for slot = 1, slots do
            local link = GetContainerItemLink(bag, slot)
            local id = GetContainerItemID(bag, slot)
            if (link and Equip.IsFishingPole(link)) or (id and Equip.IsFishingPole(id)) then
                bestID = id
                bestLink = link
                return bestID, bestLink
            end
        end
    end
    return bestID, bestLink
end

local function IsKnownFishingHat(link)
    if not link then return false end
    local low = string_lower(link)
    return string_find(low, "weather-beaten fishing hat", 1, true) ~= nil
        or string_find(low, "lucky fishing hat", 1, true) ~= nil
        or string_find(low, "nat's hat", 1, true) ~= nil
end

local function FindFishingHatInBags()
    for bag = 0, 4 do
        local slots = GetContainerNumSlots(bag)
        for slot = 1, slots do
            local link = GetContainerItemLink(bag, slot)
            if link and IsKnownFishingHat(link) then
                return GetContainerItemID(bag, slot), link
            end
        end
    end
    return nil, nil
end

local function SaveCurrentGear()
    if not ns.db then return end
    local key = ns.GetCharKey()
    local saved = ns.db.savedGear[key]
    if not saved then
        saved = {}
        ns.db.savedGear[key] = saved
    end
    if GetInventoryItemID then
        local okM, mh = pcall(GetInventoryItemID, "player", SLOT_MAINHAND)
        if okM and ns.SafeNumber(mh) and not Equip.IsFishingPole(mh) then
            saved.mainHand = ns.SafeNumber(mh)
        end
        local okO, oh = pcall(GetInventoryItemID, "player", SLOT_OFFHAND)
        if okO then
            saved.offHand = ns.SafeNumber(oh)
        end
        local okH, headLink = pcall(GetInventoryItemLink, "player", SLOT_HEAD)
        if okH and headLink and not IsKnownFishingHat(headLink) then
            local okHID, hid = pcall(GetInventoryItemID, "player", SLOT_HEAD)
            if okHID then saved.head = ns.SafeNumber(hid) end
        end
    end
end

Equip.FindPoleInBags = FindFishingPoleInBags

function Equip.EquipFishingGear()
    if InCombatLockdown and InCombatLockdown() then
        pendingAction = "equip"
        ns.Print("In combat — will equip fishing gear after combat ends.")
        return false
    end
    if not Equip.IsPoleEquipped() then
        SaveCurrentGear()
        local poleID, poleLink = FindFishingPoleInBags()
        if not poleID and not poleLink then
            ns.Print("No fishing pole found in your bags.")
            return false
        end
        if EquipItemByName then
            pcall(EquipItemByName, poleID or poleLink, SLOT_MAINHAND)
            ns.Print("Equipped fishing pole.")
        end
    end
    local hatID, hatLink = FindFishingHatInBags()
    if (hatID or hatLink) and EquipItemByName then
        local okH, curLink = pcall(GetInventoryItemLink, "player", SLOT_HEAD)
        if not (okH and curLink and IsKnownFishingHat(curLink)) then
            pcall(EquipItemByName, hatID or hatLink, SLOT_HEAD)
        end
    end
    return true
end

function Equip.RestoreGear()
    if InCombatLockdown and InCombatLockdown() then
        pendingAction = "restore"
        ns.Print("In combat — will restore gear after combat ends.")
        return false
    end
    local saved = ns.db and ns.db.savedGear and ns.db.savedGear[ns.GetCharKey()]
    if not saved or not EquipItemByName then
        return false
    end
    local restored = false
    if saved.mainHand then
        local okM, cur = pcall(GetInventoryItemID, "player", SLOT_MAINHAND)
        if okM and ns.SafeNumber(cur) ~= saved.mainHand then
            pcall(EquipItemByName, saved.mainHand, SLOT_MAINHAND)
            restored = true
        end
    end
    if saved.offHand then
        local okO, cur = pcall(GetInventoryItemID, "player", SLOT_OFFHAND)
        if okO and ns.SafeNumber(cur) ~= saved.offHand then
            pcall(EquipItemByName, saved.offHand, SLOT_OFFHAND)
            restored = true
        end
    end
    if saved.head then
        local okH, cur = pcall(GetInventoryItemID, "player", SLOT_HEAD)
        if okH and ns.SafeNumber(cur) ~= saved.head then
            pcall(EquipItemByName, saved.head, SLOT_HEAD)
            restored = true
        end
    end
    if restored then
        ns.Print("Restored your previous gear.")
    end
    return restored
end

function Equip.Init()
    if evFrame then return end
    evFrame = CreateFrame("Frame")
    evFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    evFrame:SetScript("OnEvent", function()
        if pendingAction == "equip" then
            pendingAction = nil
            Equip.EquipFishingGear()
        elseif pendingAction == "restore" then
            pendingAction = nil
            Equip.RestoreGear()
        end
    end)
end
