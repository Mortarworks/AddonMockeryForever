-- Addon Mockery Forever generic fake game: an addon's .xml UI, built like the game builds it.
-- src\xmlui.js parses each .xml file and hands its elements here (in file order, between its
-- <Script> files): frames with their textures, font strings, child frames, anchors, sizes,
-- key values, attributes and script handlers; virtual templates (used by inherits= and by
-- CreateFrame / CreateTexture / CreateFontString from Lua); Font objects. OnLoad runs once the
-- frame and its children are built, like in game. Errors go to the game's error handler.

XML_TEMPLATES = {}
local INTRINSIC = {}
MOCK_XML_INTRINSIC = INTRINSIC -- (C_XMLUtil.GetTemplateInfo in scrollbox.lua reads it)

local FRAME_TAGS = {}
for t in ("Frame Button CheckButton EditBox ScrollFrame Slider StatusBar GameTooltip Cooldown Model PlayerModel DressUpModel "
  .. "TabardModel CinematicModel ModelScene MessageFrame ScrollingMessageFrame SimpleHTML ColorSelect EventFrame DropdownButton "
  .. "ItemButton Minimap MovieFrame Browser OffScreenFrame UnitPositionFrame QuestPOIFrame ScenarioPOIFrame FogOfWarFrame "
  .. "ArchaeologyDigSiteFrame ContainedAlertFrame Checkout ScrollingEditBox"):gmatch("%S+") do FRAME_TAGS[t] = true end
local REGION_TAGS = { Texture = true, FontString = true, MaskTexture = true, Line = true }
-- Button parts given as their own elements (<NormalTexture file="..."/>, <ThumbTexture/>...).
local PART_TEXTURES = { NormalTexture = 1, PushedTexture = 1, DisabledTexture = 1, HighlightTexture = 1, CheckedTexture = 1,
  DisabledCheckedTexture = 1, ThumbTexture = 1, BarTexture = 1, ColorWheelTexture = 1, ColorWheelThumbTexture = 1,
  ColorValueTexture = 1, ColorValueThumbTexture = 1, ColorAlphaTexture = 1, ColorAlphaThumbTexture = 1, SwipeTexture = 1,
  EdgeTexture = 1, BlingTexture = 1 }

-- Handler arguments, as the game passes them to an XML script body.
local ARGS = { OnEvent = "self, event, ...", OnClick = "self, button, down", PreClick = "self, button, down", PostClick = "self, button, down",
  OnUpdate = "self, elapsed", OnEnter = "self, motion", OnLeave = "self, motion", OnMouseDown = "self, button", OnMouseUp = "self, button",
  OnMouseWheel = "self, delta", OnValueChanged = "self, value, userInput", OnTextChanged = "self, userInput", OnKeyDown = "self, key",
  OnKeyUp = "self, key", OnDragStart = "self, button", OnChar = "self, text", OnSizeChanged = "self, width, height",
  OnAttributeChanged = "self, name, value", OnDoubleClick = "self, button", OnVerticalScroll = "self, offset",
  OnHorizontalScroll = "self, offset", OnScrollRangeChanged = "self, xrange, yrange", OnTooltipSetItem = "self",
  OnEditFocusGained = "self", OnEditFocusLost = "self", OnHyperlinkClick = "self, link, text, button", OnHyperlinkEnter = "self, link, text",
  OnHyperlinkLeave = "self", OnFinished = "self, requested", OnPlay = "self", OnStop = "self, requested", OnLoop = "self, loopState" }

local Methods = getmetatable(UIParent).__index
local origCreateFrame = CreateFrame
local origCreateTexture, origCreateFontString, origCreateMask = Methods.CreateTexture, Methods.CreateFontString, Methods.CreateMaskTexture

local function Report(err) local h = geterrorhandler and geterrorhandler() if h then h(err) end end
-- Run fn; a missing game API gets its stand-in and fn runs again, other errors are reported.
local function Run(fn, ...)
  for _ = 1, 10 do
    local ok, err = pcall(fn, ...)
    if ok then return true end
    if not (MockLearn and MockLearn(err)) then Report(err) return false end
  end
end

-- "$parent" / "$Parent" in a name: the nearest named parent's name.
local function Resolve(name, parent)
  if type(name) ~= "string" then return nil end
  if name:find("$[pP]arent") then
    local p = parent
    while p and not (p.GetName and p:GetName()) do p = p.GetParent and p:GetParent() end
    local pn = p and p:GetName() or ""
    name = name:gsub("%$[pP]arent", (pn:gsub("%%", "%%%%")))
  end
  return name
end

local function Bool(v) return v == "true" end
local function Num(v) return tonumber(v) end

local function Dim(node)
  local a = node.a
  local x, y = Num(a.x), Num(a.y)
  for _, c in ipairs(node.c) do
    if c.t == "AbsDimension" or c.t == "RelDimension" then x, y = x or Num(c.a.x), y or Num(c.a.y) end
  end
  return x, y
end

-- relativeKey="$parent.Inset" / "$parent.$parent.Title"
local function ByKey(key, parent, self)
  local o
  for part in key:gmatch("[^%.]+") do
    if part == "$parent" or part == "$Parent" then o = (o or self) and (o or self):GetParent() or parent
    else o = o and o[part] end
    if o == nil then return nil end
  end
  return o
end

local Apply, MakeFrame, MakeRegion

local function Anchors(o, node, parent)
  for _, an in ipairs(node.c) do
    if an.t == "Anchor" then
      local a = an.a
      local rel
      if a.relativeKey then rel = ByKey(a.relativeKey, parent, o)
      elseif a.relativeTo then
        local n = Resolve(a.relativeTo, parent)
        rel = (a.relativeTo == "$parent" or a.relativeTo == "$Parent") and parent or _G[n]
      end
      local x, y = Num(a.x), Num(a.y)
      for _, c in ipairs(an.c) do if c.t == "Offset" then local ox, oy = Dim(c) x, y = x or ox, y or oy end end
      o:SetPoint(a.point or "TOPLEFT", rel or parent, a.relativePoint or a.point or "TOPLEFT", x or 0, y or 0)
    end
  end
end

-- intrinsicOrder="precall" / "postcall" (EventFrame, EventButton...): the intrinsic's handler runs
-- before / after the frame's own one, whatever the frame (or later SetScript / HookScript) sets.
-- The frame keeps its own handlers apart (GetScript returns those) and _scripts holds the mix.
local function Rebuild(o, n)
  local intr, own = rawget(o, "_intr"), rawget(o, "_intrOwn")
  local i, u = intr[n], own[n]
  if not i then o._scripts[n] = u return end
  o._scripts[n] = function(...)
    for _, f in ipairs(i.precall) do f(...) end
    local r1, r2 = nil, nil
    if u then r1, r2 = u(...) end
    for _, f in ipairs(i.postcall) do f(...) end
    return r1, r2
  end
end
local function AddIntrinsic(o, n, fn, order)
  local intr = rawget(o, "_intr")
  if not intr then
    intr = {}
    local own = {}
    for k, v in pairs(o._scripts) do own[k] = v end
    rawset(o, "_intr", intr)
    rawset(o, "_intrOwn", own)
    rawset(o, "SetScript", function(self, s, f) own[s] = f Rebuild(self, s) end)
    rawset(o, "GetScript", function(self, s) return own[s] end)
    rawset(o, "HookScript", function(self, s, f)
      local old = own[s]
      own[s] = old and function(...) old(...) return f(...) end or f
      Rebuild(self, s)
    end)
  end
  intr[n] = intr[n] or { precall = {}, postcall = {} }
  table.insert(intr[n][order], fn)
  Rebuild(o, n)
end

local function Handler(o, h, file)
  local a, fn = h.a
  if a["function"] then fn = _G[a["function"]]
  elseif a.method then
    local m = a.method
    fn = function(self, ...) local f = self[m] if f then return f(self, ...) end end
  elseif h.x and h.x:match("%S") then
    local code, err = load("return function(" .. (ARGS[h.t] or "self, ...") .. ")\n" .. h.x .. "\nend", "@" .. file .. ":" .. (h.line or 0))
    if not code then Report(file .. ": " .. tostring(err)) return end
    fn = code()
  end
  if not fn then return end
  if a.intrinsicOrder == "precall" or a.intrinsicOrder == "postcall" then AddIntrinsic(o, h.t, fn, a.intrinsicOrder) return end
  local old = o.GetScript and o:GetScript(h.t)
  if old and a.inherit == "prepend" then local new = fn fn = function(...) new(...) return old(...) end
  elseif old and a.inherit == "append" then local new = fn fn = function(...) old(...) return new(...) end end
  o:SetScript(h.t, fn)
end

local function KeyValue(o, kv)
  local a = kv.a
  local v = a.value
  if a.type == "number" then v = tonumber(v) elseif a.type == "boolean" then v = v == "true"
  elseif a.type == "nil" then v = nil elseif a.type == "global" then v = _G[v] end
  if a.key then o[tonumber(a.key) or a.key] = v end
end

local function FontObject(node)
  local a = node.a
  local f = rawget(_G, a.name) or (CreateFont and CreateFont(a.name))
  if not f then return end
  local base = a.inherits and rawget(_G, a.inherits)
  if base and f.CopyFontObject then f:CopyFontObject(base) end
  local size
  for _, c in ipairs(node.c) do
    if c.t == "FontHeight" then for _, v in ipairs(c.c) do if v.t == "AbsValue" then size = Num(v.a.val) end end end
    if c.t == "Color" and f.SetTextColor then f:SetTextColor(Num(c.a.r) or 1, Num(c.a.g) or 1, Num(c.a.b) or 1, Num(c.a.a) or 1) end
  end
  if a.font or size then
    local file, s, flags = f:GetFont()
    f:SetFont(a.font or file, size or Num(a.height) or s, a.outline == "NORMAL" and "OUTLINE" or a.outline == "THICK" and "THICKOUTLINE" or flags)
  end
end

-- An element's attributes and children, on the object it made (a frame, texture or font string).
Apply = function(o, node, parent, file)
  local a, region = node.a, o._kind == "Texture" or o._kind == "FontString" or o._kind == "MaskTexture" or o._kind == "Line"
  if a.mixin or a.secureMixin then
    for m in ((a.mixin or "") .. "," .. (a.secureMixin or "")):gmatch("[^,%s]+") do
      local t = _G[m]
      if type(t) == "table" then for k, v in pairs(t) do o[k] = v end end
    end
  end
  if a.parentKey and parent then parent[a.parentKey] = o end
  if a.parentArray and parent then parent[a.parentArray] = parent[a.parentArray] or {} table.insert(parent[a.parentArray], o) end
  if a.setAllPoints == "true" then o:SetAllPoints() end
  if a.alpha then o:SetAlpha(Num(a.alpha)) end
  if a.id and o.SetID then o:SetID(Num(a.id)) end
  if a.frameStrata then o:SetFrameStrata(a.frameStrata) end
  if a.frameLevel then o:SetFrameLevel(Num(a.frameLevel)) end
  if a.toplevel == "true" then o:SetToplevel(true) end
  if a.movable == "true" then o:SetMovable(true) end
  if a.enableMouse == "true" and o.EnableMouse then o:EnableMouse(true) end
  if a.clampedToScreen == "true" then o:SetClampedToScreen(true) end
  if a.justifyH then o:SetJustifyH(a.justifyH) end
  if a.justifyV then o:SetJustifyV(a.justifyV) end
  if a.text then o:SetText(rawget(_G, a.text) or a.text) end
  if a.file then o:SetTexture(a.file) end
  if a.atlas then o:SetAtlas(a.atlas, a.useAtlasSize == "true") end
  if a.font and not region and o.SetFontObject then o:SetFontObject(a.font) end
  if region and o._kind == "FontString" and a.inherits and rawget(_G, a.inherits) then o:SetFontObject(_G[a.inherits]) end
  if a.maxLines then o:SetMaxLines(Num(a.maxLines)) end
  if a.wordwrap then o:SetWordWrap(a.wordwrap == "true") end
  if a.multiLine == "true" then o:SetMultiLine(true) end
  if a.autoFocus and o.SetAutoFocus then o:SetAutoFocus(a.autoFocus == "true") end
  if a.numeric == "true" then o:SetNumeric(true) end
  if a.letters and o.SetMaxLetters then o:SetMaxLetters(Num(a.letters)) end
  if a.minValue or a.maxValue then o:SetMinMaxValues(Num(a.minValue) or 0, Num(a.maxValue) or 0) end
  if a.defaultValue then o:SetValue(Num(a.defaultValue)) end
  if a.orientation and o.SetOrientation then o:SetOrientation(a.orientation) end
  for _, c in ipairs(node.c) do
    local t = c.t
    if t == "Size" then
      local x, y = Dim(c)
      if x and y then o:SetSize(x, y) elseif x then o:SetWidth(x) elseif y then o:SetHeight(y) end
    elseif t == "Anchors" then Anchors(o, c, o:GetParent() or parent)
    elseif t == "Layers" then
      for _, layer in ipairs(c.c) do
        for _, r in ipairs(layer.c) do if REGION_TAGS[r.t] then MakeRegion(r, o, layer.a.level or "ARTWORK", file, layer.a.textureSubLevel) end end
      end
    elseif t == "Frames" then
      for _, f in ipairs(c.c) do if FRAME_TAGS[f.t] or INTRINSIC[f.t] then MakeFrame(f, o, file) end end
    elseif t == "ScrollChild" then
      for _, f in ipairs(c.c) do
        if FRAME_TAGS[f.t] or INTRINSIC[f.t] then local child = MakeFrame(f, o, file) if child then o:SetScrollChild(child) end end
      end
    elseif t == "Scripts" then for _, h in ipairs(c.c) do Handler(o, h, file) end
    elseif t == "KeyValues" then for _, kv in ipairs(c.c) do if kv.t == "KeyValue" then KeyValue(o, kv) end end
    elseif t == "Attributes" then
      for _, at in ipairs(c.c) do
        if at.t == "Attribute" and at.a.name then
          local v = at.a.value
          if at.a.type == "number" then v = tonumber(v) elseif at.a.type == "boolean" then v = v == "true" end
          o:SetAttribute(at.a.name, v)
        end
      end
    elseif t == "TexCoords" then o:SetTexCoord(Num(c.a.left) or 0, Num(c.a.right) or 1, Num(c.a.top) or 0, Num(c.a.bottom) or 1)
    elseif t == "Color" then
      local r, g, b, al = Num(c.a.r) or 1, Num(c.a.g) or 1, Num(c.a.b) or 1, Num(c.a.a) or 1
      if c.a.color and type(_G[c.a.color]) == "table" and _G[c.a.color].GetRGBA then r, g, b, al = _G[c.a.color]:GetRGBA() end
      if o._kind == "FontString" then o:SetTextColor(r, g, b, al) elseif region then o:SetColorTexture(r, g, b, al) end
    elseif PART_TEXTURES[t] then
      local tex = o["Get" .. t](o)
      if tex then
        if c.a.inherits and XML_TEMPLATES[c.a.inherits] then Apply(tex, XML_TEMPLATES[c.a.inherits], o, file) end
        Apply(tex, c, o, file)
        if t == "NormalTexture" then rawset(o, "_normal", tex) end
      end
    elseif t == "ButtonText" then
      local fs = rawget(o, "_fs") or o:CreateFontString(Resolve(c.a.name, o), "OVERLAY", c.a.inherits)
      rawset(o, "_fs", fs)
      Apply(fs, c, o, file)
    elseif t == "Animations" then
      for _, g in ipairs(c.c) do
        if g.t == "AnimationGroup" then
          local group = o:CreateAnimationGroup(Resolve(g.a.name, o))
          if g.a.parentKey then o[g.a.parentKey] = group end
          for _, an in ipairs(g.c) do
            if an.t == "Scripts" then for _, h in ipairs(an.c) do Handler(group, h, file) end
            elseif an.t ~= "KeyValues" then
              local anim = group:CreateAnimation(an.t, Resolve(an.a.name, o))
              if an.a.parentKey then group[an.a.parentKey] = anim end
            end
          end
        end
      end
    end
  end
  -- hidden="true": the object is made hidden (no OnHide, like in game); "false" undoes a template's
  if a.hidden == "true" then rawset(o, "_shown", false) elseif a.hidden == "false" then rawset(o, "_shown", true) end
end

-- An inherited template list ("A, B"): XML ones applied in order (their own inherits first).
local function ApplyTemplates(o, list, parent, file, seen)
  if type(list) ~= "string" then return end
  for name in list:gmatch("[^,%s]+") do
    local node = XML_TEMPLATES[name]
    if node and not (seen and seen[name]) then
      seen = seen or {}
      seen[name] = true
      -- a template made with an intrinsic type (<EventButton name="X" virtual="true">): that first
      if INTRINSIC[node.t] then ApplyTemplates(o, node.t, parent, file, seen) end
      ApplyTemplates(o, node.a.inherits, parent, file, seen)
      Apply(o, node, parent, file)
    end
  end
end

local function FireLoad(f)
  -- (_scripts: with any intrinsic OnLoad around the frame's own)
  local s = rawget(f, "_scripts")
  local fn = s and s.OnLoad or (f.GetScript and f:GetScript("OnLoad"))
  if fn then Run(fn, f) end
end

-- CreateFrame, as the game does it: "$parent" names, XML templates (and the fake game's built-in
-- ones), then OnLoad.
local function Construct(kind, name, parent, inherits, node, file)
  name = Resolve(name, parent or UIParent)
  local f = origCreateFrame(kind, name, parent, inherits)
  ApplyTemplates(f, inherits, parent, file or "template")
  if node then Apply(f, node, parent, file) end
  FireLoad(f)
  return f
end
function CreateFrame(kind, name, parent, template, id)
  -- An intrinsic type (ItemButton...): its base type, inheriting itself first, like in game.
  local base = type(kind) == "string" and INTRINSIC[kind]
  if base then template = kind .. (template and ("," .. template) or "") kind = base.t end
  local f = Construct(kind, name, parent, template)
  if id and f.SetID then f:SetID(id) end
  return f
end

MakeFrame = function(node, parent, file)
  local a = node.a
  if a.virtual == "true" or a.intrinsic == "true" then
    if a.name then XML_TEMPLATES[a.name] = node end
    if a.intrinsic == "true" and a.name then INTRINSIC[a.name] = node end
    return nil
  end
  if a.parent then parent = _G[a.parent] or parent end
  local kind, inherits = node.t, a.inherits
  -- An element type made with intrinsic="true": its base type, and it inherits itself.
  local base = INTRINSIC[kind]
  if base then inherits = kind .. (inherits and ("," .. inherits) or "") kind = base.t end
  local f
  Run(function() f = Construct(kind, a.name, parent, inherits, node, file) end)
  return f
end

MakeRegion = function(node, parent, layer, file, sub)
  local a = node.a
  if a.virtual == "true" then if a.name then XML_TEMPLATES[a.name] = node end return nil end
  local name = Resolve(a.name, parent)
  local r
  if node.t == "FontString" then r = parent:CreateFontString(name, layer, a.inherits)
  elseif node.t == "MaskTexture" then r = parent:CreateMaskTexture(name, layer, a.inherits)
  elseif node.t == "Line" and parent.CreateLine then r = parent:CreateLine(name, layer, a.inherits)
  else r = parent:CreateTexture(name, layer, a.inherits, tonumber(sub)) end
  Apply(r, node, parent, file)
  return r
end

-- Textures, masks and font strings made from Lua get names and XML templates too.
local function Region(orig)
  return function(self, name, layer, template, ...)
    local r = orig(self, name, layer, template, ...)
    name = Resolve(name, self)
    if name then rawset(r, "_name", name) _G[name] = r end
    if type(template) == "string" and XML_TEMPLATES[template] then ApplyTemplates(r, template, self, "template") end
    return r
  end
end
Methods.CreateTexture = Region(origCreateTexture)
Methods.CreateFontString = Region(origCreateFontString)
Methods.CreateMaskTexture = Region(origCreateMask)

---One .xml file's elements (the <Ui> element's children, without its Script/Include ones).
function MockXmlLoad(ui, file)
  for _, node in ipairs(ui.c or {}) do
    local t = node.t
    if FRAME_TAGS[t] or INTRINSIC[t] then MakeFrame(node, nil, file)
    elseif REGION_TAGS[t] then if node.a.name then XML_TEMPLATES[node.a.name] = node end
    elseif t == "Font" then Run(FontObject, node)
    elseif t == "FontFamily" then
      if node.a.name and CreateFont and not rawget(_G, node.a.name) then
        local f = CreateFont(node.a.name)
        for _, m in ipairs(node.c) do
          if m.t == "Member" then for _, fo in ipairs(m.c) do if fo.t == "Font" and fo.a.font then f:SetFont(fo.a.font, Num(fo.a.height) or 12, fo.a.outline) end end break end
        end
      end
    elseif t == "AnimationGroup" and node.a.name then XML_TEMPLATES[node.a.name] = node
    end
  end
end
