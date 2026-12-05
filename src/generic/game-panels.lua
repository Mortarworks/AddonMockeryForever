-- Addon Mockery Forever: the game's own UI windows, small. Forever builds these from XML the fake
-- game can't run, so they're stand-ins with the real global names, sizes, titles, key children and
-- toggle functions: bags (ContainerFrame1..N and the Combined Backpack), the spellbook and talents
-- (PlayerSpellsFrame), the world map with its quest log (WorldMapFrame, QuestMapFrame), Friends
-- (FriendsFrame) and the game menu (GameMenuFrame). Also the UI panel manager (ShowUIPanel,
-- HideUIPanel, CloseWindows...) that places left/center panels like the game, and Escape the way
-- the game does it (ToggleGameMenu: close what's open, else open the game menu).
-- Sidebar events (MOCK_ACTIONS, run by fire): toggle-bags, toggle-spellbook, toggle-talents,
-- toggle-questlog, toggle-map, toggle-social, toggle-gamemenu.

local function S(name, fallback) local v = rawget(_G, name) return type(v) == "string" and v or fallback end
local function Text(parent, font, text, ...)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
  if select("#", ...) > 0 then fs:SetPoint(...) end
  if text then fs:SetText(text) end
  return fs
end
local function Tex(parent, layer, tex, w, h, ...)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  if tex then
    if type(tex) == "string" and not tex:find("[\\/]") then t:SetAtlas(tex) else t:SetTexture(tex) end
  end
  if w then t:SetSize(w, h or w) end
  if select("#", ...) > 0 then t:SetPoint(...) end
  return t
end
-- SetID / GetID, kept per frame (the fake frames don't have them).
local function Ids(f)
  f.SetID = function(self, id) rawset(self, "_id", id) end
  f.GetID = function(self) return rawget(self, "_id") or 0 end
  f.Raise = function() end
  f.Lower = function() end
  return f
end

------------------------------------------------------------------------
-- The UI panel manager (UIParentPanelManager): left / center / right slots at the game's offsets.
------------------------------------------------------------------------
UIPanelWindows = UIPanelWindows or {}
local LAYOUT = { LEFT_OFFSET = 16, TOP_OFFSET = -116, DEFAULT_FRAME_WIDTH = 384 }
local SLOTS = { left = nil, center = nil, right = nil }
local ATTR = setmetatable({}, { __mode = "k" }) -- per-frame overrides (SetUIPanelAttribute)

local function Info(frame)
  local name = frame and frame.GetName and frame:GetName()
  return name and UIPanelWindows[name]
end
function GetUIPanelAttribute(frame, key)
  local a = ATTR[frame]
  if a and a[key] ~= nil then return a[key] end
  local i = Info(frame)
  return i and i[key]
end
function SetUIPanelAttribute(frame, key, value) ATTR[frame] = ATTR[frame] or {} ATTR[frame][key] = value end
function GetUIPanelLayoutAttribute(key) return LAYOUT[key] end
function GetUIPanel(area) return SLOTS[area] end
function GetUIPanelWidth(frame) return frame and (GetUIPanelAttribute(frame, "width") or frame:GetWidth()) or 0 end
-- Puts the slotted panels where the game does: left at x 16, center right of it, right after that.
function UpdateUIPanelPositions()
  local x = LAYOUT.LEFT_OFFSET
  for _, area in ipairs({ "left", "center", "right" }) do
    local f = SLOTS[area]
    if f and not f:IsShown() then SLOTS[area] = nil f = nil end
    if f then
      if not GetUIPanelAttribute(f, "centerFrameSkipAnchoring") then
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x + (GetUIPanelAttribute(f, "xoffset") or 0),
          LAYOUT.TOP_OFFSET + (GetUIPanelAttribute(f, "yoffset") or 0))
      end
      x = x + GetUIPanelWidth(f) + (GetUIPanelAttribute(f, "xoffset") or 0)
    end
  end
end
local function Unslot(frame)
  for area, f in pairs(SLOTS) do if f == frame then SLOTS[area] = nil end end
  -- the center panel moves over when the left one closes
  if not SLOTS.left and SLOTS.center and GetUIPanelAttribute(SLOTS.center, "area") ~= "center" then
    SLOTS.left, SLOTS.center = SLOTS.center, nil
  end
end
function ShowUIPanel(frame, force)
  if not frame then return end
  local area = GetUIPanelAttribute(frame, "area")
  if not area then frame:Show() return end
  if frame:IsShown() and not force then UpdateUIPanelPositions() return end
  if area == "centerOrLeft" or area == "doublewide" or area == "fullscreen" then area = "left" end
  Unslot(frame)
  if area == "left" then
    local old = SLOTS.left
    if old and old ~= frame then
      -- a pushable panel moves to the center; otherwise the new one takes its place
      if (GetUIPanelAttribute(old, "pushable") or 0) > 0 and (GetUIPanelAttribute(frame, "pushable") or 0) > 0 then
        if SLOTS.center then SLOTS.center:Hide() end
        SLOTS.center = old
      else
        old:Hide()
      end
    end
    SLOTS.left = frame
  elseif area == "center" then
    if SLOTS.center and SLOTS.center ~= frame then SLOTS.center:Hide() end
    SLOTS.center = frame
  else
    if SLOTS.right and SLOTS.right ~= frame then SLOTS.right:Hide() end
    SLOTS.right = frame
  end
  frame:Show()
  UpdateUIPanelPositions()
  if EventRegistry and EventRegistry.TriggerEvent then pcall(EventRegistry.TriggerEvent, EventRegistry, "UIPanel.FrameShown", frame) end
end
function HideUIPanel(frame)
  if not frame then return end
  Unslot(frame)
  frame:Hide()
  UpdateUIPanelPositions()
  if EventRegistry and EventRegistry.TriggerEvent then pcall(EventRegistry.TriggerEvent, EventRegistry, "UIPanel.FrameHidden", frame) end
end
function RegisterUIPanel(frame, attributes) if frame and frame.GetName and frame:GetName() then UIPanelWindows[frame:GetName()] = attributes end end
function ToggleFrame(frame) if frame:IsShown() then HideUIPanel(frame) else ShowUIPanel(frame) end end
function CloseSpecialWindows()
  local found
  for _, name in pairs(UISpecialFrames or {}) do
    local f = rawget(_G, name)
    if f and f.IsShown and f:IsShown() then f:Hide() found = 1 end
  end
  return found
end
function CloseWindows()
  local found = false
  local open = { SLOTS.left, SLOTS.center, SLOTS.right }
  for i = 1, 3 do
    local f = open[i]
    if f and f:IsShown() then found = true HideUIPanel(f) end
  end
  SLOTS.left, SLOTS.center, SLOTS.right = nil, nil, nil
  found = CloseSpecialWindows() or found
  return found
end
function CloseAllWindows()
  local bags = CloseAllBags and CloseAllBags()
  local windows = CloseWindows()
  return bags or windows
end

------------------------------------------------------------------------
-- Window and tab building (ButtonFrameTemplate / PortraitFrameTemplate, PanelTabButtonTemplate).
------------------------------------------------------------------------
local function Panel(name, w, h, title, portrait, template, attrs)
  local f = Ids(CreateFrame("Frame", name, UIParent, "PortraitFrameTemplate"))
  f._template = template or "PortraitFrameTemplate"
  f._blizz = true -- one of the game's own windows (not the addon's)
  f:SetSize(w, h)
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", LAYOUT.LEFT_OFFSET, LAYOUT.TOP_OFFSET)
  f:SetToplevel(true)
  f:Hide()
  f:SetTitle(title)
  local tt = f.TitleContainer.TitleText
  tt._font = "GameFontNormal"
  f.TitleText = tt
  rawset(_G, name .. "TitleText", tt)
  -- PortraitContainer.portrait (named <name>Portrait); the page draws the ring itself, so the
  -- texture stays hidden and the window says which picture goes in it (_portraitTex).
  f.PortraitContainer = CreateFrame("Frame", nil, f)
  f.PortraitContainer:SetSize(62, 62); f.PortraitContainer:SetPoint("TOPLEFT", -5, 7)
  local p = f.PortraitContainer:CreateTexture(name .. "Portrait", "OVERLAY")
  p:SetAllPoints(); p:Hide()
  f.PortraitContainer.portrait = p
  f.portrait = p
  f.GetPortrait = function(self) return p end
  f.SetPortraitToAsset = function(self, tex) p:SetTexture(tex) rawset(self, "_portraitTex", tex) end
  f.SetPortraitTextureRaw = f.SetPortraitToAsset
  f.SetPortraitToUnit = function(self, unit) rawset(self, "_portraitTex", "unit:" .. tostring(unit)) end
  f.SetPortraitToClassIcon = function(self, class) p:SetAtlas("classicon-" .. tostring(class):lower()) rawset(self, "_portraitTex", "classicon-" .. tostring(class):lower()) end
  f.SetPortraitAtlasRaw = function(self, atlas) p:SetAtlas(atlas) rawset(self, "_portraitTex", atlas) end
  f.SetPortraitShown = function(self, v) rawset(self, "_noPortrait", not v or nil) end
  f.SetPortraitTexCoord = function() end
  f.SetPortraitTextureSizeAndOffset = function() end
  f.SetTitleOffsets = function() end
  f.SetTitleColor = function(self, c) if c and c.GetRGB then tt:SetTextColor(c:GetRGB()) end end
  f.GetTitleText = function() return tt end
  f.SetTitleFormatted = function(self, fmt, ...) self:SetTitle(fmt:format(...)) end
  f.SetBorder = function() end
  f.SetBackgroundColor = function() end
  if portrait then f:SetPortraitToAsset(portrait) end
  rawset(_G, name .. "CloseButton", f.CloseButton)
  f.CloseButton:SetScript("OnClick", function() HideUIPanel(f) end)
  if (template or ""):find("ButtonFrameTemplate") then
    f.Inset = CreateFrame("Frame", name .. "Inset", f)
    f.Inset:SetPoint("TOPLEFT", 4, -60); f.Inset:SetPoint("BOTTOMRIGHT", -6, 26)
    f.Inset.Bg = Tex(f.Inset, "BACKGROUND", nil, nil, nil)
    f.Inset.Bg:SetAllPoints(); f.Inset.Bg:SetColorTexture(0, 0, 0, 0.35)
  end
  if attrs then UIPanelWindows[name] = attrs end
  -- closed some other way (Hide, an addon): it leaves its panel slot
  f:HookScript("OnHide", function(self) Unslot(self) end)
  return f
end

-- PanelTabButtonTemplate: tabs hanging under a window (<name>Tab1...), the game's tab art.
local function TabArt(tab, active)
  local s = active and "uiframe-activetab" or "uiframe-tab"
  tab.Left:SetAtlas(s .. "-left"); tab.Middle:SetAtlas("_" .. s .. "-center"); tab.Right:SetAtlas(s .. "-right")
  local h = active and 42 or 36
  tab.Left:SetSize(35, h); tab.Right:SetSize(37, h)
  if active then tab.Text:SetTextColor(1, 1, 1) else tab.Text:SetTextColor(1, 0.82, 0) end
end
local function Tab(frame, i, text, onClick)
  local name = frame:GetName() .. "Tab" .. i
  local tab = Ids(CreateFrame("Button", name, frame))
  tab:SetID(i)
  tab:SetSize(math.max(70, #text * 7 + 40), 32)
  if i == 1 then tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 11, 2)
  else tab:SetPoint("TOPLEFT", _G[frame:GetName() .. "Tab" .. (i - 1)], "TOPRIGHT", -15, 0) end
  tab.Left = Tex(tab, "BACKGROUND", nil, 35, 36, "TOPLEFT", -3, 0)
  tab.Right = Tex(tab, "BACKGROUND", nil, 37, 36, "TOPRIGHT", 7, 0)
  tab.Middle = Tex(tab, "BACKGROUND", nil, nil, nil)
  tab.Middle:SetPoint("TOPLEFT", tab.Left, "TOPRIGHT", 0, 0); tab.Middle:SetPoint("BOTTOMRIGHT", tab.Right, "BOTTOMLEFT", 0, 0)
  tab.Text = Text(tab, "GameFontNormalSmall", text, "CENTER", 0, 2)
  rawset(_G, name .. "Text", tab.Text)
  tab._text = nil
  tab.SetText = function(self, t) self.Text:SetText(t) end
  tab.GetText = function(self) return self.Text:GetText() end
  tab.GetFontString = function(self) return self.Text end
  TabArt(tab, false)
  tab:SetScript("OnClick", function(self) if onClick then onClick(self:GetID()) end end)
  local tabs = rawget(frame, "Tabs") or {}
  frame.Tabs = tabs
  tabs[i] = tab
  return tab
end

-- The PanelTemplates_ helpers (SharedUIPanelTemplates.lua), for our tabs and the addon's own.
local function TabOf(frame, id) return rawget(frame, "Tabs") and frame.Tabs[id] or rawget(_G, (frame:GetName() or "") .. "Tab" .. id) end
local function Define(name, fn) if rawget(_G, name) == nil then _G[name] = fn end end
Define("PanelTemplates_SetNumTabs", function(frame, n) frame.numTabs = n end)
Define("PanelTemplates_GetSelectedTab", function(frame) return frame.selectedTab end)
Define("PanelTemplates_SelectTab", function(tab) if tab.Left then TabArt(tab, true) end rawset(tab, "_selected", true) end)
Define("PanelTemplates_DeselectTab", function(tab) if tab.Left then TabArt(tab, false) end rawset(tab, "_selected", nil) end)
Define("PanelTemplates_UpdateTabs", function(frame)
  for i = 1, frame.numTabs or #(rawget(frame, "Tabs") or {}) do
    local tab = TabOf(frame, i)
    if tab then if i == frame.selectedTab then PanelTemplates_SelectTab(tab) else PanelTemplates_DeselectTab(tab) end end
  end
end)
Define("PanelTemplates_SetTab", function(frame, id) frame.selectedTab = id PanelTemplates_UpdateTabs(frame) end)
Define("PanelTemplates_TabResize", function() end)
Define("PanelTemplates_EnableTab", function(frame, id) local t = TabOf(frame, id) if t then t:Enable() end end)
Define("PanelTemplates_DisableTab", function(frame, id) local t = TabOf(frame, id) if t then t:Disable() end end)
Define("PanelTemplates_ShowTab", function(frame, id) local t = TabOf(frame, id) if t then t:Show() end end)
Define("PanelTemplates_HideTab", function(frame, id) local t = TabOf(frame, id) if t then t:Hide() end end)
Define("PanelTemplates_SetTabShown", function(frame, id, v) local t = TabOf(frame, id) if t then t:SetShown(v) end end)

------------------------------------------------------------------------
-- Bags (ContainerFrame.lua): ContainerFrame1..N for single bags and ContainerFrameCombinedBags,
-- the Combined Backpack (the default). Item buttons come from pools in Forever, so they have no
-- global names: frame.Items, each with GetBagID() and GetID() (the slot).
------------------------------------------------------------------------
NUM_BAG_FRAMES = NUM_BAG_FRAMES or 4
NUM_REAGENTBAG_FRAMES = NUM_REAGENTBAG_FRAMES or 1
NUM_TOTAL_BAG_FRAMES = NUM_TOTAL_BAG_FRAMES or (NUM_BAG_FRAMES + NUM_REAGENTBAG_FRAMES)
NUM_CONTAINER_FRAMES = NUM_CONTAINER_FRAMES or (NUM_TOTAL_BAG_FRAMES + 2) -- + backpack, + key ring
KEYRING_CONTAINER = KEYRING_CONTAINER or -1
CONTAINER_OFFSET_Y, CONTAINER_OFFSET_X = 85, -4
local ITEM, GAP, CONTAINER_WIDTH, CONTAINER_SPACING = 37, 5, 178, 8
local combined = true -- the combinedBags setting (Forever's default)

local function NumSlots(bag) return (C_Container and C_Container.GetContainerNumSlots(bag)) or 0 end
local function BagName(bag)
  if bag == 0 then return S("BAG_NAME_BACKPACK", "Backpack") end
  if bag == KEYRING_CONTAINER then return S("KEYRING", "Key Ring") end
  if bag == 5 then return S("REAGENT_BAG", "Reagent Bag") end
  -- (the bag item's name in game; the fake character's bags have none)
  return S("BAG_NAME_BAG_" .. bag, "Bag " .. bag)
end
local function IsGenericHeldBag(id) return id and id >= 0 and id <= NUM_BAG_FRAMES end

ContainerFrameContainer = CreateFrame("Frame", "ContainerFrameContainer", UIParent)
ContainerFrameContainer:SetAllPoints(UIParent)
ContainerFrameContainer.ContainerFrames = {}
-- (the bags hang on UIParent here, so each is a window of its own on the page)
ContainerFrameContainer:Hide()

-- One slot: the game's empty-slot art, the item's icon, its count and quality border.
local function ItemButton(frame)
  local b = Ids(CreateFrame("Button", nil, frame))
  b:SetSize(ITEM, ITEM)
  b.ItemSlotBackground = Tex(b, "BACKGROUND", "Interface\\PaperDoll\\UI-Backpack-EmptySlot", nil, nil)
  b.ItemSlotBackground:SetAllPoints()
  b.icon = Tex(b, "BORDER", nil, nil, nil); b.icon:SetAllPoints(); b.icon:Hide()
  b.Icon = b.icon
  b.IconBorder = Tex(b, "OVERLAY", "Interface\\Common\\WhiteIconFrame", nil, nil); b.IconBorder:SetAllPoints(); b.IconBorder:Hide()
  b.Count = Text(b, "NumberFontNormal", nil, "BOTTOMRIGHT", -5, 2); b.Count:Hide()
  b.searchOverlay = Tex(b, "OVERLAY", nil, nil, nil); b.searchOverlay:SetAllPoints(); b.searchOverlay:SetColorTexture(0, 0, 0, 0.8); b.searchOverlay:Hide()
  b.GetBagID = function(self) return self.bagID or self:GetParent():GetID() end
  b.SetBagID = function(self, id) self.bagID = id self:SetAttribute("bagid", id) end
  b.GetSlotAndBagID = function(self) return self:GetID(), self:GetBagID() end
  b.IsCombined = function(self) return self.containerFrame and self.containerFrame:IsCombinedBagContainer() end
  b.HasItem = function(self) return self.hasItem end
  b.GetItemLocation = function(self) return ItemLocation and ItemLocation.CreateFromBagAndSlot and ItemLocation:CreateFromBagAndSlot(self:GetBagID(), self:GetID()) end
  b.Initialize = function(self, container, bag, slot) self.containerFrame = container self:SetBagID(bag) self:SetID(slot) self:Show() end
  -- A click does what the game's does: left picks the item up, right uses it.
  b:SetScript("OnClick", function(self, button)
    local slot, bag = self:GetSlotAndBagID()
    if button == "RightButton" then C_Container.UseContainerItem(bag, slot) else C_Container.PickupContainerItem(bag, slot) end
  end)
  return b
end
local function UpdateItem(b)
  local bag, slot = b:GetBagID(), b:GetID()
  local info = C_Container.GetContainerItemInfo(bag, slot)
  local itemID = info and (info.itemID or (info.hyperlink and tonumber(tostring(info.hyperlink):match("item:(%d+)"))))
  local icon = info and (info.iconFileID or (itemID and C_Item.GetItemIconByID(itemID)) or 134400)
  b.hasItem = icon ~= nil
  if icon then b.icon:SetTexture(icon) b.icon:Show() else b.icon:SetTexture(nil) b.icon:Hide() end
  local count = info and info.stackCount or 0
  b.count = count
  if count > 1 then b.Count:SetText(count) b.Count:Show() else b.Count:Hide() end
  local q = info and info.quality
  if q and q >= 2 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] then
    local c = ITEM_QUALITY_COLORS[q]
    b.IconBorder:SetVertexColor(c.r, c.g, c.b); b.IconBorder:Show()
  else b.IconBorder:Hide() end
  b.icon:SetDesaturated(info and info.isLocked or false)
end

local function Money(parent, ...)
  local m = CreateFrame("Frame", parent:GetName() .. "MoneyFrame", parent)
  m:SetSize(160, 16); m:SetPoint(...)
  local parts = {}
  local x = 0
  for i, coin in ipairs({ "Copper", "Silver", "Gold" }) do
    local icon = Tex(m, "ARTWORK", "Interface\\MoneyFrame\\UI-" .. coin .. "Icon", 13, 13, "RIGHT", m, "RIGHT", x, 0)
    local t = Text(m, "NumberFontNormal", nil, "RIGHT", icon, "LEFT", -2, 0)
    parts[i] = t
    x = x - 46
  end
  m.Update = function()
    local money = GetMoney and GetMoney() or 0
    parts[3]:SetText(math.floor(money / 10000)); parts[2]:SetText(math.floor(money / 100) % 100); parts[1]:SetText(money % 100)
  end
  m:Update()
  return m
end

local function ContainerFrame(name, isCombined)
  local f = Panel(name, isCombined and 430 or CONTAINER_WIDTH, 200, "", "Interface\\Icons\\INV_Misc_Bag_08", isCombined and "ContainerFrameCombinedBagsTemplate" or "ContainerFrameTemplate")
  f:SetFrameStrata("MEDIUM")
  f.Items, f.size = {}, 0
  f.PortraitButton = Ids(CreateFrame("Button", name .. "PortraitButton", f))
  f.PortraitButton:SetSize(40, 40); f.PortraitButton:SetPoint("TOPLEFT", -6, 6)
  f.FilterIcon = CreateFrame("Frame", nil, f); f.FilterIcon:Hide()
  f.MoneyFrame = Money(f, "BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 8)
  f.MoneyFrame:Hide()
  f.CloseButton:SetScript("OnClick", function() f:OnCloseClicked() end)
  f.IsCombinedBagContainer = function() return isCombined end
  f.GetBagID = function(self) return self:GetID() end
  f.SetBagID = function(self, id) self:SetID(id) end
  f.GetBagSize = function(self) return self.size end
  f.SetBagSize = function(self, n) self.size = n end
  f.IsBackpack = function(self) return self:GetID() == 0 end
  f.IsExtended = function() return false end
  f.MatchesBagID = function(self, id) if isCombined then return IsGenericHeldBag(id) end return self:GetID() == id end
  f.CanUseForBagID = function(self, id) if isCombined then return IsGenericHeldBag(id) end return true end
  f.IsBagOpen = function(self, id) if isCombined and self:IsShown() and id and id <= NUM_BAG_FRAMES and id >= 0 then return id end end
  f.GetContainedBagIDs = function(self, out)
    if isCombined then for i = 0, NUM_BAG_FRAMES do out[#out + 1] = i end else out[#out + 1] = self:GetID() end
    return out
  end
  f.EnumerateItems = function(self) return ipairs(self.Items) end
  f.EnumerateValidItems = function(self) return ipairs(self.Items) end
  f.GetColumns = function() return isCombined and 10 or 4 end
  f.GetFirstButtonOffsetY = function() return isCombined and 30 or 9 end
  f.OnCloseClicked = function(self) if isCombined then CloseBackpack() else CloseBag(self:GetBagID()) end end
  f.UpdateItems = function(self) for _, b in ipairs(self.Items) do UpdateItem(b) end end
  f.Update = function(self) self:UpdateItems() if self.MoneyFrame:IsShown() then self.MoneyFrame:Update() end end
  f.UpdateIfShown = function(self) if self:IsShown() then self:Update() end end
  -- The slots, laid out like the game's grid: from the bottom right, right to left, then up.
  f.UpdateItemSlots = function(self)
    for _, b in ipairs(self.Items) do b:Hide() end
    self.pool = self.pool or {}
    for _, b in ipairs(self.Items) do self.pool[#self.pool + 1] = b end
    self.Items = {}
    local bags = {}
    if isCombined then for bag = NUM_BAG_FRAMES, 0, -1 do bags[#bags + 1] = bag end else bags[1] = self:GetID() end
    for _, bag in ipairs(bags) do
      local n = NumSlots(bag)
      for i = 1, n do
        local b = table.remove(self.pool) or ItemButton(self)
        b:Initialize(self, bag, n - i + 1)
        self.Items[#self.Items + 1] = b
      end
    end
    local cols = self:GetColumns()
    for i, b in ipairs(self.Items) do
      local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
      b:ClearAllPoints()
      b:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -7 - c * (ITEM + GAP), self:GetFirstButtonOffsetY() + r * (ITEM + GAP))
    end
    local rows = math.max(1, math.ceil(#self.Items / cols))
    local extra = (isCombined or self:IsBackpack()) and 26 or 0 -- the search box row
    self:SetHeight(rows * ITEM + (rows - 1) * GAP + self:GetFirstButtonOffsetY() + 48 + extra)
  end
  f:SetScript("OnEvent", function(self, event, bag)
    if event == "BAG_OPEN" then
      if self:GetID() == bag then OpenBag(bag) end
    elseif event == "BAG_CLOSED" then
      if self:IsShown() and self:MatchesBagID(bag) then self:Hide() end
    elseif (event == "BAG_UPDATE" and self:MatchesBagID(bag)) or event == "BAG_UPDATE_DELAYED" or event == "ITEM_LOCK_CHANGED" or event == "PLAYER_MONEY" then
      self:UpdateIfShown()
    end
  end)
  for _, e in ipairs({ "BAG_OPEN", "BAG_CLOSED", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "PLAYER_MONEY" }) do f:RegisterEvent(e) end
  f:HookScript("OnShow", function(self) if EventRegistry and EventRegistry.TriggerEvent then pcall(EventRegistry.TriggerEvent, EventRegistry, "ContainerFrame.OpenBag", self) end end)
  f:HookScript("OnHide", function(self)
    if EventRegistry and EventRegistry.TriggerEvent then pcall(EventRegistry.TriggerEvent, EventRegistry, "ContainerFrame.CloseBag", self) end
    UpdateContainerFrameAnchors()
  end)
  return f
end

for i = 1, NUM_CONTAINER_FRAMES do
  local f = ContainerFrame("ContainerFrame" .. i, false)
  ContainerFrameContainer.ContainerFrames[i] = f
  f.canUseForReagentBag = true
end
ContainerFrameCombinedBags = ContainerFrame("ContainerFrameCombinedBags", true)

-- The search box and sort button (BagItemSearchBox / BagItemAutoSortButton) sit on the backpack.
BagItemSearchBox = CreateFrame("EditBox", "BagItemSearchBox", ContainerFrameCombinedBags, "BagSearchBoxTemplate")
BagItemSearchBox._input = true
BagItemSearchBox:SetSize(130, 20)
BagItemSearchBox:SetScript("OnTextChanged", function(self) if fire then fire("INVENTORY_SEARCH_UPDATE") end end)
BagItemAutoSortButton = CreateFrame("Button", "BagItemAutoSortButton", ContainerFrameCombinedBags)
BagItemAutoSortButton:SetSize(28, 26)
BagItemAutoSortButton:SetNormalTexture("Interface\\Icons\\INV_Pet_Broom")
BagItemAutoSortButton:SetScript("OnClick", function() local sort = rawget(C_Container, "SortBags") if sort then sort() end end)
local function PlaceSearch(frame)
  BagItemSearchBox:SetParent(frame); BagItemSearchBox:ClearAllPoints()
  BagItemAutoSortButton:SetParent(frame); BagItemAutoSortButton:ClearAllPoints()
  BagItemAutoSortButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -9, -28)
  BagItemSearchBox:SetPoint("TOPLEFT", frame, "TOPLEFT", frame:IsCombinedBagContainer() and 56 or 42, -32)
  BagItemSearchBox:SetPoint("RIGHT", BagItemAutoSortButton, "LEFT", -8, 0)
end

ContainerFrameSettingsManager = ContainerFrameSettingsManager or {}
function ContainerFrameSettingsManager:IsUsingCombinedBags(id)
  if id and (not IsGenericHeldBag(id)) then return false end
  return combined
end
function ContainerFrameSettingsManager:SetUsingCombinedBags(v)
  if CloseAllBags then CloseAllBags() end
  combined = v and true or false
end
-- What's shown, in the order the game stacks them (combined first, then single bags).
local OPEN_ORDER = {}
function ContainerFrameSettingsManager:GetBagsShown()
  local out = {}
  if ContainerFrameCombinedBags:IsShown() then out[1] = ContainerFrameCombinedBags end
  for _, f in ipairs(OPEN_ORDER) do if f:IsShown() and f ~= ContainerFrameCombinedBags then out[#out + 1] = f end end
  return out
end
function ContainerFrameSettingsManager:MarkBagsShownDirty() end
function ContainerFrameSettingsManager:CheckBagSetup() end

function ContainerFrameUtil_EnumerateContainerFrames()
  local list = {}
  if combined then list[1] = ContainerFrameCombinedBags end
  for i = 1, NUM_CONTAINER_FRAMES do list[#list + 1] = ContainerFrameContainer.ContainerFrames[i] end
  return ipairs(list)
end
function ContainerFrameUtil_EnumerateBagFrames()
  if combined then return ipairs({ ContainerFrameCombinedBags }) end
  local list = {}
  for i = 1, NUM_BAG_FRAMES do list[i] = ContainerFrameContainer.ContainerFrames[i] end
  return ipairs(list)
end
function ContainerFrameUtil_GetShownFrameForID(id)
  for i, frame in ContainerFrameUtil_EnumerateContainerFrames() do
    if frame:IsShown() and (not id or frame:MatchesBagID(id)) then return frame, i end
  end
end
function ContainerFrameUtil_GetItemButtonAndContainer(bag, slot)
  local container = ContainerFrameUtil_GetShownFrameForID(bag)
  if container then
    for _, b in container:EnumerateValidItems() do
      if b:GetBagID() == bag and b:GetID() == slot then return b, container end
    end
  end
end
function ContainerFrame_GetOpenFrame(id)
  for _, frame in ContainerFrameUtil_EnumerateContainerFrames() do
    if not frame:IsShown() and frame:CanUseForBagID(id) and frame ~= ContainerFrameCombinedBags then return frame end
  end
end
function ContainerFrame_AllowedToOpenBags() return true end
function ContainerFrame_GetContainerNumSlots(bag) return NumSlots(bag), NumSlots(bag) end
function ContainerFrame_IsReagentBag(id) return id == 5 end
function ContainerFrame_GenerateFrame(frame, size, id)
  frame:SetBagID(id)
  frame:SetBagSize(size)
  frame:UpdateItemSlots()
  frame:SetTitle(frame:IsCombinedBagContainer() and S("COMBINED_BAG_TITLE", "Combined Backpack") or BagName(id))
  frame:SetPortraitToAsset((frame:IsCombinedBagContainer() or id == 0) and "Interface\\Icons\\INV_Misc_Bag_08"
    or id == KEYRING_CONTAINER and "Interface\\Icons\\INV_Misc_Key_14" or id == 5 and "Interface\\Icons\\INV_Misc_Bag_Herbpouch" or "Interface\\Icons\\INV_Misc_Bag_07")
  local money = frame:IsCombinedBagContainer() or id == 0
  frame.MoneyFrame:SetShown(money)
  if money then PlaceSearch(frame) end
  for i, f in ipairs(OPEN_ORDER) do if f == frame then table.remove(OPEN_ORDER, i) break end end
  OPEN_ORDER[#OPEN_ORDER + 1] = frame
  frame:Show()
  frame:Update()
  UpdateContainerFrameAnchors()
end
function ContainerFrame_UpdateAll() for _, f in ContainerFrameUtil_EnumerateContainerFrames() do f:UpdateIfShown() end end
-- Stacks the shown bags up from the bottom right, a new column when one won't fit (the game's way).
function UpdateContainerFrameAnchors()
  local screenH = GetScreenHeight and GetScreenHeight() or 1080
  local xOffset, yOffset = 10, CONTAINER_OFFSET_Y
  local free = screenH - yOffset
  local previous, firstInColumn
  for index, frame in ipairs(ContainerFrameSettingsManager:GetBagsShown()) do
    frame:ClearAllPoints()
    if index == 1 then
      frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -xOffset, yOffset)
      firstInColumn = frame
    elseif free < frame:GetHeight() or previous:IsCombinedBagContainer() then
      free = screenH - yOffset
      frame:SetPoint("BOTTOMRIGHT", firstInColumn, "BOTTOMLEFT", -11, 0)
      firstInColumn = frame
    else
      frame:SetPoint("BOTTOMRIGHT", previous, "TOPRIGHT", 0, CONTAINER_SPACING)
    end
    previous = frame
    free = free - frame:GetHeight() - CONTAINER_SPACING
  end
end

function IsBagOpen(id)
  local i = ContainerFrameCombinedBags:IsBagOpen(id)
  if i then return i end
  local _, index = ContainerFrameUtil_GetShownFrameForID(id)
  return index
end
function OpenBag(id)
  if ContainerFrameSettingsManager:IsUsingCombinedBags(id) then
    if not IsBagOpen(id) then ContainerFrame_GenerateFrame(ContainerFrameCombinedBags, 0, 0) end
    return
  end
  local size = NumSlots(id)
  if size > 0 and not ContainerFrameUtil_GetShownFrameForID(id) then
    local frame = ContainerFrame_GetOpenFrame(id)
    if frame then ContainerFrame_GenerateFrame(frame, size, id) end
  end
end
function CloseBag(id)
  if ContainerFrameSettingsManager:IsUsingCombinedBags(id) then
    if ContainerFrameCombinedBags:IsShown() then ContainerFrameCombinedBags:Hide() return true end
    return false
  end
  local frame = ContainerFrameUtil_GetShownFrameForID(id)
  if frame then frame:Hide() return true end
  return false
end
function ToggleBag(id) if IsBagOpen(id) then CloseBag(id) else OpenBag(id) end end
function OpenBackpack() OpenBag(0) end
function CloseBackpack() return CloseBag(0) end
function ToggleBackpack()
  if combined then
    if ContainerFrameCombinedBags:IsShown() then ContainerFrameCombinedBags:Hide() else OpenBackpack() end
  elseif IsBagOpen(0) then CloseAllBags() else ToggleBag(0) end
end
function GetBackpackFrame() if ContainerFrame1:IsShown() then return ContainerFrame1 end end
function IsAnyBagOpen() for i = 0, NUM_TOTAL_BAG_FRAMES do if IsBagOpen(i) then return true end end return IsBagOpen(KEYRING_CONTAINER) and true or false end
function IsAnyStandardHeldBagOpen() for i = 0, NUM_BAG_FRAMES do if IsBagOpen(i) then return true end end return false end
function AreAllBagsOpen() for i = 0, NUM_TOTAL_BAG_FRAMES do if NumSlots(i) > 0 and not IsBagOpen(i) then return false end end return true end
local FRAME_THAT_OPENED_BAGS
local function OpenAllBagsInternal()
  OpenBackpack()
  for i = combined and (NUM_BAG_FRAMES + 1) or 1, NUM_TOTAL_BAG_FRAMES do OpenBag(i) end
  if EventRegistry and EventRegistry.TriggerEvent then pcall(EventRegistry.TriggerEvent, EventRegistry, "ContainerFrame.OpenAllBags") end
end
-- frame: the window that opened them (the bank, mail...); only it closes them again with CloseAllBags(frame).
function OpenAllBags(frame, forceUpdate)
  if IsAnyBagOpen() then if forceUpdate then ContainerFrame_UpdateAll() end return end
  if frame and not FRAME_THAT_OPENED_BAGS then FRAME_THAT_OPENED_BAGS = frame:GetName() end
  OpenAllBagsInternal()
end
function CloseAllBags(frame, forceUpdate)
  if frame and frame:GetName() ~= FRAME_THAT_OPENED_BAGS then
    if forceUpdate then ContainerFrame_UpdateAll() end
    return false
  end
  FRAME_THAT_OPENED_BAGS = nil
  local closed = CloseBackpack()
  for i = 1, NUM_TOTAL_BAG_FRAMES do closed = CloseBag(i) or closed end
  closed = CloseBag(KEYRING_CONTAINER) or closed
  if EventRegistry and EventRegistry.TriggerEvent then pcall(EventRegistry.TriggerEvent, EventRegistry, "ContainerFrame.CloseAllBags") end
  return closed
end
function ToggleAllBags()
  local open, total = 0, 1
  if IsBagOpen(0) then open = open + 1 CloseBackpack() end
  for i = 1, NUM_TOTAL_BAG_FRAMES do
    if not (combined and IsGenericHeldBag(i)) then
      if NumSlots(i) > 0 then total = total + 1 end
      if IsBagOpen(i) then CloseBag(i) open = open + 1 end
    end
  end
  if open < total then OpenAllBagsInternal() return end
  if EventRegistry and EventRegistry.TriggerEvent then pcall(EventRegistry.TriggerEvent, EventRegistry, "ContainerFrame.CloseAllBags") end
end

------------------------------------------------------------------------
-- Spellbook and talents: Forever's PlayerSpellsFrame (one frame, two "tabs" that act like the
-- classic separate windows). Opened through PlayerSpellsUtil (Blizzard's own file runs after this).
------------------------------------------------------------------------
local SPELLBOOK_W, SPELLBOOK_H, TALENTS_W, TALENTS_H = 577, 623, 1210, 640
local FrameTabs = { ClassSpecializations = 1, ClassTalents = 2, SpellBook = 3 }
PlayerSpellsFrame = Panel("PlayerSpellsFrame", SPELLBOOK_W, SPELLBOOK_H, S("SPELLBOOK", "Spellbook"), "Interface\\Icons\\INV_Misc_Book_09", "ButtonFrameTemplate",
  { area = "left", pushable = 0, whileDead = 1 })
local PSF = PlayerSpellsFrame
PSF.specTabID, PSF.talentTabID, PSF.spellBookTabID = 1, 2, 3
PSF.frameTabsToTabID = { [FrameTabs.ClassSpecializations] = 1, [FrameTabs.ClassTalents] = 2, [FrameTabs.SpellBook] = 3 }
PSF.tab = 3
PSF.SpecFrame = CreateFrame("Frame", nil, PSF); PSF.SpecFrame:SetAllPoints(); PSF.SpecFrame:Hide()

-- The spellbook: class spells in two columns, skill line tabs on the right edge (General, Arcane,
-- Fire, Frost), page buttons at the bottom. Light, made-up contents for the fake mage.
local SB = Ids(CreateFrame("Frame", nil, PSF))
PSF.SpellBookFrame = SB
SB:SetPoint("TOPLEFT", 4, -60); SB:SetPoint("BOTTOMRIGHT", -6, 26)
SB.categories = { Class = 1, General = 2, Pet = 3 }
SB.category = 1
local SPELLS = {
  { "Frostbolt", "Rank 11", "Interface\\Icons\\Spell_Frost_FrostBolt02" }, { "Fireball", "Rank 12", "Interface\\Icons\\Spell_Fire_FlameBolt" },
  { "Arcane Missiles", "Rank 8", "Interface\\Icons\\Spell_Nature_StarFall" }, { "Frost Nova", "Rank 4", "Interface\\Icons\\Spell_Frost_FrostNova" },
  { "Blink", "", "Interface\\Icons\\Spell_Arcane_Blink" }, { "Polymorph", "Rank 4", "Interface\\Icons\\Spell_Nature_Polymorph" },
  { "Arcane Intellect", "Rank 5", "Interface\\Icons\\Spell_Holy_MagicalSentry" }, { "Ice Armor", "Rank 4", "Interface\\Icons\\Spell_Frost_FrostArmor02" },
  { "Blizzard", "Rank 6", "Interface\\Icons\\Spell_Frost_IceStorm" }, { "Counterspell", "", "Interface\\Icons\\Spell_Frost_IceShock" },
  { "Teleport: Undercity", "", "Interface\\Icons\\Spell_Arcane_TeleportUnderCity" }, { "Conjure Water", "Rank 7", "Interface\\Icons\\INV_Drink_18" },
}
SB.Buttons = {}
for i, s in ipairs(SPELLS) do
  local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
  local b = Ids(CreateFrame("Button", nil, SB))
  b:SetID(i)
  b:SetSize(37, 37)
  b:SetPoint("TOPLEFT", SB, "TOPLEFT", 40 + col * 250, -40 - row * 80)
  b.Icon = Tex(b, "ARTWORK", s[3], nil, nil); b.Icon:SetAllPoints()
  b.Name = Text(b, "GameFontNormal", s[1], "TOPLEFT", b, "TOPRIGHT", 10, -4)
  b.SubName = Text(b, "SystemFont_Shadow_Small", s[2], "TOPLEFT", b.Name, "BOTTOMLEFT", 0, -4)
  b.SubName:SetTextColor(0.75, 0.75, 0.75)
  b:SetScript("OnClick", function() end)
  SB.Buttons[i] = b
end
SB.PagedSpellsFrame = SB
SB.PageText = Text(SB, "GameFontNormal", (S("PAGE_NUMBER", "Page %d")):format(1), "BOTTOM", 0, 22)
SB.NextPageButton = CreateFrame("Button", nil, SB, "UIPanelButtonTemplate"); SB.NextPageButton:SetSize(70, 22); SB.NextPageButton:SetPoint("BOTTOMRIGHT", -16, 16); SB.NextPageButton:SetText(S("NEXT", "Next")); SB.NextPageButton:Disable()
SB.PrevPageButton = CreateFrame("Button", nil, SB, "UIPanelButtonTemplate"); SB.PrevPageButton:SetSize(70, 22); SB.PrevPageButton:SetPoint("BOTTOMLEFT", 16, 16); SB.PrevPageButton:SetText(S("PREV", "Prev")); SB.PrevPageButton:Disable()
SB.SkillLineTabs = {}
for i, t in ipairs({ { "General", "Interface\\Icons\\INV_Misc_Book_09" }, { "Arcane", "Interface\\Icons\\Spell_Holy_MagicalSentry" },
  { "Fire", "Interface\\Icons\\Spell_Fire_FireBolt02" }, { "Frost", "Interface\\Icons\\Spell_Frost_FrostBolt02" } }) do
  local tab = Ids(CreateFrame("CheckButton", nil, PSF))
  tab:SetID(i)
  tab:SetSize(32, 32)
  tab:SetPoint("TOPLEFT", PSF, "TOPRIGHT", 0, -48 - (i - 1) * 50)
  tab.Bg = Tex(tab, "BACKGROUND", "spellbook-skilllinetab", 40, 58, "TOPLEFT", -3, 11)
  tab.Icon = Tex(tab, "ARTWORK", t[2], nil, nil); tab.Icon:SetAllPoints()
  tab.tooltip = t[1]
  tab:SetChecked(i == 2)
  tab:SetScript("OnClick", function(self) for _, x in ipairs(SB.SkillLineTabs) do x:SetChecked(x == self) end end)
  SB.SkillLineTabs[i] = tab
end
function SB:TrySetCategory(c) self.category = c or self.category return true end
function SB:IsCategoryActive(c) return self.category == c end
function SB:GoToSpell() return nil end

-- Talents: three trees side by side (Arcane, Fire, Frost) with a few made-up talents.
local TF = CreateFrame("Frame", nil, PSF)
PSF.TalentsFrame = TF
TF:SetPoint("TOPLEFT", 4, -60); TF:SetPoint("BOTTOMRIGHT", -6, 26)
TF:Hide()
TF.Trees = {}
local TREES = {
  { "Arcane", "talents-background-mage-arcane", { "Spell_Holy_DispelMagic", "Spell_Holy_Devotion", "Spell_Nature_AstralRecal", "Spell_Shadow_DetectLesserInvisibility", "Spell_Nature_EnchantArmor", "Spell_Arcane_ArcanePotency" } },
  { "Fire", "talents-background-mage-fire", { "Spell_Fire_FlameBolt", "Spell_Fire_MeteorStorm", "Spell_Fire_Fireball", "Spell_Fire_FlameShock", "Spell_Fire_SoulBurn", "Spell_Fire_Fireball02" } },
  { "Frost", "talents-background-mage-frost", { "Spell_Frost_FrostWard", "Spell_Frost_FrostBolt02", "Spell_Frost_IceShard", "Spell_Frost_Wisp", "Spell_Frost_FrostArmor", "Spell_Frost_ColdHearted" } },
}
for i, t in ipairs(TREES) do
  local tree = CreateFrame("Frame", nil, TF)
  tree:SetSize(390, 520)
  tree:SetPoint("TOPLEFT", TF, "TOPLEFT", 8 + (i - 1) * 398, -8)
  tree.Bg = Tex(tree, "BACKGROUND", t[2], nil, nil); tree.Bg:SetAllPoints()
  tree.Header = Text(tree, "GameFontNormalLarge", t[1] .. " (0)", "TOP", 0, -12)
  tree.Buttons = {}
  for j, icon in ipairs(t[3]) do
    local col, row = (j - 1) % 3, math.floor((j - 1) / 3)
    local b = CreateFrame("Button", nil, tree)
    b:SetSize(40, 40)
    b:SetPoint("TOP", tree, "TOP", (col - 1) * 90, -60 - row * 80)
    b.Icon = Tex(b, "ARTWORK", "Interface\\Icons\\" .. icon, nil, nil); b.Icon:SetAllPoints(); b.Icon:SetDesaturated(true)
    b.Border = Tex(b, "OVERLAY", "talents-node-square-gray", 52, 52, "CENTER")
    b.Rank = Text(b, "NumberFontNormal", "0/5", "BOTTOMRIGHT", 8, -8)
    b:SetScript("OnClick", function() end)
    tree.Buttons[j] = b
  end
  TF.Trees[i] = tree
end
TF.PointsText = Text(TF, "GameFontNormal", (S("TALENT_POINTS", "Talents")) .. ": 51", "BOTTOMLEFT", 16, 10)
TF.ApplyButton = CreateFrame("Button", nil, TF, "UIPanelButtonTemplate"); TF.ApplyButton:SetSize(120, 22); TF.ApplyButton:SetPoint("BOTTOMRIGHT", -16, 6); TF.ApplyButton:SetText(S("APPLY", "Apply")); TF.ApplyButton:Disable()

function PSF:GetTab() return self.tab end
function PSF:SetTab(tabID)
  self.tab = tabID
  local book = tabID == self.spellBookTabID
  SB:SetShown(book); TF:SetShown(tabID == self.talentTabID); self.SpecFrame:SetShown(tabID == self.specTabID)
  for _, t in ipairs(SB.SkillLineTabs) do t:SetShown(book) end
  self:SetSize(book and SPELLBOOK_W or TALENTS_W, book and SPELLBOOK_H or TALENTS_H)
  self:SetTitle(book and S("SPELLBOOK", "Spellbook") or S("TALENTS", "Talents"))
  if book then self:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Book_09") else self:SetPortraitToClassIcon(select(2, UnitClass("player")) or "MAGE") end
  if self:IsShown() then UpdateUIPanelPositions() end
end
function PSF:IsTabAvailable(tabID) return tabID == self.talentTabID or tabID == self.spellBookTabID end
function PSF:TrySetTab(frameTab)
  local id = self.frameTabsToTabID[frameTab]
  if not (id and self:IsTabAvailable(id)) then return false end
  self:SetTab(id)
  return true
end
function PSF:IsFrameTabActive(frameTab) local id = self.frameTabsToTabID[frameTab] return id ~= nil and self.tab == id end
function PSF:IsInspecting() return false end
function PSF:ClearInspectUnit() end
function PSF:SetInspectUnit() end
function PSF:SetInspectString() end
function PSF:ShouldOpenToSpecTab() return false end
function PSF:SetMinimizedOnNextShow() end
function PSF:GetClassID() return select(3, UnitClass("player")) or 8 end
PSF:SetTab(PSF.spellBookTabID)
function PlayerSpellsFrame_LoadUI() end
-- Forever has no ToggleSpellBook / ToggleTalentFrame: PlayerSpellsUtil and TogglePlayerSpellsFrame.

------------------------------------------------------------------------
-- The world map with the quest log beside it (WorldMapFrame, QuestMapFrame).
------------------------------------------------------------------------
local MAP_W, MAP_H, LOG_W = 702, 534, 333
WorldMapFrame = Panel("WorldMapFrame", MAP_W + LOG_W, MAP_H, S("WORLD_MAP", "Map"), "Interface\\Icons\\INV_Misc_Map_01", "PortraitFrameTemplateMinimizable",
  { area = "left", pushable = 0, xoffset = 0, yoffset = 0, whileDead = 1, minYOffset = 0, maximizePoint = "TOP", allowOtherPanels = 1 })
local WM = WorldMapFrame
WM.BorderFrame = WM
WM.isMaximized = false
WM.mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or 1458
WM.ScrollContainer = CreateFrame("ScrollFrame", "WorldMapFrameScrollContainer", WM)
WM.ScrollContainer:SetPoint("TOPLEFT", WM, "TOPLEFT", 3, -63)
WM.ScrollContainer:SetSize(MAP_W - 6, MAP_H - 66)
WM.ScrollContainer.Child = CreateFrame("Frame", nil, WM.ScrollContainer)
WM.ScrollContainer.Child:SetAllPoints()
WM.ScrollContainer:SetScrollChild(WM.ScrollContainer.Child)
-- The zone map: Tirisfal Glades' classic tiles (4 x 3), stretched over the map area.
do
  local canvas = WM.ScrollContainer.Child
  local tw, th = (MAP_W - 6) / 4, (MAP_H - 66) / 3
  canvas.Tiles = {}
  for i = 1, 12 do
    local c, r = (i - 1) % 4, math.floor((i - 1) / 4)
    local t = Tex(canvas, "BACKGROUND", "Interface\\WorldMap\\Tirisfal\\Tirisfal" .. i, tw, th * 1.0, "TOPLEFT", canvas, "TOPLEFT", c * tw, -r * th)
    canvas.Tiles[i] = t
  end
  canvas.Player = Tex(canvas, "OVERLAY", "Interface\\WorldMap\\WorldMapArrow", 24, 24, "CENTER", canvas, "TOPLEFT", (MAP_W - 6) * 0.62, -(MAP_H - 66) * 0.66)
end
WM.NavBar = CreateFrame("Frame", "WorldMapFrameNavBar", WM)
WM.NavBar:SetPoint("TOPLEFT", WM, "TOPLEFT", 64, -30); WM.NavBar:SetSize(MAP_W - 120, 30)
WM.NavBar.Home = Text(WM.NavBar, "GameFontHighlight", S("WORLD", "World") .. "  >  Eastern Kingdoms  >  Tirisfal Glades", "LEFT", 4, 0)
WM.dataProviders, WM.callbacks = {}, {}
function WM:IsMaximized() return self.isMaximized == true end
function WM:IsMinimized() return self.isMaximized == false end
function WM:Minimize() self.isMaximized = false end
function WM:Maximize() self.isMaximized = true end
function WM:GetMapID() return self.mapID end
function WM:SetMapID(id) self.mapID = id if self.TriggerEvent then self:TriggerEvent("MapCanvas.MapChanged", id) end end
function WM:GetCanvas() return self.ScrollContainer.Child end
function WM:GetCanvasContainer() return self.ScrollContainer end
function WM:AddDataProvider(p) self.dataProviders[p] = true if p.OnAdded then pcall(p.OnAdded, p, self) end end
function WM:RemoveDataProvider(p) self.dataProviders[p] = nil if p.OnRemoved then pcall(p.OnRemoved, p, self) end end
function WM:RefreshAllDataProviders() for p in pairs(self.dataProviders) do if p.RefreshAllData then pcall(p.RefreshAllData, p) end end end
function WM:AddOverlayFrame() end
function WM:RegisterCallback(event, fn, owner) self.callbacks[event] = self.callbacks[event] or {} self.callbacks[event][owner or fn] = { fn, owner } end
function WM:UnregisterCallback(event, owner) if self.callbacks[event] then self.callbacks[event][owner] = nil end end
function WM:TriggerEvent(event, ...) for _, c in pairs(self.callbacks[event] or {}) do if c[2] ~= nil then pcall(c[1], c[2], ...) else pcall(c[1], event, ...) end end end
-- Pin pools by template, as MapCanvasMixin keeps them (HereBeDragons puts its own pool here).
WM.pinPools = {}
function WM:EnumeratePinsByTemplate(template)
  local pool = self.pinPools[template]
  if pool and pool.EnumerateActive then return pool:EnumerateActive() end
  return function() end
end
function WM:RemoveAllPinsByTemplate(template)
  local pool = self.pinPools[template]
  if pool and pool.ReleaseAll then pool:ReleaseAll() end
end
function WM:AcquirePin(template, ...)
  local pool = self.pinPools[template]
  if pool and pool.Acquire then
    local pin = pool:Acquire()
    pin.pinTemplate, pin.owningMap = template, self
    if pin.OnAcquired then pin:OnAcquired(...) end
    pin:Show()
    return pin
  end
  local pin = CreateFrame("Button", nil, self.ScrollContainer.Child)
  pin:SetSize(16, 16)
  pin.SetPosition = function(p, x, y) p:ClearAllPoints() p:SetPoint("CENTER", self.ScrollContainer.Child, "TOPLEFT", x * (MAP_W - 6), -y * (MAP_H - 66)) end
  return pin
end
WM.ScrollContainer.GetNormalizedCursorPosition = function() return 0.5, 0.5 end

-- The quest log on the map's right side.
QuestMapFrame = CreateFrame("Frame", "QuestMapFrame", WM)
QuestMapFrame:SetPoint("TOPLEFT", WM, "TOPLEFT", MAP_W, -60); QuestMapFrame:SetPoint("BOTTOMRIGHT", WM, "BOTTOMRIGHT", -6, 4)
QuestMapFrame.Background = Tex(QuestMapFrame, "BACKGROUND", "questlogbackground", nil, nil); QuestMapFrame.Background:SetAllPoints()
QuestMapFrame.QuestsFrame = CreateFrame("ScrollFrame", "QuestScrollFrame", QuestMapFrame)
QuestMapFrame.QuestsFrame:SetPoint("TOPLEFT", 4, -4); QuestMapFrame.QuestsFrame:SetPoint("BOTTOMRIGHT", -4, 30)
QuestScrollFrame.Contents = CreateFrame("Frame", nil, QuestScrollFrame)
QuestScrollFrame.Contents:SetSize(LOG_W - 20, 400)
QuestScrollFrame:SetScrollChild(QuestScrollFrame.Contents)
QuestMapFrame.QuestsFrame.Title = Text(QuestScrollFrame.Contents, "GameFontNormalLarge", S("QUEST_LOG", "Quest Log"), "TOP", 0, -8)
QuestMapFrame.QuestsFrame.Empty = Text(QuestScrollFrame.Contents, "GameFontHighlight", nil, "TOP", 0, -40)
QuestMapFrame.QuestCountFrame = Text(QuestMapFrame, "GameFontNormalSmall", nil, "BOTTOM", 0, 10)
QuestMapFrame.DetailsFrame = CreateFrame("Frame", "QuestMapDetailsFrame", QuestMapFrame); QuestMapFrame.DetailsFrame:SetAllPoints(); QuestMapFrame.DetailsFrame:Hide()
QuestMapFrame.questRows = {}
-- What C_QuestLog says (the fake character has no quests unless a test gives it some).
function QuestMapFrame_UpdateAll()
  local QL = C_QuestLog
  local n = QL and QL.GetNumQuestLogEntries and QL.GetNumQuestLogEntries() or 0
  local rows = QuestMapFrame.questRows
  for _, r in ipairs(rows) do r:Hide() end
  local y, count = -36, 0
  for i = 1, n do
    local info = QL.GetInfo and QL.GetInfo(i)
    if info and info.title then
      local r = rows[i] or Text(QuestScrollFrame.Contents, info.isHeader and "GameFontNormal" or "GameFontHighlight", nil, "TOPLEFT", 12, y)
      rows[i] = r
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", info.isHeader and 8 or 20, y)
      r:SetText(info.title); r:Show()
      y = y - 18
      if not info.isHeader then count = count + 1 end
    end
  end
  QuestMapFrame.QuestsFrame.Empty:SetText(count == 0 and "You have no quests." or "")
  QuestMapFrame.QuestCountFrame:SetText(("Quests: %d/%d"):format(count, MAX_QUESTS or 25))
end
function QuestMapFrame_Open() QuestMapFrame:Show() QuestMapFrame_UpdateAll() end
function QuestMapFrame_Close() QuestMapFrame:Hide() end
function QuestMapFrame_IsQuestLogOpen() return QuestMapFrame:IsVisible() end
WM.QuestLog = QuestMapFrame
local function MapShow(withLog)
  QuestMapFrame:SetShown(withLog)
  WM:SetWidth(withLog and MAP_W + LOG_W or MAP_W)
  ShowUIPanel(WM)
  if withLog then QuestMapFrame_UpdateAll() end
  UpdateUIPanelPositions()
end
function WM:HandleUserActionToggleSelf() if self:IsShown() then HideUIPanel(self) else MapShow(true) end end
function WM:HandleUserActionToggleQuestLog() if self:IsShown() and QuestMapFrame:IsShown() then HideUIPanel(self) else MapShow(true) end end
function WM:HandleUserActionOpenQuestLog(mapID) MapShow(true) if mapID then self:SetMapID(mapID) end end
function WM:HandleUserActionOpenSelf(mapID) if not self:IsShown() then MapShow(true) end if mapID then self:SetMapID(mapID) end end
function WM:HandleUserActionToggleSidePanel() MapShow(not QuestMapFrame:IsShown()) end
function WM:OnQuestLogOpen() end
function ToggleWorldMap() WM:HandleUserActionToggleSelf() end
function ToggleQuestLog() WM:HandleUserActionToggleQuestLog() end
function OpenWorldMap(mapID) WM:HandleUserActionOpenSelf(mapID) end
function OpenQuestLog(mapID) WM:HandleUserActionOpenQuestLog(mapID) end

------------------------------------------------------------------------
-- Social: FriendsFrame with Forever's tabs (Friends, Raid, Quick Join).
------------------------------------------------------------------------
FRIEND_TAB_COUNT, FRIEND_TAB_FRIENDS, FRIEND_TAB_RAID, FRIEND_TAB_QUICK_JOIN = 3, 1, 2, 3
FriendsFrame = Panel("FriendsFrame", 338, 424, S("FRIENDS_LIST", "Friends List"), "Interface\\FriendsFrame\\Battlenet-Portrait", "ButtonFrameTemplate",
  { area = "left", pushable = 0, whileDead = 1 })
local FF = FriendsFrame
FF.FriendsTabHeader = CreateFrame("Frame", "FriendsTabHeader", FF)
FriendsTabHeader:SetPoint("TOPLEFT", 4, -24); FriendsTabHeader:SetPoint("TOPRIGHT", -6, -24); FriendsTabHeader:SetHeight(34)
FriendsTabHeader.Status = Text(FriendsTabHeader, "GameFontHighlightSmall", UnitName("player"), "LEFT", 60, 0)
FF.FriendsListFrame = CreateFrame("Frame", "FriendsListFrame", FF)
FriendsListFrame:SetPoint("TOPLEFT", 4, -60); FriendsListFrame:SetPoint("BOTTOMRIGHT", -6, 26)
FriendsListFrame.ScrollBox = CreateFrame("Frame", nil, FriendsListFrame); FriendsListFrame.ScrollBox:SetAllPoints()
FriendsListFrame.Empty = Text(FriendsListFrame, "GameFontDisable", nil, "TOP", 0, -40)
FF.RaidFrame = CreateFrame("Frame", "RaidFrame", FF)
RaidFrame:SetPoint("TOPLEFT", 4, -60); RaidFrame:SetPoint("BOTTOMRIGHT", -6, 26); RaidFrame:Hide()
RaidFrame.Text = Text(RaidFrame, "GameFontHighlight", "You are not in a raid group.", "TOP", 0, -40)
FF.QuickJoinFrame = CreateFrame("Frame", "QuickJoinFrame", FF)
QuickJoinFrame:SetPoint("TOPLEFT", 4, -60); QuickJoinFrame:SetPoint("BOTTOMRIGHT", -6, 26); QuickJoinFrame:Hide()
QuickJoinFrame.Text = Text(QuickJoinFrame, "GameFontHighlight", "No groups available.", "TOP", 0, -40)
FriendsFrameAddFriendButton = CreateFrame("Button", "FriendsFrameAddFriendButton", FriendsListFrame, "UIPanelButtonTemplate")
FriendsFrameAddFriendButton:SetSize(131, 21); FriendsFrameAddFriendButton:SetPoint("BOTTOMLEFT", FF, "BOTTOMLEFT", 4, 4)
FriendsFrameAddFriendButton:SetText(S("ADD_FRIEND", "Add Friend"))
FriendsFrameSendMessageButton = CreateFrame("Button", "FriendsFrameSendMessageButton", FriendsListFrame, "UIPanelButtonTemplate")
FriendsFrameSendMessageButton:SetSize(131, 21); FriendsFrameSendMessageButton:SetPoint("BOTTOMRIGHT", FF, "BOTTOMRIGHT", -6, 4)
FriendsFrameSendMessageButton:SetText(S("SEND_MESSAGE", "Send Message"))
local PAGES = { FriendsListFrame, RaidFrame, QuickJoinFrame }
function FriendsFrame_Update()
  local tab = PanelTemplates_GetSelectedTab(FF) or FRIEND_TAB_FRIENDS
  for i, p in ipairs(PAGES) do p:SetShown(i == tab) end
  FriendsTabHeader:SetShown(tab == FRIEND_TAB_FRIENDS)
  FF:SetTitle(tab == FRIEND_TAB_FRIENDS and S("FRIENDS_LIST", "Friends List") or tab == FRIEND_TAB_RAID and S("RAID", "Raid") or S("QUICK_JOIN", "Quick Join"))
  if tab == FRIEND_TAB_FRIENDS then
    local n = (C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetNumFriends() or 0) + ((BNGetNumFriends and BNGetNumFriends()) or 0)
    FriendsListFrame.Empty:SetText(n == 0 and "You have no friends on your list." or "")
  end
end
for i, label in ipairs({ S("FRIENDS", "Friends"), S("RAID", "Raid"), S("QUICK_JOIN", "Quick Join") }) do
  Tab(FF, i, label, function(id) PanelTemplates_SetTab(FF, id) FriendsFrame_Update() end)
end
PanelTemplates_SetNumTabs(FF, FRIEND_TAB_COUNT)
PanelTemplates_SetTab(FF, FRIEND_TAB_FRIENDS)
FF:HookScript("OnShow", FriendsFrame_Update)
function ToggleFriendsFrame(tab)
  if not tab then
    if FF:IsShown() then HideUIPanel(FF) else ShowUIPanel(FF) end
  elseif tab == PanelTemplates_GetSelectedTab(FF) and FF:IsShown() then
    HideUIPanel(FF)
  else
    PanelTemplates_SetTab(FF, tab)
    if FF:IsShown() then FriendsFrame_Update() else ShowUIPanel(FF) end
  end
end
function FriendsFrame_ShowSubFrame() FriendsFrame_Update() end

------------------------------------------------------------------------
-- The game menu (Escape): GameMenuFrame, buttons from InitButtons/AddButton like Forever's, so
-- addons that hook InitButtons to add their own button work.
------------------------------------------------------------------------
GameMenuFrame = Ids(CreateFrame("Frame", "GameMenuFrame", UIParent, "BackdropTemplate"))
local GM = GameMenuFrame
GM._blizz = true
GM:SetSize(240, 300); GM:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
GM:SetFrameStrata("DIALOG"); GM:SetToplevel(true)
GM:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
  tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
GM:Hide()
UIPanelWindows["GameMenuFrame"] = { area = "center", pushable = 0, whileDead = 1, centerFrameSkipAnchoring = true }
GM.Header = CreateFrame("Frame", nil, GM)
GM.Header:SetSize(180, 32); GM.Header:SetPoint("TOP", 0, 12)
GM.Header.Bg = Tex(GM.Header, "ARTWORK", "Interface\\DialogFrame\\UI-DialogBox-Header", 256, 64, "TOP", 0, 12)
GM.Header.Text = Text(GM.Header, "GameFontNormal", S("MAINMENU_BUTTON", "Game Menu"), "TOP", 0, -2)
GM.buttons, GM.buttonPool = {}, {}
function GM:Reset()
  for _, b in ipairs(self.buttons) do b:Hide() self.buttonPool[#self.buttonPool + 1] = b end
  self.buttons, self.sectionSpacing, self.nextLayoutIndex, self.buttonCount = {}, nil, 1, 0
end
function GM:Layout()
  local y = -26
  for _, b in ipairs(self.buttons) do
    y = y - (b.topPadding or 0)
    b:ClearAllPoints(); b:SetPoint("TOP", self, "TOP", 0, y)
    y = y - 26
  end
  self:SetHeight(-y + 18)
end
function GM:MarkDirty() self:Layout() end
function GM:AddButton(text, callback, isDisabled)
  local b = table.remove(self.buttonPool) or CreateFrame("Button", nil, self, "UIPanelButtonTemplate")
  b:SetSize(200, 24)
  b.layoutIndex = self.nextLayoutIndex; self.nextLayoutIndex = self.nextLayoutIndex + 1
  b.topPadding = self.sectionSpacing; self.sectionSpacing = nil
  b:SetText(text)
  b:SetScript("OnClick", callback)
  b:SetEnabled(not isDisabled)
  b:Show()
  self.buttons[#self.buttons + 1] = b
  self.buttonCount = self.buttonCount + 1
  self:MarkDirty()
  return b
end
function GM:AddSection(spacing) self.sectionSpacing = spacing or 20 end
function GM:AddCloseButton(text, spacing) self:AddSection(spacing) return self:AddButton(text or S("RETURN_TO_GAME", "Return to Game"), function() HideUIPanel(self) end) end
function GM:CloseMenu() HideUIPanel(self) end
function GM:GetLogoutText() return S("LOGOUT", "Logout") end
local function Say(what) return function() CHAT[#CHAT + 1] = "[Game menu] " .. what end end
function GM:InitButtons()
  self:Reset()
  local function After(fn) return function() HideUIPanel(self) fn() end end
  self:AddButton(S("GAMEMENU_OPTIONS", "Options"), After(function() if SettingsPanel then SettingsPanel:Open() end end))
  self:AddButton(S("BLIZZARD_STORE", "Shop"), After(Say("Shop")), true)
  self:AddSection()
  self:AddButton(S("GAMEMENU_NEW_BUTTON", "What's New"), After(Say("What's New")))
  self:AddButton(S("HUD_EDIT_MODE_MENU", "Edit Mode"), After(Say("Edit Mode")))
  self:AddButton(S("GAMEMENU_SUPPORT", "Support"), After(Say("Support")))
  self:AddButton(S("MACROS", "Macros"), After(Say("Macros")))
  self:AddButton(S("ADDONS", "AddOns"), After(function() if AddonList then AddonList:Show() end end))
  self:AddSection()
  self:AddButton(self:GetLogoutText(), After(Say("Logout (the fake game stays logged in)")))
  self:AddButton(S("EXIT_GAME", "Exit Game"), After(Say("Exit Game (the fake game keeps running)")))
  self:AddCloseButton()
end
GM:SetScript("OnShow", function(self)
  self:InitButtons()
  self:Layout()
  if EventRegistry and EventRegistry.TriggerEvent then pcall(EventRegistry.TriggerEvent, EventRegistry, "GameMenuFrame.Shown") end
end)
function GameMenuFrame_IsShown() return GM:IsShown() end
function GameMenuFrame_Show() ShowUIPanel(GM) end
function GameMenuFrame_EscapePressed()
  if not GM:IsShown() then return false end
  HideUIPanel(GM)
  return true
end

-- Escape, like Forever's ToggleGameMenu (Blizzard_GameMenuEsc runs first): drop-down menus close,
-- then the game menu if it's open, then every open window and bag (CloseAllWindows); when nothing
-- was open, the game menu opens.
if RegisterGameMenuEscHandler and GameMenuEscPriority then
  RegisterGameMenuEscHandler(GameMenuEscPriority.Menu, function()
    local found = false
    for _, n in ipairs(UIMenus or { "DropDownList1", "DropDownList2" }) do
      local m = rawget(_G, n)
      if m and m.IsShown and m:IsShown() then m:Hide() found = true end
    end
    return found
  end)
  RegisterGameMenuEscHandler(GameMenuEscPriority.Framework, GameMenuFrame_EscapePressed)
  RegisterGameMenuEscHandler(GameMenuEscPriority.AddOnPost, CloseAllWindows)
else
  function ToggleGameMenu()
    if GameMenuFrame_EscapePressed() or CloseAllWindows() then return end
    GameMenuFrame_Show()
  end
end

-- SettingsPanel (settings-panel.lua) is a center panel that keeps its own spot, like in game.
UIPanelWindows["SettingsPanel"] = UIPanelWindows["SettingsPanel"] or { area = "center", pushable = 0, whileDead = 1, centerFrameSkipAnchoring = true }
if SettingsPanel then
  SettingsPanel.Open = function(self) ShowUIPanel(self) end
  SettingsPanel:HookScript("OnHide", function(self) Unslot(self) end)
end

------------------------------------------------------------------------
-- The sidebar's buttons (POST /event): names that aren't game events run an action instead.
-- game-windows.lua and others can add to MOCK_ACTIONS.
------------------------------------------------------------------------
MOCK_ACTIONS = MOCK_ACTIONS or {}
MOCK_ACTIONS["toggle-bags"] = function() ToggleAllBags() end
MOCK_ACTIONS["toggle-spellbook"] = function() PlayerSpellsUtil.ToggleSpellBookFrame() end
MOCK_ACTIONS["toggle-talents"] = function() PlayerSpellsUtil.ToggleClassTalentFrame() end
MOCK_ACTIONS["toggle-questlog"] = function() ToggleQuestLog() end
MOCK_ACTIONS["toggle-map"] = function() ToggleWorldMap() end
MOCK_ACTIONS["toggle-social"] = function() ToggleFriendsFrame() end
MOCK_ACTIONS["toggle-gamemenu"] = function() ToggleGameMenu() end
if fire and not rawget(_G, "MOCK_ACTIONS_WRAPPED") then
  MOCK_ACTIONS_WRAPPED = true
  local fire0 = fire
  function fire(ev, ...)
    local action = MOCK_ACTIONS[ev]
    if action then return action(...) end
    return fire0(ev, ...)
  end
end
