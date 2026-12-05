-- Addon Mockery Forever generic fake game: the common game API every addon touches, as safe stand-ins.
-- One made-up level 60 character with empty bags, no group, out of combat. Anything not here is
-- stubbed when an addon first calls it (missing.lua) and listed as "Missing API".
local debug = debug -- kept: addons don't get the debug library (addonmock.js hides it)

-- The addon's toc (addonmock.js sets TOC_VERSION, TOC_TITLE, ADDON_NAME).
C_AddOns = {
  GetAddOnMetadata = function(name, key)
    local meta = ADDON_META and ADDON_META[name]
    if meta then
      if meta[key] ~= nil then return meta[key] end
      -- the game reads the key in any case ("version", "x-website")
      local low = type(key) == "string" and key:lower()
      for k, v in pairs(meta) do if k:lower() == low then return v end end
      return nil
    end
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
-- class, englishClass, race, englishRace, sex, name, realm ("" = your own realm), like the game.
function GetPlayerInfoByGUID(guid)
  if guid == UnitGUID("player") then
    local class, englishClass = UnitClass("player")
    local race, englishRace = UnitRace("player")
    return class, englishClass, race, englishRace, UnitSex("player"), UnitName("player"), ""
  end
end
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
-- Forever's version and build (from the API docs' build, "1.60.1 (71309)"), and its interface number (the toc's 16001).
function GetBuildInfo()
  local v, b = tostring(rawget(_G, "MOCK_API") and MOCK_API.build or ""):match("^([%d%.]+)%s*%((%d+)%)")
  return v or "1.60.1", b or "71309", "Jan 1 2026", 16001
end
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
-- Like WoW's: every character of sep is a delimiter; limit caps the number of pieces.
function strsplit(sep, s, limit)
  s = tostring(s)
  local set = "[" .. tostring(sep):gsub("[%]%[%^%-%%]", "%%%0") .. "]"
  local out, pos = {}, 1
  while true do
    if limit and limit > 0 and #out == limit - 1 then out[#out + 1] = s:sub(pos) break end
    local a = s:find(set, pos)
    if not a then out[#out + 1] = s:sub(pos) break end
    out[#out + 1] = s:sub(pos, a - 1)
    pos = a + 1
  end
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
-- The same functions as the globals (delimiter first: (""):split(text) = strsplit("", text)).
string.split, string.trim, string.join = strsplit, strtrim, strjoin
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
-- debugstack(start, top, bottom): the call stack, one "Interface/AddOns/<Addon>/<file>.lua:26: in ..."
-- line per level like the game (libraries such as LibGraph find their own folder in it).
function debugstack(start, top, bottom, ...)
  local co
  if type(start) == "thread" then co, start, top, bottom = start, top, bottom, ... end
  local lines, level = {}, (start or 1) + (co and 0 or 1)
  local limit = (top or 12) + (bottom or 10)
  while #lines < limit do
    local info
    if co then info = debug.getinfo(co, level, "Sln") else info = debug.getinfo(level, "Sln") end
    if not info then break end
    local src = info.source or "?"
    if src:sub(1, 1) == "@" then
      src = src:sub(2)
      local first = src:match("^([^/\\]+)[/\\]")
      local isAddon = false
      for _, n in ipairs(LOADED_ADDONS or {}) do if n == first then isAddon = true end end
      if not src:find("^Interface") and not src:find("^Blizzard/") then src = "Interface/AddOns/" .. (isAddon and "" or ((ADDON_NAME or "Addon") .. "/")) .. src end
    else src = '[string "' .. src:sub(1, 40) .. '"]' end
    lines[#lines + 1] = ("%s:%d: in %s"):format(src, info.currentline or 0, info.name and ("function '" .. info.name .. "'") or (info.what == "main" and "main chunk" or "function <" .. src .. ":" .. (info.linedefined or 0) .. ">"))
    level = level + 1
  end
  return table.concat(lines, "\n") .. "\n"
end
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
securecallmethod = rawget(_G, "securecallmethod") or function(obj, name, ...) return obj[name](obj, ...) end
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
function FontMethods:GetJustifyH() return self._justify or "CENTER" end
function FontMethods:GetJustifyV() return self._justifyV or "MIDDLE" end
function FontMethods:SetSpacing(s) self._spacing = s end
function FontMethods:GetSpacing() return self._spacing or 0 end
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
function GetNumMacros() return 0, 0 end -- (account, character) macros: none yet
function CreateFromMixins(...) return Mixin({}, ...) end
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a, GetRGB = function() return r, g, b end, WrapTextInColorCode = function(_, t) return t end } end
-- Enums: the real values from Forever's API docs (MOCK_API); an enum or value they don't have
-- answers 0.
Enum = setmetatable({}, { __index = function(t, k)
  local docs = rawget(_G, "MOCK_API") and MOCK_API.enums[k]
  local e = {}
  -- a documented enum has exactly its members (an unlisted one is nil, like in game); one the docs
  -- don't have at all answers 0 so code still loads
  if docs then for name, v in pairs(docs) do e[name] = v end
  else setmetatable(e, { __index = function() return 0 end }) end
  rawset(t, k, e)
  return e
end })

-- Constants (Constants.InventoryConstants.NumBagSlots...): the C side's constant tables, from the docs.
Constants = setmetatable({}, { __index = function(t, k)
  local docs = rawget(_G, "MOCK_API") and MOCK_API.consts and MOCK_API.consts[k]
  if not docs then return nil end
  local c = {}
  for name, v in pairs(docs) do c[name] = v end
  rawset(t, k, c)
  return c
end })
-- The calling code's global table (Blizzard's Color.lua puts its colors there).
function GetCurrentEnvironment() return _G end
-- Marks a table of constants read-only in game (Blizzard's Constants.lua); nothing to do here.
function RegisterStaticConstants(t) return t end
-- Shapeshift form ids the client defines (GetShapeshiftFormID); Blizzard's Constants.lua keys tables by them.
DRUID_CAT_FORM, DRUID_TREE_FORM, DRUID_TRAVEL_FORM, DRUID_ACQUATIC_FORM, DRUID_BEAR_FORM = 1, 2, 3, 4, 5
SHAMAN_GHOST_WOLF_FORM, DRUID_FLIGHT_FORM = 16, 27
-- LFG categories the client defines (retail's values); Constants.lua keys LFG_CATEGORY_NAMES by them.
LE_LFG_CATEGORY_LFD, LE_LFG_CATEGORY_LFR, LE_LFG_CATEGORY_RF, LE_LFG_CATEGORY_SCENARIO = 1, 2, 3, 4
LE_LFG_CATEGORY_FLEXRAID, LE_LFG_CATEGORY_WORLDPVP, LE_LFG_CATEGORY_BATTLEFIELD, LE_LFG_CATEGORY_LAIR = 5, 6, 7, 8

-- Pop-ups: kept so the page can show them; nothing is accepted by itself.
StaticPopupDialogs = {}
function StaticPopup_Show(which) CHAT[#CHAT + 1] = "[Pop-up] " .. tostring(which) end
function StaticPopup_Hide() end

-- The game windows addons hang things on (BankFrame, MerchantFrame, MailFrame, AuctionHouseFrame,
-- CharacterFrame) are in game-windows.lua, loaded with Blizzard's UI code.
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
-- Forever's (retail) quest tracker and XP/rep bar holder, which addons hook and hide
ObjectiveTrackerFrame = rawget(_G, "ObjectiveTrackerFrame") or Hidden("Frame", "ObjectiveTrackerFrame")
MainStatusTrackingBarContainer = rawget(_G, "MainStatusTrackingBarContainer") or Hidden("Frame", "MainStatusTrackingBarContainer")
-- The tracker's tracked-recipes module (Blizzard_ProfessionsRecipeTracker) and its Header, which
-- addons hang frames on.
if rawget(_G, "ProfessionsRecipeTracker") == nil then
  ProfessionsRecipeTracker = CreateFrame("Frame", "ProfessionsRecipeTracker", ObjectiveTrackerFrame)
  ProfessionsRecipeTracker.Header = CreateFrame("Frame", nil, ProfessionsRecipeTracker)
  ProfessionsRecipeTracker.Header:SetSize(260, 26); ProfessionsRecipeTracker.Header:SetPoint("TOP")
end
-- The cutscene and movie screens (FrameXML CinematicFrame / MovieFrame), hidden until one plays.
CinematicFrame = rawget(_G, "CinematicFrame") or Hidden("Frame", "CinematicFrame")
MovieFrame = rawget(_G, "MovieFrame") or Hidden("MovieFrame", "MovieFrame")
-- The battle pet tooltips (FrameXML BattlePetTooltip, loaded on Forever too).
BattlePetTooltip = rawget(_G, "BattlePetTooltip") or Hidden("Frame", "BattlePetTooltip")
FloatingBattlePetTooltip = rawget(_G, "FloatingBattlePetTooltip") or Hidden("Frame", "FloatingBattlePetTooltip")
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

-- Events: every frame that registered one hears it. (The game's own windows open and close with
-- their events through game-windows.lua's MOCK_ACTIONS.)
function fire(ev, ...)
  for _, o in ipairs(MOCK_FRAMES) do
    if o._events[ev] and o._scripts.OnEvent then
      -- an error in an event handler is a Lua error in game too: it counts as a problem (once each)
      local ok, err = MockCall("event " .. ev, o._scripts.OnEvent, o, ev, ...)
      if not ok and err and Problem then
        local key = "Lua error (event " .. ev .. "): " .. tostring(err)
        MOCK_EVENT_ERRORS = MOCK_EVENT_ERRORS or {}
        if not MOCK_EVENT_ERRORS[key] then MOCK_EVENT_ERRORS[key] = true; Problem(key) end
      end
    end
  end
end
function Click(f) if f and f._scripts.OnClick then MockCall("click", f._scripts.OnClick, f, "LeftButton") end end

-- Console variables: the game's defaults for common ones; a name the game doesn't have answers nil.
MOCK_CVARS = MOCK_CVARS or {
  minimapZoom = "0", minimapInsideZoom = "0", rotateMinimap = "0", autoLootDefault = "0", lootUnderMouse = "0",
  uiScale = "1", useUiScale = "0", portal = "US", textLocale = "enUS", audioLocale = "enUS",
  timeMgrUseMilitaryTime = "0", timeMgrUseLocalTime = "0", showTargetOfTarget = "1", autoQuestWatch = "1",
  nameplateShowEnemies = "1", nameplateShowFriends = "0", nameplateMaxDistance = "41", scriptErrors = "0",
  taintLog = "0", colorblindMode = "0", SpellQueueWindow = "400", chatStyle = "im", whisperMode = "inline",
  showTutorials = "0", alwaysShowActionBars = "0", lockActionBars = "1", autoSelfCast = "1", statusText = "0",
  statusTextDisplay = "NUMERIC", ActionButtonUseKeyDown = "1", cameraDistanceMaxZoomFactor = "1.9",
  Sound_EnableAllSound = "1", Sound_EnableSFX = "1", Sound_EnableMusic = "1", Sound_EnableAmbience = "1",
  Sound_EnableDialog = "1", Sound_MasterVolume = "1.0", Sound_SFXVolume = "1.0", Sound_MusicVolume = "0.4",
  Sound_AmbienceVolume = "0.6", Sound_DialogVolume = "1.0", showQuestTrackingTooltips = "1", UnitNameOwn = "0",
  UnitNameNPC = "0", UnitNameFriendlyPlayerName = "1", UnitNameEnemyPlayerName = "1", cameraSmoothStyle = "0",
}
local CVAR_DEFAULTS = {}
for k, v in pairs(MOCK_CVARS) do CVAR_DEFAULTS[k] = v end
local function CVarGet(name) return name and MOCK_CVARS[name] end
local function CVarSet(name, value)
  if name == nil then return false end
  MOCK_CVARS[name] = value == nil and nil or tostring(value == true and "1" or value == false and "0" or value)
  if fire then fire("CVAR_UPDATE", name, MOCK_CVARS[name]) end
  return true
end
local function CVarBool(name) local v = MOCK_CVARS[name] return v ~= nil and v ~= "0" and v ~= "" end
local function CVarDefault(name) return CVAR_DEFAULTS[name] end
local function CVarRegister(name, value) if MOCK_CVARS[name] == nil then MOCK_CVARS[name] = value ~= nil and tostring(value) or "" end end
C_CVar = rawget(_G, "C_CVar") or {}
for k, fn in pairs({ GetCVar = CVarGet, SetCVar = CVarSet, GetCVarBool = CVarBool, GetCVarDefault = CVarDefault, RegisterCVar = CVarRegister }) do
  if rawget(C_CVar, k) == nil then C_CVar[k] = fn end
  if rawget(_G, k) == nil then _G[k] = fn end
end

-- The C_ tables above answer any function they lack from Forever's docs (missing.lua).
if MockAttach then MockAttach() end
