local _, ns = ...

local pcall = pcall
local type = type
local math_max = math.max
local string_find = string.find
local string_lower = string.lower
local table_sort = table.sort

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
local SLOT_FEET = 8
local SLOT_HANDS = 10

-- Classic/Forever fishing poles: { reqSkill, bonus }
-- Classic/Forever fishing lures: { reqSkill, bonus }
local KNOWN_LURES = {
    [6533] = { req = 100, bonus = 100 }, -- Aquadynamic Fish Attractor
    [7307] = { req = 100, bonus = 75 },  -- Flesh Eating Worm
    [6532] = { req = 100, bonus = 75 },  -- Bright Baubles
    [6811] = { req = 50,  bonus = 50 },  -- Aquadynamic Fish Lens
    [6530] = { req = 50,  bonus = 50 },  -- Nightcrawlers
    [6529] = { req = 1,   bonus = 25 },  -- Shiny Bauble
}

local KNOWN_BOOTS = {
    [19969] = true, -- Nat Pagle's Extreme Anglin' Boots
}

local KNOWN_POLES = {
    [6256]  = { req = 1,   bonus = 0 },  -- Fishing Pole
    [6365]  = { req = 10,  bonus = 5 },  -- Strong Fishing Pole
    [12225] = { req = 10,  bonus = 3 },  -- Blump Family Fishing Pole
    [6366]  = { req = 50,  bonus = 15 }, -- Darkwood Fishing Pole
    [6367]  = { req = 100, bonus = 20 }, -- Big Iron Fishing Pole
    [19022] = { req = 225, bonus = 25 }, -- Nat Pagle's Extreme Angler FC-5000
    [19970] = { req = 300, bonus = 35 }, -- Arcanite Fishing Pole
}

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

local function GetFishingSkillLevel()
    if GetNumSkillLines and GetSkillLineInfo then
        local okN, num = pcall(GetNumSkillLines)
        if okN then
            num = ns.SafeNumber(num) or 0
            for i = 1, num do
                local okI, name, isHeader, _, rank = pcall(GetSkillLineInfo, i)
                if okI and not isHeader then
                    local nm = string_lower(ns.SafeString(name) or "")
                    if nm == "fishing" then
                        return ns.SafeNumber(rank) or 1
                    end
                end
            end
        end
    end
    return 1
end

function Equip.IsFishingPole(itemIDOrLink)
    if not itemIDOrLink then return false end
    if type(itemIDOrLink) == "number" and KNOWN_POLES[itemIDOrLink] then
        return true
    end
    local instantFn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if instantFn then
        local ok, itemID, _, itemSubType, _, _, classID, subClassID = pcall(instantFn, itemIDOrLink)
        if ok then
            itemID = ns.SafeNumber(itemID)
            if itemID and KNOWN_POLES[itemID] then
                return true
            end
            classID = ns.SafeNumber(classID)
            subClassID = ns.SafeNumber(subClassID)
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
    if GetInventoryItemID then
        local ok, id = pcall(GetInventoryItemID, "player", SLOT_MAINHAND)
        if ok then
            id = ns.SafeNumber(id)
            if id and Equip.IsFishingPole(id) then
                return true
            end
        end
    end
    if GetInventoryItemLink then
        local okL, link = pcall(GetInventoryItemLink, "player", SLOT_MAINHAND)
        if okL then
            link = ns.SafeString(link)
            if link and Equip.IsFishingPole(link) then
                return true
            end
        end
    end
    return false
end

-- Returns the best usable pole in bags (respecting required Fishing skill!).
local function FindBestUsablePoleInBags()
    local skill = GetFishingSkillLevel()
    local candidates = {}
    for bag = 0, 4 do
        local slots = GetContainerNumSlots(bag)
        for slot = 1, slots do
            local id = GetContainerItemID(bag, slot)
            local link = GetContainerItemLink(bag, slot)
            if (id and Equip.IsFishingPole(id)) or (link and Equip.IsFishingPole(link)) then
                local meta = id and KNOWN_POLES[id]
                local req = meta and meta.req or 1
                local bonus = meta and meta.bonus or 0
                if req <= skill then
                    candidates[#candidates + 1] = {
                        bag = bag,
                        slot = slot,
                        id = id,
                        link = link,
                        req = req,
                        bonus = bonus,
                    }
                end
            end
        end
    end
    if #candidates == 0 then
        return nil
    end
    table_sort(candidates, function(a, b)
        if a.bonus ~= b.bonus then return a.bonus > b.bonus end
        return a.req > b.req
    end)
    return candidates[1]
end

function Equip.FindPoleInBags()
    local best = FindBestUsablePoleInBags()
    if best then
        return best.id, best.link
    end
    return nil, nil
end

local function IsKnownFishingHat(link)
    if not link then return false end
    local low = string_lower(link)
    return string_find(low, "weather-beaten fishing hat", 1, true) ~= nil
        or string_find(low, "lucky fishing hat", 1, true) ~= nil
        or string_find(low, "nat's hat", 1, true) ~= nil
end

local function IsKnownFishingBoots(id, link)
    if id and KNOWN_BOOTS[id] then return true end
    if link then
        local low = string_lower(link)
        if string_find(low, "anglin' boots", 1, true) or string_find(low, "fishing boots", 1, true) then
            return true
        end
    end
    return false
end

local function IsKnownFishingGloves(link)
    if not link then return false end
    local low = string_lower(link)
    return string_find(low, "fishing gloves", 1, true) ~= nil
        or string_find(low, "angler's gloves", 1, true) ~= nil
end

local function FindFishingBootsInBags()
    for bag = 0, 4 do
        local slots = GetContainerNumSlots(bag)
        for slot = 1, slots do
            local id = GetContainerItemID(bag, slot)
            local link = GetContainerItemLink(bag, slot)
            if IsKnownFishingBoots(id, link) then
                return bag, slot, id, link
            end
        end
    end
    return nil, nil, nil, nil
end

local function FindFishingGlovesInBags()
    for bag = 0, 4 do
        local slots = GetContainerNumSlots(bag)
        for slot = 1, slots do
            local link = GetContainerItemLink(bag, slot)
            if link and IsKnownFishingGloves(link) then
                return bag, slot, GetContainerItemID(bag, slot), link
            end
        end
    end
    return nil, nil, nil, nil
end

function Equip.FindBestLureInBags()
    local skill = GetFishingSkillLevel()
    local best = nil
    for bag = 0, 4 do
        local slots = GetContainerNumSlots(bag)
        for slot = 1, slots do
            local id = GetContainerItemID(bag, slot)
            local meta = id and KNOWN_LURES[id]
            if meta and meta.req <= skill then
                if not best or meta.bonus > best.bonus then
                    best = {
                        bag = bag,
                        slot = slot,
                        id = id,
                        bonus = meta.bonus,
                        link = GetContainerItemLink(bag, slot),
                    }
                end
            end
        end
    end
    return best
end

function Equip.HasActiveLure()
    if not GetWeaponEnchantInfo then return false end
    local ok, hasMain = pcall(GetWeaponEnchantInfo)
    return ok and (not ns.IsSecret(hasMain)) and (hasMain and true or false) or false
end

local function FindFishingHatInBags()
    for bag = 0, 4 do
        local slots = GetContainerNumSlots(bag)
        for slot = 1, slots do
            local link = GetContainerItemLink(bag, slot)
            if link and IsKnownFishingHat(link) then
                return bag, slot, GetContainerItemID(bag, slot), link
            end
        end
    end
    return nil, nil, nil, nil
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
        local okF, feetID = pcall(GetInventoryItemID, "player", SLOT_FEET)
        local okFL, feetLink = pcall(GetInventoryItemLink, "player", SLOT_FEET)
        if okF and ns.SafeNumber(feetID) and not IsKnownFishingBoots(ns.SafeNumber(feetID), okFL and feetLink or nil) then
            saved.feet = ns.SafeNumber(feetID)
        end
        local okG, glovesLink = pcall(GetInventoryItemLink, "player", SLOT_HANDS)
        if okG and glovesLink and not IsKnownFishingGloves(glovesLink) then
            local okGID, gid = pcall(GetInventoryItemID, "player", SLOT_HANDS)
            if okGID then saved.hands = ns.SafeNumber(gid) end
        end
    end
end

function Equip.EquipFishingGear()
    if InCombatLockdown and InCombatLockdown() then
        pendingAction = "equip"
        ns.Print("In combat — will equip fishing gear after combat ends.")
        return false
    end
    if not Equip.IsPoleEquipped() then
        SaveCurrentGear()
        local pole = FindBestUsablePoleInBags()
        if not pole then
            ns.Print("No usable fishing pole found in your bags (skill " .. GetFishingSkillLevel() .. ").")
            return false
        end
        if C_Container and C_Container.UseContainerItem then
            pcall(C_Container.UseContainerItem, pole.bag, pole.slot)
        elseif EquipItemByName then
            pcall(EquipItemByName, pole.id or pole.link, SLOT_MAINHAND)
        end
        ns.Print("Equipped " .. (pole.link or "fishing pole") .. ".")
    end
    local hBag, hSlot, hID, hLink = FindFishingHatInBags()
    if hBag and hSlot then
        local okH, curLink = pcall(GetInventoryItemLink, "player", SLOT_HEAD)
        if not (okH and curLink and IsKnownFishingHat(curLink)) then
            if C_Container and C_Container.UseContainerItem then
                pcall(C_Container.UseContainerItem, hBag, hSlot)
            elseif EquipItemByName then
                pcall(EquipItemByName, hID or hLink, SLOT_HEAD)
            end
        end
    end
    local fBag, fSlot, fID, fLink = FindFishingBootsInBags()
    if fBag and fSlot then
        local okF, curID = pcall(GetInventoryItemID, "player", SLOT_FEET)
        local okFL, curLink = pcall(GetInventoryItemLink, "player", SLOT_FEET)
        if not IsKnownFishingBoots(okF and ns.SafeNumber(curID) or nil, okFL and curLink or nil) then
            if C_Container and C_Container.UseContainerItem then
                pcall(C_Container.UseContainerItem, fBag, fSlot)
            elseif EquipItemByName then
                pcall(EquipItemByName, fID or fLink, SLOT_FEET)
            end
        end
    end
    local gBag, gSlot, gID, gLink = FindFishingGlovesInBags()
    if gBag and gSlot then
        local okG, curLink = pcall(GetInventoryItemLink, "player", SLOT_HANDS)
        if not (okG and curLink and IsKnownFishingGloves(curLink)) then
            if C_Container and C_Container.UseContainerItem then
                pcall(C_Container.UseContainerItem, gBag, gSlot)
            elseif EquipItemByName then
                pcall(EquipItemByName, gID or gLink, SLOT_HANDS)
            end
        end
    end
    return true
end

local function FindItemInBagsByID(targetID)
    if not targetID then return nil, nil end
    for bag = 0, 4 do
        local slots = GetContainerNumSlots(bag)
        for slot = 1, slots do
            local id = GetContainerItemID(bag, slot)
            if id and id == targetID then
                return bag, slot
            end
        end
    end
    return nil, nil
end

local function EquipSavedSlot(itemID, slotID)
    if not itemID then return false end
    local okC, cur = pcall(GetInventoryItemID, "player", slotID)
    if okC and ns.SafeNumber(cur) == itemID then
        return false
    end
    local bag, slot = FindItemInBagsByID(itemID)
    if bag and slot and C_Container and C_Container.UseContainerItem then
        local okU = pcall(C_Container.UseContainerItem, bag, slot)
        if okU then return true end
    end
    if EquipItemByName then
        local okE = pcall(EquipItemByName, itemID, slotID)
        if okE then return true end
    end
    return false
end

function Equip.RestoreGear()
    if InCombatLockdown and InCombatLockdown() then
        pendingAction = "restore"
        ns.Print("In combat — will restore gear after combat ends.")
        return false
    end
    local saved = ns.db and ns.db.savedGear and ns.db.savedGear[ns.GetCharKey()]
    if not saved then
        return false
    end
    local restored = false
    if saved.mainHand then
        if EquipSavedSlot(saved.mainHand, SLOT_MAINHAND) then
            restored = true
        end
    end
    if saved.head then
        if EquipSavedSlot(saved.head, SLOT_HEAD) then
            restored = true
        end
    end
    if saved.feet then
        if EquipSavedSlot(saved.feet, SLOT_FEET) then
            restored = true
        end
    end
    if saved.hands then
        if EquipSavedSlot(saved.hands, SLOT_HANDS) then
            restored = true
        end
    end
    if saved.offHand then
        if C_Timer and C_Timer.After then
            local ohID = saved.offHand
            C_Timer.After(0.10, function()
                if not (InCombatLockdown and InCombatLockdown()) then
                    EquipSavedSlot(ohID, SLOT_OFFHAND)
                end
            end)
            restored = true
        elseif EquipSavedSlot(saved.offHand, SLOT_OFFHAND) then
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
