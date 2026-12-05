-- Addon Mockery Forever generic fake game: logging in. Fires what the game fires when you log in, lets time
-- pass, then says in chat which slash commands the addon registered and what's missing.

local function Settle(n) for _ = 1, n or 40 do Pump(1) end end
for _, name in ipairs(LOADED_ADDONS or { ADDON_NAME }) do fire("ADDON_LOADED", name) end
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD", true, false)
Settle()

local commands = {}
for key in pairs(SlashCmdList) do
  for i = 1, 9 do
    local s = rawget(_G, "SLASH_" .. key .. i)
    if not s then break end
    commands[#commands + 1] = s
  end
end
table.sort(commands)
CHAT[#CHAT + 1] = "|cffffd100[Addon Mockery Forever]|r " .. table.concat(LOADED_ADDONS or { ADDON_NAME }, ", ") .. " loaded. Slash commands: " .. (#commands > 0 and table.concat(commands, " ") or "none")
-- (Game APIs the fake game had to stand in for are listed on the page, not in chat.)
-- A scene for the test run: whatever is on screen after logging in.
Snap("After logging in", "What " .. table.concat(LOADED_ADDONS or { ADDON_NAME }, ", ") .. " shows on its own after logging in.", ShownWindows())
-- --run "/cmd": each slash command in turn, then a scene of what's open. "event:NAME" fires a game
-- event or a sidebar button's action instead (event:toggle-bank, event:MERCHANT_SHOW).
for _, line in ipairs(MOCK_RUN or {}) do
  local ev = line:match("^event:(.+)$")
  if ev then LiveEvent(ev) else LiveCommand(line) end
  Settle()
  Snap("After " .. line, ev and ("What's open after " .. ev .. ".") or ("What's open after typing " .. line .. "."), ShownWindows())
end
-- For --chat on the command line.
OUTPUT_CHAT = table.concat(CHAT, "\n")
