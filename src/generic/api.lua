-- Addon Mockery Forever generic fake game: the common game API every addon touches, as safe stand-ins.
-- One made-up level 60 character with empty bags, no group, out of combat. Anything not here is
-- stubbed when an addon first calls it (missing.lua) and listed as "Missing API".

-- The addon's toc (addonmock.js sets TOC_VERSION, TOC_TITLE, ADDON_NAME).
C_AddOns = {
  GetAddOnMetadata = function(name, key)
    local meta = ADDON_META and ADDON_META[name]
    if meta then return meta[key] end
    if key == "Version" then return TOC_VERSION end
    if key == "Title" then return TOC_TITLE end
  end,
  IsAddOnLoaded = function(name)
    for _, n in ipairs(LOADED_ADDONS or { ADDON_NAME }) do if n == name then return true end end
    return false
  end,
  GetNumAddOns = function() return #(LOADED_ADDONS or { 1 }) end,
  LoadAddOn = function() return false, "MISSING" end,
}
GetAddOnMetadata = C_AddOns.GetAddOnMetadata
IsAddOnLoaded = C_AddOns.IsAddOnLoaded

-- The character.
function UnitName(unit) if unit == "player" then return "Tester" end end
function UnitFullName(unit) if unit == "player" then return "Tester", "Mockrealm" end end
function UnitClass(unit) if unit == "player" then return "Mage", "MAGE", 8 end end
function UnitRace(unit) if unit == "player" then return "Human", "Human", 1 end end
function UnitSex() return 2 end
function UnitLevel(unit) return unit == "player" and 60 or 0 end
function UnitGUID(unit) if unit == "player" then return "Player-1-00000001" end end
function UnitExists(unit) return unit == "player" end
function UnitIsPlayer(unit) return unit == "player" end
function UnitIsUnit(a, b) return a == b end
function UnitFactionGroup() return "Alliance", "Alliance" end
function UnitHealth() return 1000 end
function UnitHealthMax() return 1000 end
function UnitPower() return 800 end
function UnitPowerMax() return 1000 end
function UnitAffectingCombat() return false end
function GetRealmName() return "Mockrealm" end
function GetLocale() return "enUS" end
function InCombatLockdown() return false end
function IsInGuild() return false end
function IsInGroup() return false end
function IsInRaid() return false end
function GetNumGroupMembers() return 0 end
function GetMoney() return 1234567 end
function IsShiftKeyDown() return false end
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
function IsModifiedClick() return false end
function GetCursorPosition() return 960, 540 end
function GetScreenWidth() return 1920 end
function GetScreenHeight() return 1080 end
function GetBuildInfo() return "1.16.1", "60000", "Jan 1 2026", 11601 end
function GetServerTime() return time() end
function GetCurrentRegion() return 1 end
function GetCurrentRegionName() return "US" end
RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, colorStr = "ffffffff" } end })
LOCALIZED_CLASS_NAMES_MALE = { MAGE = "Mage", WARRIOR = "Warrior", PRIEST = "Priest", ROGUE = "Rogue", DRUID = "Druid",
  HUNTER = "Hunter", PALADIN = "Paladin", SHAMAN = "Shaman", WARLOCK = "Warlock" }
YES, NO, OKAY, CANCEL, ACCEPT, CLOSE = "Yes", "No", "Okay", "Cancel", "Accept", "Close"
NUM_BAG_SLOTS = 4
INVSLOT_AMMO, INVSLOT_HEAD, INVSLOT_NECK, INVSLOT_SHOULDER, INVSLOT_BODY, INVSLOT_CHEST = 0, 1, 2, 3, 4, 5
INVSLOT_WAIST, INVSLOT_LEGS, INVSLOT_FEET, INVSLOT_WRIST, INVSLOT_HAND = 6, 7, 8, 9, 10
INVSLOT_FINGER1, INVSLOT_FINGER2, INVSLOT_TRINKET1, INVSLOT_TRINKET2 = 11, 12, 13, 14
INVSLOT_BACK, INVSLOT_MAINHAND, INVSLOT_OFFHAND, INVSLOT_RANGED, INVSLOT_TABARD = 15, 16, 17, 18, 19
INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED = 1, 19
BACKPACK_CONTAINER, BANK_CONTAINER = 0, nil -- Forever has no BANK_CONTAINER: bank tabs are bag IDs 6+

-- Bags: five empty ones.
BAGS, SIZES = {}, { [0] = 16, [1] = 16, [2] = 16, [3] = 16, [4] = 16 }
for b in pairs(SIZES) do BAGS[b] = {} end
C_Container = {
  GetContainerNumSlots = function(b) return SIZES[b] or 0 end,
  GetContainerItemLink = function(b, s) return BAGS[b] and BAGS[b][s] end,
  GetContainerItemInfo = function(b, s) if BAGS[b] and BAGS[b][s] then return { stackCount = 1, hyperlink = BAGS[b][s] } end end,
  GetContainerItemID = function(b, s) local l = BAGS[b] and BAGS[b][s]; return l and tonumber(l:match("item:(%d+)")) end,
  GetContainerNumFreeSlots = function(b) local n = 0 for s = 1, SIZES[b] or 0 do if not BAGS[b][s] then n = n + 1 end end return n, 0 end,
  PickupContainerItem = function() end,
  UseContainerItem = function() end,
}
function GetInventoryItemLink() return nil end
function GetInventoryItemID() return nil end
function GetInventorySlotInfo(name) return 0, "" end

-- Items and spells: unknown, but answered without errors.
C_Item = {
  GetItemInfo = function() return nil end,
  GetItemInfoInstant = function(item) local id = tonumber(tostring(item):match("(%d+)")) return id, "", "", "" end,
  GetItemIconByID = function() return 134400 end,
  GetItemQualityByID = function() return 1 end,
  GetItemNameByID = function() return nil end,
  RequestLoadItemDataByID = function() end,
  GetItemInventoryTypeByID = function() return 0 end,
}
GetItemInfo = C_Item.GetItemInfo
GetItemInfoInstant = C_Item.GetItemInfoInstant
C_Spell = { GetSpellInfo = function() return nil end, GetSpellTexture = function() return 136243 end, GetSpellName = function() return nil end }
GetSpellInfo = function() return nil end
GetSpellTexture = C_Spell.GetSpellTexture
Item = { CreateFromItemID = function() return { ContinueOnItemLoad = function(_, fn) if fn then fn() end end, IsItemEmpty = function() return true end } end }
ITEM_QUALITY_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, hex = "|cffffffff" } end })

-- More of the game that addons often ask about, with plain answers: logged in, no friends online,
-- no auras, not in a raid map, no talents spent, every event name is valid.
function IsLoggedIn() return true end
UnitNameUnmodified = UnitName
C_EventUtils = { IsEventValid = function() return true end }
C_BattleNet = { SendGameData = function() end, GetFriendNumGameAccounts = function() return 0 end, GetAccountInfoByID = function() return nil end }
BNSendGameData = C_BattleNet.SendGameData
BNGetNumFriends = function() return 0, 0 end
C_Engraving = { IsEngravingEnabled = function() return false end }
C_TradeSkillUI = { GetTradeSkillDisplayName = function(line) return tostring(line or "") end, GetAllRecipeIDs = function() return {} end,
  GetBaseProfessionInfo = function() return { professionID = 0, professionName = "" } end, IsTradeSkillReady = function() return false end }
C_SkillInfo = { GetSkillLineInfoByID = function() return nil end }
C_SpellBook = { IsSpellKnown = function() return false end, IsSpellInSpellBook = function() return false end }
IsSpellKnown = C_SpellBook.IsSpellKnown
C_QuestLog = { GetTitleForQuestID = function() return nil end, IsQuestFlaggedCompleted = function() return false end, GetNumQuestLogEntries = function() return 0, 0 end }
C_Traits = setmetatable({}, { __index = function() return function() return nil end end })
C_ClassTalents = { GetActiveConfigID = function() return nil end }
C_FriendList = { GetNumFriends = function() return 0 end, GetNumOnlineFriends = function() return 0 end, GetFriendInfoByIndex = function() return nil end }
C_Map = { GetBestMapForUnit = function() return 1458 end, GetMapInfo = function(id) return { mapID = id, name = "Undercity", mapType = 3 } end,
  GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.5 end } end }
C_UnitAuras = { GetAuraDataByIndex = function() return nil end, GetPlayerAuraBySpellID = function() return nil end }
GetZoneText, GetRealZoneText, GetSubZoneText, GetMinimapZoneText = function() return "Undercity" end, function() return "Undercity" end, function() return "" end, function() return "Undercity" end

-- Chat and addon messages: recorded, never sent anywhere.
SENT = {}
C_ChatInfo = {
  RegisterAddonMessagePrefix = function() return true end,
  IsAddonMessagePrefixRegistered = function() return true end,
  SendAddonMessage = function(prefix, msg, channel, target) SENT[#SENT + 1] = { prefix = prefix, msg = msg, channel = channel, target = target } return true end,
}
SendAddonMessage = C_ChatInfo.SendAddonMessage
SendChatMessage = function(msg, kind) CHAT[#CHAT + 1] = "[You " .. tostring(kind or "SAY") .. "] " .. tostring(msg) end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) CHAT[#CHAT + 1] = m end }
ChatFrame1 = DEFAULT_CHAT_FRAME
function ChatFrame_AddMessageEventFilter() end
function ChatFrame_RemoveMessageEventFilter() end
function ChatEdit_InsertLink() return false end
function ChatEdit_GetActiveWindow() return nil end
function ChatFrame_OpenChat() end
function SetItemRef() end
CHANNELS = {}
function GetChannelName(name) return CHANNELS[name] or 0 end
function JoinTemporaryChannel(name) CHANNELS[name] = 5 end
function JoinChannelByName(name) CHANNELS[name] = 5 end
function LeaveChannelByName(name) CHANNELS[name] = nil end
function GetChannelList() return 1, "General", false end

-- Strings and tables the game adds.
function strtrim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
function strsplit(sep, s, limit)
  local out = {}
  for part in (tostring(s) .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
  return table.unpack(out)
end
function strjoin(sep, ...) return table.concat({ ... }, sep) end
strlower, strupper, strlen, strsub, strfind, strmatch, gsub, format = string.lower, string.upper, string.len, string.sub, string.find, string.match, string.gsub, string.format
floor, ceil, abs, max, min, random, sqrt = math.floor, math.ceil, math.abs, math.max, math.min, math.random, math.sqrt
-- The rest of WoW's Lua shortcuts (the game's Lua 5.1 has these as globals; trig is in degrees).
strchar, strbyte, strrep, strrev, gmatch = string.char, string.byte, string.rep, string.reverse, string.gmatch
function strconcat(...) local t = {} for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end return table.concat(t) end
function strlenutf8(s) local n = 0 for _ in tostring(s):gmatch("[^\128-\191]") do n = n + 1 end return n end
function strcmputf8i(a, b) a, b = tostring(a):lower(), tostring(b):lower() return a < b and -1 or a > b and 1 or 0 end
function tostringall(...) local t = {} for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end return table.unpack(t, 1, select("#", ...)) end
string.split, string.trim, string.join = function(s, sep, limit) return strsplit(sep, s, limit) end, strtrim, function(sep, ...) return strjoin(sep, ...) end
getn = function(t) return #t end
foreach = function(t, fn) for k, v in pairs(t) do local r = fn(k, v) if r ~= nil then return r end end end
foreachi = function(t, fn) for i, v in ipairs(t) do local r = fn(i, v) if r ~= nil then return r end end end
sort = table.sort
mod, fmod, exp, log, pow = math.fmod, math.fmod, math.exp, math.log, function(a, b) return a ^ b end
log10 = function(x) return math.log(x, 10) end
frexp = math.frexp or function(x) if x == 0 then return 0, 0 end local e = math.floor(math.log(math.abs(x), 2)) + 1 return x / 2 ^ e, e end
ldexp = math.ldexp or function(m, e) return m * 2 ^ e end
local rad, deg = math.pi / 180, 180 / math.pi
sin, cos, tan = function(d) return math.sin(d * rad) end, function(d) return math.cos(d * rad) end, function(d) return math.tan(d * rad) end
asin, acos, atan = function(x) return math.asin(x) * deg end, function(x) return math.acos(x) * deg end, function(x) return math.atan(x) * deg end
atan2 = function(y, x) return math.atan(y, x) * deg end
PI = math.pi
function debugstack() return "" end
function debugprofilestop() return NOW * 1000 end
bit = bit or {}
bit.band = function(a, ...) a = math.floor(a) for _, b in ipairs({ ... }) do a = a & math.floor(b) end return a end
bit.bor = function(a, ...) a = math.floor(a) for _, b in ipairs({ ... }) do a = a | math.floor(b) end return a end
bit.bxor = function(a, ...) a = math.floor(a) for _, b in ipairs({ ... }) do a = a ~ math.floor(b) end return a end
bit.bnot = function(a) return (~math.floor(a)) & 0xFFFFFFFF end
bit.lshift = function(a, n) return (math.floor(a) << n) & 0xFFFFFFFF end
bit.rshift = function(a, n) return (math.floor(a) & 0xFFFFFFFF) >> n end
bit.arshift = function(a, n) a = math.floor(a) if a >= 0x80000000 then a = a - 0x100000000 end return a >> n end
bit.mod = math.fmod
bit.tobit = function(a) a = math.floor(a) & 0xFFFFFFFF if a >= 0x80000000 then a = a - 0x100000000 end return a end
function Ambiguate(name) return (tostring(name):match("^[^%-]+")) end
function CopyTable(t) local c = {} for k, v in pairs(t) do c[k] = type(v) == "table" and CopyTable(v) or v end return c end
function tContains(t, v) for _, x in pairs(t) do if x == v then return true end end return false end
function Mixin(o, ...) for i = 1, select("#", ...) do local m = select(i, ...) if type(m) == "table" then for k, v in pairs(m) do o[k] = v end end end return o end
-- The game's secure-call helpers (the fake game has no taint, so they just call).
securecallfunction = securecallfunction or function(fn, ...) return fn(...) end
securecall = securecall or function(fn, ...) if type(fn) == "string" then fn = _G[fn] end return fn(...) end
secureexecuterange = secureexecuterange or function(t, fn, ...) for k, v in pairs(t) do fn(k, v, ...) end end
issecure = issecure or function() return false end
issecurevariable = issecurevariable or function() return true, nil end
forceinsecure = forceinsecure or function() end
scrub = scrub or function(...) return ... end
-- The game's Lua 5.1 lets a gsub replacement use "%" before any character ("%." means "."); the
-- Lua here (5.3) errors on that, so it's turned into what 5.1 does.
do
  local gsub0 = string.gsub
  -- "%%" stays a percent sign, "%<digit>" a capture, "%<other>" becomes that character, and a
  -- "%" at the very end stays a "%".
  local function fix(r)
    return (gsub0(r, "%%(.?)", function(c)
      if c == "" then return "%%" end
      if c == "%" or c:match("%d") then return "%" .. c end
      return c
    end))
  end
  string.gsub = function(s, p, r, n) if type(r) == "string" and r:find("%", 1, true) then r = fix(r) end return gsub0(s, p, r, n) end
  gsub = string.gsub
end
-- Lua 5.1 functions the game's Lua has.
loadstring = loadstring or function(s, name) return load(s, name) end
getfenv = getfenv or function() return _G end
unpack = unpack or table.unpack
-- Font objects (CreateFont): enough for addons that make and copy fonts.
local FontMeta = { __index = {} }
local FontMethods = FontMeta.__index
function FontMethods:SetFont(file, size, flags) self._file, self._size, self._flags = file, size, flags return true end
function FontMethods:GetFont() return self._file or "Fonts\\FRIZQT__.TTF", self._size or 12, self._flags or "" end
function FontMethods:SetFontObject(f) if type(f) == "table" and f.GetFont then self:SetFont(f:GetFont()) end end
function FontMethods:CopyFontObject(f) self:SetFontObject(type(f) == "string" and _G[f] or f) end
function FontMethods:SetTextColor(r, g, b, a) self._color = { r, g, b, a } end
function FontMethods:GetTextColor() local c = self._color or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4] end
function FontMethods:SetShadowColor() end
function FontMethods:GetShadowColor() return 0, 0, 0, 1 end
function FontMethods:SetShadowOffset() end
function FontMethods:GetShadowOffset() return 1, -1 end
function FontMethods:SetJustifyH(j) self._justify = j end
function FontMethods:SetJustifyV(j) self._justifyV = j end
function FontMethods:SetSpacing() end
function FontMethods:GetName() return self._name end
function FontMethods:GetObjectType() return "Font" end
function FontMethods:IsObjectType(t) return t == "Font" end
function CreateFont(name) local f = setmetatable({ _name = name }, FontMeta) if name then _G[name] = f end return f end
for _, n in ipairs({ "GameFontNormal", "GameFontNormalSmall", "GameFontNormalLarge", "GameFontNormalHuge", "GameFontHighlight",
  "GameFontHighlightSmall", "GameFontHighlightLarge", "GameFontDisable", "GameFontDisableSmall", "GameFontGreen", "GameFontRed",
  "NumberFontNormal", "NumberFontNormalSmall", "ChatFontNormal", "SystemFont_Small", "GameTooltipText", "GameTooltipHeaderText" }) do
  if rawget(_G, n) == nil then local f = CreateFont(n) f:SetFont(n:find("Number") or n:find("Chat") and "Fonts\\ARIALN.TTF" or "Fonts\\FRIZQT__.TTF", n:find("Small") and 10 or n:find("Large") and 16 or n:find("Huge") and 20 or 12) end
end
-- EventRegistry (Blizzard's callback hub): a fallback for when Blizzard's own (from its UI code)
-- isn't there; callbacks registered and fired by name.
EventRegistry = EventRegistry or {}
do
  local cbs = {}
  function EventRegistry:RegisterCallback(event, fn, owner, ...) cbs[event] = cbs[event] or {} cbs[event][owner or fn] = { fn, owner, ... } return owner or fn end
  function EventRegistry:UnregisterCallback(event, owner) if cbs[event] then cbs[event][owner] = nil end end
  function EventRegistry:TriggerEvent(event, ...) for _, c in pairs(cbs[event] or {}) do if c[2] ~= nil then c[1](c[2], ...) else c[1](event, ...) end end end
  function EventRegistry:RegisterFrameEventAndCallback(event, fn, owner, ...) return self:RegisterCallback(event, fn, owner, ...) end
  function EventRegistry:UnregisterFrameEventAndCallback(event, owner) self:UnregisterCallback(event, owner) end
end
function GetMacroIndexByName() return 0 end
function CreateFromMixins(...) return Mixin({}, ...) end
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a, GetRGB = function() return r, g, b end, WrapTextInColorCode = function(_, t) return t end } end
-- Enums: the real values from Forever's API docs (MOCK_API); an enum or value they don't have
-- answers 0.
Enum = setmetatable({}, { __index = function(t, k)
  local docs = rawget(_G, "MOCK_API") and MOCK_API.enums[k]
  local e = {}
  if docs then for name, v in pairs(docs) do e[name] = v end end
  setmetatable(e, { __index = function() return 0 end })
  rawset(t, k, e)
  return e
end })

-- Pop-ups: kept so the page can show them; nothing is accepted by itself.
StaticPopupDialogs = {}
function StaticPopup_Show(which) CHAT[#CHAT + 1] = "[Pop-up] " .. tostring(which) end
function StaticPopup_Hide() end

-- A few game windows addons hang things on (faint outlines on the page).
local function GameWindow(name, w, h, x, y)
  local f = CreateFrame("Frame", name, UIParent, "PortraitFrameTemplate")
  f:SetSize(w, h); f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y)
  rawset(f, "_game", true)
  f:Hide()
  return f
end
CharacterFrame = GameWindow("CharacterFrame", 338, 424, 20, -100)
BankFrame = GameWindow("BankFrame", 386, 452, 20, -100)
MerchantFrame = GameWindow("MerchantFrame", 336, 444, 20, -100)
MailFrame = GameWindow("MailFrame", 338, 424, 20, -100)
AuctionHouseFrame = GameWindow("AuctionHouseFrame", 800, 540, 40, -140)
AuctionHouseFrame.SearchBar = CreateFrame("Frame", nil, AuctionHouseFrame)
AuctionHouseFrame.SearchBar.SearchBox = CreateFrame("EditBox", nil, AuctionHouseFrame.SearchBar)
AuctionHouseFrame.SearchBar.StartSearch = function() CHAT[#CHAT + 1] = "[Auction House] searching: " .. tostring(AuctionHouseFrame.SearchBar.SearchBox:GetText()) end
Minimap = CreateFrame("Frame", "Minimap", UIParent)
-- Lined up with the minimap the page draws (round map, 168 across, centered at 1802, 126), so
-- buttons addons put around its edge sit on the ring. The page draws the map itself, not this frame.
Minimap:SetSize(168, 168); Minimap:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -34, -42)
Minimap._screenpart = true
-- Blizzard frames libraries look at (Poncho reads their method tables), hidden.
local function Hidden(kind, name, parent) local f = CreateFrame(kind, name, parent or UIParent) f:Hide() return f end
ChatFrame1EditBox = rawget(_G, "ChatFrame1EditBox") or Hidden("EditBox", "ChatFrame1EditBox")
ChatFrameChannelButton = rawget(_G, "ChatFrameChannelButton") or Hidden("Button", "ChatFrameChannelButton")
AddonList = rawget(_G, "AddonList") or Hidden("Frame", "AddonList")
AddonList.ForceLoad = rawget(AddonList, "ForceLoad") or Hidden("CheckButton", "AddonListForceLoad", AddonList)
-- The game's other tooltips (item links, shopping comparisons), made like GameTooltip.
for _, n in ipairs({ "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2", "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2", "EmbeddedItemTooltip" }) do
  if rawget(_G, n) == nil then
    local t = CreateFrame("GameTooltip", n, UIParent) t:Hide()
    for _, m in ipairs({ "SetOwner", "AddLine", "AddDoubleLine", "GetItem", "SetHyperlink", "SetBagItem", "SetInventoryItem", "ClearLines", "NumLines", "SetItemByID", "SetSpellByID", "SetUnit", "GetSpell", "GetUnit" }) do
      if rawget(t, m) == nil and rawget(GameTooltip, m) then t[m] = GameTooltip[m] end
    end
  end
end

-- Events: every frame that registered one hears it. The game's own windows open and close with
-- their events, like in game.
local SHOWS = { BANKFRAME_OPENED = "BankFrame", MERCHANT_SHOW = "MerchantFrame", MAIL_SHOW = "MailFrame", AUCTION_HOUSE_SHOW = "AuctionHouseFrame" }
local HIDES = { BANKFRAME_CLOSED = "BankFrame", MERCHANT_CLOSED = "MerchantFrame", MAIL_CLOSED = "MailFrame", AUCTION_HOUSE_CLOSED = "AuctionHouseFrame" }
function fire(ev, ...)
  if SHOWS[ev] then _G[SHOWS[ev]]:Show() end
  if HIDES[ev] then _G[HIDES[ev]]:Hide() end
  for _, o in ipairs(ALL) do
    if o._events[ev] and o._scripts.OnEvent then MockCall("event " .. ev, o._scripts.OnEvent, o, ev, ...) end
  end
end
function Click(f) if f and f._scripts.OnClick then MockCall("click", f._scripts.OnClick, f, "LeftButton") end end

-- The C_ tables above answer any function they lack from Forever's docs (missing.lua).
if MockAttach then MockAttach() end
