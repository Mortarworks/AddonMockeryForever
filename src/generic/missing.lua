-- Addon Mockery Forever generic fake game: catching what's missing. When addon code calls (or
-- indexes) a game API the fake game doesn't have, it gets a stand-in instead of an error:
--   * checked against Forever's own API docs (MOCK_API, built by src\apidocs.js from Blizzard's
--     API documentation for the installed game version). A documented function answers values of
--     the documented types (false for a bool, 0 for a number, "" for a string, a table with the
--     documented fields for a structure...), as many as it returns.
--   * a call that isn't in Forever's docs at all is flagged: a typo, or an API Forever doesn't
--     have (it would error in game too).
-- Every stand-in is listed in MOCK_MISSING (the page's Log shows it with what the docs say).
-- Only globals that were actually used get stand-ins, so "if SomeAPI then" checks keep working.
-- Covers: missing globals, missing C_ namespaces, missing functions in C_ tables the fake game
-- has (MockAttach), and frame methods the fake frames don't have (MockMethod, from frames.lua).

MOCK_MISSING, MOCK_MISSING_ORDER = {}, {}

-- how: "documented" (in Forever's docs), "unknown" (not in them), "nodocs" (no docs loaded)
local function Note(name, how, info)
  if MOCK_MISSING[name] then return end
  MOCK_MISSING[name] = { how = how, info = info }
  MOCK_MISSING_ORDER[#MOCK_MISSING_ORDER + 1] = name
end

local API = function() return rawget(_G, "MOCK_API") end

-- A default value of a documented type.
local NUMBER = { number = true, luaIndex = true, time_t = true, size_t = true, uiUnit = true, fileID = true, BigInteger = true,
  BigUInteger = true, uiAddon = true, SingleColorValue = true, uiFontHeight = true, uiMapID = true, normalizedValue = true,
  textureAtlas = false, textureKit = false }
local function Default(typ, nilable, depth)
  if nilable then return nil end
  local api = API()
  if typ == "bool" then return false end
  if NUMBER[typ] then return 0 end
  if typ == "string" or typ == "cstring" or typ == "mstring" or typ == "WOWGUID" or typ == "textureAtlas" or typ == "textureKit" then return "" end
  if typ == "table" then return {} end
  if api and api.enums[typ] then
    local first
    for _, v in pairs(api.enums[typ]) do if first == nil or v < first then first = v end end
    return first or 0
  end
  if api and api.types[typ] then
    local t = {}
    if (depth or 0) < 3 then
      for _, f in ipairs(api.types[typ].f) do t[f[1]] = Default(f[2], f[3], (depth or 0) + 1) end
    end
    return t
  end
  if typ:match("Mixin$") then return {} end
  return nil
end

-- A stand-in function: the documented returns, or nothing.
local function StandIn(entry)
  if not (entry and entry.r and #entry.r > 0) then return function() return nil end end
  return function()
    local out = {}
    for i, r in ipairs(entry.r) do out[i] = Default(r[2], r[3]) end
    return table.unpack(out, 1, #entry.r)
  end
end

-- "returns canBeRefunded (bool)" for the Log.
local function Describe(entry)
  if not (entry and entry.r) then return nil end
  if #entry.r == 0 then return "returns nothing" end
  local p = {}
  for _, r in ipairs(entry.r) do p[#p + 1] = r[1] .. " (" .. r[2] .. (r[3] and ", or nil" or "") .. ")" end
  return "returns " .. table.concat(p, ", ")
end

local UI_NOTE = "from Blizzard's UI code (FrameXML), not the C API: the fake game answers nothing"
local function Lookup(name)
  local api = API()
  if not api then return nil, "nodocs" end
  local e = api.fn[name]
  if e then return e, "documented" end
  -- a global function Blizzard's own UI Lua defines is real in Forever too
  if not name:find("%.") and api.ui and (api.ui.fn[name] or (api.ui.called and api.ui.called[name])) then return nil, "ui" end
  -- a C_ function Blizzard's UI calls (in files Forever loads) is real too, even if the docs leave it out
  if api.ui and api.ui.ccalled and api.ui.ccalled[name] then return nil, "ui" end
  return nil, "unknown"
end

-- A stand-in function for a global or namespace function, noted (with what the docs say) the
-- first time it's called.
local function StandInFor(name, entry, how)
  if not how then entry, how = Lookup(name) end
  local answer = StandIn(entry)
  return function(...)
    Note(name, how, how == "ui" and UI_NOTE or Describe(entry))
    return answer(...)
  end
end

-- A table of stand-ins. For a namespace Forever documents, a function its docs don't list stays
-- nil, like in game (so "if C_X.Thing then" checks come out right, and calling it errors like it
-- would there). A namespace Forever doesn't have at all is already flagged; its functions keep
-- the addon going.
-- Inside a group Forever doesn't have, a field might be a function, a table of constants or a
-- value; the stand-in works as all of them: calling it is noted and answers nothing, indexing it
-- gives more stand-ins, and comparing, adding or joining it with text doesn't stop the addon.
local Hybrid
local function HybridMeta(path, entry, how)
  local call = StandInFor(path, entry, how)
  return {
    __call = function(_, ...) return call(...) end,
    __index = function(t, k)
      if type(k) ~= "string" then return nil end
      local h = Hybrid(path .. "." .. k)
      rawset(t, k, h)
      return h
    end,
    __tostring = function() return "" end, __concat = function(a, b) return (type(a) == "table" and "" or tostring(a)) .. (type(b) == "table" and "" or tostring(b)) end,
    __lt = function() return false end, __le = function() return true end, __len = function() return 0 end,
    __add = function() return 0 end, __sub = function() return 0 end, __mul = function() return 0 end, __div = function() return 0 end,
    __unm = function() return 0 end, __mod = function() return 0 end,
  }
end
Hybrid = function(path) local entry, how = Lookup(path) return setmetatable({}, HybridMeta(path, entry, how)) end

local function StubTable(path, documented)
  return setmetatable({}, {
    __index = function(t, k)
      if type(k) ~= "string" then return nil end
      local entry, how = Lookup(path .. "." .. k)
      if how == "unknown" and documented then MOCK_LAST_UNKNOWN = path .. "." .. k; return nil end
      -- A documented function is a plain stand-in; anything else in an unknown group is a hybrid.
      local fn = (how == "documented" or documented) and StandInFor(path .. "." .. k, entry, how) or Hybrid(path .. "." .. k)
      rawset(t, k, fn)
      return fn
    end,
  })
end

-- A C_ namespace the fake game doesn't have: its functions come from the docs. One that Forever
-- doesn't document at all is flagged as unknown.
local function Namespace(k)
  local api = API()
  local known = false
  if api then
    local prefix = k .. "."
    for name in pairs(api.fn) do if name:sub(1, #prefix) == prefix then known = true; break end end
  end
  if not known then Note(k, (not api) and "nodocs" or "unknown", "a whole API group Forever's docs don't have") end
  return StubTable(k, known)
end

-- Unknown C_ namespaces (C_Engraving, C_TradeSkillUI...) get a stand-in table the first time
-- anything looks at them, so code using them never has to run twice (a re-run repeats its side
-- effects). A global function Forever has (its API docs, or Blizzard's own UI Lua) exists from the
-- start like in game, so "local PlaySound = PlaySound" at the top of a file gets a working stand-in
-- (noted when it's called). Other globals stay nil, so "if SomeAPI then" and saved variables keep working.
setmetatable(_G, { __index = function(t, k)
  if type(k) ~= "string" then return nil end
  if k:match("^C_%u") then
    local s = Namespace(k)
    rawset(t, k, s)
    return s
  end
  local api = API()
  -- An old name Blizzard's code hands straight to a C_ function (GetAutoCompleteRealms ->
  -- C_AutoComplete.GetAutoCompleteRealms): calls that, the fake game's own or its stand-in.
  local alias = api and api.ui and api.ui.alias and api.ui.alias[k]
  if alias then
    local ns, f = alias:match("^([%w_]+)%.([%w_]+)$")
    local fn = function(...) return t[ns][f](...) end
    rawset(t, k, fn)
    return fn
  end
  if api and (api.fn[k] or (api.ui and (api.ui.fn[k] or (api.ui.called and api.ui.called[k])))) then
    local entry, how = Lookup(k)
    local fn = StandInFor(k, entry, how)
    rawset(t, k, fn)
    return fn
  end
end })

---The C_ tables the fake game does have (api.lua) get the same treatment for functions they lack.
function MockAttach()
  for k, v in pairs(_G) do
    if type(k) == "string" and k:match("^C_%u") and type(v) == "table" and getmetatable(v) == nil then
      setmetatable(v, { __index = function(t, f)
        if type(f) ~= "string" then return nil end
        local entry, how = Lookup(k .. "." .. f)
        if how == "unknown" then MOCK_LAST_UNKNOWN = k .. "." .. f; return nil end -- like in game
        local fn = StandInFor(k .. "." .. f, entry, how)
        rawset(t, f, fn)
        return fn
      end })
    end
  end
end

---A frame method the fake frames don't have (frames.lua asks): documented ones answer typed
---values, others are flagged. kind is the frame's type ("Button"...).
function MockMethod(kind, name)
  local api = API()
  local entry = api and api.methods[name]
  local label = tostring(kind or "Frame") .. ":" .. name
  if not MOCK_MISSING[label] then
    local ui = not entry and api and api.ui and api.ui.methods[name]
    Note(label, (not api) and "nodocs" or entry and "documented" or ui and "ui" or "unknown",
      entry and Describe(entry) or ui and UI_NOTE or nil)
  end
  return StandIn(entry)
end

---Turn a "missing global" error into a stand-in. Returns the name if it learned something.
function MockLearn(err)
  err = tostring(err)
  local called = err:match("attempt to call a nil value %(global '([%w_]+)'%)")
  if called and rawget(_G, called) == nil then
    -- noted now (the call already happened); later calls go straight to the stand-in
    local entry, how = Lookup(called)
    Note(called, how, how == "ui" and UI_NOTE or Describe(entry) or (how == "unknown" and "not in Forever's API: in game this call errors" or nil))
    rawset(_G, called, StandInFor(called, entry, how))
    return called
  end
  local indexed = err:match("attempt to index a nil value %(global '([%w_]+)'%)")
  if indexed and rawget(_G, indexed) == nil then
    rawset(_G, indexed, Namespace(indexed))
    return indexed
  end
  local field = err:match("attempt to call a nil value %(field '([%w_]+)'%)") or err:match("attempt to call a nil value %(method '([%w_]+)'%)")
  if field then
    -- the table's name, if a lookup just missed on it
    local last = rawget(_G, "MOCK_LAST_UNKNOWN")
    local full = (last and last:sub(-#field - 1) == "." .. field) and last or ("?." .. field)
    Note(full, "unknown", "not in Forever's API: in game this call errors too")
  end
  return nil
end

---Run fn; when it fails on a missing global, give it a stand-in and run again (a few times).
---Other errors go to chat as LUA ERROR, like the game's error frame would show them.
function MockCall(label, fn, ...)
  for _ = 1, 25 do
    local ok, err = pcall(fn, ...)
    if ok then return true end
    if not MockLearn(err) then
      CHAT[#CHAT + 1] = "LUA ERROR (" .. tostring(label) .. "): " .. tostring(err)
      return false, err
    end
  end
  return false
end

---Every stand-in, one line each: "C_Item.CanBeRefunded|documented|returns canBeRefunded (bool)".
function MockMissingLines()
  local out = {}
  for i, name in ipairs(MOCK_MISSING_ORDER) do
    if i <= (MOCK_MISSING_SKIP or 0) then goto continue end
    local m = MOCK_MISSING[name]
    out[#out + 1] = name .. "|" .. m.how .. "|" .. (m.info or "")
    ::continue::
  end
  return table.concat(out, "\n")
end

---"Missing API (stubbed, N): C_Foo.Bar, SomeFunc" or nil (for the test run's summary).
function MockMissingText()
  local names = {}
  for i, name in ipairs(MOCK_MISSING_ORDER) do
    -- The first MOCK_MISSING_SKIP came from Blizzard's own UI code loading, not the addon.
    if i > (MOCK_MISSING_SKIP or 0) then
      names[#names + 1] = MOCK_MISSING[name].how == "unknown" and (name .. " (not in Forever's API)") or name
    end
  end
  if #names == 0 then return nil end
  return "Missing API (stubbed, " .. #names .. "): " .. table.concat(names, ", ")
end
