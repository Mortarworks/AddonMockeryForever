-- Addon Mockery Forever: the game's own windows you walk up to an NPC for (bank, vendor, mailbox,
-- Auction House) and the character window, as stand-ins with Forever's real names, sizes and
-- parts (from Blizzard's Forever UI code: Blizzard_UIPanels_Game Camelot/Mainline, MailFrame,
-- Blizzard_AuctionHouseUI). The real UI panel manager (ShowUIPanel / HideUIPanel, loaded just
-- before this file) places them, and Blizzard's PlayerInteractionFrameManager opens them.
--
-- Opening one runs like the client: PLAYER_INTERACTION_MANAGER_FRAME_SHOW (the window shows, its
-- OnShow hooks run), then the old event (BANKFRAME_OPENED, MERCHANT_SHOW, MAIL_SHOW,
-- AUCTION_HOUSE_SHOW). Closing (its X, Escape, or walking away) hides it, then
-- PLAYER_INTERACTION_MANAGER_FRAME_HIDE and the CLOSED event. The page's buttons are toggles:
-- toggle-bank, toggle-vendor, toggle-mail, toggle-auction, toggle-character (MOCK_ACTIONS);
-- the old event names still work.
--
-- Fake contents: a bank tab with a few trade goods, a food and drink vendor, three letters (one
-- with items, one with gold). Moving things works: right-click a bank item (to your bags) or a
-- bag item at the bank (to the bank) or at a vendor (sold), buy from the vendor, take mail.

local function noop() end
-- A global string from the game (GlobalStrings), or the English text when it isn't one.
local function S(name, fallback) local v = rawget(_G, name) return type(v) == "string" and v or fallback end
-- "|4Day:Days;" picks the singular or plural by the number before it, like the game.
local function Plural(text, n) return (text:gsub("|4([^:]*):([^;]*);", function(one, many) return n == 1 and one or many end)) end

-- What these windows' frames need that the fake frames don't have (only on our own frames).
local CreateFrame0 = CreateFrame
local function CreateFrame(kind, name, parent, template)
  local f = CreateFrame0(kind, name, parent, template)
  f.SetID = function(self, id) rawset(self, "_id", id) end
  f.GetID = function(self) return rawget(self, "_id") or 0 end
  f.Raise, f.Lower = noop, noop
  f.LockHighlight, f.UnlockHighlight = noop, noop
  f.SetNormalFontObject, f.SetHighlightFontObject, f.SetDisabledFontObject = noop, noop, noop
  return f
end

UIPanelWindows = UIPanelWindows or {}
-- Bags open with the bank, vendor and mailbox in game; only when the fake game has bag windows.
local function Bags(open, frame)
  local fn = rawget(_G, open and "OpenAllBags" or "CloseAllBags")
  if type(fn) == "function" then pcall(fn, frame) end
end

------------------------------------------------------------------------
-- Items the fake windows hold (Classic items: id = name, icon, quality, sell price, stack)
------------------------------------------------------------------------
MOCK_ITEMS = MOCK_ITEMS or {}
local function Item(id, name, icon, fdid, quality, sell, stack, class, sub)
  MOCK_ITEMS[id] = { id = id, name = name, icon = "Interface\\Icons\\" .. icon, fdid = fdid, quality = quality or 1,
    sell = sell or 0, stack = stack or 20, class = class or 7, sub = sub or 0 }
end
-- Trade goods (bank, mail)
Item(2589, "Linen Cloth", "INV_Fabric_Linen_01", 132889, 1, 13, 20, 7, 5)
Item(2592, "Wool Cloth", "INV_Fabric_Wool_01", 132911, 1, 33, 20, 7, 5)
Item(4306, "Silk Cloth", "INV_Fabric_Silk_01", 132905, 1, 150, 20, 7, 5)
Item(2770, "Copper Ore", "INV_Ore_Copper_01", 134566, 1, 5, 20, 7, 7)
Item(2835, "Rough Stone", "INV_Stone_04", 135230, 1, 2, 20, 7, 7)
Item(2447, "Peacebloom", "INV_Misc_Flower_02", 133939, 1, 5, 20, 7, 9)
Item(765, "Silverleaf", "INV_Misc_Herb_10", 134190, 1, 5, 20, 7, 9)
Item(10940, "Strange Dust", "INV_Enchant_DustStrange", 132858, 1, 25, 20, 7, 12)
-- Food and drink (the vendor)
Item(159, "Refreshing Spring Water", "INV_Drink_07", 132794, 1, 1, 20, 0, 5)
Item(1179, "Ice Cold Milk", "INV_Drink_09", 132796, 1, 6, 20, 0, 5)
Item(1205, "Melon Juice", "INV_Drink_09", 132796, 1, 25, 20, 0, 5)
Item(1708, "Sweet Nectar", "INV_Drink_12", 132799, 1, 50, 20, 0, 5)
Item(1645, "Moonberry Juice", "INV_Drink_04", 132791, 1, 100, 20, 0, 5)
Item(8766, "Morning Glory Dew", "INV_Drink_02", 132789, 1, 200, 20, 0, 5)
Item(4540, "Tough Hunk of Bread", "INV_Misc_Food_11", 133964, 1, 1, 20, 0, 5)
Item(4541, "Freshly Baked Bread", "INV_Misc_Food_09", 133951, 1, 6, 20, 0, 5)
Item(4542, "Moist Cornbread", "INV_Misc_Food_09", 133951, 1, 25, 20, 0, 5)
Item(4544, "Mulgore Spice Bread", "INV_Misc_Food_09", 133951, 1, 50, 20, 0, 5)
Item(4601, "Soft Banana Bread", "INV_Misc_Food_08", 133950, 1, 100, 20, 0, 5)
Item(8950, "Homemade Cherry Pie", "INV_Misc_Food_10", 133952, 1, 200, 20, 0, 5)

-- Any other item ID an addon asks about is a real item in game, so it becomes a made-up one the
-- first time: "Item 10259", common, the question-mark icon, item level 1, Miscellaneous/Junk,
-- stack 1, no sell price. (Kept apart from MOCK_ITEMS, which holds the items the windows use.)
MOCK_MADEUP_ITEMS = MOCK_MADEUP_ITEMS or {}
function MockItemOf(id)
  id = tonumber(id)
  if not id or id <= 0 or id ~= math.floor(id) then return nil end
  local it = MOCK_ITEMS[id] or MOCK_MADEUP_ITEMS[id]
  if not it then
    it = { id = id, name = "Item " .. id, icon = "Interface\\Icons\\INV_Misc_QuestionMark", fdid = 134400, quality = 1,
      sell = 0, stack = 1, class = 15, sub = 0, madeUp = true }
    MOCK_MADEUP_ITEMS[id] = it
  end
  return it
end

local QUALITY_HEX = { [0] = "ff9d9d9d", [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee", [5] = "ffff8000" }
function MockItemLink(id)
  local it = MOCK_ITEMS[id] or MOCK_MADEUP_ITEMS[id]
  if not it then return nil end
  return "|c" .. QUALITY_HEX[it.quality] .. "|Hitem:" .. id .. "::::::::60:::::::::|h[" .. it.name .. "]|h|r"
end
local function IdOf(link) return link and tonumber(tostring(link):match("item:(%d+)")) end
local function Money(copper)
  copper = math.floor(copper or 0)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  -- like the game's money frames: parts that are zero are left out
  local out = {}
  if g > 0 then out[#out + 1] = g .. "|cffffd700g|r" end
  if s > 0 then out[#out + 1] = s .. "|cffc7c7cfs|r" end
  if c > 0 or #out == 0 then out[#out + 1] = c .. "|cffeda55fc|r" end
  return table.concat(out, " ")
end
MockMoneyText = Money

-- The item APIs answer for these items (others as before).
do
  local info, instant, icon, name, quality = C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.GetItemIconByID, C_Item.GetItemNameByID, C_Item.GetItemQualityByID
  -- an ID, an item link or item string, or the name of one of the fake game's own items
  local function Known(item)
    if type(item) == "number" or (type(item) == "string" and item:match("^%d+$")) then return MockItemOf(item) end
    local id = IdOf(item)
    if id then return MockItemOf(id) end
    if type(item) == "string" then for _, it in pairs(MOCK_ITEMS) do if it.name == item then return it end end end
  end
  local TYPES = { [0] = "Consumable", [7] = "Trade Goods", [15] = "Miscellaneous" }
  local SUBTYPES = { [15] = { [0] = "Junk" } }
  local function TypeOf(it) return TYPES[it.class] or "Trade Goods", SUBTYPES[it.class] and SUBTYPES[it.class][it.sub] or "" end
  C_Item.GetItemInfo = function(item, ...)
    local it = Known(item)
    if not it then return info(item, ...) end
    local t, st = TypeOf(it)
    return it.name, MockItemLink(it.id), it.quality, 1, 1, t, st, it.stack, "", it.fdid, it.sell, it.class, it.sub
  end
  C_Item.GetItemInfoInstant = function(item, ...)
    local it = Known(item)
    if not it then return instant(item, ...) end
    local t, st = TypeOf(it)
    return it.id, t, st, "", it.fdid, it.class, it.sub
  end
  C_Item.IsItemDataCachedByID = function(item) return Known(item) ~= nil end
  C_Item.IsItemDataCached = function(loc) return loc ~= nil end
  C_Item.GetDetailedItemLevelInfo = function(item) local it = Known(item) if it then return 1, nil, 1 end end
  C_Item.DoesItemExistByID = function(item) return Known(item) ~= nil end
  GetDetailedItemLevelInfo = C_Item.GetDetailedItemLevelInfo
  -- Item:CreateFromItemID: loads at once (every ID is an item here), so its callbacks fire.
  local function ItemObject(id)
    local o = { itemID = id }
    function o:GetItemID() return self.itemID end
    function o:IsItemEmpty() return Known(self.itemID) == nil end
    function o:IsItemDataCached() return not self:IsItemEmpty() end
    function o:GetItemName() local it = Known(self.itemID) return it and it.name end
    function o:GetItemLink() local it = Known(self.itemID) return it and MockItemLink(it.id) end
    function o:GetItemIcon() local it = Known(self.itemID) return it and it.fdid end
    function o:GetItemQuality() local it = Known(self.itemID) return it and it.quality end
    function o:GetCurrentItemLevel() return Known(self.itemID) and 1 or nil end
    function o:ContinueOnItemLoad(fn) if fn then fn() end end
    function o:ContinueWithCancelOnItemLoad(fn) if fn then fn() end return function() end end
    return o
  end
  Item = rawget(_G, "Item") or {}
  Item.CreateFromItemID = function(_, id) return ItemObject(id) end
  Item.CreateFromItemLink = function(_, link) return ItemObject(IdOf(link)) end
  -- An item in a bag slot (empty slot = an empty item), with its ItemLocation.
  Item.CreateFromBagAndSlot = function(_, bag, slot)
    local o = ItemObject(IdOf(BAGS[bag] and BAGS[bag][slot]))
    o.itemLocation = ItemLocation and ItemLocation.CreateFromBagAndSlot and ItemLocation:CreateFromBagAndSlot(bag, slot)
    function o:GetItemLocation() return self.itemLocation end
    function o:GetBagAndSlot() return bag, slot end
    return o
  end
  Item.CreateFromItemLocation = function(_, loc)
    if loc and loc.GetBagAndSlot then local b, s = loc:GetBagAndSlot() if b then return Item:CreateFromBagAndSlot(b, s) end end
    return ItemObject(nil)
  end
  C_Item.GetItemIconByID = function(item, ...) local it = Known(item) if it then return it.fdid end return icon(item, ...) end
  C_Item.GetItemNameByID = function(item, ...) local it = Known(item) if it then return it.name end return name(item, ...) end
  C_Item.GetItemQualityByID = function(item, ...) local it = Known(item) if it then return it.quality end return quality(item, ...) end
  GetItemInfo, GetItemInfoInstant = C_Item.GetItemInfo, C_Item.GetItemInfoInstant
  GetItemIcon = rawget(_G, "GetItemIcon") or C_Item.GetItemIconByID
end

-- Your money changes when you buy, sell or take mail gold.
MOCK_MONEY = MOCK_MONEY or (GetMoney and GetMoney()) or 1234567
GetMoney = function() return MOCK_MONEY end
local function AddMoney(n)
  MOCK_MONEY = math.max(0, MOCK_MONEY + n)
  fire("PLAYER_MONEY")
end

------------------------------------------------------------------------
-- Bags and the bank's container: stack counts, the bank tab (bag 6 = CharacterBankTab_1, 48
-- slots), moving items
------------------------------------------------------------------------
MOCK_BANK_TAB = 6 -- Enum.BagIndex.CharacterBankTab_1 on Forever
SIZES[MOCK_BANK_TAB] = SIZES[MOCK_BANK_TAB] or 48
BAGS[MOCK_BANK_TAB] = BAGS[MOCK_BANK_TAB] or {}
MOCK_COUNTS = MOCK_COUNTS or {}
local function Counts(b) MOCK_COUNTS[b] = MOCK_COUNTS[b] or {} return MOCK_COUNTS[b] end
local function Put(b, s, id, count)
  BAGS[b][s] = id and MockItemLink(id) or nil
  Counts(b)[s] = id and (count or 1) or nil
end
for s, it in ipairs({ { 2589, 20 }, { 2592, 14 }, { 2770, 8 }, { 2835, 5 }, { 2447, 12 }, { 765, 9 } }) do
  if not BAGS[MOCK_BANK_TAB][s] then Put(MOCK_BANK_TAB, s, it[1], it[2]) end
end
local function IsBank(b) return b ~= nil and b >= 6 and b <= 23 end
local function FreeSlot(bags)
  for _, b in ipairs(bags) do
    for s = 1, SIZES[b] or 0 do if BAGS[b] and not BAGS[b][s] then return b, s end end
  end
end
local PLAYER_BAGS = { 0, 1, 2, 3, 4 }
-- Put count of id in your bags (stacking first). Returns false when there's no room.
local function GiveItem(id, count)
  local it = MOCK_ITEMS[id]
  local left = count or 1
  for _, b in ipairs(PLAYER_BAGS) do
    for s = 1, SIZES[b] or 0 do
      if left > 0 and IdOf(BAGS[b][s]) == id and (Counts(b)[s] or 1) < (it and it.stack or 1) then
        local add = math.min(left, (it and it.stack or 1) - (Counts(b)[s] or 1))
        Counts(b)[s] = (Counts(b)[s] or 1) + add
        left = left - add
        fire("BAG_UPDATE", b)
      end
    end
  end
  while left > 0 do
    local b, s = FreeSlot(PLAYER_BAGS)
    if not b then return false end
    local n = math.min(left, it and it.stack or left)
    Put(b, s, id, n)
    left = left - n
    fire("BAG_UPDATE", b)
  end
  fire("BAG_UPDATE_DELAYED")
  return true
end
MockGiveItem = GiveItem
do
  local itemInfo = C_Container.GetContainerItemInfo
  C_Container.GetContainerItemInfo = function(b, s)
    local link = BAGS[b] and BAGS[b][s]
    if not link then return nil end
    local id = IdOf(link)
    local it = MOCK_ITEMS[id]
    if not it then return itemInfo(b, s) end
    return { iconFileID = it.fdid, stackCount = Counts(b)[s] or 1, isLocked = false, quality = it.quality, isReadable = false,
      hasLoot = false, hyperlink = link, isFiltered = false, hasNoValue = it.sell == 0, itemID = id, isBound = false, itemName = it.name }
  end
end

------------------------------------------------------------------------
-- Building blocks: the window frame (ButtonFrameTemplate), insets, item buttons, tabs
------------------------------------------------------------------------
local function Tex(parent, layer, w, h, tex, atlas)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  if w then t:SetSize(w, h) end
  if atlas then t:SetAtlas(atlas) elseif tex then t:SetTexture(tex) end
  return t
end
local function Text(parent, font, text, name)
  local fs = parent:CreateFontString(name, "OVERLAY", font or "GameFontNormal")
  if name then _G[name] = fs end
  if text then fs:SetText(text) end
  return fs
end
local function PanelButton(parent, name, text, w, h)
  local b = CreateFrame("Button", name, parent, "UIPanelButtonTemplate")
  b:SetSize(w or 80, h or 22)
  b:SetText(text)
  return b
end
-- An inset (InsetFrameTemplate): a dark sunken area.
local function Inset(parent, name)
  local f = CreateFrame("Frame", name, parent)
  f.Bg = Tex(f, "BACKGROUND")
  f.Bg:SetAllPoints()
  f.Bg:SetColorTexture(0.02, 0.02, 0.02, 0.55)
  return f
end
-- The portrait: the page draws the ring and the picture in it (_portraitTex); the texture itself
-- stays hidden but answers GetTexture like in game.
local function SetPortrait(f, tex)
  rawset(f, "_portraitTex", tex)
  local p = f.PortraitContainer and f.PortraitContainer.portrait
  if p and type(tex) == "string" and not tex:find("^unit:") then p:SetTexture(tex) end
end
-- A window made with ButtonFrameTemplate (PortraitFrameTemplate + Inset), hidden, at the left
-- panel spot until the panel manager places it.
local function Window(name, w, h, title, portrait)
  local f = CreateFrame("Frame", name, UIParent, "PortraitFrameTemplate")
  rawset(f, "_template", "ButtonFrameTemplate")
  rawset(f, "_blizz", true) -- one of the game's own windows (not the addon's)
  f:Hide()
  f:SetSize(w, h)
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
  f:SetToplevel(true)
  f:EnableMouse(true)
  f.TitleText = f.TitleContainer.TitleText
  _G[name .. "TitleText"] = f.TitleText
  f:SetTitle(title or "")
  _G[name .. "CloseButton"] = f.CloseButton
  -- UIPanelCloseButton: a panel closes through the panel manager
  f.CloseButton:SetScript("OnClick", function() if UIPanelWindows[name] then HideUIPanel(f) else f:Hide() end end)
  f.PortraitContainer = CreateFrame("Frame", nil, f)
  f.PortraitContainer:SetSize(62, 62)
  f.PortraitContainer:SetPoint("TOPLEFT", -5, 7)
  local portraitTex = f.PortraitContainer:CreateTexture(name .. "Portrait", "OVERLAY")
  portraitTex:SetAllPoints()
  portraitTex:Hide()
  f.PortraitContainer.portrait = portraitTex
  _G[name .. "Portrait"] = portraitTex
  f.portrait = portraitTex
  function f:SetPortraitToAsset(tex) SetPortrait(self, tex) end
  function f:SetPortraitTextureRaw(tex) SetPortrait(self, tex) end
  function f:SetPortraitToUnit(unit) SetPortrait(self, "unit:" .. tostring(unit)) end
  function f:SetPortraitToSpecIcon() SetPortrait(self, "unit:player") end
  function f:GetPortrait() return portraitTex end
  function f:SetTitleColor(c) if c and c.r then self.TitleText:SetTextColor(c.r, c.g, c.b) end end
  function f:SetTitleFormatted(fmt, ...) self:SetTitle(string.format(fmt, ...)) end
  function f:SetTitleMaxLinesAndHeight() end
  function f:GetTitleText() return self.TitleText end
  f.Inset = Inset(f, name .. "Inset")
  f.Inset:SetPoint("TOPLEFT", 4, -60)
  f.Inset:SetPoint("BOTTOMRIGHT", -6, 26)
  SetPortrait(f, portrait)
  return f
end
-- Moves a texture made later under the button's other parts (the page draws them in order).
local function Under(b, t)
  local list = rawget(b, "_regions") or {}
  for i, r in ipairs(list) do if r == t then table.remove(list, i) table.insert(list, 1, t) break end end
  return t
end
-- An item button (ItemButtonTemplate): 37x37 with icon, count, border and slot art.
local function ItemButton(parent, name, slotAtlas, slotTex, bgAtlas)
  local b = CreateFrame("Button", name, parent)
  b:SetSize(37, 37)
  -- (made in drawing order: the slot's background, the icon, then the slot frame over it)
  if bgAtlas then
    b.Background = Tex(b, "BACKGROUND", nil, nil, nil, bgAtlas)
    b.Background:SetAllPoints()
  end
  b.icon = Tex(b, "BORDER")
  b.icon:SetAllPoints()
  b.Icon = b.icon
  b.IconBorder = Tex(b, "OVERLAY")
  b.IconBorder:SetAllPoints()
  b.IconBorder:Hide()
  b.Count = Text(b, "NumberFontNormal", nil, name and name .. "Count")
  b.Count:SetPoint("BOTTOMRIGHT", -5, 2)
  b.Count:SetJustifyH("RIGHT")
  if name then _G[name .. "IconTexture"] = b.icon end
  if slotAtlas then b:SetNormalAtlas(slotAtlas) elseif slotTex then b:SetNormalTexture(slotTex) end
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  return b
end
local function ShowItem(b, id, count, emptyTex)
  local it = id and MOCK_ITEMS[id]
  if it then
    b.icon:SetTexture(it.icon)
    b.icon:Show()
    b.Count:SetText(count and count > 1 and tostring(count) or "")
    b.hasItem = true
  else
    b.icon:SetTexture(emptyTex)
    if emptyTex then b.icon:Show() else b.icon:Hide() end
    b.Count:SetText("")
    b.hasItem = nil
  end
end
-- Bottom tabs (PanelTabButtonTemplate, Forever's art): Left/Middle/Right and their Active pieces.
local function Tab(parent, name, text, id)
  local t = CreateFrame("Button", name, parent)
  t:SetID(id)
  t:SetHeight(32)
  local function Piece(atlas, point, w)
    local x = Tex(t, "BACKGROUND", w, 36, nil, atlas)
    x:SetPoint(point, 0, 0)
    return x
  end
  t.Left = Piece("uiframe-tab-left-c60", "TOPLEFT", 35)
  t.Right = Piece("uiframe-tab-right-c60", "TOPRIGHT", 37)
  t.Middle = Tex(t, "BACKGROUND", nil, nil, nil, "_uiframe-tab-center-c60")
  t.Middle:SetPoint("TOPLEFT", t.Left, "TOPRIGHT"); t.Middle:SetPoint("BOTTOMRIGHT", t.Right, "BOTTOMLEFT")
  t.LeftActive = Piece("uiframe-tab-left-c60", "TOPLEFT", 35)
  t.RightActive = Piece("uiframe-tab-right-c60", "TOPRIGHT", 37)
  t.MiddleActive = Tex(t, "BACKGROUND", nil, nil, nil, "_uiframe-tab-center-c60")
  t.MiddleActive:SetPoint("TOPLEFT", t.LeftActive, "TOPRIGHT"); t.MiddleActive:SetPoint("BOTTOMRIGHT", t.RightActive, "BOTTOMLEFT")
  for _, k in ipairs({ "LeftActive", "RightActive", "MiddleActive" }) do t[k]:SetVertexColor(1, 0.95, 0.75) t[k]:Hide() end
  t.Text = Text(t, "GameFontNormalSmall", text, name and name .. "Text") -- over the art
  t.Text:SetPoint("CENTER", 0, 2)
  t:SetWidth(math.max(80, t.Text:GetStringWidth() + 40))
  return t
end
local function SelectTab(owner, id)
  owner.selectedTab = id
  for i, t in ipairs(owner.Tabs or {}) do
    local on = i == id
    for _, k in ipairs({ "Left", "Middle", "Right" }) do t[k]:SetShown(not on); t[k .. "Active"]:SetShown(on) end
    t.Text:ClearAllPoints(); t.Text:SetPoint("CENTER", 0, on and -3 or 2)
    -- the selected tab is disabled in game but its text stays white (GameFontHighlightSmall)
    t.isSelected = on
    if on then t.Text:SetTextColor(1, 1, 1) else t.Text:SetTextColor(1, 0.82, 0) end
  end
end
-- Tabs under the window's bottom edge, left to right (PanelTemplates_AnchorTabs: 3 apart).
local function Tabs(owner, prefix, texts, onSelect)
  owner.Tabs = {}
  for i, text in ipairs(texts) do
    local t = Tab(owner, prefix .. i, text, i)
    if i == 1 then t:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 12, 2) else t:SetPoint("TOPLEFT", owner.Tabs[i - 1], "TOPRIGHT", 3, 0) end
    t:SetScript("OnClick", function() if t.isSelected then return end SelectTab(owner, i); if onSelect then onSelect(i) end end)
    owner.Tabs[i] = t
  end
  owner.numTabs = #texts
  SelectTab(owner, 1)
end
-- The PanelTemplates helpers, for addons that use them on these windows (when Blizzard's own
-- SharedUIPanelTemplates isn't loaded).
PanelTemplates_SetTab = rawget(_G, "PanelTemplates_SetTab") or function(frame, id) SelectTab(frame, id) end
PanelTemplates_GetSelectedTab = rawget(_G, "PanelTemplates_GetSelectedTab") or function(frame) return frame.selectedTab end
PanelTemplates_SetNumTabs = rawget(_G, "PanelTemplates_SetNumTabs") or function(frame, n) frame.numTabs = n end
PanelTemplates_UpdateTabs = rawget(_G, "PanelTemplates_UpdateTabs") or function(frame) if frame.selectedTab then SelectTab(frame, frame.selectedTab) end end
-- A side tab (SidePanelTabButtonTemplate, Forever's art): Background, Icon, SelectedTexture.
local function SideTab(parent, name, icon)
  local t = CreateFrame("CheckButton", name, parent)
  t:SetSize(43, 47)
  t.Background = Tex(t, "BACKGROUND", nil, nil, nil, "common-sidetab-c60")
  t.Background:SetAllPoints()
  t.Icon = Tex(t, "ARTWORK", 26, 26, icon)
  t.Icon:SetPoint("CENTER", 2, 0)
  t.SelectedTexture = Tex(t, "OVERLAY", nil, nil, nil, "common-sidetab-selected-c60")
  t.SelectedTexture:SetAllPoints()
  t.SelectedTexture:Hide()
  t:HookScript("OnClick", function() end)
  local set = t.SetChecked
  function t:SetChecked(v) set(self, v) self.SelectedTexture:SetShown(v and true or false) end
  return t
end

------------------------------------------------------------------------
-- Talking to NPCs: the interactions, their events and the C functions that end them
------------------------------------------------------------------------
local PIT = Enum.PlayerInteractionType
local INTERACTIONS = {
  bank = { type = PIT.Banker, frame = "BankFrame", open = "BANKFRAME_OPENED", close = "BANKFRAME_CLOSED" },
  vendor = { type = PIT.Merchant, frame = "MerchantFrame", open = "MERCHANT_SHOW", close = "MERCHANT_CLOSED", after = { "MERCHANT_UPDATE" } },
  mail = { type = PIT.MailInfo, frame = "MailFrame", open = "MAIL_SHOW", close = "MAIL_CLOSED", after = { "MAIL_INBOX_UPDATE", "UPDATE_PENDING_MAIL" } },
  auction = { type = PIT.Auctioneer, frame = "AuctionHouseFrame", open = "AUCTION_HOUSE_SHOW", close = "AUCTION_HOUSE_CLOSED" },
}
local OPEN = {} -- which interaction is going on (the server's side)
MOCK_ACTIONS = MOCK_ACTIONS or {}
-- A game event, past the sidebar actions (the old event names are actions too, see below).
local function rawFire(ev, ...)
  local action = MOCK_ACTIONS[ev]
  MOCK_ACTIONS[ev] = nil
  local ok, err = pcall(fire, ev, ...)
  MOCK_ACTIONS[ev] = action
  if not ok then error(err, 0) end
end
local Close
local function Open(key)
  if OPEN[key] then return end
  -- walking up to another NPC ends the one you were talking to
  for other in pairs(OPEN) do Close(other) end
  local i = INTERACTIONS[key]
  OPEN[key] = true
  rawFire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", i.type)
  rawFire(i.open)
  for _, ev in ipairs(i.after or {}) do rawFire(ev) end
end
Close = function(key)
  if not OPEN[key] then return end
  local i = INTERACTIONS[key]
  OPEN[key] = nil
  rawFire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", i.type)
  -- (the manager hides the window; a window closed by hand is already hidden)
  local f = _G[i.frame]
  if f and f:IsShown() then HideUIPanel(f) end
  rawFire(i.close)
end
function MockInteractionOpen(key) return OPEN[key] == true end
-- The C side: closing the window ends the interaction.
C_Bank = C_Bank or {}
C_Bank.CloseBankFrame = function() Close("bank") end
CloseBankFrame = C_Bank.CloseBankFrame
CloseMerchant = function() Close("vendor") end
CloseMail = function() Close("mail") end
C_AuctionHouse = C_AuctionHouse or {}
C_AuctionHouse.CloseAuctionHouse = function() Close("auction") end
C_PlayerInteractionManager = C_PlayerInteractionManager or {}
C_PlayerInteractionManager.IsInteractingWithNpcOfType = function(t)
  for key, i in pairs(INTERACTIONS) do if i.type == t and OPEN[key] then return true end end
  return false
end
C_PlayerInteractionManager.ClearInteraction = function(t)
  for key, i in pairs(INTERACTIONS) do if (t == nil or i.type == t) and OPEN[key] then Close(key) end end
end

-- The page's buttons (MOCK_ACTIONS, run by fire; see game-panels.lua) are toggles, like walking up
-- to the NPC and away again.
for key in pairs(INTERACTIONS) do
  MOCK_ACTIONS["toggle-" .. key] = function() if OPEN[key] then Close(key) else Open(key) end end
end
MOCK_ACTIONS["toggle-character"] = function() ToggleCharacter("PaperDollFrame") end
-- The old event names still work: BANKFRAME_OPENED opens the bank the way the client does it,
-- BANKFRAME_CLOSED ends it (when the bank isn't open, it's just the event).
for key, i in pairs(INTERACTIONS) do
  MOCK_ACTIONS[i.open] = function() Open(key) end
  MOCK_ACTIONS[i.close] = function(...) if OPEN[key] then Close(key) else rawFire(i.close, ...) end end
end

------------------------------------------------------------------------
-- BankFrame (Forever: 560 wide, the character bank's tabs shown as pages of 8 columns)
------------------------------------------------------------------------
local BankFrame = Window("BankFrame", 560, 460, S("BANK", "Bank"))
UIPanelWindows["BankFrame"] = { area = "left", pushable = 6, width = 560 }
local BankPanel = CreateFrame("Frame", "BankPanel", BankFrame)
BankFrame.BankPanel = BankPanel
BankPanel:SetAllPoints()
BankFrame.Inset:Hide()
BankPanel.Background = Tex(BankPanel, "BACKGROUND", nil, nil, nil, "bank-frame-background-c60")
BankPanel.Background:SetPoint("TOPLEFT", 3, -21)
BankPanel.Background:SetPoint("BOTTOMRIGHT", -3, 3)
BankPanel.currentPage = 1
BankPanel.bankType = Enum.BankType.Character
BankPanel.itemButtons = {}
function BankPanel:GetActiveBankType() return self.bankType end
function BankPanel:SetBankType(t) self.bankType = t end
function BankPanel:GetSelectedTabID() return self.bankType == Enum.BankType.Character and MOCK_BANK_TAB or nil end
function BankPanel:IsBankTypeLocked() return false end
function BankPanel:GetMaximumTotalSlotsPerPage() return 98 end
function BankPanel:EnumerateValidItems()
  local i, list = 0, self.itemButtons
  return function() repeat i = i + 1 until not list[i] or list[i]:IsShown() return list[i] end
end
function BankPanel:FindItemButtonByContainerSlotID(slot) return self.itemButtons[slot] end
function BankFrame:GetActiveBankType() return BankPanel:IsShown() and BankPanel:GetActiveBankType() or nil end
-- The 48 slots: like BankPanelMixin:GenerateItemSlotsForSelectedTab with player bags in the bank
-- (8 columns, a wider gap after every 2, first one at 47,-63).
local function BankButton(slot)
  local b = ItemButton(BankPanel, nil, "bank-frame-item-slotframe-c60", nil, "bank-frame-bag-slot-bg-c60")
  b:SetID(slot)
  b.bankTabID, b.containerSlotID = MOCK_BANK_TAB, slot
  function b:GetBankTabID() return self.bankTabID end
  function b:GetContainerSlotID() return self.containerSlotID end
  function b:GetBankType() return BankPanel.bankType end
  function b:GetBagID() return nil end -- measured in game: nil on these buttons
  function b:GetItemLocation() return ItemLocation and ItemLocation.CreateFromBagAndSlot and ItemLocation:CreateFromBagAndSlot(self.bankTabID, self.containerSlotID) end
  function b:Refresh() ShowItem(self, IdOf(BAGS[MOCK_BANK_TAB][slot]), Counts(MOCK_BANK_TAB)[slot]) end
  b:SetScript("OnClick", function(self, button)
    if button == "RightButton" then C_Container.UseContainerItem(MOCK_BANK_TAB, slot) else C_Container.PickupContainerItem(MOCK_BANK_TAB, slot) end
  end)
  return b
end
do
  local col, rowStart, last = 1, nil, nil
  for slot = 1, SIZES[MOCK_BANK_TAB] do
    local b = BankButton(slot)
    if slot == 1 then b:SetPoint("TOPLEFT", BankPanel, "TOPLEFT", 47, -63); rowStart = b
    elseif slot % 8 == 1 then b:SetPoint("TOPLEFT", rowStart, "BOTTOMLEFT", 0, -10); rowStart = b; col = 1
    else col = col + 1; b:SetPoint("TOPLEFT", last, "TOPRIGHT", (col % 2 == 1) and 19 or 8, 0) end
    BankPanel.itemButtons[slot] = b
    last = b
  end
end
-- The page tab on the right edge (BankPageTabTemplate; the chest icon).
BankFrame.PageTab = SideTab(BankFrame, nil, "Interface\\Icons\\INV_Misc_Bag_10_Blue")
BankFrame.PageTab:SetPoint("TOPLEFT", BankFrame, "TOPRIGHT", 0, -60)
BankFrame.PageTab:SetChecked(true)
BankFrame.PageTab.pageNumber, BankFrame.PageTab.bankType = 1, Enum.BankType.Character
-- Bag slots for the bank's other tabs (bought ones show, the rest are locked).
BankFrame.BagButtons = {}
for i = 2, 7 do
  local b = ItemButton(BankFrame, nil, "bank-frame-bag-slotframe-c60")
  b:SetPoint("LEFT", BankFrame, "BOTTOMLEFT", 200 + (i - 2) * 50, 80)
  b.DisabledOverlay = Tex(b, "OVERLAY")
  b.DisabledOverlay:SetAllPoints()
  b.DisabledOverlay:SetColorTexture(0.6, 0, 0, 0.35)
  b.bankType, b.bagSlotID = Enum.BankType.Character, i
  b.tooltipText = S("BANK_BAG_PURCHASE", "Purchase this bank slot")
  BankFrame.BagButtons[#BankFrame.BagButtons + 1] = b
end
BankFrame.BagCost = Text(BankPanel, "GameFontNormalSmall", (S("COSTS_LABEL", "Cost:")) .. " " .. Money(10000))
BankFrame.BagCost:SetPoint("BOTTOMLEFT", BankFrame, "BOTTOMLEFT", 22, 40)
BankPanel.MoneyDisplay = BankFrame.BagCost
function BankPanel.MoneyDisplay:Refresh() end
-- The "buy a tab" prompt (BankPanelPurchasePromptTemplate), hidden while every tab is bought:
-- TabCostFrame with its MoneyDisplay, TabCost and PurchaseButton, as addons reach for them.
BankPanel.PurchasePrompt = CreateFrame("Frame", nil, BankPanel)
BankPanel.PurchasePrompt:SetAllPoints()
BankPanel.PurchasePrompt:Hide()
BankPanel.Prompts = { BankPanel.PurchasePrompt }
do
  local cost = CreateFrame("Frame", nil, BankPanel.PurchasePrompt)
  cost:SetSize(300, 24); cost:SetPoint("CENTER")
  BankPanel.PurchasePrompt.TabCostFrame = cost
  cost.MoneyDisplay = CreateFrame("Frame", nil, cost); cost.MoneyDisplay:SetSize(100, 16); cost.MoneyDisplay:SetPoint("LEFT")
  cost.TabCost = Text(cost, "GameFontNormal", S("COSTS_LABEL", "Cost:"))
  cost.TabCost:SetPoint("RIGHT", cost.MoneyDisplay, "LEFT", -4, 0)
  cost.PurchaseButton = CreateFrame("Button", nil, cost, "UIPanelButtonTemplate")
  cost.PurchaseButton:SetSize(120, 22); cost.PurchaseButton:SetPoint("LEFT", cost.MoneyDisplay, "RIGHT", 8, 0)
  cost.PurchaseButton:SetText(S("BANKSLOTPURCHASE", "Purchase"))
end
BankPanel.PurchaseButton = PanelButton(BankFrame, nil, S("BANKSLOTPURCHASE", "Purchase"), 120, 22)
BankPanel.PurchaseButton:SetPoint("BOTTOMLEFT", 22, 12)
BankPanel.PurchaseButton:SetScript("OnClick", function() StaticPopup_Show("CONFIRM_BUY_BANK_TAB") end)
BankFrame.MoneyFrame = CreateFrame("Frame", "BankFrameMoneyFrame", BankFrame)
BankFrame.MoneyFrame:SetSize(160, 16)
BankFrame.MoneyFrame:SetPoint("BOTTOMRIGHT", -10, 10)
BankFrame.MoneyFrame.Text = Text(BankFrame.MoneyFrame, "GameFontHighlight")
BankFrame.MoneyFrame.Text:SetPoint("RIGHT")
-- The Warband bank: nothing bought yet.
BankFrame.AccountNote = Text(BankPanel, "GameFontHighlight", S("ACCOUNT_BANK_TAB_PURCHASE_PROMPT", "Purchase a Warband Bank Tab to store items for all your characters."))
BankFrame.AccountNote:SetPoint("TOP", 0, -140)
BankFrame.AccountNote:SetWidth(360)
BankFrame.AccountNote:Hide()
local function BankRefresh()
  local char = BankPanel.bankType == Enum.BankType.Character
  for _, b in ipairs(BankPanel.itemButtons) do b:SetShown(char) if char then b:Refresh() end end
  for _, b in ipairs(BankFrame.BagButtons) do b:SetShown(char) end
  BankFrame.AccountNote:SetShown(not char)
  BankFrame.PageTab.bankType = BankPanel.bankType
  BankFrame.MoneyFrame.Text:SetText(Money(MOCK_MONEY))
  BankFrame:SetTitle(char and (S("BANK", "Bank")) or (S("ACCOUNT_BANK_PANEL_TITLE", "Warband Bank")))
end
BankFrame.RefreshAll = BankRefresh
Tabs(BankFrame, "BankFrameTab", { S("BANK", "Bank"), S("ACCOUNT_BANK_PANEL_TITLE", "Warband Bank") }, function(i)
  BankPanel:SetBankType(i == 1 and Enum.BankType.Character or Enum.BankType.Account)
  BankRefresh()
end)
BankFrame.TabSystem = CreateFrame("Frame", nil, BankFrame)
BankFrame.TabSystem:SetPoint("TOPLEFT", BankFrame, "BOTTOMLEFT", 12, 2)
BankFrame.TabSystem:SetSize(200, 32)
BankFrame.TabSystem.tabs = BankFrame.Tabs
function BankFrame:SetTab(id) SelectTab(self, id) BankPanel:SetBankType(id == 1 and Enum.BankType.Character or Enum.BankType.Account) BankRefresh() end
function BankFrame:GetTab() return self.selectedTab end
BankFrame:SetScript("OnShow", function(self)
  Bags(true, self)
  self:SetTab(1)
  if EventRegistry then EventRegistry:TriggerEvent("BankFrame.Show") end
end)
BankFrame:SetScript("OnHide", function(self)
  Bags(false, self)
  C_Bank.CloseBankFrame()
end)
for _, ev in ipairs({ "BAG_UPDATE", "PLAYERBANKSLOTS_CHANGED", "PLAYER_MONEY" }) do BankFrame:RegisterEvent(ev) end
BankFrame:SetScript("OnEvent", function(self) if self:IsShown() then BankRefresh() end end)
BankFrame_Open = function()
  BankFrame:SetPortraitToUnit("npc")
  ShowUIPanel(BankFrame)
  if not BankFrame:IsShown() then C_Bank.CloseBankFrame() end
end

-- C_Bank as Forever answers it for this character: one bought character bank tab (bag 6).
C_Bank.CanViewBank = function() return true end
C_Bank.AreAnyBankTypesViewable = function() return true end
C_Bank.ShouldUsePlayerBagsInBank = function() return true end
C_Bank.FetchNumPurchasedBankTabs = function(t) return t == Enum.BankType.Character and 1 or 0 end
C_Bank.FetchMaxNumBankTabs = function() return 7 end
C_Bank.FetchPurchasedBankTabIDs = function(t) return t == Enum.BankType.Character and { MOCK_BANK_TAB } or {} end
C_Bank.FetchPurchasedBankTabData = function(t)
  if t ~= Enum.BankType.Character then return {} end
  return { { ID = MOCK_BANK_TAB, bankType = t, name = S("BANK", "Bank"), icon = 133639, depositFlags = 0, tabCleanupConfirmation = false, tabNameEditBoxHeader = "" } }
end
C_Bank.FetchNextPurchasableBankTabData = function(t) return { tabCost = 10000, canAfford = MOCK_MONEY >= 10000 } end
C_Bank.CanPurchaseBankTab = function() return true end
C_Bank.HasMaxBankTabs = function() return false end
C_Bank.IsLocked = function() return false end

------------------------------------------------------------------------
-- MerchantFrame (336x444, 10 items a page, Merchant / Buyback tabs)
------------------------------------------------------------------------
local VENDOR = { name = "Innkeeper Allison", items = {
  { 159, 25 }, { 1179, 62 }, { 1205, 200 }, { 1708, 400 }, { 1645, 800 }, { 8766, 1600 },
  { 4540, 25 }, { 4541, 62 }, { 4542, 200 }, { 4544, 400 }, { 4601, 800 }, { 8950, 1600 } } }
local BUYBACK = {}
MERCHANT_ITEMS_PER_PAGE = MERCHANT_ITEMS_PER_PAGE or 10
BUYBACK_ITEMS_PER_PAGE = BUYBACK_ITEMS_PER_PAGE or 12
local MerchantFrame = Window("MerchantFrame", 336, 444, VENDOR.name)
UIPanelWindows["MerchantFrame"] = UIPanelWindows["MerchantFrame"] or { area = "left", pushable = 0 }
MerchantFrame.page = 1
MerchantFrame.Inset:ClearAllPoints()
MerchantFrame.Inset:SetPoint("TOPLEFT", 4, -60)
MerchantFrame.Inset:SetPoint("BOTTOMRIGHT", -6, 114)
for i = 1, BUYBACK_ITEMS_PER_PAGE do
  local f = CreateFrame("Frame", "MerchantItem" .. i, MerchantFrame)
  f:SetSize(153, 44)
  if i == 1 then f:SetPoint("TOPLEFT", 11, -69)
  elseif i % 2 == 0 then f:SetPoint("TOPLEFT", _G["MerchantItem" .. (i - 1)], "TOPRIGHT", 12, 0)
  else f:SetPoint("TOPLEFT", _G["MerchantItem" .. (i - 2)], "BOTTOMLEFT", 0, -8) end
  f.SlotTexture = Tex(f, "BORDER", 64, 64, "Interface\\Buttons\\UI-EmptySlot")
  _G["MerchantItem" .. i .. "SlotTexture"] = f.SlotTexture
  f.SlotTexture:SetPoint("TOPLEFT", -13, 13)
  f.NameFrame = Tex(f, "BACKGROUND", 128, 78, "Interface\\MerchantFrame\\UI-Merchant-LabelSlots")
  _G["MerchantItem" .. i .. "NameFrame"] = f.NameFrame
  f.NameFrame:SetPoint("LEFT", f.SlotTexture, "RIGHT", -9, -10)
  f.ItemButton = ItemButton(f, "MerchantItem" .. i .. "ItemButton")
  f.ItemButton:SetPoint("TOPLEFT", 0, 0)
  f.ItemButton:SetID(i)
  f.Name = Text(f, "GameFontNormalSmall", nil, "MerchantItem" .. i .. "Name")
  f.Name:SetSize(100, 30)
  f.Name:SetPoint("TOPLEFT", f.ItemButton, "TOPRIGHT", 6, 2)
  f.Name:SetJustifyH("LEFT")
  f.MoneyFrame = CreateFrame("Frame", "MerchantItem" .. i .. "MoneyFrame", f)
  f.MoneyFrame:SetSize(100, 14)
  f.MoneyFrame:SetPoint("BOTTOMLEFT", f.ItemButton, "BOTTOMRIGHT", 6, 0)
  f.MoneyFrame.Text = Text(f.MoneyFrame, "GameFontHighlightSmall")
  f.MoneyFrame.Text:SetPoint("LEFT")
  f.ItemButton:SetScript("OnClick", function(self, button)
    if MerchantFrame.selectedTab == 2 then BuybackItem(self:GetID()) return end
    local index = (MerchantFrame.page - 1) * MERCHANT_ITEMS_PER_PAGE + self:GetID()
    if button == "RightButton" or button == "LeftButton" then BuyMerchantItem(index, 1) end
  end)
end
MerchantPageText = Text(MerchantFrame, "GameFontNormal", nil, "MerchantPageText")
MerchantPageText:SetPoint("BOTTOM", 0, 92)
local function PageButton(name, dir, point, x)
  local b = CreateFrame("Button", name, MerchantFrame)
  b:SetSize(32, 32)
  b:SetPoint(point, x, 82)
  local base = "Interface\\Buttons\\UI-SpellbookIcon-" .. dir .. "Page-"
  b:SetNormalTexture(base .. "Up"); b:SetPushedTexture(base .. "Down"); b:SetDisabledTexture(base .. "Disabled")
  b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight")
  local label = Text(b, "GameFontNormalSmall", dir == "Prev" and (S("PREV", "Prev")) or (S("NEXT", "Next")))
  if dir == "Prev" then label:SetPoint("LEFT", b, "RIGHT", 2, 0) else label:SetPoint("RIGHT", b, "LEFT", -2, 0) end
  return b
end
MerchantPrevPageButton = PageButton("MerchantPrevPageButton", "Prev", "BOTTOMLEFT", 25)
MerchantNextPageButton = PageButton("MerchantNextPageButton", "Next", "BOTTOMRIGHT", -25)
MerchantRepairAllButton = CreateFrame("Button", "MerchantRepairAllButton", MerchantFrame)
MerchantRepairAllButton:SetSize(36, 36); MerchantRepairAllButton:Hide()
MerchantRepairItemButton = CreateFrame("Button", "MerchantRepairItemButton", MerchantFrame)
MerchantRepairItemButton:SetSize(36, 36); MerchantRepairItemButton:Hide()
MerchantGuildBankRepairButton = CreateFrame("Button", "MerchantGuildBankRepairButton", MerchantFrame)
MerchantGuildBankRepairButton:SetSize(36, 36); MerchantGuildBankRepairButton:Hide()
MerchantSellAllJunkButton = CreateFrame("Button", "MerchantSellAllJunkButton", MerchantFrame)
MerchantSellAllJunkButton:SetSize(36, 36)
MerchantSellAllJunkButton:SetPoint("BOTTOMRIGHT", MerchantFrame, "BOTTOMRIGHT", -160, 33)
MerchantSellAllJunkButton.Icon = Tex(MerchantSellAllJunkButton, "ARTWORK", nil, nil, nil, "SpellIcon-256x256-SellJunk")
MerchantSellAllJunkButton.Icon:SetAllPoints()
MerchantSellAllJunkButton:SetScript("OnClick", function() C_MerchantFrame.SellAllJunkItems() end)
MerchantBuyBackItem = CreateFrame("Frame", "MerchantBuyBackItem", MerchantFrame)
MerchantBuyBackItem:SetSize(140, 37)
MerchantBuyBackItem:SetPoint("BOTTOMRIGHT", -14, 33)
MerchantBuyBackItem.ItemButton = ItemButton(MerchantBuyBackItem, "MerchantBuyBackItemItemButton", nil, "Interface\\Buttons\\UI-EmptySlot-Disabled")
MerchantBuyBackItem.ItemButton:SetPoint("LEFT")
MerchantBuyBackItem.ItemButton:SetScript("OnClick", function() if #BUYBACK > 0 then BuybackItem(#BUYBACK) end end)
MerchantBuyBackItem.Name = Text(MerchantBuyBackItem, "GameFontNormalSmall", nil, "MerchantBuyBackItemName")
MerchantBuyBackItem.Name:SetPoint("TOPLEFT", MerchantBuyBackItem.ItemButton, "TOPRIGHT", 6, -2)
MerchantBuyBackItem.Name:SetWidth(95)
MerchantBuyBackItem.Name:SetJustifyH("LEFT")
MerchantMoneyFrame = CreateFrame("Frame", "MerchantMoneyFrame", MerchantFrame)
MerchantMoneyFrame:SetSize(160, 16)
MerchantMoneyFrame:SetPoint("BOTTOMRIGHT", -8, 8)
MerchantMoneyFrame.Text = Text(MerchantMoneyFrame, "GameFontHighlight")
MerchantMoneyFrame.Text:SetPoint("RIGHT")
MerchantFrame.FilterDropdown = CreateFrame("Frame", nil, MerchantFrame)
MerchantFrame.FilterDropdown:SetSize(152, 22)
MerchantFrame.FilterDropdown:SetPoint("TOPRIGHT", -12, -30)
MerchantFrame.FilterDropdown.Text = Text(MerchantFrame.FilterDropdown, "GameFontHighlightSmall", "Mage")
MerchantFrame.FilterDropdown.Text:SetPoint("LEFT", 8, 0)
MerchantFrame.FilterDropdown.Update = noop
MerchantFrame.FilterDropdown:Hide() -- (Classic content: no spec filter shown here; not checked in game)

function MerchantFrame_Update()
  local buyback = MerchantFrame.selectedTab == 2
  local n = buyback and #BUYBACK or #VENDOR.items
  local per = buyback and BUYBACK_ITEMS_PER_PAGE or MERCHANT_ITEMS_PER_PAGE
  local pages = math.max(1, math.ceil(n / MERCHANT_ITEMS_PER_PAGE))
  if MerchantFrame.page > pages then MerchantFrame.page = pages end
  for i = 1, BUYBACK_ITEMS_PER_PAGE do
    local f = _G["MerchantItem" .. i]
    local index = buyback and i or (MerchantFrame.page - 1) * MERCHANT_ITEMS_PER_PAGE + i
    local row = i <= per and (buyback and BUYBACK[i] or (not buyback and VENDOR.items[index]))
    f:SetShown(i <= per)
    if row then
      local it = MOCK_ITEMS[row[1]]
      ShowItem(f.ItemButton, row[1], buyback and row[2] or 1)
      f.Name:SetText(it.name)
      f.MoneyFrame.Text:SetText(Money(buyback and it.sell * row[2] or row[2]))
      f.ItemButton.link = MockItemLink(row[1])
      f.ItemButton.hasItem = true
    else
      ShowItem(f.ItemButton, nil)
      f.Name:SetText("")
      f.MoneyFrame.Text:SetText("")
      f.ItemButton.link = nil
    end
  end
  MerchantPageText:SetText(string.format(S("MERCHANT_PAGE_NUMBER", "Page %s of %s"), MerchantFrame.page, pages))
  local paged = not buyback and n > MERCHANT_ITEMS_PER_PAGE
  MerchantPageText:SetShown(paged); MerchantPrevPageButton:SetShown(paged); MerchantNextPageButton:SetShown(paged)
  MerchantPrevPageButton:SetEnabled(MerchantFrame.page > 1)
  MerchantNextPageButton:SetEnabled(MerchantFrame.page < pages)
  MerchantBuyBackItem:SetShown(not buyback)
  MerchantSellAllJunkButton:SetShown(not buyback)
  local last = BUYBACK[#BUYBACK]
  ShowItem(MerchantBuyBackItem.ItemButton, last and last[1], last and last[2], "Interface\\Buttons\\UI-EmptySlot-Disabled")
  MerchantBuyBackItem.Name:SetText(last and MOCK_ITEMS[last[1]].name or "")
  MerchantMoneyFrame.Text:SetText(Money(MOCK_MONEY))
end
MerchantFrame_UpdateMerchantInfo = MerchantFrame_Update
MerchantFrame_UpdateBuybackInfo = MerchantFrame_Update
MerchantPrevPageButton:SetScript("OnClick", function() MerchantFrame.page = math.max(1, MerchantFrame.page - 1) MerchantFrame_Update() end)
MerchantNextPageButton:SetScript("OnClick", function() MerchantFrame.page = MerchantFrame.page + 1 MerchantFrame_Update() end)
Tabs(MerchantFrame, "MerchantFrameTab", { S("MERCHANT", "Merchant"), S("BUYBACK", "Buyback") }, function() MerchantFrame.page = 1 MerchantFrame_Update() end)
MerchantFrame:SetScript("OnShow", function(self)
  Bags(true, self)
  SelectTab(self, 1)
  MerchantFrame_Update()
end)
MerchantFrame:SetScript("OnHide", function(self)
  CloseMerchant()
  Bags(false, self)
end)
for _, ev in ipairs({ "MERCHANT_UPDATE", "BAG_UPDATE", "PLAYER_MONEY" }) do MerchantFrame:RegisterEvent(ev) end
MerchantFrame:SetScript("OnEvent", function(self) if self:IsShown() then MerchantFrame_Update() end end)
MerchantFrame_MerchantShow = function()
  ShowUIPanel(MerchantFrame)
  if not MerchantFrame:IsShown() then CloseMerchant() return end
  MerchantFrame.page = 1
  MerchantFrame_Update()
end
MerchantFrame_MerchantClosed = function() HideUIPanel(MerchantFrame) end

-- The merchant API (classic globals and C_MerchantFrame).
function GetMerchantNumItems() return OPEN.vendor and #VENDOR.items or 0 end
function GetMerchantItemLink(i) local row = VENDOR.items[i] return row and MockItemLink(row[1]) end
function GetMerchantItemID(i) local row = VENDOR.items[i] return row and row[1] end
function GetMerchantItemInfo(i)
  local row = VENDOR.items[i]
  if not row then return nil end
  local it = MOCK_ITEMS[row[1]]
  return it.name, it.fdid, row[2], 1, -1, true, true, 0, false
end
function GetMerchantItemMaxStack(i) local row = VENDOR.items[i] return row and MOCK_ITEMS[row[1]].stack or 0 end
function GetMerchantItemCostInfo() return 0 end
function CanMerchantRepair() return false end
function GetRepairAllCost() return 0, false end
function CanAffordMerchantItem(i) local row = VENDOR.items[i] return row and MOCK_MONEY >= row[2] or false end
function GetNumBuybackItems() return #BUYBACK end
function GetBuybackItemLink(i) local row = BUYBACK[i] return row and MockItemLink(row[1]) end
function GetBuybackItemInfo(i)
  local row = BUYBACK[i]
  if not row then return nil end
  local it = MOCK_ITEMS[row[1]]
  return it.name, it.fdid, it.sell * row[2], row[2], -1, true, false
end
function GetMerchantFilter() return LE_LOOT_FILTER_CLASS or 1 end
SetMerchantFilter, ResetSetMerchantFilter = noop, noop
function BuyMerchantItem(i, qty)
  local row = VENDOR.items[i]
  if not (OPEN.vendor and row) then return end
  qty = qty or 1
  if MOCK_MONEY < row[2] * qty then CHAT[#CHAT + 1] = "|cffff2020" .. (S("ERR_NOT_ENOUGH_MONEY", "You don't have enough money.")) .. "|r" return end
  if not GiveItem(row[1], qty) then CHAT[#CHAT + 1] = "|cffff2020" .. (S("ERR_INV_FULL", "Inventory is full.")) .. "|r" return end
  AddMoney(-row[2] * qty)
  fire("MERCHANT_UPDATE")
end
function BuybackItem(i)
  local row = BUYBACK[i]
  if not (OPEN.vendor and row) then return end
  local cost = MOCK_ITEMS[row[1]].sell * row[2]
  if MOCK_MONEY < cost or not GiveItem(row[1], row[2]) then return end
  table.remove(BUYBACK, i)
  AddMoney(-cost)
  fire("MERCHANT_UPDATE")
end
local function SellFromBag(b, s)
  local link = BAGS[b] and BAGS[b][s]
  local id = IdOf(link)
  local it = id and MOCK_ITEMS[id]
  if not link then return end
  local count = Counts(b)[s] or 1
  Put(b, s, nil)
  table.insert(BUYBACK, { id, count })
  while #BUYBACK > BUYBACK_ITEMS_PER_PAGE do table.remove(BUYBACK, 1) end
  fire("BAG_UPDATE", b)
  if it and it.sell > 0 then AddMoney(it.sell * count) end
  fire("MERCHANT_UPDATE")
  fire("BAG_UPDATE_DELAYED")
end
C_MerchantFrame = C_MerchantFrame or {}
C_MerchantFrame.GetItemInfo = function(i)
  local row = VENDOR.items[i]
  if not row then return nil end
  local it = MOCK_ITEMS[row[1]]
  return { name = it.name, texture = it.fdid, price = row[2], stackCount = 1, numAvailable = -1, isPurchasable = true, isUsable = true,
    hasExtendedCost = false, currencyID = nil, spellID = nil, isQuestStartItem = false }
end
C_MerchantFrame.GetNumJunkItems = function()
  local n = 0
  for _, b in ipairs(PLAYER_BAGS) do for s = 1, SIZES[b] or 0 do local it = MOCK_ITEMS[IdOf(BAGS[b][s]) or -1] if it and it.quality == 0 then n = n + 1 end end end
  return n
end
C_MerchantFrame.IsSellAllJunkEnabled = function() return true end
C_MerchantFrame.SellAllJunkItems = function()
  for _, b in ipairs(PLAYER_BAGS) do for s = 1, SIZES[b] or 0 do local it = MOCK_ITEMS[IdOf(BAGS[b][s]) or -1] if it and it.quality == 0 then SellFromBag(b, s) end end end
end
C_MerchantFrame.IsMerchantItemRefundable = function() return false end
C_MerchantFrame.GetBuybackItemID = function(i) local row = BUYBACK[i] return row and row[1] end

------------------------------------------------------------------------
-- MailFrame (338x424, Inbox / Send Mail tabs, 7 letters a page) and OpenMailFrame
------------------------------------------------------------------------
local INBOX = {
  { sender = "Auction House", subject = "Auction successful: Linen Cloth (20)", money = 4560, days = 29.8, text = "", wasRead = false, items = {}, invoice = true },
  { sender = "Aelwen", subject = "Mats for your enchanting", money = 0, days = 2.6, wasRead = false,
    text = "Here's the cloth and dust you asked for. Have fun!", items = { { 4306, 20 }, { 10940, 12 } } },
  { sender = "Postmaster", subject = "Welcome to Azeroth's mail", money = 0, days = 0.4, wasRead = true,
    text = "Letters and parcels sent to you wait here for 30 days.", items = {} },
}
INBOXITEMS_TO_DISPLAY = INBOXITEMS_TO_DISPLAY or 7
ATTACHMENTS_MAX_RECEIVE = ATTACHMENTS_MAX_RECEIVE or 16
local MailFrame = Window("MailFrame", 338, 424, S("INBOX", "Inbox"), "Interface\\MailFrame\\Mail-Icon")
UIPanelWindows["MailFrame"] = UIPanelWindows["MailFrame"] or { area = "left", pushable = 0 }
MailFrameInset = MailFrame.Inset
MailFrameInset:ClearAllPoints()
MailFrameInset:SetPoint("TOPLEFT", 4, -58)
MailFrameInset:SetPoint("BOTTOMRIGHT", -6, 4)
InboxFrame = CreateFrame("Frame", "InboxFrame", MailFrame)
MailFrame.InboxFrame = InboxFrame
InboxFrame:SetAllPoints()
InboxFrame.pageNum = 1
for i = 1, INBOXITEMS_TO_DISPLAY do
  local row = CreateFrame("Frame", "MailItem" .. i, InboxFrame)
  row:SetSize(305, 42)
  row:SetPoint("TOPLEFT", InboxFrame, "TOPLEFT", 14, -66 - (i - 1) * 42)
  local b = ItemButton(row, "MailItem" .. i .. "Button")
  b:SetPoint("LEFT", 2, 0)
  b.Slot = Under(b, Tex(b, "BACKGROUND", 64, 64, "Interface\\Buttons\\UI-EmptySlot"))
  _G["MailItem" .. i .. "ButtonSlot"] = b.Slot
  b.Slot:SetPoint("CENTER")
  _G["MailItem" .. i .. "ButtonIcon"] = b.icon
  b.COD = Text(b, "GameFontNormalSmall", S("COD", "COD"), "MailItem" .. i .. "ButtonCOD")
  b.COD:SetPoint("BOTTOM", 0, 2); b.COD:Hide()
  b.CODBackground = Tex(b, "OVERLAY", 37, 14)
  _G["MailItem" .. i .. "ButtonCODBackground"] = b.CODBackground
  b.CODBackground:SetPoint("BOTTOM"); b.CODBackground:SetColorTexture(0, 0, 0, 0.6); b.CODBackground:Hide()
  b:SetScript("OnClick", function(self) InboxFrame_OnClick(self, self.index) end)
  row.Button = b
  row.Sender = Text(row, "GameFontNormal", nil, "MailItem" .. i .. "Sender")
  row.Sender:SetPoint("TOPLEFT", b, "TOPRIGHT", 8, -2)
  row.Sender:SetWidth(180); row.Sender:SetJustifyH("LEFT")
  row.Subject = Text(row, "GameFontHighlightSmall", nil, "MailItem" .. i .. "Subject")
  row.Subject:SetPoint("TOPLEFT", row.Sender, "BOTTOMLEFT", 0, -4)
  row.Subject:SetWidth(240); row.Subject:SetJustifyH("LEFT"); row.Subject:SetWordWrap(false)
  row.ExpireTime = Text(row, "GameFontHighlightSmall", nil, "MailItem" .. i .. "ExpireTime")
  row.ExpireTime:SetPoint("TOPRIGHT", -4, -4)
end
InboxPrevPageButton = CreateFrame("Button", "InboxPrevPageButton", InboxFrame)
InboxPrevPageButton:SetSize(28, 28); InboxPrevPageButton:SetPoint("BOTTOMLEFT", 20, 14)
InboxPrevPageButton:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
InboxPrevPageButton:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Disabled")
InboxNextPageButton = CreateFrame("Button", "InboxNextPageButton", InboxFrame)
InboxNextPageButton:SetSize(28, 28); InboxNextPageButton:SetPoint("BOTTOMRIGHT", -22, 14)
InboxNextPageButton:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
InboxNextPageButton:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Disabled")
InboxFrame.PrevPageButton, InboxFrame.NextPageButton = InboxPrevPageButton, InboxNextPageButton
InboxPrevPageButton:SetScript("OnClick", function() InboxFrame.pageNum = math.max(1, InboxFrame.pageNum - 1) InboxFrame_Update() end)
InboxNextPageButton:SetScript("OnClick", function() InboxFrame.pageNum = InboxFrame.pageNum + 1 InboxFrame_Update() end)
InboxFrame.OpenAllMail = PanelButton(InboxFrame, "OpenAllMail", S("OPEN_ALL_MAIL_BUTTON", "Open All"), 100, 22)
InboxFrame.OpenAllMail:SetPoint("BOTTOM", 0, 17)
InboxFrame.OpenAllMail:SetScript("OnClick", function()
  for i = #INBOX, 1, -1 do AutoLootMailItem(i) end
end)
InboxTooMuchMail = Text(InboxFrame, "GameFontRed", S("INBOX_TOO_MUCH_MAIL", "Your inbox is full."), "InboxTooMuchMail")
InboxTooMuchMail:SetPoint("TOP", 0, -40); InboxTooMuchMail:Hide()

function InboxFrame_Update()
  local num = #INBOX
  local pages = math.max(1, math.ceil(num / INBOXITEMS_TO_DISPLAY))
  if InboxFrame.pageNum > pages then InboxFrame.pageNum = pages end
  for i = 1, INBOXITEMS_TO_DISPLAY do
    local index = (InboxFrame.pageNum - 1) * INBOXITEMS_TO_DISPLAY + i
    local row = _G["MailItem" .. i]
    local m = INBOX[index]
    row.Button.index = index
    if m then
      local first = m.items[1]
      ShowItem(row.Button, first and first[1], first and first[2],
        (m.money > 0 and #m.items == 0) and "Interface\\Icons\\INV_Misc_Coin_01" or "Interface\\Icons\\INV_Misc_Note_01")
      row.Button:Show()
      row.Sender:SetText(m.sender)
      row.Subject:SetText(m.subject)
      local d = math.floor(m.days)
      row.ExpireTime:SetText(m.days >= 1 and Plural(string.format(S("DAYS_ABBR", "%d Days"), d), d) or S("LESS_THAN_ONE_DAY", "< 1 Day"))
      row.ExpireTime:Show()
      local c = m.wasRead and 0.5 or 1
      row.Sender:SetTextColor(c, c * 0.82, m.wasRead and 0.5 or 0)
      row.Button.Slot:SetVertexColor(m.wasRead and 0.5 or 1, m.wasRead and 0.5 or 0.82, m.wasRead and 0.5 or 0)
    else
      row.Button:Hide()
      row.Sender:SetText("")
      row.Subject:SetText("")
      row.ExpireTime:Hide()
    end
  end
  InboxPrevPageButton:SetEnabled(InboxFrame.pageNum > 1)
  InboxNextPageButton:SetEnabled(InboxFrame.pageNum < pages)
  InboxFrame.OpenAllMail:SetEnabled(num > 0)
end
function MailFrame:RefreshInbox() InboxFrame_Update() end

-- Send Mail
SendMailFrame = CreateFrame("Frame", "SendMailFrame", MailFrame)
MailFrame.SendMailFrame = SendMailFrame
SendMailFrame:SetAllPoints()
SendMailFrame:Hide()
local function Field(name, label, y, w)
  local l = Text(SendMailFrame, "GameFontNormalSmall", label)
  l:SetPoint("TOPLEFT", 16, y - 4)
  local e = CreateFrame("EditBox", name, SendMailFrame, "InputBoxTemplate")
  e:SetSize(w, 20)
  e:SetPoint("TOPLEFT", 80, y)
  e:SetAutoFocus(false)
  return e
end
SendMailNameEditBox = Field("SendMailNameEditBox", S("MAIL_TO_LABEL", "To:"), -68, 180)
SendMailSubjectEditBox = Field("SendMailSubjectEditBox", S("MAIL_SUBJECT_LABEL", "Subject:"), -94, 230)
SendMailScrollFrame = CreateFrame("ScrollFrame", "SendMailScrollFrame", SendMailFrame)
SendMailScrollFrame:SetPoint("TOPLEFT", 16, -124)
SendMailScrollFrame:SetPoint("BOTTOMRIGHT", -16, 110)
SendMailScrollFrame.Bg = Tex(SendMailScrollFrame, "BACKGROUND", nil, nil, "Interface\\Stationery\\StationeryTest1")
SendMailScrollFrame.Bg:SetAllPoints()
SendMailBodyEditBox = CreateFrame("EditBox", "SendMailBodyEditBox", SendMailScrollFrame)
SendMailBodyEditBox:SetMultiLine(true)
SendMailBodyEditBox:SetAutoFocus(false)
SendMailBodyEditBox:SetPoint("TOPLEFT", 6, -6)
SendMailBodyEditBox:SetSize(280, 160)
SendMailBodyEditBox:SetTextColor(0.18, 0.12, 0.06)
SendMailMoneyFrame = CreateFrame("Frame", "SendMailMoneyFrame", SendMailFrame)
SendMailMoneyFrame:SetSize(160, 16); SendMailMoneyFrame:SetPoint("BOTTOMLEFT", 16, 46)
SendMailMoneyFrame.Text = Text(SendMailMoneyFrame, "GameFontHighlight")
SendMailMoneyFrame.Text:SetPoint("LEFT")
SendMailMoney = CreateFrame("Frame", "SendMailMoney", SendMailFrame)
SendMailMoney:SetSize(160, 18); SendMailMoney:SetPoint("BOTTOMLEFT", 16, 72)
SendMailMoneyText = Text(SendMailFrame, "GameFontNormalSmall", S("SEND_MONEY", "Send Money"), "SendMailMoneyText")
SendMailMoneyText:SetPoint("BOTTOMLEFT", SendMailMoney, "TOPLEFT", 0, 2)
SendMailMailButton = PanelButton(SendMailFrame, "SendMailMailButton", S("SEND_LABEL", "Send"), 80, 22)
SendMailMailButton:SetPoint("BOTTOMRIGHT", -88, 8)
SendMailCancelButton = PanelButton(SendMailFrame, "SendMailCancelButton", S("CANCEL", "Cancel"), 80, 22)
SendMailCancelButton:SetPoint("BOTTOMRIGHT", -6, 8)
SendMailCancelButton:SetScript("OnClick", function() HideUIPanel(MailFrame) end)
SendMailMailButton:SetScript("OnClick", function()
  SendMail(SendMailNameEditBox:GetText(), SendMailSubjectEditBox:GetText(), SendMailBodyEditBox:GetText())
end)
function SendMailFrame_Update() SendMailMoneyFrame.Text:SetText(Money(MOCK_MONEY)) end
function SendMail(to, subject, body)
  if not OPEN.mail then return end
  if (to or "") == "" then CHAT[#CHAT + 1] = "|cffff2020" .. (S("ERR_MAIL_TARGET_NOT_FOUND", "Cannot find player.")) .. "|r" fire("MAIL_FAILED") return end
  AddMoney(-30)
  CHAT[#CHAT + 1] = "[Mail] sent to " .. tostring(to) .. ": " .. tostring(subject or "")
  SendMailNameEditBox:SetText(""); SendMailSubjectEditBox:SetText(""); SendMailBodyEditBox:SetText("")
  fire("MAIL_SEND_SUCCESS")
  fire("MAIL_SUCCESS")
end
function MailFrameTab_OnClick(_, id)
  SelectTab(MailFrame, id)
  InboxFrame:SetShown(id == 1)
  SendMailFrame:SetShown(id == 2)
  MailFrame:SetTitle(id == 1 and (S("INBOX", "Inbox")) or (S("SENDMAIL", "Send Mail")))
  MailFrameInset:ClearAllPoints()
  MailFrameInset:SetPoint("TOPLEFT", 4, id == 1 and -58 or -60)
  MailFrameInset:SetPoint("BOTTOMRIGHT", -6, id == 1 and 4 or 36)
  if id == 2 then SendMailFrame_Update() SetSendMailShowing(true) else SetSendMailShowing(false) end
  if id == 1 then HideUIPanel(OpenMailFrame) end
end
Tabs(MailFrame, "MailFrameTab", { S("INBOX", "Inbox"), S("SENDMAIL", "Send Mail") }, function(i) MailFrameTab_OnClick(nil, i) end)
SetSendMailShowing = rawget(_G, "SetSendMailShowing") or noop

-- Reading a letter (OpenMailFrame, beside the mailbox).
OpenMailFrame = Window("OpenMailFrame", 338, 424, S("OPEN_MAIL", "Open Mail"), "Interface\\MailFrame\\Mail-Icon")
OpenMailFrame:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 0, 0)
OpenMailFrame:ClearAllPoints()
OpenMailFrame:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 0, 0)
OpenMailFrame.Inset:ClearAllPoints()
OpenMailFrame.Inset:SetPoint("TOPLEFT", 4, -80); OpenMailFrame.Inset:SetPoint("BOTTOMRIGHT", -6, 26)
OpenMailSender = CreateFrame("Frame", "OpenMailSender", OpenMailFrame)
OpenMailSender:SetSize(250, 16); OpenMailSender:SetPoint("TOPLEFT", 64, -30)
OpenMailSender.Name = Text(OpenMailSender, "GameFontHighlight", nil, "OpenMailSenderName")
OpenMailSender.Name:SetPoint("LEFT")
OpenMailSubject = Text(OpenMailFrame, "GameFontNormal", nil, "OpenMailSubject")
OpenMailSubject:SetPoint("TOPLEFT", 64, -52); OpenMailSubject:SetWidth(250); OpenMailSubject:SetJustifyH("LEFT")
OpenMailBodyText = Text(OpenMailFrame, "GameFontBlack", nil, "OpenMailBodyText")
OpenMailBodyText:SetPoint("TOPLEFT", OpenMailFrame.Inset, "TOPLEFT", 12, -12); OpenMailBodyText:SetWidth(290)
OpenMailBodyText:SetJustifyH("LEFT"); OpenMailBodyText:SetTextColor(0.18, 0.12, 0.06)
OpenMailFrame.Stationery = Tex(OpenMailFrame.Inset, "BACKGROUND", nil, nil, "Interface\\Stationery\\StationeryTest1")
OpenMailFrame.Stationery:SetAllPoints()
OpenMailMoneyButton = ItemButton(OpenMailFrame, "OpenMailMoneyButton")
OpenMailMoneyButton:SetPoint("BOTTOMLEFT", OpenMailFrame.Inset, "BOTTOMLEFT", 12, 60)
OpenMailMoneyButton:SetScript("OnClick", function() if InboxFrame.openMailID then TakeInboxMoney(InboxFrame.openMailID) end end)
OpenMailFrame.OpenMailAttachments = {}
for a = 1, 7 do
  local b = ItemButton(OpenMailFrame, "OpenMailAttachmentButton" .. a)
  b:SetPoint("BOTTOMLEFT", OpenMailFrame.Inset, "BOTTOMLEFT", 12 + a * 41, 60)
  b:SetID(a)
  b:SetScript("OnClick", function(self) if InboxFrame.openMailID then TakeInboxItem(InboxFrame.openMailID, self:GetID()) end end)
  OpenMailFrame.OpenMailAttachments[a] = b
end
OpenMailAttachmentText = Text(OpenMailFrame, "GameFontNormal", S("TAKE_ATTACHMENTS", "Take Attachments"), "OpenMailAttachmentText")
OpenMailAttachmentText:SetPoint("BOTTOMLEFT", OpenMailFrame.Inset, "BOTTOMLEFT", 12, 102)
OpenMailReplyButton = PanelButton(OpenMailFrame, "OpenMailReplyButton", S("REPLY_MESSAGE", "Reply"), 82, 22)
OpenMailReplyButton:SetPoint("BOTTOMRIGHT", -176, 4)
OpenMailDeleteButton = PanelButton(OpenMailFrame, "OpenMailDeleteButton", S("DELETE", "Delete"), 82, 22)
OpenMailDeleteButton:SetPoint("BOTTOMRIGHT", -91, 4)
OpenMailCancelButton = PanelButton(OpenMailFrame, "OpenMailCancelButton", S("CLOSE", "Close"), 82, 22)
OpenMailCancelButton:SetPoint("BOTTOMRIGHT", -6, 4)
OpenMailCancelButton:SetScript("OnClick", function() HideUIPanel(OpenMailFrame) end)
OpenMailDeleteButton:SetScript("OnClick", function() if InboxFrame.openMailID then DeleteInboxItem(InboxFrame.openMailID) end end)
OpenMailReplyButton:SetScript("OnClick", function()
  local m = INBOX[InboxFrame.openMailID or 0]
  if not m then return end
  MailFrameTab_OnClick(nil, 2)
  SendMailNameEditBox:SetText(m.sender)
  SendMailSubjectEditBox:SetText("RE: " .. m.subject)
end)
OpenMailFrame:SetScript("OnHide", function() InboxFrame.openMailID = nil end)
function OpenMail_Update()
  local m = INBOX[InboxFrame.openMailID or 0]
  if not m then HideUIPanel(OpenMailFrame) return end
  OpenMailSender.Name:SetText(m.sender)
  OpenMailSubject:SetText(m.subject)
  OpenMailBodyText:SetText(m.invoice and ((AUCTION_SOLD_MAIL_SUBJECT and "" or "") .. "Sale price: " .. Money(m.money + 240) .. "\nDeposit: " .. Money(60) .. "\nAuction House cut: " .. Money(240)) or m.text)
  ShowItem(OpenMailMoneyButton, nil, nil, m.money > 0 and "Interface\\Icons\\INV_Misc_Coin_01" or nil)
  OpenMailMoneyButton:SetShown(m.money > 0)
  OpenMailMoneyButton.Count:SetText(m.money > 0 and Money(m.money) or "")
  for a, b in ipairs(OpenMailFrame.OpenMailAttachments) do
    local it = m.items[a]
    ShowItem(b, it and it[1], it and it[2])
    b:SetShown(it ~= nil)
  end
  OpenMailAttachmentText:SetShown(#m.items > 0 or m.money > 0)
  OpenMailReplyButton:SetEnabled(not m.invoice)
end
function InboxFrame_OnClick(_, index)
  local m = INBOX[index or 0]
  if not m then return end
  m.wasRead = true
  InboxFrame.openMailID = index
  ShowUIPanel(OpenMailFrame)
  OpenMailFrame:Show()
  OpenMail_Update()
  InboxFrame_Update()
end
MailFrame:SetScript("OnShow", function(self)
  Bags(true, self)
  MailFrameTab_OnClick(nil, 1)
  InboxFrame_Update()
end)
MailFrame:SetScript("OnHide", function(self)
  CloseMail()
  HideUIPanel(OpenMailFrame)
  OpenMailFrame:Hide()
  SendMailBodyEditBox:SetText(""); SendMailNameEditBox:SetText(""); SendMailSubjectEditBox:SetText("")
  SetSendMailShowing(false)
  Bags(false, self)
end)
for _, ev in ipairs({ "MAIL_INBOX_UPDATE", "PLAYER_MONEY" }) do MailFrame:RegisterEvent(ev) end
MailFrame:SetScript("OnEvent", function(self)
  if not self:IsShown() then return end
  InboxFrame_Update()
  if OpenMailFrame:IsShown() then OpenMail_Update() end
  if SendMailFrame:IsShown() then SendMailFrame_Update() end
end)
MailFrame_Show = function()
  ShowUIPanel(MailFrame)
  if not MailFrame:IsShown() then CloseMail() return end
  MailFrameTab_OnClick(nil, 1)
  InboxFrame_Update()
end
MailFrame_Hide = function() HideUIPanel(MailFrame) end

-- The mail API.
function GetInboxNumItems() return #INBOX, #INBOX end
function GetInboxHeaderInfo(i)
  local m = INBOX[i]
  if not m then return nil end
  local first = m.items[1]
  local icon = first and MOCK_ITEMS[first[1]].fdid or nil
  local count = 0
  for _ in pairs(m.items) do count = count + 1 end
  return icon, "Interface\\Icons\\INV_Misc_Note_01", m.sender, m.subject, m.money, 0, m.days, count > 0 and count or nil,
    m.wasRead, false, true, not m.invoice, false, first and first[2], first and MockItemLink(first[1])
end
function GetInboxText(i) local m = INBOX[i] if m then m.wasRead = true return m.text, nil, nil, false, m.invoice end end
function GetInboxInvoiceInfo(i)
  local m = INBOX[i]
  if not (m and m.invoice) then return nil end
  return "seller", "Linen Cloth", "Bob", 4800, 60, 240, 0, 0, 0, 0, 20
end
function GetInboxItem(i, a)
  local m = INBOX[i]
  local it = m and m.items[a]
  if not it then return nil end
  local d = MOCK_ITEMS[it[1]]
  return d.name, it[1], d.fdid, it[2], d.quality, true
end
function GetInboxItemLink(i, a) local m = INBOX[i] local it = m and m.items[a] return it and MockItemLink(it[1]) end
function HasNewMail() for _, m in ipairs(INBOX) do if not m.wasRead then return true end end return false end
function CheckInbox() fire("MAIL_INBOX_UPDATE") end
function TakeInboxMoney(i)
  local m = INBOX[i]
  if not (OPEN.mail and m and m.money > 0) then return end
  AddMoney(m.money)
  m.money = 0
  fire("MAIL_SUCCESS")
  fire("MAIL_INBOX_UPDATE")
end
function TakeInboxItem(i, a)
  local m = INBOX[i]
  local it = m and m.items[a]
  if not (OPEN.mail and it) then return end
  if not GiveItem(it[1], it[2]) then CHAT[#CHAT + 1] = "|cffff2020" .. (S("ERR_INV_FULL", "Inventory is full.")) .. "|r" return end
  table.remove(m.items, a)
  fire("MAIL_SUCCESS")
  fire("MAIL_INBOX_UPDATE")
end
function AutoLootMailItem(i)
  local m = INBOX[i]
  if not (OPEN.mail and m) then return end
  if m.money > 0 then TakeInboxMoney(i) end
  while m.items[1] do
    local before = #m.items
    TakeInboxItem(i, 1)
    if #m.items == before then break end
  end
  if m.money == 0 and #m.items == 0 and (m.text == "" or m.invoice) then DeleteInboxItem(i) end
end
function DeleteInboxItem(i)
  if not (OPEN.mail and INBOX[i]) then return end
  table.remove(INBOX, i)
  if InboxFrame.openMailID == i then HideUIPanel(OpenMailFrame) OpenMailFrame:Hide() end
  fire("MAIL_INBOX_UPDATE")
end
ReturnInboxItem = DeleteInboxItem
function InboxItemCanDelete() return true end

------------------------------------------------------------------------
-- AuctionHouseFrame (the modern one: 800x538, search bar, categories, Buy / Sell / Auctions)
------------------------------------------------------------------------
local AuctionHouseFrame = Window("AuctionHouseFrame", 800, 538, S("AUCTION_HOUSE_FRAME_TITLE", "Auction House"), "Interface\\Icons\\INV_Misc_Coin_01")
UIPanelWindows["AuctionHouseFrame"] = { area = "doublewide", pushable = 0, xoffset = 20, yoffset = 0 }
AuctionHouseFrame.Inset:Hide()
AuctionHouseFrameDisplayMode = AuctionHouseFrameDisplayMode or {
  Buy = { "CategoriesList", "SearchBar", "BrowseResultsFrame" },
  WoWTokenBuy = { "CategoriesList", "SearchBar", "WoWTokenResults" },
  CommoditiesBuy = { "CategoriesList", "SearchBar", "CommoditiesBuyFrame" },
  ItemBuy = { "CategoriesList", "SearchBar", "ItemBuyFrame" },
  CommoditiesSell = { "CommoditiesSellFrame", "CommoditiesSellList" },
  ItemSell = { "ItemSellFrame", "ItemSellList" },
  WoWTokenSell = { "WoWTokenSellFrame" },
  Auctions = { "AuctionsFrame" },
}
local AH_PARTS = {}
local function AHPart(key, kind, l, t, r, b)
  local f = CreateFrame(kind or "Frame", nil, AuctionHouseFrame)
  f:SetPoint("TOPLEFT", l, t)
  f:SetPoint("BOTTOMRIGHT", r, b)
  AuctionHouseFrame[key] = f
  AH_PARTS[#AH_PARTS + 1] = key
  return f
end
-- search bar across the top
local bar = AHPart("SearchBar", "Frame", 64, -24, -10, 0)
bar:ClearAllPoints()
bar:SetPoint("TOPLEFT", 64, -24)
bar:SetPoint("TOPRIGHT", -10, -24)
bar:SetHeight(40)
bar.SearchBox = CreateFrame("EditBox", nil, bar, "InputBoxTemplate")
bar.SearchBox:SetSize(250, 22); bar.SearchBox:SetPoint("LEFT", 120, 0); bar.SearchBox:SetAutoFocus(false)
bar.SearchBox.Instructions = Text(bar.SearchBox, "GameFontDisable", S("SEARCH", "Search"))
bar.SearchBox.Instructions:SetPoint("LEFT", 4, 0)
bar.FavoritesSearchButton = CreateFrame("Button", nil, bar)
bar.FavoritesSearchButton:SetSize(22, 22); bar.FavoritesSearchButton:SetPoint("LEFT", 92, 0)
bar.FavoritesSearchButton.Icon = Tex(bar.FavoritesSearchButton, "ARTWORK", nil, nil, nil, "auctionhouse-icon-favorite")
bar.FavoritesSearchButton.Icon:SetAllPoints()
bar.FilterButton = PanelButton(bar, nil, S("FILTER", "Filter"), 93, 22)
bar.FilterButton:SetPoint("LEFT", bar.SearchBox, "RIGHT", 6, 0)
bar.SearchButton = PanelButton(bar, nil, S("SEARCH", "Search"), 132, 22)
bar.SearchButton:SetPoint("LEFT", bar.FilterButton, "RIGHT", 6, 0)
-- categories down the left
local cats = AHPart("CategoriesList", "Frame", 4, -72, -630, 34)
cats.Background = Tex(cats, "BACKGROUND", nil, nil, nil, "auctionhouse-background-categories")
cats.Background:SetAllPoints()
local CATEGORIES = { S("AUCTION_CATEGORY_WEAPONS", "Weapons"), S("AUCTION_CATEGORY_ARMOR", "Armor"), S("AUCTION_CATEGORY_CONTAINERS", "Containers"),
  S("AUCTION_CATEGORY_CONSUMABLES", "Consumables"), S("AUCTION_CATEGORY_TRADE_GOODS", "Trade Goods"), S("AUCTION_CATEGORY_PROJECTILE", "Projectile"),
  S("AUCTION_CATEGORY_RECIPES", "Recipes"), S("AUCTION_CATEGORY_QUEST_ITEMS", "Quest Items"), S("AUCTION_CATEGORY_MISCELLANEOUS", "Miscellaneous") }
cats.buttons = {}
for i, name in ipairs(CATEGORIES) do
  local b = CreateFrame("Button", nil, cats)
  b:SetSize(152, 20); b:SetPoint("TOPLEFT", 8, -8 - (i - 1) * 21)
  b.Bg = Tex(b, "BACKGROUND", nil, nil, nil, "auctionhouse-nav-button")
  b.Bg:SetAllPoints()
  b.Text = Text(b, "GameFontNormalSmall", name)
  b.Text:SetPoint("LEFT", 10, 0)
  b:SetScript("OnClick", function() cats.selected = i bar:StartSearch() end)
  cats.buttons[i] = b
end
function cats:IsWoWTokenCategorySelected() return false end
function cats:GetSelectedCategory() return self.selected end
function AuctionHouseFrame:GetCategoriesList() return cats end
-- results on the right
local results = AHPart("BrowseResultsFrame", "Frame", 174, -72, -10, 34)
results.Background = Tex(results, "BACKGROUND", nil, nil, nil, "auctionhouse-background-index")
results.Background:SetAllPoints()
results.ItemList = CreateFrame("Frame", nil, results)
results.ItemList:SetAllPoints()
results.ItemList.ResultsText = Text(results.ItemList, "GameFontNormal", S("AUCTION_HOUSE_BROWSE_FAVORITES_TIP", "Search for items, or pick a category on the left."))
results.ItemList.ResultsText:SetPoint("CENTER")
results.ItemList.ResultsText:SetWidth(400)
for _, key in ipairs({ "WoWTokenResults", "CommoditiesBuyFrame", "ItemBuyFrame", "CommoditiesSellList", "ItemSellList", "WoWTokenSellFrame" }) do
  AHPart(key, "Frame", 174, -72, -10, 34):Hide()
end
local function SellPart(key, l, r)
  local f = AHPart(key, "Frame", l, -24, r, 34)
  f.Background = Tex(f, "BACKGROUND", nil, nil, nil, key == "ItemSellFrame" and "auctionhouse-background-sell-left" or "auctionhouse-background-sell-left")
  f.Background:SetAllPoints()
  f.Text = Text(f, "GameFontNormal", S("AUCTION_HOUSE_DROP_ITEM_INSTRUCTIONS", "Drop an item here to sell it."))
  f.Text:SetPoint("TOP", 0, -70); f.Text:SetWidth(260)
  f.GetItem = function() return nil end
  f:Hide()
  return f
end
SellPart("ItemSellFrame", 4, -440)
SellPart("CommoditiesSellFrame", 4, -440)
AuctionHouseFrame.WoWTokenSellFrame.GetItem = function() return nil end
local auctions = AHPart("AuctionsFrame", "Frame", 4, -24, -10, 34)
auctions.Background = Tex(auctions, "BACKGROUND", nil, nil, nil, "auctionhouse-background-auctions")
auctions.Background:SetAllPoints()
auctions.Text = Text(auctions, "GameFontNormal", S("AUCTION_HOUSE_NO_AUCTIONS", "You don't have any auctions up."))
auctions.Text:SetPoint("CENTER")
auctions:Hide()
AuctionHouseFrame.MoneyFrameBorder = CreateFrame("Frame", nil, AuctionHouseFrame)
AuctionHouseFrame.MoneyFrameBorder:SetSize(180, 24)
AuctionHouseFrame.MoneyFrameBorder:SetPoint("BOTTOMLEFT", 8, 6)
AuctionHouseFrame.MoneyFrameBorder.Text = Text(AuctionHouseFrame.MoneyFrameBorder, "GameFontHighlight")
AuctionHouseFrame.MoneyFrameBorder.Text:SetPoint("LEFT", 6, 0)
function AuctionHouseFrame:SetDisplayMode(mode)
  if type(mode) ~= "table" then return end
  local on = {}
  for _, key in ipairs(mode) do on[key] = true end
  for _, key in ipairs(AH_PARTS) do AuctionHouseFrame[key]:SetShown(on[key] == true) end
  self.displayMode = mode
end
function AuctionHouseFrame:GetDisplayMode() return self.displayMode end
function AuctionHouseFrame:SetSearchText(text) bar.SearchBox:SetText(text) end
function bar:StartSearch()
  local text = self.SearchBox:GetText() or ""
  local cat = cats.selected and CATEGORIES[cats.selected]
  CHAT[#CHAT + 1] = "[Auction House] searching: " .. text .. (cat and (" in " .. cat) or "")
  results.ItemList.ResultsText:SetText(S("BROWSE_NO_RESULTS", "No items found"))
  if C_AuctionHouse.SendBrowseQuery then pcall(C_AuctionHouse.SendBrowseQuery, { searchString = text, sorts = {}, filters = {} }) end
  fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
end
function bar:GetSearchString() return self.SearchBox:GetText() end
bar.SearchButton:SetScript("OnClick", function() bar:StartSearch() end)
bar.SearchBox:SetScript("OnEnterPressed", function() bar:StartSearch() end)
local MODES = { AuctionHouseFrameDisplayMode.Buy, AuctionHouseFrameDisplayMode.ItemSell, AuctionHouseFrameDisplayMode.Auctions }
Tabs(AuctionHouseFrame, "AuctionHouseFrameTab", { S("AUCTION_HOUSE_BUY_TAB", "Buy"), S("AUCTION_HOUSE_SELL_TAB", "Sell"), S("AUCTION_HOUSE_AUCTIONS_TAB", "Auctions") },
  function(i) AuctionHouseFrame:SetDisplayMode(MODES[i]) end)
AuctionHouseFrame.BuyTab, AuctionHouseFrame.SellTab, AuctionHouseFrame.AuctionsTab = AuctionHouseFrame.Tabs[1], AuctionHouseFrame.Tabs[2], AuctionHouseFrame.Tabs[3]
AuctionHouseFrameBuyTab, AuctionHouseFrameSellTab, AuctionHouseFrameAuctionsTab = AuctionHouseFrame.BuyTab, AuctionHouseFrame.SellTab, AuctionHouseFrame.AuctionsTab
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
AuctionHouseFrame:SetScript("OnShow", function(self)
  Bags(true, self)
  SelectTab(self, 1)
  self:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
  self.MoneyFrameBorder.Text:SetText(Money(MOCK_MONEY))
end)
AuctionHouseFrame:SetScript("OnHide", function(self)
  C_AuctionHouse.CloseAuctionHouse()
  Bags(false, self)
end)
AuctionHouseFrame:RegisterEvent("PLAYER_MONEY")
AuctionHouseFrame:SetScript("OnEvent", function(self) self.MoneyFrameBorder.Text:SetText(Money(MOCK_MONEY)) end)

------------------------------------------------------------------------
-- CharacterFrame (Forever: 631x484 with the stats pane, PaperDollFrame and side mode tabs)
------------------------------------------------------------------------
CHARACTERFRAME_SUBFRAMES = { "PaperDollFrame", "ReputationFrame", "TokenFrame", "PVPRankFrame", "SkillsFrame", "StatisticsFrame" }
CHARACTER_FRAME_WIDTH, CHARACTER_FRAME_HEIGHT, CHARACTER_FRAME_COLLAPSED_WIDTH = 631, 484, 398
local CharacterFrame = Window("CharacterFrame", CHARACTER_FRAME_WIDTH, CHARACTER_FRAME_HEIGHT, UnitName("player"), "unit:player")
UIPanelWindows["CharacterFrame"] = UIPanelWindows["CharacterFrame"] or { area = "left", pushable = 3, whileDead = 1 }
CharacterFrame.TitleText:SetTextColor(1, 1, 1)
CharacterFrame.Inset:ClearAllPoints()
CharacterFrame.Inset:SetPoint("TOPLEFT", 4, -60)
CharacterFrame.Inset:SetPoint("BOTTOMLEFT", 4, 4)
CharacterFrame.Inset:SetWidth(CHARACTER_FRAME_COLLAPSED_WIDTH - 10)
CharacterFrame.LeftPaneHost = CreateFrame("Frame", nil, CharacterFrame)
CharacterFrame.LeftPaneHost:SetPoint("TOPLEFT")
CharacterFrame.LeftPaneHost:SetPoint("BOTTOMLEFT")
CharacterFrame.LeftPaneHost:SetWidth(CHARACTER_FRAME_COLLAPSED_WIDTH)
CharacterFrame.InsetRight = Inset(CharacterFrame, "CharacterFrameInsetRight")
CharacterFrame.InsetRight:SetPoint("TOPLEFT", CharacterFrame.Inset, "TOPRIGHT", 2, 0)
CharacterFrame.InsetRight:SetPoint("BOTTOMRIGHT", -4, 4)
CharacterLevelText = Text(CharacterFrame, "GameFontHighlightSmall", nil, "CharacterLevelText")
CharacterLevelText:SetPoint("TOP", CharacterFrame.LeftPaneHost, "TOP", 0, -36)
do
  local race, _, _ = UnitRace("player")
  local class = UnitClass("player")
  CharacterLevelText:SetText((S("LEVEL", "Level")) .. " " .. UnitLevel("player") .. " " .. (race or "") .. " " .. (class or ""))
end
-- the subframes; PaperDollFrame holds the slots and the model
for _, name in ipairs(CHARACTERFRAME_SUBFRAMES) do
  local f = CreateFrame("Frame", name, CharacterFrame)
  f:SetAllPoints()
  f:Hide()
  if name ~= "PaperDollFrame" then
    f.Note = Text(f, "GameFontHighlight", nil)
    f.Note:SetPoint("TOP", CharacterFrame.Inset, "TOP", 0, -30)
  end
end
ReputationFrame.Note:SetText(S("REPUTATION", "Reputation"))
SkillsFrame.Note:SetText(S("SKILLS", "Skills"))
PVPRankFrame.Note:SetText(S("PVP", "PvP"))
TokenFrame.Note:SetText(S("CURRENCY", "Currency"))
StatisticsFrame.Note:SetText(S("STATISTICS", "Statistics"))
PaperDollItemsFrame = CreateFrame("Frame", "PaperDollItemsFrame", PaperDollFrame)
PaperDollItemsFrame:SetAllPoints(CharacterFrame.Inset)
PaperDollFrame.ItemsFrame = PaperDollItemsFrame
CharacterModelScene = CreateFrame("Frame", "CharacterModelScene", PaperDollFrame)
CharacterModelScene:SetPoint("TOPLEFT", CharacterFrame.Inset, "TOPLEFT", 52, -66)
CharacterModelScene:SetPoint("BOTTOMRIGHT", CharacterFrame.Inset, "BOTTOMRIGHT", -52, 60)
CharacterModelScene.ControlFrame = CreateFrame("Frame", nil, CharacterModelScene)
CharacterModelScene.ControlFrame:SetSize(120, 20)
CharacterModelScene.ControlFrame:SetPoint("TOP", 0, -4)
CharacterModelScene.ControlFrame:Hide()
do -- the race background behind the model, in four pieces like the game
  local race = select(2, UnitRace("player")) or "Human"
  local function Piece(key, n, point, rel, relPoint)
    local t = Tex(CharacterModelScene, "BACKGROUND", nil, nil, "Interface\\DressUpFrame\\DressUpBackground-" .. race .. n)
    _G["CharacterModelFrameBackground" .. key] = t
    t:SetPoint(point, CharacterModelScene, relPoint or point)
    return t
  end
  local tl = Piece("TopLeft", 1, "TOPLEFT")
  tl:SetPoint("BOTTOMRIGHT", CharacterModelScene, "BOTTOMRIGHT", -52, 90)
  local tr = Piece("TopRight", 2, "TOPRIGHT")
  tr:SetPoint("BOTTOMLEFT", tl, "BOTTOMRIGHT")
  local bl = Piece("BotLeft", 3, "BOTTOMLEFT")
  bl:SetPoint("TOPRIGHT", tl, "BOTTOMRIGHT")
  local br = Piece("BotRight", 4, "BOTTOMRIGHT")
  br:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT")
end
-- The slots, like the classic paper doll: 8 down the left, 8 down the right, weapons under it.
local SLOTS = {
  { "HeadSlot", 1, "Head" }, { "NeckSlot", 2, "Neck" }, { "ShoulderSlot", 3, "Shoulder" }, { "BackSlot", 15, "Chest" },
  { "ChestSlot", 5, "Chest" }, { "ShirtSlot", 4, "Shirt" }, { "TabardSlot", 19, "Tabard" }, { "WristSlot", 9, "Wrists" },
  { "HandsSlot", 10, "Hands" }, { "WaistSlot", 6, "Waist" }, { "LegsSlot", 7, "Legs" }, { "FeetSlot", 8, "Feet" },
  { "Finger0Slot", 11, "Finger" }, { "Finger1Slot", 12, "Finger" }, { "Trinket0Slot", 13, "Trinket" }, { "Trinket1Slot", 14, "Trinket" },
  { "MainHandSlot", 16, "MainHand" }, { "SecondaryHandSlot", 17, "SecondaryHand" }, { "RangedSlot", 18, "Ranged" }, { "AmmoSlot", 0, "Ammo" },
}
local SLOT_INFO = {}
for _, s in ipairs(SLOTS) do SLOT_INFO[s[1]] = { s[2], "Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. s[3] } end
SLOT_INFO.RelicSlot = { 18, "Interface\\PaperDoll\\UI-PaperDoll-Slot-Relic" }
do local up = {} for k, v in pairs(SLOT_INFO) do up[k:upper()] = v end for k, v in pairs(up) do SLOT_INFO[k] = v end end
-- The real slot ids and empty-slot pictures; the name in any case ("AMMOSLOT"), like the game.
function GetInventorySlotInfo(name)
  local key = tostring(name):upper():gsub("^CHARACTER", "")
  local info = SLOT_INFO[name] or SLOT_INFO[key]
  if not info then error("Invalid inventory slot in GetInventorySlotInfo", 2) end
  return info[1], info[2], false
end
GetInventoryItemTexture = rawget(_G, "GetInventoryItemTexture") or function(unit, slot)
  local id = GetInventoryItemID(unit, slot)
  return id and (MOCK_ITEMS[id] and MOCK_ITEMS[id].fdid or C_Item.GetItemIconByID(id)) or nil
end
GetInventoryItemCount = rawget(_G, "GetInventoryItemCount") or function() return 0 end
UnitUsesAmmo = rawget(_G, "UnitUsesAmmo") or function() local _, c = UnitClass("player") return c == "HUNTER" or c == "ROGUE" or c == "WARRIOR" end
CharacterFrame.slotButtons = {}
local function SlotButton(def)
  local name = "Character" .. def[1]
  local b = ItemButton(PaperDollItemsFrame, name, nil, nil)
  b:SetID(def[2])
  b.slotName = def[1]
  b.IconBorder:Hide()
  b.ignoreTexture = Tex(b, "OVERLAY")
  b.ignoreTexture:SetAllPoints(); b.ignoreTexture:Hide()
  b.Frame = Under(b, Tex(b, "BACKGROUND", 46, 46, "Interface\\Buttons\\UI-EmptySlot"))
  b.Frame:SetPoint("CENTER")
  function b:Refresh()
    local id = GetInventoryItemID("player", self:GetID())
    local tex = id and GetInventoryItemTexture("player", self:GetID())
    if id and MOCK_ITEMS[id] then tex = MOCK_ITEMS[id].icon end
    if tex then
      self.icon:SetTexture(tex)
      self.hasItem = true
    else
      self.icon:SetTexture(SLOT_INFO[self.slotName][2])
      self.hasItem = nil
    end
    self.icon:Show()
  end
  b:SetScript("OnClick", function(self, button)
    if button == "LeftButton" and PickupInventoryItem then pcall(PickupInventoryItem, self:GetID()) end
  end)
  CharacterFrame.slotButtons[#CharacterFrame.slotButtons + 1] = b
  return b
end
do
  local left, right, prevL, prevR
  for i, def in ipairs(SLOTS) do
    local b = SlotButton(def)
    if i <= 8 then
      if prevL then b:SetPoint("TOPLEFT", prevL, "BOTTOMLEFT", 0, -4) else b:SetPoint("TOPLEFT", PaperDollItemsFrame, "TOPLEFT", 4, -2) end
      prevL = b
    elseif i <= 16 then
      if prevR then b:SetPoint("TOPLEFT", prevR, "BOTTOMLEFT", 0, -4) else b:SetPoint("TOPRIGHT", PaperDollItemsFrame, "TOPRIGHT", -4, -2) end
      prevR = b
    end
  end
  -- PaperDollItemSlotButton_OnLoad: main hand at the bottom of the left pane, the rest beside it
  local ammo = UnitUsesAmmo("player")
  CharacterMainHandSlot:SetPoint("BOTTOM", CharacterFrame.LeftPaneHost, "BOTTOM", ammo and -60 or -40, 30)
  CharacterSecondaryHandSlot:SetPoint("TOPLEFT", CharacterMainHandSlot, "TOPRIGHT", 5, 0)
  CharacterRangedSlot:SetPoint("TOPLEFT", CharacterSecondaryHandSlot, "TOPRIGHT", 5, 0)
  CharacterAmmoSlot:SetPoint("TOPLEFT", CharacterRangedSlot, "TOPRIGHT", 5, 0)
  CharacterAmmoSlot:SetSize(28, 28)
  CharacterAmmoSlot:SetShown(ammo)
end
local function RefreshSlots() for _, b in ipairs(CharacterFrame.slotButtons) do b:Refresh() end end
PaperDollFrame:SetScript("OnShow", RefreshSlots)
PaperDollFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
PaperDollFrame:RegisterEvent("UNIT_INVENTORY_CHANGED")
PaperDollFrame:SetScript("OnEvent", function(self) if self:IsVisible() then RefreshSlots() end end)
-- The stats pane on the right.
CharacterStatsPane = CreateFrame("Frame", "CharacterStatsPane", CharacterFrame.InsetRight)
CharacterStatsPane:SetAllPoints()
CharacterStatsPaneScrollBox = CreateFrame("Frame", "CharacterStatsPaneScrollBox", CharacterStatsPane)
CharacterStatsPaneScrollBox:SetAllPoints()
CharacterStatsPaneScrollBox.ClassBackground = Tex(CharacterStatsPaneScrollBox, "BACKGROUND")
CharacterStatsPaneScrollBox.ClassBackground:SetAtlas("ui-character-info-" .. string.lower(select(2, UnitClass("player")) or "mage") .. "-bg-c60")
CharacterStatsPaneScrollBox.ClassBackground:SetAllPoints()
do
  local rows = {
    { S("STAT_CATEGORY_ATTRIBUTES", "Attributes") },
    { S("SPELL_STAT1_NAME", "Strength"), "32" }, { S("SPELL_STAT2_NAME", "Agility"), "38" }, { S("SPELL_STAT3_NAME", "Stamina"), "142" },
    { S("SPELL_STAT4_NAME", "Intellect"), "261" }, { S("SPELL_STAT5_NAME", "Spirit"), "153" }, { S("ARMOR", "Armor"), "812" },
    { S("STAT_CATEGORY_SPELL", "Spell") },
    { S("STAT_SPELLDAMAGE", "Bonus Damage"), "418" }, { S("STAT_SPELLHEALING", "Bonus Healing"), "120" },
    { S("STAT_SPELLHIT", "Hit Chance"), "6.00%" }, { S("SPELL_CRIT_CHANCE", "Crit Chance"), "9.12%" }, { S("MANA_REGEN", "Mana Regen"), "42" },
  }
  local y = -16
  for _, r in ipairs(rows) do
    if not r[2] then
      local h = Text(CharacterStatsPaneScrollBox, "GameFontNormal", r[1])
      h:SetPoint("TOP", 0, y)
      y = y - 24
    else
      local l = Text(CharacterStatsPaneScrollBox, "GameFontNormalSmall", r[1])
      l:SetPoint("TOPLEFT", 18, y)
      local v = Text(CharacterStatsPaneScrollBox, "GameFontHighlightSmall", r[2])
      v:SetPoint("TOPRIGHT", -18, y)
      y = y - 17
    end
  end
end
-- Side mode tabs (Character, Reputation, Skills, PvP, Currency, Statistics).
local MODE_ICONS = { nil, "Interface\\ICONS\\INV_SideTab_Reputation2_c60", "Interface\\ICONS\\Ability_Racial_JackofAllTrades",
  UnitFactionGroup("player") == "Alliance" and "Interface\\ICONS\\INV_SideTab_Honor_Alliance_c60" or "Interface\\ICONS\\INV_SideTab_Honor_Horde_c60",
  "Interface\\ICONS\\INV_SideTab_Currency_c60", "Interface\\ICONS\\INV_SideTab_Stats_c60" }
local MODE_FRAMES = { "PaperDollFrame", "ReputationFrame", "SkillsFrame", "PVPRankFrame", "TokenFrame", "StatisticsFrame" }
CHARACTER_FRAME_TAB = CHARACTER_FRAME_TAB or { Character = 1, Reputation = 2, Skills = 3, PVP = 4, Currency = 5, Statistics = 6 }
CharacterFrame.ModeTabs = CreateFrame("Frame", nil, CharacterFrame)
CharacterFrame.ModeTabs:SetPoint("TOPLEFT", CharacterFrame, "TOPRIGHT", 0, -36)
CharacterFrame.ModeTabs:SetSize(43, 300)
CharacterFrame.ModeTabs.Tabs = {}
CharacterFrame.Tab = CHARACTER_FRAME_TAB
for i, frameName in ipairs(MODE_FRAMES) do
  local t = SideTab(CharacterFrame.ModeTabs, "CharacterFrameModeTab" .. i, MODE_ICONS[i] or "Interface\\CharacterFrame\\TemporaryPortrait-Male-Human")
  t:SetID(i)
  t.frameName = frameName
  t:SetScript("OnClick", function(self) ToggleCharacter(self.frameName, true) end)
  CharacterFrame.ModeTabs.Tabs[i] = t
end
CharacterFrame.ModeTabs.CharacterTab = CharacterFrame.ModeTabs.Tabs[1]
CharacterFrameModeTab5:Hide() -- Currency: only with currencies
do
  local prev
  for _, t in ipairs(CharacterFrame.ModeTabs.Tabs) do
    if t:IsShown() then
      if prev then t:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -2) else t:SetPoint("TOPLEFT", CharacterFrame.ModeTabs, "TOPLEFT") end
      prev = t
    end
  end
end
local TITLES = { ReputationFrame = S("REPUTATION", "Reputation"), TokenFrame = S("CURRENCY", "Currency"), PVPRankFrame = S("PVP", "PvP"),
  SkillsFrame = S("SKILLS", "Skills"), StatisticsFrame = S("STATISTICS", "Statistics") }
function CharacterFrame:GetTab(id) return self.ModeTabs.Tabs[id] end
function CharacterFrame:ShowSubFrame(frameName)
  self.activeSubframe = frameName
  for _, v in ipairs(CHARACTERFRAME_SUBFRAMES) do if v ~= frameName then _G[v]:Hide() end end
  for _, v in ipairs(CHARACTERFRAME_SUBFRAMES) do if v == frameName then _G[v]:Show() end end
end
function CharacterFrame:RefreshDisplay()
  local sub = self.activeSubframe
  self:SetTitle(TITLES[sub] or UnitName("player"))
  if TITLES[sub] then self.TitleText:SetTextColor(1, 0.82, 0) else self.TitleText:SetTextColor(1, 1, 1) end
  for _, t in ipairs(self.ModeTabs.Tabs) do
    t:SetChecked(t.frameName == sub)
    if t.frameName == sub then self.selectedTab = t:GetID() end
  end
end
function CharacterFrame:UpdateSize() self:SetSize(CHARACTER_FRAME_WIDTH, CHARACTER_FRAME_HEIGHT) end
function CharacterFrame:IsRightPaneCollapsed() return false end
function CharacterFrame:GetStatsPane() return CharacterStatsPane end
CharacterFrame:SetScript("OnShow", function(self)
  if EventRegistry then EventRegistry:TriggerEvent("CharacterFrame.Show") end
end)
CharacterFrame:SetScript("OnHide", function(self)
  PaperDollFrame.currentSideBar = nil
  if EventRegistry then EventRegistry:TriggerEvent("CharacterFrame.Hide") end
end)
-- Like Camelot's ToggleCharacter: shows that subframe, or closes the window when it's showing.
function ToggleCharacter(tab, onlyShow)
  local sub = _G[tab]
  if not sub or sub.hidden then return end
  if CharacterFrame:IsShown() then
    if sub:IsShown() then
      if not onlyShow then HideUIPanel(CharacterFrame) end
    else
      CharacterFrame:ShowSubFrame(tab)
    end
  else
    CharacterFrame:ShowSubFrame(tab)
    ShowUIPanel(CharacterFrame)
  end
  CharacterFrame:RefreshDisplay()
end
CharacterFrame:ShowSubFrame("PaperDollFrame")
CharacterFrame:RefreshDisplay()

------------------------------------------------------------------------
-- Opening through Blizzard's PlayerInteractionFrameManager (loaded before this file), or our
-- own small one when it isn't there.
------------------------------------------------------------------------
local SHOW = { [PIT.Banker] = BankFrame_Open, [PIT.Merchant] = MerchantFrame_MerchantShow, [PIT.MailInfo] = MailFrame_Show,
  [PIT.Auctioneer] = function() ShowUIPanel(AuctionHouseFrame) end }
local HIDE = { [PIT.Merchant] = MerchantFrame_MerchantClosed, [PIT.MailInfo] = MailFrame_Hide }
if type(rawget(_G, "RegisterPlayerInteraction")) == "function" then
  for t, show in pairs(SHOW) do
    local frame = t == PIT.Banker and "BankFrame" or t == PIT.Merchant and "MerchantFrame" or t == PIT.MailInfo and "MailFrame" or "AuctionHouseFrame"
    RegisterPlayerInteraction(t, { frame = frame, showFunc = show, hideFunc = HIDE[t] })
  end
else
  local m = CreateFrame("Frame")
  m:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
  m:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
  m:SetScript("OnEvent", function(_, ev, t)
    if ev == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then if SHOW[t] then SHOW[t]() end
    else
      local fn = HIDE[t]
      if fn then fn() else
        local f = t == PIT.Banker and BankFrame or t == PIT.Auctioneer and AuctionHouseFrame
        if f then HideUIPanel(f) end
      end
    end
  end)
end

------------------------------------------------------------------------
-- Using a container item: at the bank it moves between bags and bank, at a vendor it sells.
------------------------------------------------------------------------
do
  local use = C_Container.UseContainerItem
  C_Container.UseContainerItem = function(b, s, ...)
    local link = BAGS[b] and BAGS[b][s]
    if link and OPEN.bank and (IsBank(b) or (b >= 0 and b <= 4)) then
      local to = IsBank(b) and PLAYER_BAGS or { MOCK_BANK_TAB }
      local tb, ts = FreeSlot(to)
      if not tb then CHAT[#CHAT + 1] = "|cffff2020" .. (S("ERR_INV_FULL", "Inventory is full.")) .. "|r" return end
      local id, count = IdOf(link), Counts(b)[s]
      BAGS[tb][ts] = link; Counts(tb)[ts] = count
      Put(b, s, nil)
      for _, bag in ipairs({ b, tb }) do
        if bag == MOCK_BANK_TAB then fire("PLAYERBANKSLOTS_CHANGED", bag == b and s or ts) end
        fire("BAG_UPDATE", bag)
      end
      fire("BAG_UPDATE_DELAYED")
      return
    end
    if link and OPEN.vendor and b >= 0 and b <= 4 then SellFromBag(b, s) return end
    return use(b, s, ...)
  end
  UseContainerItem = C_Container.UseContainerItem
end
