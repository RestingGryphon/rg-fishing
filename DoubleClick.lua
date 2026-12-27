local _, ns = ...

local pcall = pcall
local GetTime = GetTime

local CreateFrame = CreateFrame
local WorldFrame = WorldFrame
local InCombatLockdown = InCombatLockdown
local IsMouselooking = IsMouselooking
local IsUnitModelLoaded = IsUnitModelLoaded
local SetOverrideBindingClick = SetOverrideBindingClick
local ClearOverrideBindings = ClearOverrideBindings
local C_Timer = C_Timer

local DoubleClick = {}
ns.DoubleClick = DoubleClick

local castBtn = nil
local ownerFrame = nil
local lastRightClick = 0
local bindingActive = false
local initialized = false

local function ClearBinding()
    if not bindingActive or not ownerFrame then return end
    if InCombatLockdown and InCombatLockdown() then return end
    pcall(ClearOverrideBindings, ownerFrame)
    bindingActive = false
end

local function OnWorldMouseDown(_, button)
    if button ~= "RightButton" then return end
    if not ns.db or not ns.db.enabled or not ns.db.doubleClickCast then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if IsMouselooking and IsMouselooking() then return end

    -- Only trigger when a fishing pole is equipped (or Fishing Mode is on with auto-equip).
    local hasPole = ns.Equip and ns.Equip.IsPoleEquipped and ns.Equip.IsPoleEquipped()
    if not hasPole then
        if ns.db.fishingMode and ns.db.autoEquip and ns.Equip and ns.Equip.EquipFishingGear then
            -- First double-click equips pole when Fishing Mode is active.
        else
            return
        end
    end

    local now = GetTime and GetTime() or 0
    local window = ns.db.doubleClickWindow or 0.35
    if (now - lastRightClick) <= window then
        lastRightClick = 0
        if not hasPole then
            ns.Equip.EquipFishingGear()
            return
        end
        if castBtn and ownerFrame then
            local ok = pcall(SetOverrideBindingClick, ownerFrame, true, "BUTTON2", "RGFishingCastBtn")
            if ok then
                bindingActive = true
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.4, ClearBinding)
                end
            end
        end
    else
        lastRightClick = now
    end
end

function DoubleClick.Init()
    if initialized then return end
    initialized = true

    ownerFrame = CreateFrame("Frame", "RGFishingBindingOwner", UIParent)
    ownerFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    ownerFrame:SetScript("OnEvent", ClearBinding)

    castBtn = CreateFrame("Button", "RGFishingCastBtn", UIParent, "SecureActionButtonTemplate")
    castBtn:SetAttribute("type", "spell")
    castBtn:SetAttribute("spell", "Fishing")
    castBtn:RegisterForClicks("RightButtonUp", "RightButtonDown")
    castBtn:SetScript("PostClick", function()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.05, ClearBinding)
        else
            ClearBinding()
        end
    end)

    if WorldFrame and WorldFrame.HookScript then
        WorldFrame:HookScript("OnMouseDown", OnWorldMouseDown)
    end
end
