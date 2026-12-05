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
    if l and (rawget(o, "_kind") == "ScrollFrame" or rawget(o, "_clipKids")) then clip = { l, r, t, b } end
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
        screenpart = rawget(o, "_screenpart") or nil, justifyV = rawget(o, "_justifyV"), sized = o._kind == "FontString" and HasWidth(o) or nil, nowrap = rawget(o, "_nowrap"), maxlines = rawget(o, "_maxlines"), multiline = rawget(o, "_multiline"),
        bdbg = rawget(o, "_bdbg"), bdedge = rawget(o, "_bdedge"), barcolor = rawget(o, "_barcolor"),
        value = rawget(o, "_value"), max = rawget(o, "_max"), desat = rawget(o, "_desat") or false, alpha = rawget(o, "_alpha"),
        template = rawget(o, "_template"), input = rawget(o, "_input") or false, vcolor = rawget(o, "_vcolor"),
        atlas = rawget(o, "_atlas"), scrollbar = rawget(o, "_uiScrollBar") or nil,
        blizz = rawget(o, "_blizz") or nil, portraitTex = rawget(o, "_portraitTex"), noPortrait = rawget(o, "_noPortrait"),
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

-- UIPanelScrollFrameTemplate's ScrollBar hangs outside its scroll frame (see frames.lua), so it can
-- land on whatever sits right of the list. For each shown one: report it sticking out of its window,
-- and covering text, a texture or another frame of that window. Once per scroll bar and thing.
local SCROLL_SEEN = {}

local function Within(a, l, r, t, b) return a.l <= l + 1 and a.r >= r - 1 and a.t >= t - 1 and a.b <= b + 1 end
local function CheckScrollBars(root, where)
  if not (root and root.IsVisible and root:IsVisible()) then return end
  local bars, all = {}, {}
  local function Walk(o, inside)
    if not rawget(o, "_shown") then return end
    all[#all + 1] = o
    if rawget(o, "_uiScrollBar") then bars[#bars + 1] = o end
    for _, x in ipairs(rawget(o, "_regions") or {}) do Walk(x) end
    for _, c in ipairs(rawget(o, "_children") or {}) do Walk(c) end
  end
  Walk(root)
  if #bars == 0 then return end
  local RL, RR, RT, RB = Rect(root)
  for _, bar in ipairs(bars) do
    local l, r, t, b = Rect(bar)
    if l then
      -- the bar with its buttons
      for _, k in ipairs({ "ScrollUpButton", "ScrollDownButton" }) do
        local x = rawget(bar, k)
        if x and rawget(x, "_shown") then
          local xl, xr, xt, xb = Rect(x)
          if xl then l, r, t, b = math.min(l, xl), math.max(r, xr), math.max(t, xt), math.min(b, xb) end
        end
      end
      local scroll = bar._parent
      -- the bar's window: the root, or, when the root fills the screen (a canvas or overlay rather
      -- than a window), the frame right under it that holds the bar
      local win, chain = root, {}
      do local y = bar while y and y ~= root do table.insert(chain, 1, y) y = rawget(y, "_parent") end end
      for _, y in ipairs(chain) do
        local wl, wr, wt, wb = Rect(win)
        if not (wl and wr - wl >= 1700 and wt - wb >= 950) or y == scroll then break end
        win = y
      end
      local function InWin(o)
        if win == root then return true end
        local y = o
        while y do if y == win then return true end y = rawget(y, "_parent") end
      end
      local sname = Label(scroll) or rawget(scroll, "_name") or ("a scroll frame (" .. tostring(rawget(scroll, "_template")) .. ")")
      local skip = {}
      local x = bar
      while x do skip[x] = true; x = rawget(x, "_parent") end -- the bar and every frame it sits in
      local function Under(o) -- inside the scroll frame (clipped to it, so never under the bar)
        local y = o
        while y do if y == scroll then return true end y = rawget(y, "_parent") end
      end
      local function Report(key, text)
        key = tostring(bar) .. key
        if SCROLL_SEEN[key] then return end
        SCROLL_SEEN[key] = true
        Problem(where .. ": " .. text)
      end
      local RL, RR, RT, RB = Rect(win)
      -- (only when the scroll frame itself is inside: otherwise the frame is what's misplaced)
      local sl, sr, st, sb = Rect(scroll)
      local frameIn = sl and RL and sl >= RL - 1 and sr <= RR + 1 and st <= RT + 1 and sb >= RB - 1
      if frameIn and (l < RL - 1 or r > RR + 1 or t > RT + 1 or b < RB - 1) then
        Report("out", ("the scroll bar of %s sticks out of its window (%d,%d,%d,%d) of (%d,%d,%d,%d)"):format(sname, l, r, t, b, RL, RR, RT, RB))
      end
      for _, o in ipairs(all) do
        if not skip[o] and not Under(o) and InWin(o) then
          local kind = rawget(o, "_kind")
          local ol, or_, ot, ob = Rect(o)
          local hits = ol and math.min(r, or_) - math.max(l, ol) > 1 and math.min(t, ot) - math.max(b, ob) > 1
          local counts = false
          if hits then
            local box = { l = ol, r = or_, t = ot, b = ob }
            if kind == "FontString" then counts = (rawget(o, "_text") or "") ~= ""
            elseif kind == "Texture" then
              local c = rawget(o, "_color")
              counts = (rawget(o, "_tex") or rawget(o, "_atlas") or (c and (c[4] or 1) > 0.02)) and not Within(box, l, r, t, b) and true or false
              if rawget(o, "_role") then counts = false end -- a button's own art: the button is checked
            elseif kind ~= "MaskTexture" then
              -- frames that hold the bar's spot entirely are backgrounds/containers; a plain frame with
              -- no backdrop draws nothing (what's in it is checked on its own)
              counts = not Within(box, l, r, t, b) and (kind ~= "Frame" or rawget(o, "_backdrop") ~= nil)
            end
          end
          if counts and MockDrawOrder then
            -- something drawn above the bar (a higher strata or frame level) covers it on purpose: a pop-up
            local owner = (kind == "FontString" or kind == "Texture") and rawget(o, "_parent") or o
            local s1, l1 = MockDrawOrder(bar)
            local s2, l2 = MockDrawOrder(owner)
            if s2 > s1 or (s2 == s1 and l2 > l1) then counts = false end
          end
          if counts and MOCK_DEBUG_PATHS then
            local path, y = {}, o
            while y do table.insert(path, 1, (rawget(y, "_name") or rawget(y, "_kind")) .. (Label(y) and ("'" .. Label(y):sub(1, 12) .. "'") or "")) y = rawget(y, "_parent") end
            Problem("PATH " .. table.concat(path, " > "))
            path, y = {}, bar
            while y do table.insert(path, 1, (rawget(y, "_name") or rawget(y, "_kind"))) y = rawget(y, "_parent") end
            Problem("BAR  " .. table.concat(path, " > "))
          end
          if counts then
            Report(tostring(o), ("the scroll bar of %s (%d,%d,%d,%d) covers %s %q (%d,%d,%d,%d)"):format(sname, l, r, t, b,
              kind, Label(o) or rawget(o, "_name") or "?", ol, or_, ot, ob))
          end
        end
      end
    end
  end
end
function CheckScrollBarsIn(roots, where) for _, root in ipairs(roots or {}) do CheckScrollBars(root, where) end end

---Record a scene for the preview page.
function Snap(title, note, roots, extra)
  CheckScrollBarsIn(roots, title)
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
  if MockCall then
    local ok, err = MockCall(label, fn, ...)
    if not ok and err then Problem("Lua error (" .. label .. "): " .. tostring(err)) end
    return ok
  end
  local ok, err = pcall(fn, ...)
  if not ok then CHAT[#CHAT + 1] = "LUA ERROR (" .. label .. "): " .. tostring(err) Problem("Lua error (" .. label .. "): " .. tostring(err)) end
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
    MOCK_TYPING = o
    local ok, err = pcall(o.SetText, o, text or "")
    MOCK_TYPING = nil
    if not ok then error(err, 0) end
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
  -- The generic game has the game's own Escape (game-panels.lua): close what's open, else the game menu.
  if rawget(_G, "GameMenuFrame_EscapePressed") and ToggleGameMenu then Try("Escape", ToggleGameMenu) Settle() return end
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
