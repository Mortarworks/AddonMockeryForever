-- Addon Mockery Forever generic fake game: Blizzard's ScrollBox system. Blizzard's own Lua for it
-- runs from the API docs download (ScrollBox*, ScrollView*, ScrollBar*, ScrollUtil, DataProvider,
-- EventFrame / EventButton...: see BLIZZARD_UI in addonmock.js); its XML isn't downloaded, so these
-- are stand-ins for the templates with the real names, child keys, key values and mixins:
-- EventFrame, EventButton, WowScrollBox, WowScrollBoxList, ScrollBarBaseTemplate, MinimalScrollBar,
-- WowTrimScrollBar. Plus what the game engine does for them: C_XMLUtil.GetTemplateInfo (template
-- sizes, so list views know their row height), OnSizeChanged when a scroll frame's size changes
-- and OnUpdate for them (queued updates, held steppers), each Pump.

local function E(t, a, c) return { t = t, a = a or {}, c = c or {}, line = 0 } end
local function Size(x, y) return E("Size", { x = x and tostring(x), y = y and tostring(y) }) end
local function At(point, x, y, rel, relPoint)
  return E("Anchor", { point = point, x = x and tostring(x), y = y and tostring(y), relativeKey = rel, relativePoint = relPoint })
end
local function Anchors(...) return E("Anchors", nil, { ... }) end
local function Layer(level, ...) return E("Layer", { level = level }, { ... }) end
local function Layers(...) return E("Layers", nil, { ... }) end
local function Frames(...) return E("Frames", nil, { ... }) end
local function Scripts(...) return E("Scripts", nil, { ... }) end
local function On(script, method, order) return E(script, { method = method, intrinsicOrder = order }) end
local function Call(script, fn, order) return E(script, { ["function"] = fn, intrinsicOrder = order }) end
local function KV(list)
  local c = {}
  for _, kv in ipairs(list) do
    local v = kv[2]
    c[#c + 1] = E("KeyValue", { key = kv[1], value = tostring(v), type = type(v) == "number" and "number" or type(v) == "boolean" and "boolean" or "string" })
  end
  return E("KeyValues", nil, c)
end

------------------------------------------------------------------------
-- What the engine does: size changes and OnUpdate for the scroll frames
------------------------------------------------------------------------
-- Frames the fake game watches (ScrollBox, its ScrollTarget, scroll bars and their parts). Only
-- these get OnSizeChanged and OnUpdate from the fake game, so nothing changes for other frames.
local WATCHED = setmetatable({}, { __mode = "k" })
local ORDER = {}
function MockScrollWatch(self)
  if WATCHED[self] then return end
  WATCHED[self] = { }
  ORDER[#ORDER + 1] = setmetatable({ f = self }, { __mode = "v" })
end
local function Visible(f) return f.IsVisible and f:IsVisible() end
local function Tick(dt)
  -- sizes first (a few passes: one frame's new size can change another's), then OnUpdate
  for _ = 1, 4 do
    local changed = false
    for _, ref in ipairs(ORDER) do
      local f = ref.f
      local w = f and WATCHED[f]
      if w and Visible(f) then
        local width, height = f:GetSize()
        width, height = math.floor(width * 100 + 0.5) / 100, math.floor(height * 100 + 0.5) / 100
        if (width > 0 or height > 0) and (w.w ~= width or w.h ~= height) then
          w.w, w.h = width, height
          changed = true
          local fn = rawget(f, "_scripts") and f._scripts.OnSizeChanged
          if fn then PumpCall("OnSizeChanged", fn, f, width, height) end
        end
      end
    end
    if not changed then break end
  end
  for _, ref in ipairs(ORDER) do
    local f = ref.f
    if f and WATCHED[f] and Visible(f) then
      local fn = rawget(f, "_scripts") and f._scripts.OnUpdate
      if fn then PumpCall("OnUpdate", fn, f, dt) end
    end
  end
  -- forget released frames
  local live = {}
  for _, ref in ipairs(ORDER) do if ref.f then live[#live + 1] = ref end end
  ORDER = live
end
do
  local pump = Pump
  function Pump(n)
    for _ = 1, n or 1 do
      pump(1)
      Tick(0.15)
    end
  end
end
-- A ScrollBox clips its rows to its own rect on the page (preview.lua reads _clipKids).
function MockScrollClip(self) rawset(self, "_clipKids", true) end

-- A click on the live page sends only OnClick; the game sends mouse down and up first. Scroll bar
-- steppers scroll on mouse down, so a page click on one plays the down and up too.
function MockStepperClick(self, button)
  if rawget(self, "_mockDown") then return end
  local s = rawget(self, "_scripts") or {}
  if s.OnMouseDown then s.OnMouseDown(self, button or "LeftButton") end
  if s.OnMouseUp then s.OnMouseUp(self, button or "LeftButton", true) end
end
local function Down(self) rawset(self, "_mockDown", true) end
local function Up(self) rawset(self, "_mockDown", nil) end
MockStepperDown, MockStepperUp = Down, Up

------------------------------------------------------------------------
-- Frame methods the scroll code uses that the fake frames didn't have yet
------------------------------------------------------------------------
do
  local Methods = getmetatable(UIParent).__index
  if not rawget(Methods, "GetPointByName") then
    function Methods:GetPointByName(name)
      for _, p in ipairs(rawget(self, "_points") or {}) do
        if tostring(p.point):upper() == tostring(name):upper() then return p.point, p.rel, p.relPoint, p.x, p.y end
      end
    end
  end
  if not rawget(Methods, "AdjustPointsOffset") then
    function Methods:AdjustPointsOffset(x, y)
      for _, p in ipairs(rawget(self, "_points") or {}) do p.x, p.y = p.x + (x or 0), p.y + (y or 0) end
    end
  end
  if not rawget(Methods, "ClearPointsOffset") then
    function Methods:ClearPointsOffset() for _, p in ipairs(rawget(self, "_points") or {}) do p.x, p.y = 0, 0 end end
  end
  -- Button:Click(): PreClick, OnClick, PostClick, like a click (nothing when disabled)
  if not rawget(Methods, "Click") then
    function Methods:Click(button, down)
      if rawget(self, "_enabled") == false then return end
      local s = rawget(self, "_scripts") or {}
      button = button or "LeftButton"
      for _, n in ipairs({ "PreClick", "OnClick", "PostClick" }) do
        if s[n] then s[n](self, button, down or false) end
      end
    end
  end
  if not rawget(Methods, "SetClipsChildren") then function Methods:SetClipsChildren(v) rawset(self, "_clips", v and true or nil) end end
  if not rawget(Methods, "DoesClipChildren") then function Methods:DoesClipChildren() return rawget(self, "_clips") or false end end
end

-- The scroll bars' atlas sizes (from Forever's atlas table), so useAtlasSize sizes their art and
-- C_Texture.GetAtlasInfo answers them; other atlases go to the stand-in as before.
do
  local SIZES = {
    ["minimal-scrollbar-arrow-top"] = { 17, 11 }, ["minimal-scrollbar-arrow-bottom"] = { 17, 11 },
    ["minimal-scrollbar-track-top"] = { 8, 8 }, ["minimal-scrollbar-track-bottom"] = { 8, 8 }, ["!minimal-scrollbar-track-middle"] = { 8, 1 },
    ["minimal-scrollbar-thumb-top"] = { 8, 8 }, ["minimal-scrollbar-thumb-bottom"] = { 8, 8 }, ["minimal-scrollbar-thumb-middle"] = { 8, 715 },
    ["ui-scrollbar-endcap-top"] = { 25, 32 }, ["ui-scrollbar-endcap-bottom"] = { 25, 31 }, ["!ui-scrollbar-center"] = { 25, 32 },
    ["ui-scrollbar-scrollupbutton-up"] = { 18, 16 }, ["ui-scrollbar-scrolldownbutton-up"] = { 18, 16 }, ["ui-scrollbar-button-overlay"] = { 27, 25 },
    ["ui-scrollbar-knob-endcap-top"] = { 18, 21 }, ["ui-scrollbar-knob-endcap-bottom"] = { 18, 21 }, ["ui-scrollbar-knob-center"] = { 18, 1022 },
  }
  -- the same size for each state (-over, -down, -disabled, mouseover)
  local base = {}
  for name, s in pairs(SIZES) do base[name] = s end
  for name, s in pairs(base) do
    for _, suffix in ipairs({ "-over", "-down", "-disabled" }) do SIZES[name .. suffix] = SIZES[name .. suffix] or s end
  end
  for _, k in ipairs({ "up", "down" }) do
    for _, st in ipairs({ "down", "disabled", "highlight" }) do SIZES["ui-scrollbar-scroll" .. k .. "button-" .. st] = { 18, 16 } end
  end
  for _, p in ipairs({ "endcap-top", "endcap-bottom", "center" }) do
    SIZES["ui-scrollbar-knob-mouseover-" .. p] = SIZES["ui-scrollbar-knob-" .. p]
    SIZES["ui-scrollbar-knob-" .. p .. "-disabled"] = SIZES["ui-scrollbar-knob-" .. p]
  end
  C_Texture = C_Texture or {}
  local get = C_Texture.GetAtlasInfo
  C_Texture.GetAtlasInfo = function(name, ...)
    local s = type(name) == "string" and SIZES[name:lower()]
    if s then
      return { width = s[1], height = s[2], rawSize = { x = s[1], y = s[2] }, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1,
        tilesHorizontally = false, tilesVertically = name:sub(1, 1) == "!", file = nil, filename = nil }
    end
    if get then return get(name, ...) end
  end
end

------------------------------------------------------------------------
-- C_XMLUtil.GetTemplateInfo: an XML template's type and size (nil for a plain frame type)
------------------------------------------------------------------------
local BUILT_IN = { UIPanelButtonTemplate = "Button", UICheckButtonTemplate = "CheckButton", UIPanelScrollFrameTemplate = "ScrollFrame",
  BackdropTemplate = "Frame", InputBoxTemplate = "EditBox", SecureActionButtonTemplate = "Button", SecureHandlerBaseTemplate = "Frame" }
local function Info(name, seen)
  local node = XML_TEMPLATES[name]
  if not node then return nil end
  seen = seen or {}
  if seen[name] then return nil end
  seen[name] = true
  local intrinsic = MOCK_XML_INTRINSIC or {}
  local info = { type = node.t, width = 0, height = 0, keyValues = {}, inherits = node.a.inherits }
  -- what it inherits first (an intrinsic element type, then inherits=), then its own size
  local bases = {}
  if intrinsic[node.t] and node.t ~= name then bases[#bases + 1] = node.t end
  for b in tostring(node.a.inherits or ""):gmatch("[^,%s]+") do bases[#bases + 1] = b end
  for _, b in ipairs(bases) do
    local i = Info(b, seen)
    if i then
      if i.width > 0 then info.width = i.width end
      if i.height > 0 then info.height = i.height end
      for _, kv in ipairs(i.keyValues) do info.keyValues[#info.keyValues + 1] = kv end
    end
  end
  for _, c in ipairs(node.c) do
    if c.t == "Size" then
      local x, y = tonumber(c.a.x), tonumber(c.a.y)
      for _, d in ipairs(c.c) do if d.t == "AbsDimension" then x, y = x or tonumber(d.a.x), y or tonumber(d.a.y) end end
      if x then info.width = x end
      if y then info.height = y end
    elseif c.t == "KeyValues" then
      for _, kv in ipairs(c.c) do
        if kv.t == "KeyValue" then info.keyValues[#info.keyValues + 1] = { key = kv.a.key, keyType = "string", type = kv.a.type or "string", value = kv.a.value } end
      end
    end
  end
  -- the base type: an intrinsic's own (EventButton -> Button)
  local t, guard = info.type, 0
  while intrinsic[t] and intrinsic[t].t ~= t and guard < 8 do t = intrinsic[t].t guard = guard + 1 end
  info.type = t
  return info
end
C_XMLUtil = C_XMLUtil or {}
C_XMLUtil.GetTemplateInfo = function(name)
  if type(name) ~= "string" then return nil end
  local info = Info(name)
  if info then return info end
  if BUILT_IN[name] then return { type = BUILT_IN[name], width = 0, height = 0, keyValues = {} } end
  return nil
end

------------------------------------------------------------------------
-- The templates
------------------------------------------------------------------------
local ui = {}
local function Add(node) ui[#ui + 1] = node end

-- EventFrame / EventButton (intrinsic): a frame / button with a callback registry that sends its
-- own scripts as events (OnShow, OnSizeChanged, OnMouseDown, OnClick...).
Add(E("Frame", { name = "EventFrame", intrinsic = "true", mixin = "EventFrameMixin" }, {
  Scripts(On("OnLoad", "OnLoad_Intrinsic", "precall"), On("OnShow", "OnShow_Intrinsic", "postcall"),
    On("OnHide", "OnHide_Intrinsic", "postcall"), On("OnSizeChanged", "OnSizeChanged_Intrinsic", "postcall")),
}))
Add(E("Button", { name = "EventButton", intrinsic = "true", mixin = "EventButtonMixin" }, {
  Scripts(On("OnLoad", "OnLoad_Intrinsic", "precall"), On("OnMouseDown", "OnMouseDown_Intrinsic", "postcall"),
    On("OnMouseUp", "OnMouseUp_Intrinsic", "postcall"), On("OnClick", "OnClick_Intrinsic", "postcall"),
    On("OnEnter", "OnEnter_Intrinsic", "postcall"), On("OnLeave", "OnLeave_Intrinsic", "postcall"),
    On("OnSizeChanged", "OnSizeChanged_Intrinsic", "postcall")),
}))

-- ScrollBoxBaseTemplate: ScrollTarget (the frame the rows sit on, moved to scroll), Shadows and
-- DragDelegate (the drag behaviors' always-shown helper).
Add(E("Frame", { name = "ScrollBoxBaseTemplate", mixin = "ScrollBoxBaseMixin", clipChildren = "true", virtual = "true" }, {
  KV({ { "canInterpolateScroll", false } }),
  Frames(
    E("EventFrame", { parentKey = "ScrollTarget" }, { Scripts(Call("OnLoad", "MockScrollWatch", "precall")) }),
    E("Frame", { parentKey = "Shadows", setAllPoints = "true", hidden = "true" }, {
      Layers(Layer("OVERLAY", E("Texture", { parentKey = "Lower" }), E("Texture", { parentKey = "Upper" }))),
    }),
    E("Frame", { parentKey = "DragDelegate" }, { Size(1, 1), Anchors(At("TOPLEFT")) })),
  Scripts(Call("OnLoad", "MockScrollWatch", "precall"), Call("OnLoad", "MockScrollClip", "precall"),
    On("OnLoad", "OnLoad"), On("OnSizeChanged", "OnSizeChanged"), On("OnMouseWheel", "OnMouseWheel")),
}))
Add(E("Frame", { name = "WowScrollBox", inherits = "ScrollBoxBaseTemplate", mixin = "ScrollBoxMixin", virtual = "true" }))
Add(E("Frame", { name = "WowScrollBoxList", inherits = "ScrollBoxBaseTemplate", mixin = "ScrollBoxListMixin", virtual = "true" }))

-- ScrollBarBaseTemplate: Back / Forward steppers and the Track with its Thumb.
local function Stepper(key, dir, point, mixin, kv, layers, size)
  return E("EventButton", { parentKey = key, mixin = mixin }, {
    size, Anchors(At(point)), KV(kv), layers,
    Scripts(On("OnLoad", "OnLoad"), On("OnEnter", "OnEnter"), On("OnLeave", "OnLeave"), On("OnMouseDown", "OnMouseDown"),
      On("OnMouseUp", "OnMouseUp"), On("OnEnable", "OnEnable"), On("OnDisable", "OnDisable"), On("OnShow", "OnShow"),
      Call("OnMouseDown", "MockStepperDown", "precall"), Call("OnClick", "MockStepperClick", "postcall"),
      Call("OnClick", "MockStepperUp", "postcall")),
  })
end
Add(E("EventFrame", { name = "ScrollBarBaseTemplate", mixin = "ScrollBarMixin", virtual = "true" }, {
  KV({ { "panRepeatTime", 0.1 }, { "panDelay", 0.4 }, { "minThumbExtent", 23 }, { "thumbAnchor", "TOPLEFT" }, { "useProportionalThumb", true } }),
  Scripts(Call("OnLoad", "MockScrollWatch", "precall"), On("OnLoad", "OnLoad"), On("OnMouseWheel", "OnMouseWheel")),
}))

-- MinimalScrollBar: the thin modern bar (8 wide, small arrows above and below the track).
do
  local function Arrow(key, dir, point, name)
    return Stepper(key, dir, point, "MinimalScrollBarStepperScriptsMixin",
      { { "direction", dir }, { "normalTexture", name }, { "overTexture", name .. "-over" }, { "downTexture", name .. "-down" } },
      Layers(Layer("ARTWORK", E("Texture", { parentKey = "Texture", atlas = name, useAtlasSize = "true" }, { Anchors(At("CENTER")) }))),
      Size(17, 11))
  end
  Add(E("EventFrame", { name = "MinimalScrollBar", inherits = "ScrollBarBaseTemplate", virtual = "true" }, {
    Size(8, 560),
    Frames(
      E("Frame", { parentKey = "Track" }, {
        Anchors(At("TOPLEFT", 0, -13), At("BOTTOMRIGHT", 0, 13)),
        Layers(Layer("ARTWORK",
          E("Texture", { parentKey = "Begin", atlas = "minimal-scrollbar-track-top", useAtlasSize = "true" }, { Anchors(At("TOPLEFT")) }),
          E("Texture", { parentKey = "End", atlas = "minimal-scrollbar-track-bottom", useAtlasSize = "true" }, { Anchors(At("BOTTOMLEFT")) }),
          E("Texture", { parentKey = "Middle", atlas = "!minimal-scrollbar-track-middle" },
            { Anchors(At("TOPLEFT", 0, 0, "$parent.Begin", "BOTTOMLEFT"), At("BOTTOMRIGHT", 0, 0, "$parent.End", "TOPRIGHT")) }))),
        Frames(E("EventButton", { parentKey = "Thumb", mixin = "MinimalScrollBarThumbScriptsMixin" }, {
          Size(8, 23),
          KV({ { "upBeginTexture", "minimal-scrollbar-thumb-top" }, { "upMiddleTexture", "minimal-scrollbar-thumb-middle" }, { "upEndTexture", "minimal-scrollbar-thumb-bottom" },
            { "overBeginTexture", "minimal-scrollbar-thumb-top-over" }, { "overMiddleTexture", "minimal-scrollbar-thumb-middle-over" }, { "overEndTexture", "minimal-scrollbar-thumb-bottom-over" },
            { "downBeginTexture", "minimal-scrollbar-thumb-top-down" }, { "downMiddleTexture", "minimal-scrollbar-thumb-middle-down" }, { "downEndTexture", "minimal-scrollbar-thumb-bottom-down" } }),
          Layers(Layer("ARTWORK",
            E("Texture", { parentKey = "Begin", atlas = "minimal-scrollbar-thumb-top", useAtlasSize = "true" }, { Anchors(At("TOPLEFT")) }),
            E("Texture", { parentKey = "End", atlas = "minimal-scrollbar-thumb-bottom", useAtlasSize = "true" }, { Anchors(At("BOTTOMLEFT")) }),
            E("Texture", { parentKey = "Middle", atlas = "minimal-scrollbar-thumb-middle" },
              { Anchors(At("TOPLEFT", 0, 0, "$parent.Begin", "BOTTOMLEFT"), At("BOTTOMRIGHT", 0, 0, "$parent.End", "TOPRIGHT")) }))),
          Scripts(Call("OnLoad", "MockScrollWatch", "precall"), On("OnLoad", "OnLoad"), On("OnSizeChanged", "OnSizeChanged"),
            On("OnEnter", "OnEnter"), On("OnLeave", "OnLeave"), On("OnMouseDown", "OnMouseDown"), On("OnMouseUp", "OnMouseUp"),
            On("OnEnable", "OnEnable"), On("OnDisable", "OnDisable"), On("OnShow", "OnShow")),
        })),
        Scripts(Call("OnLoad", "MockScrollWatch")),
      }),
      Arrow("Back", -1, "TOP", "minimal-scrollbar-arrow-top"),
      Arrow("Forward", 1, "BOTTOM", "minimal-scrollbar-arrow-bottom")),
  }))
end

-- WowTrimScrollBar: the framed bar of the game's windows (end caps, up/down buttons, knob).
do
  local function Arrow(key, dir, point, name)
    return Stepper(key, dir, point, "WowTrimScrollBarStepperMixin",
      { { "direction", dir }, { "upTexture", name .. "-up" }, { "downTexture", name .. "-down" }, { "disabledTexture", name .. "-disabled" } },
      Layers(Layer("ARTWORK", E("Texture", { parentKey = "Texture", atlas = name .. "-up", useAtlasSize = "true" }, { Anchors(At("CENTER")) })),
        Layer("OVERLAY", E("Texture", { parentKey = "Overlay", atlas = "ui-scrollbar-button-overlay", useAtlasSize = "true", hidden = "true" }, { Anchors(At("CENTER")) }))),
      Size(18, 16))
  end
  Add(E("EventFrame", { name = "WowTrimScrollBar", inherits = "ScrollBarBaseTemplate", mixin = "WowTrimScrollBarMixin", virtual = "true" }, {
    Size(25, 560),
    KV({ { "thumbAnchor", "TOP" } }),
    Layers(Layer("BACKGROUND", E("Texture", { parentKey = "Backplate", setAllPoints = "true" }, { E("Color", { r = "0", g = "0", b = "0", a = "0.75" }) }))),
    Frames(
      E("Frame", { parentKey = "Background", setAllPoints = "true" }, {
        Layers(Layer("ARTWORK",
          E("Texture", { parentKey = "Begin", atlas = "ui-scrollbar-endcap-top", useAtlasSize = "true" }, { Anchors(At("TOPLEFT")) }),
          E("Texture", { parentKey = "End", atlas = "ui-scrollbar-endcap-bottom", useAtlasSize = "true" }, { Anchors(At("BOTTOMLEFT")) }),
          E("Texture", { parentKey = "Middle", atlas = "!ui-scrollbar-center" },
            { Anchors(At("TOPLEFT", 0, 0, "$parent.Begin", "BOTTOMLEFT"), At("BOTTOMRIGHT", 0, 0, "$parent.End", "TOPRIGHT")) }))),
      }),
      E("Frame", { parentKey = "Track" }, {
        Anchors(At("TOPLEFT", 4, -22), At("BOTTOMRIGHT", -4, 22)),
        Frames(E("EventButton", { parentKey = "Thumb", mixin = "WowScrollBarThumbScriptsMixin" }, {
          Size(18, 23), Anchors(At("TOP")),
          KV({ { "upBeginTexture", "ui-scrollbar-knob-endcap-top" }, { "upMiddleTexture", "ui-scrollbar-knob-center" }, { "upEndTexture", "ui-scrollbar-knob-endcap-bottom" },
            { "overBeginTexture", "ui-scrollbar-knob-mouseover-endcap-top" }, { "overMiddleTexture", "ui-scrollbar-knob-mouseover-center" }, { "overEndTexture", "ui-scrollbar-knob-mouseover-endcap-bottom" },
            { "disabledBeginTexture", "ui-scrollbar-knob-endcap-top-disabled" }, { "disabledMiddleTexture", "ui-scrollbar-knob-center-disabled" }, { "disabledEndTexture", "ui-scrollbar-knob-endcap-bottom-disabled" } }),
          Layers(Layer("ARTWORK",
            E("Texture", { parentKey = "Begin", atlas = "ui-scrollbar-knob-endcap-top", useAtlasSize = "true" }, { Anchors(At("TOP")) }),
            E("Texture", { parentKey = "End", atlas = "ui-scrollbar-knob-endcap-bottom", useAtlasSize = "true" }, { Anchors(At("BOTTOM")) }),
            E("Texture", { parentKey = "Middle", atlas = "ui-scrollbar-knob-center" },
              { Anchors(At("TOPLEFT", 0, 0, "$parent.Begin", "BOTTOMLEFT"), At("BOTTOMRIGHT", 0, 0, "$parent.End", "TOPRIGHT")) }))),
          Scripts(Call("OnLoad", "MockScrollWatch", "precall"), On("OnLoad", "OnLoad"), On("OnSizeChanged", "OnSizeChanged"),
            On("OnEnter", "OnEnter"), On("OnLeave", "OnLeave"), On("OnMouseDown", "OnMouseDown"), On("OnMouseUp", "OnMouseUp"),
            On("OnEnable", "OnEnable"), On("OnDisable", "OnDisable"), On("OnShow", "OnShow")),
        })),
        Scripts(Call("OnLoad", "MockScrollWatch")),
      }),
      Arrow("Back", -1, "TOP", "ui-scrollbar-scrollupbutton"),
      Arrow("Forward", 1, "BOTTOM", "ui-scrollbar-scrolldownbutton")),
  }))
end

MockXmlLoad({ c = ui }, "Blizzard scroll templates (stand-ins)")
