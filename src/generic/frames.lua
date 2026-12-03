-- Addon Mockery Forever generic fake game: frames, layout and timers for loading any addon outside the game
-- (fengari, Lua 5.3). Started as Gear Sync's test mock.
-- Frames remember anchors and sizes so the test can tell what sticks out of the window.

unpack = table.unpack
table.maxn = table.maxn or function(t) local n = 0 for k in pairs(t) do if type(k) == "number" and k > n then n = k end end return n end
tinsert, tremove, wipe = table.insert, table.remove, function(t) for k in pairs(t) do t[k] = nil end return t end
setfenv = function(f) return f end
bit = { band = function(a, b) return math.floor(a) & math.floor(b) end }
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

------------------------------------------------------------------------
-- Frames
------------------------------------------------------------------------
ALL = {}
local Obj = {}
local function noop() end
local function new(kind, parent, name)
  local o = setmetatable({ _kind = kind, _parent = parent, _name = name, _points = {}, _shown = true,
    _scripts = {}, _children = {}, _regions = {}, _events = {}, _enabled = true }, Obj)
  ALL[#ALL + 1] = o
  if parent then
    if kind == "Texture" or kind == "FontString" or kind == "MaskTexture" then table.insert(parent._regions, o)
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
Obj.__index = function(t, k)
  local m = rawget(Obj, k)
  if m then return m end
  if type(k) ~= "string" or not k:match("^%u") then return nil end
  local part = k:match("^Get(%w*Texture)$")
  if part then return function(self) return Part(self, "_part" .. part, "Texture") end end
  part = k:match("^Set(%w*Texture)$")
  if part then return function(self, tex) local p = Part(self, "_part" .. part, "Texture"); if type(tex) == "table" then p._tex = rawget(tex, "_tex"); p._atlas = rawget(tex, "_atlas") else p._tex = tex end end end
  part = k:match("^Set(%w+)Atlas$")
  if part then return function(self, atlas) local p = Part(self, "_part" .. part .. "Texture", "Texture"); p._atlas = atlas end end
  part = k:match("^Get(%w*FontString)$")
  if part then return function(self) return Part(self, "_part" .. part, "FontString") end end
  -- A method the fake frames don't have: noted (with what Forever's docs say) only when it's
  -- actually called, so "if frame.Something then" checks don't raise false alarms.
  local kind = rawget(t, "_kind")
  return function(...)
    if MockMethod then return MockMethod(kind, k)(...) end
  end
end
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
  local o = self
  while o do if not o._shown then return false end o = o._parent end
  return true
end
function Obj:SetText(t)
  self._text = t ~= nil and tostring(t) or nil
  if self._kind == "Button" or self._kind == "CheckButton" then
    if not rawget(self, "_fs") then self._fs = new("FontString", self) ; self._fs:SetPoint("CENTER") end
    self._fs._text = self._text
  end
  if self._kind == "EditBox" then Fire(self, "OnTextChanged", true) end
end
function Obj:GetText() return self._text end
function Obj:GetFontString() return rawget(self, "_fs") end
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
function Obj:GetFont() return "Fonts\\FRIZQT__.TTF", 10 end
function Obj:GetStringWidth() return #((self._text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "WW")) * 6 end
function Obj:GetStringHeight() return 12 end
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
function Obj:CreateFontString(_, layer, font) local t = new("FontString", self); t._font = font; return t end
-- Looks, recorded for the preview
function Obj:SetTextColor(r, g, b) self._tcolor = { r, g, b } end
function Obj:SetJustifyH(j) self._justify = j end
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
function Obj:SetPoint(...) table.insert(self._points, Norm(self, ...)) end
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
    local a, b = list[1], nil
    for i = 2, #list do if list[i][1] ~= a[1] then b = list[i] end end
    if b then local s = (b[2] - a[2]) / (b[1] - a[1]); return a[2] - a[1] * s, a[2] - a[1] * s + s end
    if not size then
      -- text with no size: guess from its text
      if o._kind == "FontString" and o._text then size = (list == xs) and o:GetStringWidth() or 12 else return nil end
    end
    local lo = a[2] - a[1] * size
    return lo, lo + size
  end
  local l, r = Solve(xs, o._w)
  local b, t = Solve(ys, o._h)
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
  if template:find("UIPanelButtonTemplate") then f._normal = new("Texture", f); f._normal:SetAllPoints() end
  if template:find("UICheckButtonTemplate") then f:SetSize(26, 26); f.Text = new("FontString", f) end
  if template:find("UIPanelCloseButton") then f:SetSize(24, 24); f._label = "X"; CloseOnClick(f) end
  if template:find("CharacterStatFrameCategoryTemplate") then f.Title = new("FontString", f); f.Title:SetPoint("CENTER") end
  if template:find("BackdropTemplate") then f.SetBackdrop = function(self, b) self._backdrop = b end end
  if template:find("InputBoxTemplate") then f._input = true end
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
function geterrorhandler() return function(e) CHAT[#CHAT + 1] = "LUA ERROR " .. tostring(e) end end
function seterrorhandler() end

------------------------------------------------------------------------
-- Timers: run by hand from the scenario
------------------------------------------------------------------------
AFTER, TICKERS = {}, {}
C_Timer = {
  After = function(s, fn) AFTER[#AFTER + 1] = fn end,
  NewTicker = function(s, fn) local t = { fn = fn }; t.Cancel = function() t.dead = true end; TICKERS[#TICKERS + 1] = t; return t end,
}
function Pump(n)
  for _ = 1, n or 1 do
    NOW = NOW + 0.15
    local a = AFTER; AFTER = {}
    for _, fn in ipairs(a) do fn() end
    for _, t in ipairs(TICKERS) do if not t.dead then t.fn(t) end end
  end
end
