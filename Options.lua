local _, ns = ...

local pcall = pcall
local math_floor = math.floor
local string_format = string.format

local Settings = Settings
local MinimalSliderWithSteppersMixin = MinimalSliderWithSteppersMixin

local Options = {}
ns.Options = Options

local settingsCategory = nil

local function GetRGParentCategory()
    local parentName = "RG's Simple Suite"
    if _G.RGSimpleSuiteOptionsCategory then
        return _G.RGSimpleSuiteOptionsCategory
    end
    if Settings and Settings.GetCategory then
        local ok, existing = pcall(Settings.GetCategory, parentName)
        if ok and existing then
            _G.RGSimpleSuiteOptionsCategory = existing
            return existing
        end
    end
    if Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnCategory then
        local ok, parent = pcall(Settings.RegisterVerticalLayoutCategory, parentName)
        if ok and parent then
            Settings.RegisterAddOnCategory(parent)
            _G.RGSimpleSuiteOptionsCategory = parent
            return parent
        end
    end
    return nil
end

local function AddCheckbox(cat, var, name, tip, def, getter, setter)
    if not Settings or not Settings.RegisterProxySetting then return end
    local fn = Settings.CreateCheckbox or Settings.CreateCheckBox
    if not fn then return end
    local s = Settings.RegisterProxySetting(cat, var, Settings.VarType.Boolean, name, def, getter, setter)
    if s then fn(cat, s, tip) end
end

local function AddSlider(cat, var, name, tip, def, mn, mx, step, fmt, getter, setter)
    if not Settings or not Settings.RegisterProxySetting or not Settings.CreateSlider or not Settings.CreateSliderOptions then return end
    local s = Settings.RegisterProxySetting(cat, var, Settings.VarType.Number, name, def, getter, setter)
    if s then
        local opts = Settings.CreateSliderOptions(mn, mx, step)
        if opts and opts.SetLabelFormatter and MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
            opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, fmt)
        end
        Settings.CreateSlider(cat, s, opts, tip)
    end
end

function Options.Open()
    if settingsCategory and Settings and Settings.OpenToCategory and settingsCategory.GetID then
        pcall(Settings.OpenToCategory, settingsCategory:GetID())
    end
end

function Options.Init()
    if settingsCategory or not Settings or not Settings.RegisterVerticalLayoutCategory then return end
    local rgParent = GetRGParentCategory()
    local cat = (rgParent and Settings.RegisterVerticalLayoutSubcategory)
        and Settings.RegisterVerticalLayoutSubcategory(rgParent, "Simple Fishing")
        or Settings.RegisterVerticalLayoutCategory("RG's Simple Fishing")
    if not cat then return end
    settingsCategory = cat

    AddCheckbox(cat, "RGF_ENABLED", "Enable RG's Simple Fishing", "Turn fishing helpers and stat tracking on or off.", ns.DEFAULTS.enabled,
        function() return ns.db.enabled end,
        function(v) ns.db.enabled = not not v end)

    AddCheckbox(cat, "RGF_DOUBLECLICK", "Double Right-Click to Cast", "Double right-click on water while a fishing pole is equipped to cast Fishing.", ns.DEFAULTS.doubleClickCast,
        function() return ns.db.doubleClickCast end,
        function(v) ns.db.doubleClickCast = not not v end)

    AddSlider(cat, "RGF_DC_WINDOW", "Double-Click Window", "Maximum time between right-clicks to trigger a cast.", ns.DEFAULTS.doubleClickWindow, 0.20, 0.60, 0.05,
        function(v) return string_format("%.2fs", v or 0.35) end,
        function() return ns.db.doubleClickWindow end,
        function(v) ns.db.doubleClickWindow = v end)

    AddCheckbox(cat, "RGF_AUTO_EQUIP", "Auto-Equip Fishing Gear", "Automatically equip a fishing pole (and fishing hat if in bags) when turning Fishing Mode on (/rf).", ns.DEFAULTS.autoEquip,
        function() return ns.db.autoEquip end,
        function(v) ns.db.autoEquip = not not v end)

    AddCheckbox(cat, "RGF_AUTO_RESTORE", "Restore Previous Gear", "Automatically re-equip your previous weapons and hat when turning Fishing Mode off.", ns.DEFAULTS.autoRestore,
        function() return ns.db.autoRestore end,
        function(v) ns.db.autoRestore = not not v end)

    AddCheckbox(cat, "RGF_AUTO_LURE", "Auto-Lure", "When enabled, double right-clicking with no active lure applies your best usable lure before casting.", ns.DEFAULTS.autoLure,
        function() return ns.db.autoLure end,
        function(v) ns.db.autoLure = not not v; if ns.HUD and ns.HUD.Refresh then ns.HUD.Refresh() end end)

    AddCheckbox(cat, "RGF_TRACK_STATS", "Track Per-Location Stats", "Record time spent fishing, casts, catches, and catch percentages per zone/subzone.", ns.DEFAULTS.trackStats,
        function() return ns.db.trackStats end,
        function(v) ns.db.trackStats = not not v end)

    if not rgParent then
        Settings.RegisterAddOnCategory(cat)
    end
end
