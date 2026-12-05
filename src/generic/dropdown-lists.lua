-- Addon Mockery Forever generic fake game: the dropdown lists. In game UIDropDownMenu.xml makes
-- DropDownList1..3 (one button each); Blizzard's UIDropDownMenu.lua (CloseDropDownMenus,
-- UIDropDownMenu_Initialize...) expects them. Made here with Blizzard's own UIDropDownMenu_CreateFrames.
if UIDropDownMenu_CreateFrames and not rawget(_G, "DropDownList1") then
  local levels = UIDROPDOWNMENU_MAXLEVELS or 3
  UIDROPDOWNMENU_MAXLEVELS = 0
  UIDropDownMenu_CreateFrames(levels, 0)
end
