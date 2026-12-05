-- Addon Mockery Forever generic fake game: C_EncodingUtil, working like Forever's (its API docs):
-- Base64 (standard and URL-safe), hex, compression (Deflate / Zlib / Gzip, done by node's zlib
-- through MOCK_ZLIB), CBOR and JSON both ways. Addons that ship packed data (QuestieDB) unpack it.

local E = {}

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64URL = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local DEC = {}
for i = 1, 64 do
  DEC[B64:byte(i)] = i - 1
  DEC[B64URL:byte(i)] = i - 1
end

function E.EncodeBase64(source, variant)
  local abc = variant == 1 and B64URL or B64
  local out, s = {}, tostring(source or "")
  for i = 1, #s, 3 do
    local a, b, c = s:byte(i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    local q = { (n >> 18) & 63, (n >> 12) & 63, (n >> 6) & 63, n & 63 }
    out[#out + 1] = abc:sub(q[1] + 1, q[1] + 1) .. abc:sub(q[2] + 1, q[2] + 1)
      .. (b and abc:sub(q[3] + 1, q[3] + 1) or "=") .. (c and abc:sub(q[4] + 1, q[4] + 1) or "=")
  end
  return table.concat(out)
end

function E.DecodeBase64(source)
  local out, n, bits = {}, 0, 0
  for i = 1, #(source or "") do
    local v = DEC[source:byte(i)]
    if v then
      n = (n << 6) | v
      bits = bits + 6
      if bits >= 8 then
        bits = bits - 8
        out[#out + 1] = string.char((n >> bits) & 255)
      end
    end
  end
  return table.concat(out)
end

function E.EncodeHex(source) return (tostring(source or ""):gsub(".", function(c) return ("%02x"):format(c:byte()) end)) end
function E.DecodeHex(source) return (tostring(source or ""):gsub("%x%x", function(h) return string.char(tonumber(h, 16)) end)) end

function E.CompressString(source, method, level) return MOCK_ZLIB(true, tostring(source or ""), method or 0, level or 0) end
function E.DecompressString(source, method) return MOCK_ZLIB(false, tostring(source or ""), method or 0) end

------------------------------------------------------------------------
-- CBOR (RFC 8949)
------------------------------------------------------------------------
local function Half(h)
  local s, e, m = (h >> 15) == 1 and -1 or 1, (h >> 10) & 31, h & 1023
  if e == 0 then return s * m * 2.0 ^ -24 end
  if e == 31 then return m == 0 and s * math.huge or 0 / 0 end
  return s * (1 + m / 1024) * 2.0 ^ (e - 15)
end

function E.DeserializeCBOR(source)
  local s, pos = tostring(source or ""), 1
  local Item
  local function Arg(info)
    if info < 24 then return info end
    local fmt = info == 24 and ">I1" or info == 25 and ">I2" or info == 26 and ">I4" or info == 27 and ">I8"
    if not fmt then return nil end
    local v
    v, pos = string.unpack(fmt, s, pos)
    return v
  end
  Item = function()
    local b = s:byte(pos)
    if not b then error("CBOR: unexpected end of data", 0) end
    pos = pos + 1
    local major, info = b >> 5, b & 31
    if major == 7 then
      if info == 20 then return false elseif info == 21 then return true elseif info == 22 or info == 23 then return nil
      elseif info == 25 then local h h, pos = string.unpack(">I2", s, pos) return Half(h)
      elseif info == 26 then local f f, pos = string.unpack(">f", s, pos) return f
      elseif info == 27 then local d d, pos = string.unpack(">d", s, pos) return d end
      return nil
    end
    local n = Arg(info)
    if major == 0 then return n
    elseif major == 1 then return -1 - n
    elseif major == 2 or major == 3 then
      if n == nil then -- indefinite length: chunks until 0xff
        local parts = {}
        while s:byte(pos) ~= 0xff do parts[#parts + 1] = Item() end
        pos = pos + 1
        return table.concat(parts)
      end
      local v = s:sub(pos, pos + n - 1)
      pos = pos + n
      return v
    elseif major == 4 then
      local t = {}
      if n == nil then while s:byte(pos) ~= 0xff do t[#t + 1] = Item() end pos = pos + 1
      else for i = 1, n do t[i] = Item() end end
      return t
    elseif major == 5 then
      local t = {}
      if n == nil then
        while s:byte(pos) ~= 0xff do local k = Item() local v = Item() if k ~= nil then t[k] = v end end
        pos = pos + 1
      else
        for _ = 1, n do local k = Item() local v = Item() if k ~= nil then t[k] = v end end
      end
      return t
    elseif major == 6 then return Item() -- a tag: the value it wraps
    end
  end
  return Item()
end

function E.SerializeCBOR(value)
  local out = {}
  local function Head(major, n)
    if n < 24 then out[#out + 1] = string.char((major << 5) | n)
    elseif n < 256 then out[#out + 1] = string.char((major << 5) | 24, n)
    elseif n < 65536 then out[#out + 1] = string.char((major << 5) | 25) .. string.pack(">I2", n)
    elseif n < 4294967296 then out[#out + 1] = string.char((major << 5) | 26) .. string.pack(">I4", n)
    else out[#out + 1] = string.char((major << 5) | 27) .. string.pack(">I8", n) end
  end
  local function Put(v)
    local t = type(v)
    if v == nil then out[#out + 1] = "\246"
    elseif t == "boolean" then out[#out + 1] = v and "\245" or "\244"
    elseif t == "number" then
      if math.type(v) == "integer" or (v == math.floor(v) and math.abs(v) < 2 ^ 53) then
        v = math.tointeger(v)
        if v >= 0 then Head(0, v) else Head(1, -1 - v) end
      else out[#out + 1] = "\251" .. string.pack(">d", v) end
    elseif t == "string" then Head(3, #v) out[#out + 1] = v
    elseif t == "table" then
      local n = #v
      local count = 0
      for _ in pairs(v) do count = count + 1 end
      if count == n then Head(4, n) for i = 1, n do Put(v[i]) end
      else Head(5, count) for k, x in pairs(v) do Put(k) Put(x) end end
    else error("SerializeCBOR: can't serialize a " .. t, 0) end
  end
  Put(value)
  return table.concat(out)
end

------------------------------------------------------------------------
-- JSON
------------------------------------------------------------------------
function E.DeserializeJSON(source)
  local s, pos = tostring(source or ""), 1
  local Value
  local function Skip() pos = s:find("[^ \t\r\n]", pos) or #s + 1 end
  local ESC = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
  local function Str()
    local out = {}
    pos = pos + 1
    while true do
      local c = s:sub(pos, pos)
      if c == "" then error("JSON: unterminated string", 0) end
      if c == '"' then pos = pos + 1 break end
      if c == "\\" then
        local e = s:sub(pos + 1, pos + 1)
        if e == "u" then out[#out + 1] = utf8.char(tonumber(s:sub(pos + 2, pos + 5), 16)) pos = pos + 6
        else out[#out + 1] = ESC[e] or e pos = pos + 2 end
      else out[#out + 1] = c pos = pos + 1 end
    end
    return table.concat(out)
  end
  Value = function()
    Skip()
    local c = s:sub(pos, pos)
    if c == "{" then
      local t = {}
      pos = pos + 1 Skip()
      if s:sub(pos, pos) == "}" then pos = pos + 1 return t end
      repeat
        Skip()
        local k = Str()
        Skip() pos = pos + 1 -- ":"
        t[k] = Value()
        Skip()
        local d = s:sub(pos, pos) pos = pos + 1
      until d ~= ","
      return t
    elseif c == "[" then
      local t = {}
      pos = pos + 1 Skip()
      if s:sub(pos, pos) == "]" then pos = pos + 1 return t end
      repeat
        t[#t + 1] = Value()
        Skip()
        local d = s:sub(pos, pos) pos = pos + 1
      until d ~= ","
      return t
    elseif c == '"' then return Str()
    elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4 return true
    elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5 return false
    elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4 return nil
    end
    local num = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
    if not num or num == "" then error("JSON: unexpected character at " .. pos, 0) end
    pos = pos + #num
    return tonumber(num)
  end
  return Value()
end

function E.SerializeJSON(value)
  local function Esc(str) return '"' .. str:gsub('[%c"\\]', function(c) return ("\\u%04x"):format(c:byte()) end) .. '"' end
  local function Put(v)
    local t = type(v)
    if v == nil then return "null"
    elseif t == "boolean" then return tostring(v)
    elseif t == "number" then return (v ~= v or v == math.huge or v == -math.huge) and "null" or (math.type(v) == "integer" and tostring(v) or ("%.17g"):format(v))
    elseif t == "string" then return Esc(v)
    elseif t == "table" then
      local n, count, parts = #v, 0, {}
      for _ in pairs(v) do count = count + 1 end
      if count == n then for i = 1, n do parts[i] = Put(v[i]) end return "[" .. table.concat(parts, ",") .. "]" end
      for k, x in pairs(v) do parts[#parts + 1] = Esc(tostring(k)) .. ":" .. Put(x) end
      return "{" .. table.concat(parts, ",") .. "}"
    end
    error("SerializeJSON: can't serialize a " .. t, 0)
  end
  return Put(value)
end

C_EncodingUtil = rawget(_G, "C_EncodingUtil") or {}
for k, fn in pairs(E) do if rawget(C_EncodingUtil, k) == nil then C_EncodingUtil[k] = fn end end
