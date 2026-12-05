-- Addon Mockery Forever generic fake game: what the Forever client itself sets up after Blizzard's
-- shared UI code has loaded (values the client puts in place, not Lua files): the project and
-- expansion constants, the standard colors, item quality and class colors, a few more font objects.

-- Forever is project 18, "Camelot" inside Blizzard's code.
WOW_PROJECT_MAINLINE, WOW_PROJECT_CLASSIC, WOW_PROJECT_BURNING_CRUSADE_CLASSIC = 1, 2, 5
WOW_PROJECT_WRATH_CLASSIC, WOW_PROJECT_CATACLYSM_CLASSIC, WOW_PROJECT_CAMELOT, WOW_PROJECT_MISTS_CLASSIC = 11, 14, 18, 19
WOW_PROJECT_ID = WOW_PROJECT_CAMELOT
LE_EXPANSION_CLASSIC, LE_EXPANSION_BURNING_CRUSADE, LE_EXPANSION_WRATH_OF_THE_LICH_KING, LE_EXPANSION_CATACLYSM = 0, 1, 2, 3
LE_EXPANSION_MISTS_OF_PANDARIA, LE_EXPANSION_WARLORDS_OF_DRAENOR, LE_EXPANSION_LEGION, LE_EXPANSION_BATTLE_FOR_AZEROTH = 4, 5, 6, 7
LE_EXPANSION_SHADOWLANDS, LE_EXPANSION_DRAGONFLIGHT, LE_EXPANSION_WAR_WITHIN, LE_EXPANSION_MIDNIGHT = 8, 9, 10, 11
-- Classic content (a guess until checked in game with /dump LE_EXPANSION_LEVEL_CURRENT).
LE_EXPANSION_LEVEL_CURRENT = LE_EXPANSION_CLASSIC
MAX_PLAYER_LEVEL = MAX_PLAYER_LEVEL or 60

-- Colors (the game builds these from its GlobalColor table).
-- Like the game's color manager, each color also gets its NAME_CODE markup ("|cffffff99").
local function C(name, r, g, b)
  if rawget(_G, name) == nil and CreateColor then _G[name] = CreateColor(r, g, b, 1) end
  local c = rawget(_G, name)
  if rawget(_G, name .. "_CODE") == nil and type(c) == "table" and c.GenerateHexColorMarkup then _G[name .. "_CODE"] = c:GenerateHexColorMarkup() end
end
C("NORMAL_FONT_COLOR", 1, 0.82, 0); C("HIGHLIGHT_FONT_COLOR", 1, 1, 1); C("RED_FONT_COLOR", 1, 0.125, 0.125)
C("DIM_RED_FONT_COLOR", 0.8, 0.1, 0.1); C("GREEN_FONT_COLOR", 0.098, 1, 0.098); C("GRAY_FONT_COLOR", 0.5, 0.5, 0.5)
C("LIGHTGRAY_FONT_COLOR", 0.75, 0.75, 0.75); C("DISABLED_FONT_COLOR", 0.5, 0.5, 0.5); C("YELLOW_FONT_COLOR", 1, 1, 0)
C("LIGHTYELLOW_FONT_COLOR", 1, 1, 0.6); C("ORANGE_FONT_COLOR", 1, 0.5, 0.25); C("WHITE_FONT_COLOR", 1, 1, 1)
C("BLACK_FONT_COLOR", 0, 0, 0); C("LIGHTBLUE_FONT_COLOR", 0.53, 0.67, 1); C("BLUE_FONT_COLOR", 0, 0.749, 0.953)
C("TRANSMOGRIFY_FONT_COLOR", 1, 0.5, 1); C("PASSIVE_SPELL_FONT_COLOR", 0.77, 0.64, 0); C("EPIC_PURPLE_COLOR", 0.64, 0.21, 0.93)
C("NORMAL_FONT_COLOR_CODE_COLOR", 1, 0.82, 0)
NORMAL_FONT_COLOR_CODE, HIGHLIGHT_FONT_COLOR_CODE, RED_FONT_COLOR_CODE, GREEN_FONT_COLOR_CODE = "|cffffd100", "|cffffffff", "|cffff2020", "|cff20ff20"
GRAY_FONT_COLOR_CODE, YELLOW_FONT_COLOR_CODE, ORANGE_FONT_COLOR_CODE, FONT_COLOR_CODE_CLOSE = "|cff808080", "|cffffff00", "|cffff7f3f", "|r"

-- Item quality colors (0 poor .. 7 heirloom) and class colors.
if rawget(_G, "ITEM_QUALITY_COLORS") == nil and CreateColor then
  ITEM_QUALITY_COLORS = {}
  local q = { [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 }, { 0.9, 0.8, 0.5 }, { 0, 0.8, 1 } }
  for i = 0, 7 do
    local c = q[i]
    local color = CreateColor(c[1], c[2], c[3], 1)
    ITEM_QUALITY_COLORS[i] = { r = c[1], g = c[2], b = c[3], hex = "|c" .. (color.GenerateHexColor and color:GenerateHexColor() or "ffffffff"), color = color }
  end
end
if rawget(_G, "RAID_CLASS_COLORS") == nil then
  RAID_CLASS_COLORS = {}
  for class, c in pairs({ WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 },
    ROGUE = { 1, 0.96, 0.41 }, PRIEST = { 1, 1, 1 }, SHAMAN = { 0, 0.44, 0.87 }, MAGE = { 0.25, 0.78, 0.92 },
    WARLOCK = { 0.53, 0.53, 0.93 }, DRUID = { 1, 0.49, 0.04 } }) do
    local color = CreateColor and CreateColor(c[1], c[2], c[3], 1) or {}
    color.colorStr = color.GenerateHexColor and color:GenerateHexColor() or "ffffffff"
    RAID_CLASS_COLORS[class] = color
  end
end

-- More of the game's font objects (Left variants and others addons pick by name).
if CreateFont then
  for _, n in ipairs({ "GameFontNormalLeft", "GameFontNormalSmallLeft", "GameFontHighlightLeft", "GameFontHighlightSmallLeft",
    "GameFontDisableLeft", "GameFontNormalMed1", "GameFontNormalMed2", "GameFontNormalMed3", "GameFontHighlightMedium",
    "GameFontNormalOutline", "GameFontHighlightOutline", "NumberFontNormalRight", "NumberFontNormalLarge", "Tooltip_Med",
    "Tooltip_Small", "SystemFont_Shadow_Small", "SystemFont_Shadow_Med1", "SystemFont_Outline_Small", "QuestFont",
    "GameFontWhite", "GameFontBlack", "GameFontNormalTiny", "SubZoneTextFont", "ZoneTextFont", "FriendsFont_Normal" }) do
    if rawget(_G, n) == nil then
      local f = CreateFont(n)
      f:SetFont((n:find("Number") and "Fonts\\ARIALN.TTF") or "Fonts\\FRIZQT__.TTF", n:find("Small") and 10 or n:find("Tiny") and 9 or n:find("Large") and 16 or 12)
    end
  end
end

-- Position APIs some libraries read at load (the fake player stands at the map's middle).
UnitPosition = rawget(_G, "UnitPosition") or function() return 0, 0, 0, 0 end
