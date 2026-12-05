-- Addon Mockery Forever: the game's Settings window (Options > AddOns), small.
-- Blizzard's own Settings code (Blizzard_Settings_Shared: Settings.*, categories, settings,
-- layouts, SettingsInbound) runs on top of this; this file stands in for SettingsPanel, the big
-- XML window those call into. Categories, settings and layouts are kept the way the real panel
-- keeps them, so Settings.GetCategory / GetSetting / GetValue answer like in game, and
-- Settings.OpenToCategory shows the window with the category's canvas frame inside it.

local panel = CreateFrame("Frame", "SettingsPanel", UIParent)
panel:SetSize(920, 724)
panel:SetPoint("CENTER")
panel:SetFrameStrata("HIGH")
panel:Hide()
panel.settings, panel.categoryLayouts, panel.modified = {}, {}, {}
local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOP", 0, -6)
title:SetText(SETTINGS_TITLE or "Options")
panel.NineSlice = { Text = title }

-- The category list (SettingsCategoryListMixin's part the API reaches): a frame, panel.CategoryList,
-- like in game (addons hook its OnShow).
local list = CreateFrame("Frame", nil, panel)
list:SetPoint("TOPLEFT", 18, -60); list:SetPoint("BOTTOMLEFT", 18, 40); list:SetWidth(200)
list.all, list.groups = {}, {}
panel.CategoryList = list
function list:GetAllCategories() return self.all end
function list:GetOrCreateGroup(text, order)
  for _, g in ipairs(self.groups) do if g.text == text then return g end end
  local g = { text = text, order = order or #self.groups + 1, categories = {} }
  table.insert(self.groups, g)
  return g
end
function list:GetCategory(id)
  for _, c in ipairs(self.all) do
    if c:GetID() == id or c:GetName() == id then return c end
    for _, s in ipairs(c:GetSubcategories() or {}) do
      if s:GetID() == id or s:GetName() == id then return s end
    end
  end
end
function list:AddCategory(category, groupText, addon)
  if addon then category:SetCategorySet(Settings.CategorySet.AddOns)
  else category:SetCategorySet(Settings.CategorySet.Game) end
  table.insert(self.all, category)
  if groupText then table.insert(self:GetOrCreateGroup(groupText).categories, category) end
end
function list:SetCategorySet() end
function list:RegisterCallback() end
function panel:GetCategoryList() return list end

function panel:GetAllCategories() return list:GetAllCategories() end
function panel:RegisterCategory(category, group, addon) list:AddCategory(category, group, addon) end
function panel:GetCategory(name) return list:GetCategory(name) end
function panel:GetOrCreateGroup(group, order) return list:GetOrCreateGroup(group, order) end
function panel:AssignLayoutToCategory(category, layout) self.categoryLayouts[category] = layout end
function panel:GetLayout(category) return self.categoryLayouts[category] end
function panel:RegisterInitializer(category, initializer)
  local layout = self.categoryLayouts[category]
  if layout and layout.AddInitializer then layout:AddInitializer(initializer) end
end
local reserved = {}
function panel:RegisterSetting(category, setting)
  local variable = setting:GetVariable()
  if reserved[variable] then error(string.format("Setting variable '%s' was previously registered.", variable)) end
  reserved[variable] = true
  self.settings[setting] = category
  if SettingsInbound and SettingsInbound.RegisterOnSettingValueChanged then SettingsInbound.RegisterOnSettingValueChanged(variable) end
end
function panel:GetSetting(variable)
  for setting in pairs(self.settings) do
    if setting:GetVariable() == variable then return setting end
  end
end
function panel:OnSettingValueChanged() end
function panel:RepairDisplay() end
function panel:SetCurrentLayout(layout) self.currentLayout = layout end
function panel:SetKeybindingsCategory(category) self.keybindingsCategory = category end
function panel:IsCommitInProgress() return false end
function panel:GetSettingsList() return { ScrollToElementByName = function() end, RepairDisplay = function() end } end

-- Opening a category: the window shows, and a canvas category's own frame fills its right side
-- like in game (the category list is the left 220 px).
function panel:SelectCategory(category)
  if not category then return end
  self.currentCategory = category
  if self.shownCanvas then self.shownCanvas:Hide() self.shownCanvas = nil end
  local layout = self.categoryLayouts[category]
  self.currentLayout = layout
  local frame = layout and layout.GetFrame and layout:GetFrame()
  if frame then
    frame:SetParent(self)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", self, "TOPLEFT", 236, -60)
    frame:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -20, 50)
    frame:Show()
    self.shownCanvas = frame
    local refresh = frame.OnRefresh or frame.refresh
    if type(refresh) == "function" then pcall(refresh, frame) end
  end
end
function panel:Open() self:Show() end
function panel:OpenToCategory(categoryID)
  self:Open()
  local category = list:GetCategory(categoryID)
  if category then
    if category.SetExpanded then category:SetExpanded(true) end
    self:SelectCategory(category)
  end
  return category ~= nil
end
local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -2, -2)
close:SetScript("OnClick", function() panel:Hide() end)

-- The game's UI panel manager (ShowUIPanel / HideUIPanel), as far as Settings needs it.
UIPanelWindows = UIPanelWindows or {}
function RegisterUIPanel(frame, attributes) if frame and frame.GetName then UIPanelWindows[frame:GetName() or ""] = attributes end end
ShowUIPanel = ShowUIPanel or function(frame) if frame then frame:Show() end end
HideUIPanel = HideUIPanel or function(frame) if frame then frame:Hide() end end

-- Settings.OpenToCategory goes through C_SettingsUtil.OpenSettingsPanel in game.
C_SettingsUtil = C_SettingsUtil or {}
C_SettingsUtil.OpenSettingsPanel = function(categoryID, scrollToElementName) return panel:OpenToCategory(categoryID, scrollToElementName) end
C_SettingsUtil.NotifySettingsLoaded = C_SettingsUtil.NotifySettingsLoaded or function() end

-- What SettingsInbound copies at load (the real ones live in Blizzard_SettingControls.lua, a
-- scroll list of setting rows the fake game doesn't draw).
if not SettingsListElementInitializer then
  SettingsListElementInitializer = {}
  function SettingsListElementInitializer:Init(template, data) self.template, self.data = template, data or {} end
  function SettingsListElementInitializer:GetTemplate() return self.template end
  function SettingsListElementInitializer:GetData() return self.data end
  function SettingsListElementInitializer:GetSetting() return self.data and self.data.setting end
  function SettingsListElementInitializer:AddSearchTags(...) self.searchTags = { ... } end
  function SettingsListElementInitializer:SetSearchIgnoredInLayout() end
  function SettingsListElementInitializer:AddShownPredicate(fn) end
  function SettingsListElementInitializer:AddModifyPredicate(fn) end
  function SettingsListElementInitializer:SetParentInitializer(p) self.parent = p end
end
SettingsListPanelInitializer = SettingsListPanelInitializer or setmetatable({}, { __index = SettingsListElementInitializer })
