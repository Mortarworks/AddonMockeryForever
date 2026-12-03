-- Addon Mockery Forever: snapshots for the preview page. Loaded after the test's own mocks, before the addon.
-- Snap(title, note, roots, extra) records what's shown under the root frames (with screen rects);
-- extra is merged into the scene (e.g. bags = ..., moves = ... for a bag view). Problem(text) adds
-- a problem. Needs the frame mock's fields: _shown, _regions, _children, _kind, _name, and Rect(o).

SCENES = SCENES or {}
PREVIEW_PROBLEMS = PREVIEW_PROBLEMS or {}
CHAT = CHAT or {}

function Problem(text) PREVIEW_PROBLEMS[#PREVIEW_PROBLEMS + 1] = text end

local function Label(o)
  local t = rawget(o, "_text") or rawget(o, "_label")
  if not t and rawget(o, "_fs") then t = o._fs._text end
  if not t then return nil end
  return (tostring(t):gsub("|T.-|t", "[i]"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- Live mode: every frame drawn gets an id, so the page can click it.
local LIVE_BY_ID, LIVE_NEXT = setmetatable({}, { __mode = "v" }), 0
local function IdOf(o)
  local id = rawget(o, "_lid")
  if not id then
    LIVE_NEXT = LIVE_NEXT + 1
    id = LIVE_NEXT
    rawset(o, "_lid", id)
    LIVE_BY_ID[id] = o
  end
  return id
end
local function Scripts(o) return rawget(o, "_scripts") or {} end
-- The thing a click on o lands on: o or its nearest parent that takes clicks.
local function ClickTarget(o)
  local x = o
  while x do
    local kind = rawget(x, "_kind")
    if (kind == "Button" or kind == "CheckButton") and Scripts(x).OnClick then return x end
    if kind == "EditBox" then return x end
    x = rawget(x, "_parent")
  end
end

-- True when o's width is set (SetWidth, or anchors on both its left and its right side) rather than
-- taken from its text: the game wraps text only then.
local function HasWidth(o)
  if rawget(o, "_w") then return true end
  local seen
  for _, p in ipairs(rawget(o, "_points") or {}) do
    local pt = p.point or ""
    local h = pt:find("LEFT") and 0 or pt:find("RIGHT") and 1 or 0.5
    if seen and seen ~= h then return true end
    seen = h
  end
  return false
end

local function Collect(roots)
  local items, seen = {}, {}
  -- clip = the nearest scroll frame's rect: rows scrolled out of it aren't drawn.
  local function Walk(o, depth, root, clip)
    if seen[o] or not rawget(o, "_shown") then return end
    seen[o] = true
    local l, r, t, b = Rect(o)
    if l and clip and (t < clip[4] - 1 or b > clip[3] + 1) then return end
    if l and rawget(o, "_kind") == "ScrollFrame" then clip = { l, r, t, b } end
    if l then
      local target = ClickTarget(o)
      items[#items + 1] = { id = IdOf(o), click = target and IdOf(target) or nil,
        edit = target and rawget(target, "_kind") == "EditBox" or nil,
        kind = o._kind, name = rawget(o, "_name"), text = Label(o), l = l, r = r, t = t, b = b, depth = depth,
        root = root, game = rawget(o, "_game") or false, color = rawget(o, "_color"),
        portrait = rawget(o, "_portrait") or false, enabled = rawget(o, "_enabled"), checked = rawget(o, "_checked") or false,
        rich = rawget(o, "_text") or (rawget(o, "_fs") and o._fs._text) or nil, tex = rawget(o, "_tex"), layer = rawget(o, "_layer"),
        font = rawget(o, "_font"), tcolor = rawget(o, "_tcolor"), justify = rawget(o, "_justify"), wide = rawget(o, "_w"),
        bd = rawget(o, "_backdrop") and { edge = o._backdrop.edgeFile, bg = o._backdrop.bgFile, edgeSize = o._backdrop.edgeSize,
          tile = o._backdrop.tile, tileSize = o._backdrop.tileSize, insets = o._backdrop.insets } or nil,
        tc = rawget(o, "_tc"), role = rawget(o, "_role"), wrap = rawget(o, "_wrap"),
        fontfile = rawget(o, "_fontfile"), fsize = rawget(o, "_fsize"),
        screenpart = rawget(o, "_screenpart") or nil, justifyV = rawget(o, "_justifyV"), sized = o._kind == "FontString" and HasWidth(o) or nil, nowrap = rawget(o, "_nowrap"), maxlines = rawget(o, "_maxlines"),
        bdbg = rawget(o, "_bdbg"), bdedge = rawget(o, "_bdedge"), barcolor = rawget(o, "_barcolor"),
        value = rawget(o, "_value"), max = rawget(o, "_max"), desat = rawget(o, "_desat") or false, alpha = rawget(o, "_alpha"),
        template = rawget(o, "_template"), input = rawget(o, "_input") or false, vcolor = rawget(o, "_vcolor"),
        atlas = rawget(o, "_atlas"),
        pdisabled = rawget(o, "_parent") and o._parent._enabled == false or false,
        pchecked = rawget(o, "_parent") and rawget(o._parent, "_checked") or false }
    end
    for _, x in ipairs(rawget(o, "_regions") or {}) do Walk(x, depth + 1, root, clip) end
    for _, c in ipairs(rawget(o, "_children") or {}) do Walk(c, depth + 1, root, clip) end
  end
  for _, root in ipairs(roots) do
    if root and root.IsVisible and root:IsVisible() then Walk(root, 0, rawget(root, "_name") or "?") end
  end
  return items
end

---Every shown window right under UIParent (what's on screen right now).
function ShownWindows()
  local list = {}
  for _, c in ipairs(rawget(UIParent, "_children") or {}) do
    if rawget(c, "_shown") and c.IsVisible and c:IsVisible() then list[#list + 1] = c end
  end
  return list
end

---Record a scene for the preview page.
function Snap(title, note, roots, extra)
  local chat = {}
  for i, line in ipairs(CHAT) do chat[i] = line end
  local s = { title = title, note = note, frames = Collect(roots), chat = chat }
  for k, v in pairs(extra or {}) do s[k] = v end
  SCENES[#SCENES + 1] = s
end

local function J(v)
  local t = type(v)
  if t == "table" then
    if #v > 0 or next(v) == nil then
      local p = {} for i = 1, #v do p[i] = J(v[i]) end return "[" .. table.concat(p, ",") .. "]"
    end
    local p = {}
    for k, x in pairs(v) do if type(x) ~= "function" and type(x) ~= "userdata" then p[#p + 1] = J(tostring(k)) .. ":" .. J(x) end end
    return "{" .. table.concat(p, ",") .. "}"
  elseif t == "string" then
    return '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
  elseif t == "number" then return (v ~= v or v == math.huge or v == -math.huge) and "0" or tostring(v)
  elseif t == "boolean" then return tostring(v) end
  return "null"
end
PreviewEncode = J

function PreviewJSON()
  return J({ scenes = SCENES, problems = PREVIEW_PROBLEMS })
end

-- Live mode (addonmock.js --live): the page asks for what's on screen and sends clicks, typing and
-- slash commands; time moves on a little after each one so timers and queued work run.
local function Settle(n) if Pump then for _ = 1, n or 6 do Pump(1) end end end
-- Run addon code from the page: the generic fake game's MockCall learns missing APIs; otherwise a
-- plain pcall. Errors show in chat as LUA ERROR.
local function Try(label, fn, ...)
  if MockCall then return MockCall(label, fn, ...) end
  local ok, err = pcall(fn, ...)
  if not ok then CHAT[#CHAT + 1] = "LUA ERROR (" .. label .. "): " .. tostring(err) end
  return ok
end

function LiveState()
  local chat = {}
  for i = math.max(1, #CHAT - 11), #CHAT do chat[#chat + 1] = CHAT[i] end
  return J({ frames = Collect(ShownWindows()), chat = chat, problems = PREVIEW_PROBLEMS })
end

function LiveClick(id, button)
  local o = LIVE_BY_ID[tonumber(id)]
  if not o then return end
  if rawget(o, "_enabled") == false then return end
  if rawget(o, "_kind") == "CheckButton" then rawset(o, "_checked", not rawget(o, "_checked")) end
  local fn = Scripts(o).OnClick
  if fn then Try("click", fn, o, button or "LeftButton", true) end
  Settle()
end

function LiveType(id, text, enter)
  local o = LIVE_BY_ID[tonumber(id)]
  if not o then return end
  Try("typing", function()
    o:SetText(text or "")
    if enter and enter ~= "" and Scripts(o).OnEnterPressed then Scripts(o).OnEnterPressed(o) end
  end)
  Settle()
end

-- "/wsgs finder": finds the slash command the addon registered and runs it.
function LiveCommand(line)
  local cmd, rest = tostring(line or ""):match("^%s*(/%S+)%s*(.*)$")
  if not cmd then return end
  cmd = cmd:lower()
  for key, fn in pairs(SlashCmdList or {}) do
    for i = 1, 9 do
      local s = rawget(_G, "SLASH_" .. key .. i)
      if not s then break end
      if s:lower() == cmd then
        Try(cmd, fn, rest)
        Settle()
        return
      end
    end
  end
  CHAT[#CHAT + 1] = "Unknown command: " .. cmd
end

-- Close everything that's open (Escape).
function LiveEscape()
  for i = #(UISpecialFrames or {}), 1, -1 do
    local f = rawget(_G, UISpecialFrames[i])
    if f and f:IsShown() then f:Hide(); Settle(); return end
  end
end

-- Shift+drag on the page: moves the window under the mouse (its top-level frame) by dx, dy
-- (screen pixels, y down), like dragging it in game. The window's OnDragStart / OnDragStop run
-- around the move so an addon that saves its spot still does.
function LiveMove(id, dx, dy)
  local o = LIVE_BY_ID[tonumber(id)]
  if not o then return end
  while rawget(o, "_parent") and rawget(o, "_parent") ~= UIParent do o = rawget(o, "_parent") end
  if rawget(o, "_screenpart") or rawget(o, "_game") then return end
  local l, _, t = Rect(o)
  if not l then return end
  local scripts = rawget(o, "_scripts") or {}
  if scripts.OnDragStart then Try("OnDragStart", scripts.OnDragStart, o, "LeftButton") end
  o:ClearAllPoints()
  o:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l + (tonumber(dx) or 0), t - (tonumber(dy) or 0))
  if scripts.OnDragStop then Try("OnDragStop", scripts.OnDragStop, o) end
  Settle()
end

function LiveEvent(name, ...)
  if fire and name and name ~= "" then Try("event " .. name, fire, name, ...) end
  Settle()
end

---What the page or a tool can read in text form: every window on screen with its buttons and
---texts (for MCP clients that can't see the picture).
function LiveText()
  local lines = {}
  for _, w in ipairs(ShownWindows()) do
    local name = rawget(w, "_name") or "(unnamed)"
    if rawget(w, "_game") then
      lines[#lines + 1] = "Game window " .. name .. " (open)"
    elseif name ~= "Minimap" then
      local items = Collect({ w })
      -- a checkbox's label is a text with the same click id
      local label = {}
      for _, f in ipairs(items) do if f.kind == "FontString" and f.click and f.text and f.text ~= "" and not label[f.click] then label[f.click] = f.text end end
      local body, done = {}, {}
      for _, f in ipairs(items) do
        if f.kind == "CheckButton" then
          body[#body + 1] = ("  [%d] checkbox %s: %q"):format(f.click or f.id, f.checked and "on" or "off", label[f.click or f.id] or "")
          done[f.click or f.id] = true
        end
      end
      for _, f in ipairs(items) do
        if f.kind == "FontString" and f.text and f.text ~= "" and not (f.click and done[f.click]) then
          body[#body + 1] = ("  %s%q%s"):format(f.click and ("[" .. f.click .. "] ") or "", f.text, f.edit and " (text box)" or "")
        elseif f.kind == "EditBox" then
          body[#body + 1] = ("  [%d] text box %q"):format(f.click or f.id, f.text or "")
        end
      end
      if #body > 0 then
        lines[#lines + 1] = "Window " .. name
        for _, l in ipairs(body) do lines[#lines + 1] = l end
      end
    end
  end
  return table.concat(lines, "\n")
end
