-- Addon Mockery Forever generic fake game: frames, layout and timers for loading any addon outside the game
-- (fengari, Lua 5.3). Started as Gear Sync's test mock.
-- Frames remember anchors and sizes so the test can tell what sticks out of the window.
local debug = debug -- kept: addons don't get the debug library (addonmock.js hides it)

unpack = table.unpack
table.maxn = table.maxn or function(t) local n = 0 for k in pairs(t) do if type(k) == "number" and k > n then n = k end end return n end
tinsert, tremove, wipe = table.insert, table.remove, function(t) for k in pairs(t) do t[k] = nil end return t end
table.wipe = wipe
-- Lua 5.1 keeps these (WoW too): table.getn, table.setn, getn.
table.getn = table.getn or function(t) return #t end
table.setn = table.setn or function() end
getn = getn or table.getn
-- Lua 5.1's ipairs reads the table raw (5.3's follows __index, so a table whose __index always
-- answers would loop forever) and wants a table.
do
  local rawget, type = rawget, type
  local function inext(t, i) i = i + 1 local v = rawget(t, i) if v ~= nil then return i, v end end
  ipairs = function(t)
    if type(t) ~= "table" then error("bad argument #1 to 'ipairs' (table expected, got " .. type(t) .. ")", 2) end
    return inext, t, 0
  end
end
-- Lua 5.1's setfenv/getfenv, which WoW has: an addon's "setfenv(1, ns.env)" keeps its globals
-- private, like in game (in 5.3 a function's globals table is its _ENV upvalue). Every table handed
-- to setfenv is listed in MOCK_ENVS so test scripts can still reach an addon's private globals.
MOCK_ENVS = {}
do
  local function envIndex(f)
    for i = 1, 255 do
      local name = debug.getupvalue(f, i)
      if name == nil then return nil end
      if name == "_ENV" then return i end
    end
  end
  local function target(f, level)
    if type(f) == "number" then
      if f == 0 then return nil end
      local info = debug.getinfo(f + level, "f")
      return info and info.func
    end
    return f
  end
  function setfenv(f, env)
    local fn = target(f, 2)
    if type(fn) ~= "function" or type(env) ~= "table" then return fn end
    local i = envIndex(fn)
    if i then
      -- a cell of its own, so functions that shared the old one keep theirs (like 5.1)
      local function cell() return env end
      debug.upvaluejoin(fn, i, cell, 1)
    end
    if env ~= _G then
      local known = false
      for _, e in ipairs(MOCK_ENVS) do if e == env then known = true break end end
      if not known then MOCK_ENVS[#MOCK_ENVS + 1] = env end
    end
    return fn
  end
  function getfenv(f)
    local fn = target(f or 1, 2)
    if type(fn) ~= "function" then return _G end
    local i = envIndex(fn)
    if i then local _, v = debug.getupvalue(fn, i) return v end
    return _G
  end
end
bit = { band = function(a, b) return math.floor(a) & math.floor(b) end }
-- The game's Lua has math.round (Blizzard's MathUtil: Round = math.round); halves away from zero.
math.round = math.round or function(x) if x >= 0 then return math.floor(x + 0.5) end return math.ceil(x - 0.5) end
-- and the rest MathUtil takes from it (Clamp, Lerp, Saturate, Sign, PercentageBetween, Wrap)
math.clamp = math.clamp or function(v, lo, hi) return math.min(math.max(v, lo), hi) end
math.lerp = math.lerp or function(a, b, t) return a + (b - a) * t end
math.normalize = math.normalize or function(v, a, b) if a == b then return 0 end return (v - a) / (b - a) end
math.saturate = math.saturate or function(v) return math.min(math.max(v, 0), 1) end
math.sign = math.sign or function(v) return v > 0 and 1 or v < 0 and -1 or 0 end
math.wrap = math.wrap or function(v, lo, hi) local n = hi - lo if n == 0 then return lo end return lo + (v - lo) % n end
-- and table.contains (TableUtil: tContains = table.contains)
table.contains = table.contains or function(t, v) for _, x in pairs(t) do if x == v then return true end end return false end
-- and table.removevalue (tDeleteItem): removes every v from the array, returns how many
table.removevalue = table.removevalue or function(t, v)
  local n = #t
  for i = n, 1, -1 do if t[i] == v then table.remove(t, i) end end
  return n - #t
end
-- Lua 5.1 formats floats with %d/%x by cutting them; 5.3 throws. Do it the 5.1 way.
do
  local fmt = string.format
  string.format = function(f, ...)
    local args, i = { ... }, 0
    for spec in f:gmatch("%%[-+ #0]*%d*%.?%d*(%a)") do
      i = i + 1
      if spec:match("[dixXc]") and type(args[i]) == "number" then args[i] = math.floor(args[i]) end
    end
    return fmt(f, table.unpack(args, 1, select("#", ...)))
  end
end

NOW = 1000
function time() return math.floor(NOW) end
function GetTime() return NOW end
date = os.date
difftime = os.difftime -- the game has it as a global too
-- fengari has no garbage collector calls (lua_gc not implemented); the game's collectgarbage works
do
  local gc = collectgarbage
  collectgarbage = function(opt, ...)
    local ok, a, b = pcall(gc, opt, ...)
    if ok then return a, b end
    if opt == "count" then return 0 end
    return 0
  end
end

------------------------------------------------------------------------
-- Frames
------------------------------------------------------------------------
-- Every frame and region made (not "ALL": that global is Blizzard's string "All").
MOCK_FRAMES = {}
local Obj = {}
local function noop() end
local function new(kind, parent, name)
  local o = setmetatable({ _kind = kind, _parent = parent, _name = name, _points = {}, _shown = true,
    _scripts = {}, _children = {}, _regions = {}, _events = {}, _enabled = true }, Obj)
  MOCK_FRAMES[#MOCK_FRAMES + 1] = o
  if parent then
    if kind == "Texture" or kind == "FontString" or kind == "MaskTexture" or kind == "Line" then table.insert(parent._regions, o)
    else table.insert(parent._children, o) end
  end
  if name then _G[name] = o end
  return o
end
-- Methods are Capitalized: anything we don't fake is a harmless no-op. Lowercase fields stay nil.
-- Buttons' other textures and font strings (SetPushedTexture / GetHighlightTexture /
-- GetFontString...) hand back a real fake region, so code can keep calling methods on them.
local function Part(self, key, kind)
  local p = rawget(self, key)
  if not p then
    p = new(kind, self)
    p:SetAllPoints()
    -- Which part it is (NormalTexture, PushedTexture, HighlightTexture...): the page only draws
    -- the ones the button shows right now.
    p._role = key:match("^_part(%w+)$")
    rawset(self, key, p)
  end
  return p
end
-- Like the game, a frame's metatable __index is a plain table of methods (libraries such as
-- Poncho read getmetatable(UIParent).__index and call methods from it). Methods the fake frames
-- don't define come from the fallback below, which works for any frame passed as self.
Obj.__index = Obj
setmetatable(Obj, { __index = function(_, k)
  if type(k) ~= "string" or not k:match("^%u") then return nil end
  local part = k:match("^Get(%w*Texture)$")
  if part then return function(self) return Part(self, "_part" .. part, "Texture") end end
  part = k:match("^Set(%w*Texture)$")
  if part then return function(self, tex) local p = Part(self, "_part" .. part, "Texture"); if type(tex) == "table" then p._tex = rawget(tex, "_tex"); p._atlas = rawget(tex, "_atlas") else p._tex = tex end end end
  part = k:match("^Set(%w+)Atlas$")
  if part then return function(self, atlas) local p = Part(self, "_part" .. part .. "Texture", "Texture"); p._atlas = atlas end end
  part = k:match("^Get(%w*FontString)$")
  if part then return function(self) return Part(self, "_part" .. part, "FontString") end end
  -- Not a method name in Forever (its API docs or Blizzard's UI code): nil, like in game, so
  -- "if not frame.TopLeftCorner then" (NineSlice) and child keys work.
  local api = rawget(_G, "MOCK_API")
  if api and not (api.methods[k] or (api.ui and api.ui.methods and api.ui.methods[k])) then return nil end
  -- A method the fake frames don't have: noted (with what Forever's docs say) only when it's
  -- actually called, so "if frame.Something then" checks don't raise false alarms.
  return function(self, ...)
    if MockMethod then return MockMethod(type(self) == "table" and rawget(self, "_kind") or "Frame", k)(self, ...) end
  end
end })
local function Fire(self, name, ...)
  local fn = self._scripts[name]
  if fn then fn(self, ...) end
end
Obj.Fire = Fire
function Obj:GetObjectType() return self._kind end
function Obj:GetName() return self._name end
function Obj:SetScript(n, fn) self._scripts[n] = fn end
function Obj:GetScript(n) return self._scripts[n] end
function Obj:HookScript(n, fn)
  local old = self._scripts[n]
  self._scripts[n] = function(...) if old then old(...) end fn(...) end
end
function Obj:RegisterEvent(e) self._events[e] = true end
function Obj:UnregisterEvent(e) self._events[e] = nil end
function Obj:GetParent() return self._parent end
function Obj:SetParent(p)
  local old = self._parent
  if old then for i, c in ipairs(old._children) do if c == self then table.remove(old._children, i) break end end end
  self._parent = p
  if p then table.insert(p._children, self) end
end
function Obj:GetChildren() return table.unpack(self._children) end
function Obj:GetRegions() return table.unpack(self._regions) end
function Obj:GetNumRegions() return #self._regions end
local function ShowTree(o, how)
  for _, c in ipairs(o._children) do
    if c._shown then Fire(c, how); ShowTree(c, how) end
  end
end
function Obj:Show()
  if self._shown then return end
  self._shown = true
  if self:IsVisible() then Fire(self, "OnShow"); ShowTree(self, "OnShow") end
end
function Obj:Hide()
  if not self._shown then return end
  local was = self:IsVisible()
  self._shown = false
  if was then Fire(self, "OnHide"); ShowTree(self, "OnHide") end
end
function Obj:SetShown(v) if v then self:Show() else self:Hide() end end
function Obj:IsShown() return self._shown end
function Obj:IsVisible()
  -- (raw fields: a parent that isn't a fake frame, like an API stand-in, ends the walk)
  local o = self
  while o do if not rawget(o, "_shown") then return false end o = rawget(o, "_parent") end
  return true
end
function Obj:SetText(t)
  self._text = t ~= nil and tostring(t) or nil
  if self._kind == "Button" or self._kind == "CheckButton" then
    if not rawget(self, "_fs") then self._fs = new("FontString", self) ; self._fs:SetPoint("CENTER") end
    self._fs._text = self._text
  end
  if self._kind == "EditBox" then
    -- userInput: typing on the live page (MOCK_TYPING) or a test script calling SetText itself;
    -- addon code setting the text is not user input, like in game
    local src = debug.getinfo(2, "S")
    local user = MOCK_TYPING == self or (src and MOCK_TEST_CHUNKS and MOCK_TEST_CHUNKS[src.source]) or false
    if MOCK_TYPING == self then MOCK_TYPING = nil end -- the handler's own SetText is code, not typing
    Fire(self, "OnTextChanged", user and true or false)
  end
end
function Obj:GetText() return self._text end
function Obj:GetFontString() return rawget(self, "_fs") end
-- SetFormattedText: SetText with string.format (a button gets its label font string too, like SetText).
function Obj:SetFormattedText(fmt, ...) self:SetText(tostring(fmt):format(...)) end
-- Animation groups (CreateAnimationGroup / CreateAnimation): they keep their settings and scripts
-- and play instantly: Play runs OnPlay, then OnFinished; Stop runs OnStop. Nothing moves on screen.
local function AnimObject(kind, owner)
  local a = { _kind = kind, _owner = owner, _scripts = {}, _anims = {}, _settings = {} }
  return setmetatable(a, { __index = function(t, k)
    if type(k) ~= "string" then return nil end
    local key = k:match("^Set(.+)$")
    if key then return function(self, v) self._settings[key] = v end end
    key = k:match("^Get(.+)$") or k:match("^Is(.+)$")
    if key then return function(self) return self._settings[key] end end
    return function() end
  end })
end
local function AnimScript(a, what, ...) local fn = a._scripts[what] if fn then fn(a, ...) end end
function Obj:CreateAnimationGroup(name)
  local g = AnimObject("AnimationGroup", self)
  g._name = name
  function g:GetParent() return self._owner end
  function g:GetName() return self._name end
  function g:SetScript(what, fn) self._scripts[what] = fn end
  function g:GetScript(what) return self._scripts[what] end
  function g:HookScript(what, fn) local old = self._scripts[what] self._scripts[what] = function(...) if old then old(...) end fn(...) end end
  function g:CreateAnimation(kind, aname)
    local a = AnimObject(kind or "Animation", self)
    a._name = aname
    function a:GetParent() return self._owner end
    function a:GetRegionParent() return self._owner._owner end
    function a:GetName() return self._name end
    function a:SetScript(what, fn) self._scripts[what] = fn end
    function a:GetScript(what) return self._scripts[what] end
    function a:GetObjectType() return self._kind end
    table.insert(self._anims, a)
    return a
  end
  function g:GetAnimations() return table.unpack(self._anims) end
  function g:IsPlaying() return self._playing == true end
  function g:Play()
    self._playing = true
    AnimScript(self, "OnPlay")
    for _, a in ipairs(self._anims) do AnimScript(a, "OnPlay") AnimScript(a, "OnFinished") end
    self._playing = false
    AnimScript(self, "OnFinished")
  end
  function g:Restart() self:Play() end
  function g:Stop() if self._playing then self._playing = false end AnimScript(self, "OnStop") end
  function g:Finish() self:Stop() end
  function g:Pause() end
  function g:IsPaused() return false end
  function g:IsDone() return not self._playing end
  function g:GetObjectType() return "AnimationGroup" end
  return g
end
function Obj:SetNumeric() end
function Obj:SetChecked(v) self._checked = v and true or false end
function Obj:GetChecked() return self._checked end
function Obj:SetEnabled(v) self._enabled = v and true or false end
function Obj:Enable() self._enabled = true end
function Obj:Disable() self._enabled = false end
function Obj:IsEnabled() return self._enabled end
function Obj:HasFocus() return false end
function Obj:IsMouseOver() return false end
function Obj:GetFrameLevel() return self._level or 1 end
function Obj:SetFrameLevel(l) self._level = l end
-- Strata: set or taken from the parent, like the game (used by the scroll bar check).
function Obj:SetFrameStrata(s) self._strata = s end
function Obj:GetFrameStrata()
  local o = self
  while o do local s = rawget(o, "_strata") if s then return s end o = rawget(o, "_parent") end
  return "MEDIUM"
end
function Obj:SetToplevel(v) self._toplevel = v and true or nil end
-- Where o draws: strata rank, then level (one above its parent unless set), like the game.
local STRATA_RANK = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
function MockDrawOrder(o)
  local level, x = nil, o
  local up = 0
  while x do
    local l = rawget(x, "_level")
    if l then level = l + up break end
    up = up + 1; x = rawget(x, "_parent")
  end
  return STRATA_RANK[o:GetFrameStrata()] or 3, level or up
end
-- Text metrics. With the game's fonts (MOCK_FONT_WIDTHS, real letter widths read from your install)
-- the size and wrapping match what the page draws; without them, 6 px per letter at 12 px.
function FontSizeOf(o)
  local s = rawget(o, "_fsize")
  if s then return s end
  local n = tostring(rawget(o, "_font") or "GameFontNormal")
  if n:find("Huge") then return 20 elseif n:find("Large") then return 16 elseif n:find("Small") or n:find("Tiny") then return 10 end
  return 12
end
local function FontWidthsOf(o)
  local w = MOCK_FONT_WIDTHS
  if not w then return nil end
  local n = tostring(rawget(o, "_fontfile") or rawget(o, "_font") or "")
  if (n:find("ARIALN") or n:find("Number") or n:find("Chat")) and w.arialn then return w.arialn end
  return w.friz
end
local function PlainText(t)
  return (t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "\226\151\134 "):gsub("|H.-|h", ""):gsub("|h", ""):gsub("|n", "\n")
end
local function Width(s, size, widths)
  if not widths then return #s * 6 * size / 12 end
  local w = 0
  for i = 1, #s do w = w + (widths[s:byte(i)] or 0.55) end
  return w * size
end
-- The lines o's text breaks into at width (nil = no wrapping), the way the page wraps them.
function TextLines(o, width)
  local size, widths = FontSizeOf(o), FontWidthsOf(o)
  local maxW = (width and width > size) and width + 1 or math.huge
  local lines = {}
  for para in (PlainText(rawget(o, "_text")) .. "\n"):gmatch("(.-)\n") do
    local line, lineW = "", 0
    for word, space in para:gmatch("(%S*)(%s*)") do
      if word ~= "" then
        local w = Width(word, size, widths)
        if lineW + w > maxW and lineW > 0 then lines[#lines + 1] = line; line, lineW = "", 0 end
        line, lineW = line .. word, lineW + w
      end
      if space ~= "" then line, lineW = line .. space, lineW + Width(space, size, widths) end
    end
    lines[#lines + 1] = line
  end
  local max = rawget(o, "_maxlines")
  if max and max > 0 and #lines > max then for i = #lines, max + 1, -1 do lines[i] = nil end end
  return lines, size, widths
end
-- Does o have its own width (SetWidth, or anchors on its left and its right)? Only then text wraps.
function HasOwnWidth(o)
  if rawget(o, "_w") then return true end
  local seen
  for _, p in ipairs(o._points) do
    local pt = p.point or ""
    local h = pt:find("LEFT") and 0 or pt:find("RIGHT") and 1 or 0.5
    if seen and seen ~= h then return true end
    seen = h
  end
  return false
end
function Obj:GetFont() return rawget(self, "_fontfile") or "Fonts\\FRIZQT__.TTF", FontSizeOf(self), rawget(self, "_fflags") or "" end
function Obj:GetStringWidth()
  local lines, size, widths = TextLines(self, nil)
  local w = 0
  for _, l in ipairs(lines) do w = math.max(w, Width(l, size, widths)) end
  return w
end
function Obj:GetUnboundedStringWidth() return self:GetStringWidth() end
function Obj:GetStringHeight()
  local width = HasOwnWidth(self) and self:GetWidth() or nil
  local lines, size = TextLines(self, width)
  if (rawget(self, "_text") or "") == "" then return 0 end
  return #lines * (size + 2) - 2
end
function Obj:GetNumLines() return #(TextLines(self, HasOwnWidth(self) and self:GetWidth() or nil)) end
function Obj:IsTruncated() return false end
function Obj:SetTexture(t, wrapH, wrapV) self._tex = t; self._atlas = nil; self._wrap = (wrapH == "REPEAT" or wrapV == "REPEAT") or nil end
function Obj:GetTexture() return self._tex end
function Obj:SetColorTexture(r, g, b, a) self._color = { r, g, b, a or 1 }; self._tex = nil end
-- 4 numbers (left, right, top, bottom) or the 8-number corner form.
function Obj:SetTexCoord(a, b, c, d, e, f, g, h)
  if e then self._tc = { a, e, b, d } elseif d then self._tc = { a, b, c, d } end
end
function Obj:GetTexCoord() local t = self._tc or { 0, 1, 0, 1 } return t[1], t[3], t[1], t[4], t[2], t[3], t[2], t[4] end
function Obj:SetNormalTexture(t) local x = Part(self, "_partNormalTexture", "Texture"); if type(t) == "table" then x._tex = rawget(t, "_tex"); x._atlas = rawget(t, "_atlas") else x._tex = t end; self._normal = x end
function Obj:GetNormalTexture() return rawget(self, "_normal") or Part(self, "_partNormalTexture", "Texture") end
function Obj:SetFontObject(f) self._font = type(f) == "table" and (rawget(f, "_name") or rawget(f, "_font")) or f end
function Obj:SetFont(file, size, flags) self._fontfile, self._fsize, self._fflags = file, size, flags; return true end
-- The game puts the scroll child at the scroll frame's top left (scrolled to the top).
function Obj:SetScrollChild(c)
  self._child = c
  if c and #c._points == 0 then c:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0) end
end
function Obj:CreateTexture(_, layer) local t = new("Texture", self); t._layer = layer; return t end
function Obj:CreateMaskTexture() return new("MaskTexture", self) end
function Obj:CreateLine(_, layer) local l = new("Line", self); l._layer = layer; return l end
function Obj:CreateFontString(_, layer, font) local t = new("FontString", self); t._font = font; return t end
-- Looks, recorded for the preview
function Obj:SetTextColor(r, g, b) self._tcolor = { r, g, b } end
-- Attributes (SetAttribute / GetAttribute), kept per frame; OnAttributeChanged runs like in game.
function Obj:SetAttribute(k, v)
  local a = rawget(self, "_attrs") or {}
  rawset(self, "_attrs", a)
  a[k] = v
  local fn = self._scripts.OnAttributeChanged
  if fn then fn(self, k, v) end
end
function Obj:GetAttribute(k) local a = rawget(self, "_attrs") return a and a[k] end
-- Moving windows (Shift+drag on the live page moves them; see LiveMove in preview.lua).
function Obj:SetMovable(v) self._movable = v and true or nil end
function Obj:IsMovable() return self._movable or false end
function Obj:StartMoving() end
function Obj:StopMovingOrSizing() end
function Obj:RegisterForDrag(...) self._drag = { ... } end
function Obj:SetClampedToScreen(v) self._clamped = v end
function Obj:SetJustifyH(j) self._justify = j end
function Obj:GetJustifyH() return self._justify or "CENTER" end
function Obj:SetJustifyV(j) self._justifyV = j end
function Obj:GetJustifyV() return self._justifyV or "MIDDLE" end
function Obj:SetWordWrap(v) self._nowrap = not v or nil end
function Obj:SetMaxLines(n) self._maxlines = n end
-- Multi-line edit boxes wrap their text at their width, starting at the top left.
function Obj:SetMultiLine(v) self._multiline = v and true or nil end
function Obj:IsMultiLine() return rawget(self, "_multiline") or false end
function Obj:SetBackdropColor(r, g, b, a) self._bdbg = { r, g, b, a or 1 } end
function Obj:SetBackdropBorderColor(r, g, b, a) self._bdedge = { r, g, b, a or 1 } end
function Obj:SetStatusBarColor(r, g, b) self._barcolor = { r, g, b } end
function Obj:SetDesaturated(v) self._desat = v and true or false end
function Obj:SetAlpha(a) self._alpha = a end
function Obj:SetAtlas(a, useSize)
  self._atlas = a; self._tex = nil; self._tc = nil
  if useSize and C_Texture and C_Texture.GetAtlasInfo then
    local info = C_Texture.GetAtlasInfo(a)
    if info and info.width and info.width > 0 then self:SetSize(info.width, info.height) end
  end
end
function Obj:GetAtlas() return self._atlas end
function Obj:SetVertexColor(r, g, b) if r then self._vcolor = { r, g, b } end end
function Obj:SetValue(v) self._value = v end
function Obj:SetMinMaxValues(a, b) self._min, self._max = a, b end

-- Layout
local function Norm(self, point, rel, relPoint, x, y)
  if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint end
  if type(rel) == "string" then rel = _G[rel] end
  if type(relPoint) == "number" then relPoint, x, y = nil, relPoint, x end
  return { point = point, rel = rel or self._parent or UIParent, relPoint = relPoint or point, x = x or 0, y = y or 0 }
end
-- Like the game, setting a point the frame already has replaces that anchor (in its place).
function Obj:SetPoint(...)
  local p = Norm(self, ...)
  local key = tostring(p.point or "CENTER"):upper()
  for i, q in ipairs(self._points) do
    if tostring(q.point or "CENTER"):upper() == key then self._points[i] = p return end
  end
  table.insert(self._points, p)
end
function Obj:ClearAllPoints() self._points = {} end
function Obj:SetAllPoints(rel)
  rel = rel or self._parent
  self._points = { { point = "TOPLEFT", rel = rel, relPoint = "TOPLEFT", x = 0, y = 0 },
    { point = "BOTTOMRIGHT", rel = rel, relPoint = "BOTTOMRIGHT", x = 0, y = 0 } }
end
function Obj:GetNumPoints() return #self._points end
function Obj:GetPoint(i) local p = self._points[i or 1]; if p then return p.point, p.rel, p.relPoint, p.x, p.y end end
function Obj:SetSize(w, h) self._w, self._h = w, h end
function Obj:SetWidth(w) self._w = w end
function Obj:SetHeight(h) self._h = h end
local function Parts(p)
  p = p or "CENTER"
  return (p:find("LEFT") and 0 or p:find("RIGHT") and 1 or 0.5), (p:find("TOP") and 1 or p:find("BOTTOM") and 0 or 0.5)
end
-- left, right, top, bottom (y grows up) or nil
function Rect(o, depth)
  if o == UIParent then return 0, 1920, 1080, 0 end
  depth = (depth or 0) + 1
  if depth > 40 then return nil end
  local xs, ys = {}, {}
  for _, p in ipairs(o._points) do
    local l, r, t, b = Rect(p.rel, depth)
    if not l then return nil end
    local rh, rv = Parts(p.relPoint)
    local h, v = Parts(p.point)
    xs[#xs + 1] = { h, l + (r - l) * rh + p.x }
    ys[#ys + 1] = { v, b + (t - b) * rv + p.y }
  end
  if #xs == 0 then return nil end
  local function Solve(list, size)
    -- Both edges anchored on this side (TOP and BOTTOM, LEFT and RIGHT): they set it, whatever the
    -- size or any middle anchor says (AceGUI's fill-height widgets: TOPLEFT + RIGHT + BOTTOM).
    local lo, hi
    for _, p in ipairs(list) do if p[1] == 0 then lo = p elseif p[1] == 1 then hi = p end end
    -- Edges that cross (a scroll bar 16 in from both ends of a frame shorter than 32) leave no room:
    -- like the game, the frame has no size there and draws nothing.
    if lo and hi then if hi[2] < lo[2] then return lo[2], lo[2] end return lo[2], hi[2] end
    local a, b = list[1], nil
    for i = 2, #list do if list[i][1] ~= a[1] then b = list[i] end end
    -- An edge anchor plus a middle one (TOPLEFT + RIGHT) with a size of its own (set, or text's
    -- own height): the size wins and the middle anchor is ignored on this side. Without a size,
    -- the two anchors set it.
    if b and size ~= nil and (a[1] == 0.5 or b[1] == 0.5) then
      if a[1] == 0.5 then a = b end
      b = nil
    end
    if b then local s = (b[2] - a[2]) / (b[1] - a[1]); return a[2] - a[1] * s, a[2] - a[1] * s + s end
    if type(size) == "function" then size = size() end
    if not size then return nil end
    local lo = a[2] - a[1] * size
    return lo, lo + size
  end
  -- Text with no size of its own: as wide as its text, as tall as its lines at that width.
  local isText = o._kind == "FontString" and o._text
  local l, r = Solve(xs, o._w or (isText and function() return o:GetStringWidth() end or nil))
  local h = o._h
  if not h and isText and l then
    h = function()
      local lines, size = TextLines(o, HasOwnWidth(o) and (r - l) or nil)
      return #lines * (size + 2) - 2
    end
  end
  local b, t = Solve(ys, h)
  if not (l and b) then return nil end
  return l, r, t, b
end
function Obj:GetLeft() return (Rect(self)) end
function Obj:GetRight() local _, r = Rect(self) return r end
function Obj:GetTop() local _, _, t = Rect(self) return t end
function Obj:GetBottom() local _, _, _, b = Rect(self) return b end
function Obj:GetWidth() local l, r = Rect(self) return l and (r - l) or self._w or 0 end
function Obj:GetHeight() local _, _, t, b = Rect(self) return t and (t - b) or self._h or 0 end
function Obj:GetSize() return self:GetWidth(), self:GetHeight() end
function Obj:GetCenter() local l, r, t, b = Rect(self); if l then return (l + r) / 2, (t + b) / 2 end end
function Obj:GetRect() local l, r, t, b = Rect(self); if l then return l, b, r - l, t - b end end
-- Scale: the fake screen is 1920x1080 at scale 1 (what you set is kept, sizes don't change).
function Obj:SetScale(s) self._scale = s end
function Obj:GetScale() return self._scale or 1 end
function Obj:GetEffectiveScale() return 1 end

-- Close buttons do what the game's do: a click hides the window they sit on (an addon can
-- still SetScript or HookScript its own OnClick).
local function CloseOnClick(b) b._scripts.OnClick = function(self) if self._parent then self._parent:Hide() end end end
-- Templates: just the parts the addon looks for
local function Template(f, template)
  template = template or ""
  if template:find("PortraitFrameTemplate") then
    f.CloseButton = new("Button", f); f.CloseButton:SetSize(24, 24); f.CloseButton:SetPoint("TOPRIGHT", -2, -2); f.CloseButton._label = "X"; CloseOnClick(f.CloseButton)
    f.TitleContainer = new("Frame", f); f.TitleContainer:SetPoint("TOPLEFT", 58, -2); f.TitleContainer:SetPoint("TOPRIGHT", -26, -2); f.TitleContainer:SetHeight(20)
    f.TitleContainer.TitleText = new("FontString", f.TitleContainer); f.TitleContainer.TitleText:SetPoint("CENTER")
    f.SetTitle = function(self, t) self.TitleContainer.TitleText:SetText(t) end
    f.NineSlice = new("Frame", f); f.NineSlice:SetAllPoints()
    f._portrait = true
  end
  if template:find("BasicFrameTemplateWithInset") then
    f.CloseButton = new("Button", f); f.CloseButton:SetSize(24, 24); f.CloseButton:SetPoint("TOPRIGHT", -2, -2); f.CloseButton._label = "X"; CloseOnClick(f.CloseButton)
    f.TitleText = new("FontString", f); f.TitleText:SetPoint("TOP", 0, -5)
    f.Bg = new("Texture", f); f.Bg:SetAllPoints()
  end
  if template:find("UIPanelButtonTemplate") then
    f._normal = new("Texture", f); f._normal:SetAllPoints()
    -- Its label fontstring exists from the start (GetFontString, .Text, <name>Text), like in game.
    f._fs = new("FontString", f); f._fs:SetPoint("CENTER"); f.Text = f._fs
    local n = f.GetName and f:GetName()
    if n then _G[n .. "Text"] = f._fs end
  end
  if template:find("UICheckButtonTemplate") then
    f:SetSize(26, 26); f.Text = new("FontString", f)
    local n = f.GetName and f:GetName()
    if n then _G[n .. "Text"] = f.Text end -- $parentText, like the game's template
  end
  -- OptionsSliderTemplate (and the Minimal one): 144x17, a caption above, min/max labels below.
  if template:find("OptionsSliderTemplate") or template:find("MinimalSliderTemplate") then
    f:SetSize(144, 17)
    local n = f.GetName and f:GetName()
    for key, at in pairs({ Text = { "BOTTOM", "TOP", 0, 0 }, Low = { "TOPLEFT", "BOTTOMLEFT", -4, 3 }, High = { "TOPRIGHT", "BOTTOMRIGHT", 4, 3 } }) do
      local fs = new("FontString", f); fs:SetPoint(at[1], f, at[2], at[3], at[4])
      f[key] = fs
      if n then _G[n .. key] = fs end
    end
  end
  if template:find("UIPanelCloseButton") then f:SetSize(24, 24); f._label = "X"; CloseOnClick(f) end
  if template:find("CharacterStatFrameCategoryTemplate") then f.Title = new("FontString", f); f.Title:SetPoint("CENTER") end
  -- BackdropTemplate: like BackdropTemplateMixin, a backdrop makes its nine pieces as keys
  -- (TopLeftCorner ... Center), which addons recolor; the page draws the backdrop from _backdrop.
  if template:find("BackdropTemplate") then
    f.SetBackdrop = function(self, b)
      self._backdrop = b
      if not b or rawget(self, "Center") then return end
      local e = tonumber(b.edgeSize) or 0
      for key, at in pairs({ TopLeftCorner = { "TOPLEFT" }, TopRightCorner = { "TOPRIGHT" }, BottomLeftCorner = { "BOTTOMLEFT" },
        BottomRightCorner = { "BOTTOMRIGHT" }, TopEdge = { "TOP" }, BottomEdge = { "BOTTOM" }, LeftEdge = { "LEFT" }, RightEdge = { "RIGHT" }, Center = {} }) do
        local t = new("Texture", self)
        t._layer = key == "Center" and "BACKGROUND" or "BORDER"
        if key == "Center" then t:SetPoint("TOPLEFT", self, "TOPLEFT", e, -e) t:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -e, e)
        elseif key:find("Corner") then t:SetSize(e, e) t:SetPoint(at[1], self, at[1])
        elseif key == "TopEdge" or key == "BottomEdge" then t:SetHeight(e) t:SetPoint(at[1] .. "LEFT", self, at[1] .. "LEFT", e, 0) t:SetPoint(at[1] .. "RIGHT", self, at[1] .. "RIGHT", -e, 0)
        else t:SetWidth(e) t:SetPoint("TOP" .. at[1], self, "TOP" .. at[1], 0, -e) t:SetPoint("BOTTOM" .. at[1], self, "BOTTOM" .. at[1], 0, e) end
        rawset(self, key, t)
      end
    end
  end
  -- GameTooltipTemplate / SharedTooltipTemplate: their NineSlice border (NineSlicePanelMixin once
  -- Blizzard's NineSlice.lua has loaded), which SharedTooltip_SetBackdropStyle lays out.
  if (template:find("GameTooltipTemplate") or template:find("SharedTooltipTemplate")) and not rawget(f, "NineSlice") then
    local ns = new("Frame", f); ns:SetAllPoints()
    local mixin = rawget(_G, "NineSlicePanelMixin")
    if type(mixin) == "table" then for k, v in pairs(mixin) do ns[k] = v end end
    f.NineSlice = ns
  end
  if template:find("InputBoxTemplate") then f._input = true end
  -- UIPanelScrollFrameTemplate (and the Input/Faux ones built on it), as in the game's
  -- SecureScrollTemplates.xml: the ScrollBar hangs OUTSIDE the frame's right edge, 16 wide,
  -- TOPLEFT at TOPRIGHT +6,-16 and BOTTOMLEFT at BOTTOMRIGHT +6,+16, its 18x16 up/down buttons
  -- just past its ends and the knob (18x24) at the top.
  -- UIPanelScrollBarTemplate on its own (a Slider): its up/down arrows ($parentScrollUpButton...)
  -- and thumb, like the game's; the arrows step the slider.
  if template:find("UIPanelScrollBarTemplate") then
    local n = f._name
    f:SetWidth(16)
    for key, at in pairs({ ScrollUpButton = { "BOTTOM", "TOP", "Up", -1 }, ScrollDownButton = { "TOP", "BOTTOM", "Down", 1 } }) do
      local b = new("Button", f, n and n .. key)
      b:SetSize(18, 16)
      b:SetPoint(at[1], f, at[2])
      b:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-Scroll" .. at[3] .. "Button-Up")
      b._scripts.OnClick = function() local lo, hi = rawget(f, "_min") or 0, rawget(f, "_max") or 0 f:SetValue(math.max(lo, math.min(hi, (rawget(f, "_value") or 0) + at[4] * (rawget(f, "scrollStep") or 1)))) end
      f[key] = b
    end
    local thumb = new("Texture", f, n and n .. "ThumbTexture")
    thumb._tex = "Interface\\Buttons\\UI-ScrollBar-Knob"; thumb:SetSize(18, 24); thumb:SetPoint("TOP")
    thumb._role = "ThumbTexture"; rawset(f, "_partThumbTexture", thumb)
    f.ThumbTexture = thumb
  end
  if template:find("UIPanelScrollFrameTemplate") or template:find("UIPanelInputScrollFrameTemplate") or template:find("FauxScrollFrameTemplate") then
    local n = f._name
    local bar = new("Slider", f, n and n .. "ScrollBar")
    bar._uiScrollBar = true
    bar:SetWidth(16)
    bar:SetPoint("TOPLEFT", f, "TOPRIGHT", 6, -16)
    bar:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 6, 16)
    bar:SetMinMaxValues(0, 0); bar:SetValue(0)
    local function Arrow(key, dir, point, relPoint)
      local b = new("Button", bar, n and n .. "ScrollBar" .. key)
      b:SetSize(18, 16)
      b:SetPoint(point, bar, relPoint)
      local base = "Interface\\Buttons\\UI-ScrollBar-Scroll" .. dir .. "Button-"
      b:SetNormalTexture(base .. "Up"); b:SetPushedTexture(base .. "Down")
      b:SetDisabledTexture(base .. "Disabled"); b:SetHighlightTexture(base .. "Highlight")
      b.Normal = b:GetNormalTexture(); b.Pushed = b:GetPushedTexture()
      b.Disabled = b:GetDisabledTexture(); b.Highlight = b:GetHighlightTexture()
      -- like UIPanelScrollBarScrollUp/DownButton_OnClick: half the frame's height per click
      b._scripts.OnClick = function()
        local step = (rawget(f, "scrollStep") or f:GetHeight() / 2) * (dir == "Up" and -1 or 1)
        f:SetVerticalScroll(math.max(0, math.min(f:GetVerticalScrollRange(), f:GetVerticalScroll() + step)))
      end
      bar[key] = b
      return b
    end
    Arrow("ScrollUpButton", "Up", "BOTTOM", "TOP")
    Arrow("ScrollDownButton", "Down", "TOP", "BOTTOM")
    local thumb = new("Texture", bar, n and n .. "ScrollBarThumbTexture")
    thumb._tex = "Interface\\Buttons\\UI-ScrollBar-Knob"; thumb._tc = { 0.20, 0.80, 0.125, 0.875 }
    thumb:SetSize(18, 24); thumb:SetPoint("TOP", bar, "TOP", 0, 0)
    thumb._role = "ThumbTexture"; rawset(bar, "_partThumbTexture", thumb)
    bar.ThumbTexture = thumb
    f.ScrollBar = bar
  end
end
-- Scrolling: the offset is kept; the scroll child moves up by it (its top-left anchor on the frame).
function Obj:SetVerticalScroll(v)
  self._vscroll = v or 0
  local c = rawget(self, "_child")
  local p = c and c._points[1]
  if p and p.rel == self then
    -- the child's own offset, from before any scrolling, plus the scroll
    if rawget(c, "_baseY") == nil or p ~= rawget(c, "_basePoint") then rawset(c, "_baseY", p.y); rawset(c, "_basePoint", p) end
    p.y = c._baseY + self._vscroll
  end
  local fn = self._scripts.OnVerticalScroll
  if fn then fn(self, self._vscroll) end
end
function Obj:GetVerticalScroll() return rawget(self, "_vscroll") or 0 end
function Obj:GetVerticalScrollRange()
  local c = rawget(self, "_child")
  if not c then return 0 end
  return math.max(0, c:GetHeight() - self:GetHeight())
end
function CreateFrame(kind, name, parent, template)
  local f = new(kind, parent or UIParent, name)
  f._template = template
  Template(f, template)
  return f
end
UIParent = new("Frame", nil, "UIParent"); UIParent:SetSize(1920, 1080)
GameTooltip = CreateFrame("GameTooltip", "GameTooltip"); GameTooltip:Hide()
TOOLTIP = {}
function GameTooltip:SetOwner() TOOLTIP = {} end
function GameTooltip:AddLine(t) TOOLTIP[#TOOLTIP + 1] = t end
function GameTooltip:AddDoubleLine(a, b) TOOLTIP[#TOOLTIP + 1] = tostring(a) .. "  " .. tostring(b) end
function GameTooltip:GetItem() end
GameTooltip_Hide = function() GameTooltip:Hide() end
function hooksecurefunc(t, k, fn)
  if type(t) == "string" then t, k, fn = _G, t, k end
  local old = t[k]
  t[k] = function(...) local r = { old(...) }; fn(...); return table.unpack(r) end
end
UISpecialFrames, SlashCmdList = {}, {}
CHAT = {}
print = function(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end CHAT[#CHAT + 1] = table.concat(t, " ") end
-- The game's error handler (Ace3 and many libraries send caught errors here): the error shows in
-- chat like the error frame, and counts as a problem once, except
-- - a call to a game API the fake game didn't have yet: it gets its stand-in now (listed with the
--   stand-ins) and works from then on, like in game;
-- - AceLocale's "Missing entry for" warnings: in chat only, they don't stop anything.
local handled = {}
local function ErrorHandler(e)
  e = tostring(e)
  if MockLearn and MockLearn(e) then return end
  CHAT[#CHAT + 1] = "LUA ERROR " .. e
  if e:find("Missing entry for '", 1, true) or handled[e] then return end
  handled[e] = true
  if Problem then Problem("Lua error: " .. e) end
end
function geterrorhandler() return ErrorHandler end
function seterrorhandler() end

------------------------------------------------------------------------
-- Timers: run by hand from the scenario
------------------------------------------------------------------------
-- Like the game, a timer waits its seconds of game time (NOW), and timers run in the order they
-- come due: each Pump is 0.15 s, or up to the next timer when none is due sooner.
-- AFTER = { {due, fn} }, TICKERS = handles { fn, due, every, left, dead }.
AFTER, TICKERS = {}, {}
local function Handle(s, fn, iterations)
  local every = math.max(tonumber(s) or 0, 0)
  local t = { fn = fn, every = every, due = NOW + every, left = iterations }
  t.Cancel = function() t.dead = true end
  t.IsCancelled = function() return t.dead == true end
  TICKERS[#TICKERS + 1] = t
  return t
end
C_Timer = {
  After = function(s, fn) AFTER[#AFTER + 1] = { due = NOW + math.max(tonumber(s) or 0, 0), fn = fn } end,
  NewTimer = function(s, fn) return Handle(s, fn, 1) end,
  NewTicker = function(s, fn, iterations) return Handle(s, fn, iterations) end,
}
function Pump(n)
  for _ = 1, n or 1 do
    NOW = NOW + 0.15
    -- nothing due yet: game time skips ahead to the next timer (in order), so a test's Pump
    -- still lets the next waiting timer run
    -- (only one-shot timers, After / NewTimer, skip time ahead; repeating tickers just run when due)
    local nextDue
    for _, a in ipairs(AFTER) do if not nextDue or a.due < nextDue then nextDue = a.due end end
    for _, t in ipairs(TICKERS) do if not t.dead and t.left == 1 and (not nextDue or t.due < nextDue) then nextDue = t.due end end
    if nextDue and nextDue > NOW then NOW = nextDue end
    local due, wait = {}, {}
    for _, a in ipairs(AFTER) do if a.due <= NOW + 1e-9 then due[#due + 1] = a else wait[#wait + 1] = a end end
    AFTER = wait
    -- like the game: an error in one timer is reported and the others still run
    for _, a in ipairs(due) do PumpCall("timer", a.fn) end
    local live = {}
    for _, t in ipairs(TICKERS) do
      if not t.dead and t.due <= NOW + 1e-9 then
        t.due = math.max(t.due + t.every, NOW)
        if t.left then t.left = t.left - 1; if t.left <= 0 then t.dead = true end end
        PumpCall("ticker", t.fn, t)
      end
      if not t.dead then live[#live + 1] = t end
    end
    TICKERS = live
  end
end
function PumpCall(label, fn, ...)
  local ok, err
  if MockCall then ok, err = MockCall(label, fn, ...) else ok, err = pcall(fn, ...) end
  if not ok and err then
    if not MockCall then CHAT[#CHAT + 1] = "LUA ERROR (" .. label .. "): " .. tostring(err) end
    if Problem then Problem("Lua error (" .. label .. "): " .. tostring(err)) end
  end
end

-- EnumerateFrames(): every frame (not textures or font strings) in the order made.
local FRAME_INDEX = setmetatable({}, { __mode = "k" })
local REGION_KIND = { Texture = true, FontString = true, MaskTexture = true, Line = true, AnimationGroup = true, Animation = true }
function EnumerateFrames(current)
  local start = 1
  if current then
    local i = FRAME_INDEX[current]
    if not (i and MOCK_FRAMES[i] == current) then
      for k, o in ipairs(MOCK_FRAMES) do FRAME_INDEX[o] = k end
      i = FRAME_INDEX[current]
    end
    if not i then return nil end
    start = i + 1
  end
  for k = start, #MOCK_FRAMES do
    local o = MOCK_FRAMES[k]
    if not REGION_KIND[rawget(o, "_kind")] then FRAME_INDEX[o] = k return o end
  end
end
