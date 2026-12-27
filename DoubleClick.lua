local _, ns = ...

local pcall = pcall
local GetTime = GetTime

local CreateFrame = CreateFrame
local WorldFrame = WorldFrame
local InCombatLockdown = InCombatLockdown
local IsMouselooking = IsMouselooking
local UnitChannelInfo = UnitChannelInfo
local SetOverrideBindingClick = SetOverrideBindingClick
local ClearOverrideBindings = ClearOverrideBindings
local C_Timer = C_Timer

local DoubleClick = {}
ns.DoubleClick = DoubleClick

local castBtn = nil
local ownerFrame = nil
local armSeq = 0
local bindingActive = false
local lastCastAt = 0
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

    local now = GetTime and GetTime() or 0
    if (now - lastCastAt) < 1.2 then return end
    -- Never hijack right-click while already channeling (e.g. clicking the bobber to loot!).
    if UnitChannelInfo then
        local okC, chName = pcall(UnitChannelInfo, "player")
        if okC and (ns.IsSecret(chName) or chName ~= nil) then
            ClearBinding()
            return
        end
    end
    local hasPole = ns.Equip and ns.Equip.IsPoleEquipped and ns.Equip.IsPoleEquipped()
    if not hasPole then return end

    -- Arm the temporary override binding right on the FIRST right-click so the
    -- SECOND right-click within doubleClickWindow fires RGFishingCastBtn immediately!
    if castBtn and ownerFrame and not bindingActive then
        -- If Auto-Lure is enabled and pole has no active lure, apply best usable lure first!
        if ns.db.autoLure and ns.Equip and ns.Equip.HasActiveLure and ns.Equip.FindBestLureInBags and not ns.Equip.HasActiveLure() then
            local lure = ns.Equip.FindBestLureInBags()
            if lure and lure.id then
                castBtn:SetAttribute("type", "macro")
                castBtn:SetAttribute("macrotext", "/use item:" .. lure.id .. "\n/use 16")
            else
                castBtn:SetAttribute("type", "spell")
                castBtn:SetAttribute("spell", "Fishing")
            end
        else
            castBtn:SetAttribute("type", "spell")
            castBtn:SetAttribute("spell", "Fishing")
        end
        local ok = pcall(SetOverrideBindingClick, ownerFrame, true, "BUTTON2", "RGFishingCastBtn")
        if ok then
            bindingActive = true
            armSeq = armSeq + 1
            local mySeq = armSeq
            local window = ns.db.doubleClickWindow or 0.35
            if C_Timer and C_Timer.After then
                C_Timer.After(window, function()
                    if armSeq == mySeq then
                        ClearBinding()
                    end
                end)
            end
        end
    end
end

function DoubleClick.Init()
    if initialized then return end
    initialized = true

    ownerFrame = CreateFrame("Frame", "RGFishingBindingOwner", UIParent)
    ownerFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    ownerFrame:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
    ownerFrame:SetScript("OnEvent", function(_, event, arg1)
        if event == "UNIT_SPELLCAST_CHANNEL_START" and ns.SafeString(arg1) ~= "player" then
            return
        end
        ClearBinding()
    end)

    castBtn = CreateFrame("Button", "RGFishingCastBtn", UIParent, "SecureActionButtonTemplate")
    castBtn:SetAttribute("type", "spell")
    castBtn:SetAttribute("spell", "Fishing")
    local useKeyDown = true
    if GetCVarBool then
        local ok, v = pcall(GetCVarBool, "ActionButtonUseKeyDown")
        if ok and not ns.IsSecret(v) then useKeyDown = v and true or false end
    end
    castBtn:RegisterForClicks(useKeyDown and "RightButtonDown" or "RightButtonUp")
    castBtn:SetScript("PostClick", function()
        lastCastAt = GetTime and GetTime() or 0
        armSeq = armSeq + 1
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
