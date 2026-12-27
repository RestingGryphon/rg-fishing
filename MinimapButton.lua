local _, ns = ...

local math_atan2 = math.atan2
local math_cos = math.cos
local math_deg = math.deg
local math_rad = math.rad
local math_sin = math.sin

local CreateFrame = CreateFrame
local Minimap = Minimap
local GetCursorPosition = GetCursorPosition
local GameTooltip = GameTooltip

local MinimapButton = {}
ns.MinimapButton = MinimapButton

local button = nil
local iconTex = nil
local dragging = false

local function UpdatePosition()
    if not button or not Minimap then return end
    local angle = (ns.db and ns.db.minimapAngle) or 248
    local rad = math_rad(angle)
    local radius = ((Minimap:GetWidth() or 140) * 0.5) + 6
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math_cos(rad) * radius, math_sin(rad) * radius)
end

local function OnDragUpdate()
    if not dragging or not Minimap then return end
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale() or 1
    cx = cx / scale
    cy = cy / scale
    local mx, my = Minimap:GetCenter()
    if not mx or not my then return end
    if ns.db then
        ns.db.minimapAngle = math_deg(math_atan2(cy - my, cx - mx))
    end
    UpdatePosition()
end

function MinimapButton.Refresh()
    if not iconTex then return end
    if ns.db and ns.db.fishingMode then
        iconTex:SetDesaturated(false)
        iconTex:SetVertexColor(1, 1, 1, 1)
    else
        iconTex:SetDesaturated(true)
        iconTex:SetVertexColor(0.75, 0.75, 0.75, 0.9)
    end
end

function MinimapButton.Init()
    if button or not Minimap then return end

    button = CreateFrame("Button", "RGFishingMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER", button, "CENTER", 0, 1)
    bg:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
    bg:SetVertexColor(0.06, 0.10, 0.16, 0.95)

    iconTex = button:CreateTexture(nil, "ARTWORK")
    iconTex:SetSize(19, 19)
    iconTex:SetPoint("CENTER", button, "CENTER", 0, 1)
    iconTex:SetTexture("Interface\\Icons\\Trade_Fishing")
    iconTex:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local hl = button:CreateTexture(nil, "HIGHLIGHT")
    hl:SetSize(24, 24)
    hl:SetPoint("CENTER", button, "CENTER", 0, 1)
    hl:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    hl:SetBlendMode("ADD")

    local function ShowTooltip(owner)
        if not GameTooltip then return end
        GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("RG's Simple Fishing", 0.30, 0.72, 1.0)
        local mode = (ns.db and ns.db.fishingMode) and "|cff4ce67aON|r" or "|cffbbbbbbOFF|r"
        GameTooltip:AddDoubleLine("Fishing Mode", mode, 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Left-click: Toggle Fishing Mode", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Right-click: Open Stats Window", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Drag: Move around minimap", 0.65, 0.65, 0.65)
        GameTooltip:Show()
    end

    button:SetScript("OnClick", function(self, mouseBtn)
        if mouseBtn == "RightButton" then
            if ns.Stats and ns.Stats.ToggleWindow then
                ns.Stats.ToggleWindow()
            end
        else
            if ns.SetFishingMode and ns.db then
                ns.SetFishingMode(not ns.db.fishingMode)
                if GameTooltip and GameTooltip:IsOwned(self) then
                    ShowTooltip(self)
                end
            end
        end
    end)

    button:SetScript("OnDragStart", function(self)
        dragging = true
        self:SetScript("OnUpdate", OnDragUpdate)
    end)
    button:SetScript("OnDragStop", function(self)
        dragging = false
        self:SetScript("OnUpdate", nil)
    end)

    button:SetScript("OnEnter", function(self)
        ShowTooltip(self)
    end)
    button:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    UpdatePosition()
    MinimapButton.Refresh()
    button:Show()
end
