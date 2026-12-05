# Addon Mockery Forever

A fake World of Warcraft **Forever** game client for building addons without the game: Lua (via
fengari) in Node.js. It loads an addon from its `.toc` and then does one of three things:

- **Test run:** plays a scenario and writes `ui-preview.html`, a page of scenes. Each scene is a whole
  fake game screen with the addon's windows where the code put them.
- **Live:** keeps the game running and serves a page where you click, type and run slash commands
  yourself. The real addon code answers, and editing the addon's files reloads it on its own.
- **MCP:** an AI assistant or any other MCP client drives the live game with tools
  (`src\mcp.js`, setup below), and whoever has the page open sees every step.

It knows **Forever's real API**: Blizzard's own API documentation and UI code for the installed game
version, downloaded on first use and kept up to date (see "Forever's API" below). With WoW Forever
installed it also uses **the game's own art and fonts**, read from your install (see "Game art"
below); without one it keeps a plain classic WoW look. Forever only: its API, bag and bank layout,
level 60.

**Needs:** Node.js. Nothing else: Lua comes with it (`src\node_modules`), and everything downloaded
(API docs, icons) is fetched over plain HTTPS. It works from any folder on any Windows PC, and finds
the WoW install by itself.

## Getting started

1. **Install Node.js** from https://nodejs.org (the LTS one). That's the only thing you need.
2. **Download** `AddonMockeryForever-x.y.z.zip` from the
   [Releases page](https://github.com/Mortarworks/AddonMockeryForever/releases) and unzip it anywhere
   (not inside the game's AddOns folder).
3. **Run `Addon Mockery Forever.exe`.** It isn't signed, so Windows may warn you the first time:
   "More info", then "Run anyway".
4. **Click "Add an addon..."** and pick your addon's folder (the one with the `.toc`). It's linked,
   not moved, so you keep editing it where it is.
5. **Tick it and click Start.** Your browser opens the fake game screen with your addon loaded.
   Click its windows, type slash commands in the **Command** box on the left, fire events, and
   watch the Log under it for errors and calls that don't exist in Forever. The problems count at
   the top right says how many there are. Save a file and the page reloads with the change.

6. **Optional, your own world behind it:** in WoW Forever, press **Alt+Z** to hide your UI and
   take a screenshot (**Print Screen**). Pick it under **Background** in the sidebar's "Screen" section (a
   shot taken while the app runs gets a button for it). Until then it's a Classic loading screen.
7. **Optional, an AI assistant or other tool:** open **"Connect an AI assistant or other tool
   (MCP)"** in the sidebar, copy the settings into your client's MCP servers and restart it.
   See "MCP" below.

The first start downloads Blizzard's API docs for Forever (about 27 MB, once; later only what
changed) and, with WoW Forever installed, gets your game's art ready behind a loading bar.

No exe? From the folder: `node src\addonmock.js <AddonName> --live --open`.

## Addon Mockery Forever.exe (double-click)

The launcher window lists the addons in the `Addons` folder:

- **Start:** tick one or more and click it. The fake game starts and the page opens in your browser.
- **Stop:** the same button, or close the window. Double-clicking an addon starts just that one.
- **Add an addon...:** links an addon folder in. It opens in Forever's `Interface\AddOns`, found
  from the registry, the addons already linked, or the usual install folders.
- **Addons folder:** opens the folder.

The last ticks are remembered in `launcher-last.txt`. Source: `src\launcher\Launcher.cs`, built by
`src\launcher\build.ps1` with Windows' own C# compiler; `src\launcher\make-icon.ps1` draws the icon.

**close-all.bat** (double-click) closes every Addon Mockery Forever window and stops every fake game,
which frees their ports. The MCP server is left alone, but the games it started get stopped.

## The Addons folder

`Addons\` works like the game's `Interface\AddOns`: each addon is a folder in it.

- **Link, don't move:** a directory junction to the real folder, so edits there show up live. Or a
  copy (`--copy`).
- **Never move the live game's addons** in here.
- **Remove a link only with `cmd /c rmdir Addons\<Name>`** (or Explorer's Delete). Never use
  `Remove-Item -Recurse` on it: in Windows PowerShell 5.1 that can delete the real addon's files
  through the junction.
- **Test folders:** `addons.json` (yours, not in git; see `addons.example.json`) says which test
  folder an addon uses, e.g. `{ "MyAddon": "C:/path/to/MyAddon/test" }`. Addons not listed load in
  the generic fake game.

## Forever's API

The generic fake game (any addon without a test folder) checks every call against Forever's real API:

- **Blizzard's API docs** for the game's C functions (5,142), frame methods (1,193), enums (881)
  and structures (769), from the `forever` branch of github.com/Gethe/wow-ui-source (the public
  mirror of Blizzard's UI files, one branch per game version).
- **Blizzard's UI code** (FrameXML and the rest): what it defines, like `SetBackdrop`,
  `StaticPopup_Show` and mixin methods. That's 6,312 functions and about 17,700 methods.

What that gives you:

- **Stand-ins with the right shape.** A call the fake game doesn't implement still answers: a
  documented bool gives `false`, a number `0`, a string `""`, a structure a table with its documented
  fields, as many values as it returns. Enums have their real values (`Enum.ItemQuality.Epic` is 4).
- **Real mistakes are caught.** A call that's in neither the docs nor the UI code shows in red as
  "isn't in Forever's API", because in game it would error too. A function looked up but not
  documented answers nil, like in game, so `if C_X.Thing then` checks come out right.
- **Missing frame methods count too,** by full name (`Frame:SetDrawLayerEnabled`), but only when
  called, so field checks don't raise false alarms.

**Updates:** the live game checks for new docs when it starts, at most every 6 hours, and right
away when your installed Forever build (read from the game's `.build.info`) differs from the docs.
Only changed files are downloaded, and the game reloads with them. By hand:

    node src\addonmock.js update-docs

The docs live in `apidocs\` (about 27 MB, Blizzard's text: downloaded on each PC, never in git).
`apidocs\forever-api.lua` is the lookup built from them.

## Loading any addon

The generic fake game is meant to run other people's addons too, not only your own:

- **The Addons list** (live sidebar, "Addons: load others"): everything in your WoW Forever
  `Interface\AddOns` folder plus the app's `Addons` folder. Tick some and load them; it's like
  logging in with just those enabled.
- **Dependencies:** an addon's `## Dependencies` / `## RequiredDeps` load first, found among your
  installed addons, like in game. One that isn't installed is listed as a problem.
- **The right .toc:** for addons that ship one per game version, the one Forever loads (its
  `## Interface` lists 16xxx, then `_Forever` / `_Camelot`, then the plain name). Its file lines'
  `[AllowLoadGameType ...]` / `[ExcludeLoadGameType ...]` / `[AllowLoad ...]` directives are read
  like Forever's own tocs read them: Forever is `camelot` and also counts as `mainline`, not
  `classic` or `standard` (`src\toc-rules.js`).
- **Blizzard's own code:** the generic game runs Blizzard's shared UI Lua (Mixin, pools,
  callback registries, EventRegistry, formatters, NineSlice, dropdowns, constants) from the
  downloaded UI code, plus Blizzard's 27,000 global strings from your install (`ITEM_QUALITY0_DESC`
  and the like), WoW's Lua 5.1 extras (`strsplit`, `loadstring`, `bit`, degree-based `sin`...),
  Forever's project constants (`WOW_PROJECT_ID` 18, Camelot), the standard colors and fonts, and
  the named UI colors from your install's GlobalColor table (`TOOLTIP_DEFAULT_COLOR`...). Only
  Blizzard files a Blizzard .toc loads on Forever count as Forever's API (the downloaded tocs say).
- **The Settings API:** Blizzard's own `Settings` code (`Settings.RegisterCanvasLayoutCategory`,
  `RegisterAddOnCategory`, `GetCategory`, `OpenToCategory`, settings and layouts) runs on a small
  stand-in for the Options window, so options pages (AceConfigDialog's `AddToBlizOptions` too)
  register like in game, and opening one shows its panel inside an Options window.
- **Lua errors count:** an error caught by the game's error handler (`geterrorhandler`, used by Ace3
  and many libraries) or in a click or slash command shows in chat and is listed as a problem
  (once; AceLocale's "Missing entry" warnings stay in chat, and a missing game API gets its
  stand-in instead).
- **Unknown APIs don't stop an addon:** a call Forever doesn't have is flagged, and its stand-in
  works as a function, a table and a value, so the addon keeps loading and you see everything
  that's missing at once.
- **Your code editor:** `file.lua:123` in the Log opens that line in your editor (VS Code, Cursor,
  Windsurf, VSCodium, Sublime Text, Notepad++, or the Windows default; pick it under "Code editor"
  in the sidebar's "Screen" section), and "Open the addon in the editor" next to it opens the
  addon's folder.
- **The third-party check:** `node src\third-party.js` runs the other people's addons listed in
  `src\third-party.json` that you have installed (opening the windows each one lists, like
  `/wse options`) and compares their problems with what's known: "worse" means a change to the
  fake game broke one. `--slow` adds the slow ones; names pick just those. An entry's `with` loads
  other addons together with it (Titan's plug-ins, QuestieDB for Questie).
- **The addon's XML:** frames, textures, font strings, fonts and `virtual` templates in its .xml
  files are built like the game builds them (`$parent` names, `parentKey`, anchors, sizes, key
  values, `mixin`, script handlers with `function=` / `method=` / inherit, OnLoad once a frame and
  its children are built), in file order between its scripts; `CreateFrame` and `CreateTexture`
  use those templates too (`src\xmlui.js`, `src\generic\xml.lua`). Common Blizzard templates
  (`ItemButton`, `ContainerFrameItemButtonTemplate`, `InputScrollFrameTemplate`,
  `PanelTabButtonTemplate`, `IconSelectorPopupFrameTemplate`, `LargeMoneyInputFrameTemplate`) are
  small stand-ins with the real child keys (`src\generic\templates.lua`). Intrinsic handlers
  (`intrinsicOrder="precall"` / `"postcall"`) run around the frame's own, like in game.
- **ScrollBox lists:** Blizzard's own ScrollBox code runs (`CreateScrollBoxListLinearView` / `GridView`,
  `CreateDataProvider`, `ScrollUtil.InitScrollBoxListWithScrollBar`, element initializers and
  factories, scroll to index), with stand-ins for its templates (`EventFrame`, `EventButton`,
  `WowScrollBox`, `WowScrollBoxList`, `MinimalScrollBar`, `WowTrimScrollBar`) and
  `C_XMLUtil.GetTemplateInfo` for row sizes (`src\generic\scrollbox.lua`). Only the rows in view
  exist and are drawn (clipped to the box); clicking a scroll bar arrow on the page scrolls a step.
  Those scroll frames get OnSizeChanged and OnUpdate from the fake game each time step; the page
  has no mouse wheel yet.
- **Every item exists:** an item ID the fake game doesn't know becomes a made-up item the first
  time it's asked for ("Item 10259", common, question-mark icon, Miscellaneous/Junk), so every item
  API answers it and `Item:ContinueOnItemLoad` fires, like in game.
- **Like the game, also:** `C_EncodingUtil` works (Base64, hex, Deflate/Zlib/Gzip, CBOR, JSON),
  `Constants.*` tables come from the API docs, timers wait their seconds of game time, Lua 5.1's
  loose string escapes (`"\("`) load, `debugstack` gives `Interface/AddOns/...` lines, and an
  `## OptionalDeps` addon that loads too goes first.
- **Lua like WoW's 5.1:** `setfenv`/`getfenv` really work, so an addon's `setfenv(1, ns.env)`
  keeps its globals private (two such addons no longer collide); `ipairs` reads the table itself
  (an `__index` that always answers doesn't loop forever); addons don't see the `debug` library;
  an unknown member of a documented `Enum` is nil; and `table.getn`, `strsplit` (any delimiter
  character, with a limit) and `string.split` work like in game. A function Forever has (its API
  docs or Blizzard's own UI code, which also counts what that code calls, like `GetProfessions`)
  exists from the start, so `local PlaySound = PlaySound` at the top of a file works.
- **Lua errors are problems** wherever they happen: load, clicks, slash commands, timers (the other
  timers keep running) and event handlers.
- **Test scripts** (a test folder's scenario and live start) run with their own globals on top of
  the game's: `ALL` is the list of every frame made, `debug` is there, and an addon's private
  `setfenv` globals can be read and set by name. What a test folder's own mock files define (a
  `PlaySound` that counts sounds) wins over Blizzard's code.

## WoW's own windows

The fake game has Forever's normal windows, with their real global names, sizes, titles and the
child frames addons reach for, so addons that hook them attach and work: **bank** (`BankFrame`,
`BankPanel`, its slots and tabs), **vendor** (`MerchantFrame`, `MerchantItem1..12`), **mailbox**
(`MailFrame`, `InboxFrame`, `MailItem1..7`, `SendMailFrame`), **Auction House**
(`AuctionHouseFrame`, its search bar and categories), **character** (`CharacterFrame`, the
`Character...Slot` buttons), **bags** (`ContainerFrame1..` and the combined backpack), **spellbook
and talents** (`PlayerSpellsFrame`), **world map and quest log** (`WorldMapFrame`, `QuestMapFrame`),
**social** (`FriendsFrame`) and the **game menu** (`GameMenuFrame`). They all start hidden.

- **Open them** from the live sidebar ("Make something happen": each button toggles one), by
  clicking the micro menu, bag buttons or minimap on the fake screen, with the game's own functions
  (`ToggleAllBags`, `ToggleCharacter`, `ToggleWorldMap`...), or in a test run with
  `--run "event:toggle-bank"`. Opening the bank, a vendor, the mailbox or the Auction House fires
  the same events in the same order as the real client (`PLAYER_INTERACTION_MANAGER_FRAME_SHOW`,
  then `BANKFRAME_OPENED`...), and closing fires the closed ones; the old event names still work.
- **They act like the game's:** right-click moves items between bags and bank, sells at a vendor
  (with buyback), you can buy, take mail and its gold, and send mail. Escape closes open windows
  first and opens the game menu when nothing is open.
- Event names for `--run "event:..."` and the MCP `event` tool: `toggle-bank`, `toggle-vendor`,
  `toggle-mail`, `toggle-auction`, `toggle-character`, `toggle-bags`, `toggle-spellbook`,
  `toggle-talents`, `toggle-questlog`, `toggle-map`, `toggle-social`, `toggle-gamemenu`.

## Game art

If WoW Forever is installed, the fake game shows the real art and fonts, taken from **your own
install** while it runs. Nothing to set up and no game needed. The app ships only code: none of
Blizzard's art is in it.

- **What:** textures an addon sets (by path like `Interface\Buttons\UI-Panel-Button-Up` or by file
  id), `SetAtlas` atlases (from the game's UiTextureAtlas tables), `SetTexCoord` pieces, vertex
  colors, `SetBackdrop` edges and backgrounds, icons, and the standard templates (panel buttons,
  close buttons, check boxes, input boxes). Text uses the game's Friz Quadrata, and Arial Narrow for
  number and chat fonts.
- **Window frames:** windows made with the game's templates (`PortraitFrameTemplate`,
  `ButtonFrameTemplate`) get Forever's own frame: the metal border and corners, the gold portrait
  ring, the title bar, the rock background and the red close button, placed the way Blizzard's
  NineSliceLayouts place them. A plain frame with no template or backdrop draws nothing, like in
  game: only its own textures show. Atlases the game keeps only as hi-res `-2x` versions are used
  at half size, like the game does.
- **The screen around your addon** (classic layout): the player frame, minimap border and zoom
  buttons, the main bar's stone strips with the XP bar border and the gryphon end caps, action
  button slots, the micro menu, bags, key ring and chat buttons all use the game's own textures,
  at the classic UI's own positions.
- **The background** (live sidebar, "Background" in the "Screen" section): any of your screenshots from this install
  (Forever's, and Classic's too), cropped to their middle so your own bars, chat and minimap stay
  out of it, or a loading screen. By default it's Classic's Kalimdor loading screen (when Classic is
  installed in the same WoW folder), else one of Forever's own. The page asks for a clean shot:
  in game press Alt+Z to hide your UI, then Print Screen. A screenshot taken while the app runs
  gets a "Use as background" button. The minimap shows a small drawn map (grass, a road, a
stream), the same made-up place every time. The pick is kept in `settings.json` (yours, not in git).
- **Ready before you see it:** the first start reads and converts what the first screen needs
  (screen art, frames, buttons, fonts, the background, the open windows' textures) while the page
  shows a loading bar, so you're greeted by the finished screen. After that it's cached.
- **Your addon's own art** (`Interface\AddOns\<YourAddon>\...`, `.tga`, `.blp` or `.png`) is read
  from the addon's folder, fresh every time, so a new picture shows after a save.
- **How:** the app reads the game's storage in the install's `Data` folder (`src\casc.js`), turns
  BLP textures into PNG (`src\blp.js`) and caches them in `gameart\<build>\` (not in git, never in a
  release). If reading the storage fails, it falls back to a folder made in game with the console
  command `ExportInterfaceFiles art` (`_forever_\BlizzardInterfaceArt`).
- **No install, or `--no-art`:** the plain look, as before. Saved scene pages carry their pictures
  inside, so they still look right on a PC without the game.

## Command line

    node src\addonmock.js list                           the addons in Addons
    node src\addonmock.js link <addon folder> [--copy]   put one in Addons (a junction, or a copy)
    node src\addonmock.js update-docs                    Forever's API docs: fetch what changed
    node src\addonmock.js <addon...> [--test folder] [--out page.html] [--chat] [--live [port]] [--open] [--no-watch] [--no-art] [--strict-port] [--parent <pid>] [--run "/cmd"]...

- **`--run "/cmd"`:** after logging in, type this slash command and snap what's open (as often as
  you like, in order), e.g. `--run "/wse options"`.
- **`--chat`:** prints the chat after a test run. **`--out`:** where the scenes page goes.
- **`--no-art`:** don't use the game's art and fonts from your install (the plain look).
- **`--remote`:** live, locked with a secret key, with a phone link through a Cloudflare quick
  tunnel (see "On a phone").
- **Addons by name** (from `Addons`) or by path.
  - Several load together in the generic fake game, each with its own namespace and
    `ADDON_LOADED`.
  - The older form `<addon folder> <test folder>` still works.
- **`--open`:** live mode opens the page in your browser.
- **Without a test folder** (none given, none in `addons.json`): the generic fake game
  (`src\generic\`) loads the addon from its `.toc` alone. The run prints its stand-ins:
  `Stand-ins: N (Forever <build>: x in the API docs, y from Blizzard's UI code, z not in Forever)`,
  with a line for each call that isn't in Forever.
- **With a test folder:** the addon's own fakes and scenario run (see below).
- **`--live [port]`:** the live page at `http://127.0.0.1:8766/` by default.
  - **The top bar:** the app's mark and "Addon Mockery Forever" on the left, then the loaded
    addon's name and version ("Dev copy" for an unpackaged dev copy). On the right a **Live** pill
    and the problems count: green "No problems" or red "N problems". Click the count to show only
    errors in the Log.
  - **The toolbar** over the game screen, in groups: zoom (− 100% +), **Fit windows** and
    **Whole screen**, then **Move windows**, **Addon only** and **Screenshot**. Under the screen a
    small caption reminds you: wheel zooms, drag an empty spot to move around, Shift+drag moves a
    window.
  - **The sidebar**, top to bottom:
    - **Command:** the slash command box, then **Escape** and **Reload addons** side by side.
    - **Make something happen:** the event buttons from `liveEvents` (open the bank, a vendor,
      mail, the Auction House...) in a compact two-column grid.
    - **Screen:** the Background picker, the Code editor picker and **Open the addon in the
      editor**.
    - **Addons: load others** (see "Loading any addon").
    - **Connect an AI assistant or other tool (MCP)** (see "MCP").
    - At the bottom: **Restart Addon Mockery Forever** and the Support link.
    - The **Log** fills the rest of the sidebar (see below).
  - **Clicking:** click any button, tab, checkbox or row on the fake screen; right-click works too.
    Every clickable thing takes clicks on its whole box, and a soft gold glow shows what a click
    will hit. Click a text box to type in it.
  - **Addon only** (toolbar): shows just your addon's windows on a plain background, full screen;
    Escape brings the game screen back.
  - **On a phone:** the page fits a phone screen (the game screen first, full width, the sidebar
    under it), taps click, and **Move windows** on the toolbar lets a drag move windows. To open it on your phone from
    anywhere, start with `--remote`: the page is locked with a secret key, and a free Cloudflare
    quick tunnel (cloudflared, fetched into `tools\` the first time, no account and no port
    forwarding) prints a `Phone link: https://...trycloudflare.com/?key=...` to open.
  - **Moving windows:** hold Shift and drag a window (or turn on **Move windows** and just drag). A gold outline follows the mouse and the
    window moves when you let go; its OnDragStart and OnDragStop run, so an addon that saves its
    spot does.
  - **Text** is measured with the game font's real letter widths (from your install), so
    `GetStringWidth`, `GetStringHeight`, wrapping and `SetJustifyV` match what the page draws.
  - **It stays current:** the page polls about every 1.5 s, so timers run and changes show up by
    themselves.
  - **The port:** 8766, or the next free one if it's taken (`--strict-port` fails instead). The
    "is running: <url>" line says which.
  - **It always lets go of the port:** Ctrl+C, being stopped, or (with `--parent <pid>`) the
    process that started it going away. The exe passes its own pid and also puts the game in a
    Windows job object, so closing or killing the exe always ends the game.
  - **Reload addons** (sidebar, "Command"): like `/reload` in game, it loads the addon files and the fake
    game again.
  - **Restart Addon Mockery Forever** (bottom of the sidebar): starts the whole program again (for changes to
    the app itself), and the page comes back by itself. Under the exe or the MCP server it exits
    with code 75 and they start it again. Run by hand, it starts its own replacement (output in
    `addonmock-live.log`).
  - **Log** (fills the rest of the sidebar, scrollable), each line once, with the time:
    - red: Lua errors, problems, and calls that aren't in Forever's API;
    - green: reloads;
    - gold: stand-ins, with what the docs say they return;
    - blue: notes, like the API docs status.

    Filter chips pick what shows: **All**, **Errors**, **Stand-ins**, **Reloads**. It follows new
    lines unless you scroll up; **Clear** empties it.
  - **Screenshot** (toolbar): saves exactly what's in view, zoom included, as a 1920x1080 PNG
    (twice that when zoomed in a lot). Live: into `screenshots\`. Scene pages: the browser
    downloads it.
  - **Icons and art** come through the live server (`/icon/<name>.jpg`, `/tex/<key>.png`,
    `/font/<name>.ttf`). Icons come from your install when it has them, else from Wowhead's icon
    CDN once (cached in `icons\`). Every copy keeps its own caches, and they all stay out of git.
  - **Zoom** (live and scene pages): the mouse wheel zooms where you point; drag an empty spot to
    move around (a drag never clicks). The toolbar has − 100% +, **Fit windows** (zooms to the
    addon's windows) and **Whole screen**. The zoom stays as the screen redraws and between
    scenes.
  - **Scene pages** (test runs) get the same top bar; the scene list stays on the left, with
    **Prev** / **Next** over the screen.
  - **Changed addon files** (`.lua`, `.xml` or `.toc`) reload the addon (like `/reload`), unless
    `--no-watch`.
  - **The app's own files are watched too:** a changed page makes open pages reload by themselves
    (the zoom stays), and changed fake-game Lua (`src\preview.lua`, `src\generic\`, the test
    folder) restarts the game.
- **Live endpoints** (the page and `mcp.js` use them):
  - `GET /state` (JSON), `GET /text` (plain text), `GET /addons` (what can be loaded), `GET /icon/<name>.jpg`, `/tex/<key>.png`,
    `/font/<name>.ttf`, `/bgshot/<screenshot>`;
  - `POST /click {id, button}`, `/type {id, text, enter}`, `/cmd {line}`, `/event {name}`,
    `/move {id, dx, dy}`, `/bg {id}`, `/load {dirs}`, `/open {file, line} | {folder}`, `/editor {id}`, `/escape`, `/tick`, `/reload`, `/restart`, `/shot {png}`.

From code:

    const { run, live, boot } = require('<app folder>/src/addonmock.js');
    run({ addon, test: __dirname });            // test run
    live({ addon, test, port: 8766 });           // live server

## MCP: connect an AI assistant or any other tool

Addon Mockery Forever is an MCP server, so any MCP client can drive the fake game: an AI
assistant, an editor, or your own tool. It loads your addon, reads the screen, clicks, types and
runs slash commands, and you watch every step on the live page.

**Setting it up (once):** add it to your client's MCP servers, in the settings file or page your
client uses for them, then restart the client. Most clients take this:

    {
      "mcpServers": {
        "addon-mockery": {
          "command": "node",
          "args": ["C:/path/to/AddonMockeryForever/src/mcp.js"]
        }
      }
    }

Use the real path of your copy. The live page has it filled in for you: open the sidebar's
**"Connect an AI assistant or other tool (MCP)"** and click **Copy the settings**. Clients with a
command line for adding servers take the same thing: a stdio server named `addon-mockery` that
runs `node <app folder>/src/mcp.js`.

It runs on your PC (the client starts it); only Node.js is needed. Programs on this PC that don't
speak MCP can drive the same game through the live page's HTTP endpoints at
`http://127.0.0.1:8766/` (see "Live endpoints" above). For safety it only listens on this PC.

The tools:

- `guide`: how to use it well (the work loop, reading the screen, what problems and stand-ins
  mean). The server also sends a short version of it when a client connects, so the AI knows the
  basics without being told; no extra file needed.
- `list_addons`: what's in `Addons`.
- `load_addon {addons: [names or folders] | addon_folder, test_folder?}`: starts the live game and
  returns the page link.
- `screen`: every open window's texts with clickable `[ids]`, text boxes and checkboxes, then the
  chat, the problems, the stand-ins (marked when they're not in Forever's API) and notes.
- `click {id | text, index?, right?}`, `type {id, text, enter?}`, `command {line}`,
  `event {name}`, `escape`, `reload`, `stop`.

Port: 8766, or set `ADDONMOCK_PORT`. Open the page link in a browser and every tool call shows up
there. Games it starts stop by themselves if the MCP server goes away.

## A test folder

`addonmock.json`:

    { "mocks": ["base.lua", "gear.lua"],     fake game files, run first (in order)
      "scenario": "scenario.lua",            the test run plays this
      "live": "live.lua",                    live mode's start (log in, demo data, open a window)
      "liveEvents": [["Open bank", "BANKFRAME_OPENED"]],
      "learnMissing": false,                 true: stand-ins + Forever's API (the generic game does)
      "env": false,                          true: the addon's files run in ns.env (setfenv style)
      "title": "My Addon",                   name on the page (default: the toc's Title)
      "logo": "../images/logo.png" }

The frame mock must record `_shown`, `_regions`, `_children`, `_kind` and `_name`, and give
`Rect(o)`. `src\generic\frames.lua` does; copy it to start a new addon. In a scenario:

- `Snap(title, note, roots, extra)` records a scene, and `ShownWindows()` gives everything on screen.
  `extra.before/bags/moves` adds a bags before/after section. Every `Snap` also checks the
  scroll bars of `UIPanelScrollFrameTemplate` scroll frames (laid out like the game's: outside
  the frame's right edge, 16 wide, buttons past its ends): one that sticks out of its window, or
  covers text, a texture or another frame there (not one drawn above it), is a problem.
- `Problem(text)` adds a problem. `OUTPUT_PROBLEMS` and `OUTPUT_CHAT` ("\n"-joined) are read too.

## Help and chat

Come hang out on the Mortarworks Discord: https://discord.gg/FcyJtQF74K. Addon Mockery Forever has
its own section there with #help and #bugs (when you join, Discord asks which of my addons you use
and shows you their sections). Bugs can also go to
[GitHub Issues](https://github.com/Mortarworks/AddonMockeryForever/issues). I'm generalwrex (Natop
in game).

## Support

Addon Mockery Forever is free and open source. If it saves you time, you can support it at
https://donorbox.org/generalwrex (also the ♥ link in the launcher and on the live page).

## Files

What you use sits at the top; the source is in `src\`. The repository is
https://github.com/Mortarworks/AddonMockeryForever (MIT, see `LICENSE`); releases there carry a
ready-to-run zip with the exe. `.gitignore` keeps out:

- `Addons\` (links to real addons), `addons.json` and `settings.json` (yours);
- the built exe, `launcher-last.txt` and preview pages;
- `apidocs\`, `gameart\`, `icons\` and `screenshots\` (Blizzard's text and art, made on each PC);
- `tools\` (cloudflared, fetched the first time `--remote` runs);
- `addonmock-live.log`.

The files:

- `Addon Mockery Forever.exe`: the launcher; `close-all.bat`: stops everything.
- `Addons\`, `addons.json` (yours) and `addons.example.json`: the addons, and their test folders.
- `README.md`: this file; `LICENSE`: MIT.
- `src\addonmock.js`: the runner, live server and CLI.
- `src\apidocs.js`: Forever's API docs and UI code (download, updates, the lookup, the game build).
- `src\gameart.js`: the game's art and fonts from your install (textures, atlases, fonts, the cache).
- `src\casc.js`: reads files from the install's game storage; `src\blp.js`: BLP and TGA to PNG;
  `src\db2.js`: reads the game's DB2 tables (the atlas data).
- `src\mcp.js`: the MCP server.
- `src\preview.lua`: Snap, ShownWindows, Problem, the Live* calls and LiveText.
- `src\preview-template.html`: the page (scenes, or live).
- `src\toc-rules.js`: what Forever loads from a .toc line (game types, directives), for addons
  and Blizzard's tocs.
- `src\generic\`: the fake game for any addon.
  - `frames.lua`: frames, layout, text metrics and timers.
  - `missing.lua`: stand-ins and Forever API checks.
  - `after-ui.lua`: what the Forever client sets up after Blizzard's UI code (project constants,
    colors, fonts).
  - `api.lua`: the common API and the game windows.
  - `templates.lua`: stand-ins for Blizzard XML templates addons inherit (real child keys).
  - `scrollbox.lua`: the ScrollBox system's template stand-ins, `C_XMLUtil.GetTemplateInfo`, and
    OnSizeChanged / OnUpdate for scroll frames.
  - `start.lua`: logging in.
- `src\launcher\`: the exe's source (`Launcher.cs`), `build.ps1`, `make-icon.ps1` and `icon.ico`.
- `src\node_modules\`: fengari 0.1.5 (MIT) with readline-sync, sprintf-js and tmp.
