@echo off
rem Addon Mockery Forever: closes every Addon Mockery Forever window and stops every fake game (node addonmock.js),
rem which frees their ports. The MCP server (mcp.js) is left alone; it only starts games
rem when asked, and those games get stopped here too.
title Addon Mockery Forever: close all
echo Closing Addon Mockery Forever...
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$n = 0;" ^
  "Get-Process -Name 'Addon Mockery Forever' -ErrorAction SilentlyContinue | ForEach-Object { Stop-Process -Id $_.Id -Force; $n++; Write-Host ('  window ' + $_.Id) };" ^
  "Get-CimInstance Win32_Process -Filter \"Name='node.exe'\" | Where-Object { $_.CommandLine -match 'addonmock\.js' -and $_.CommandLine -notmatch 'mcp\.js' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue; $n++; Write-Host ('  fake game ' + $_.ProcessId) };" ^
  "if ($n -eq 0) { Write-Host '  nothing was running' } else { Write-Host ('Closed ' + $n + '. The ports are free.') }"
rem a moment to read it, then the window closes
ping -n 3 127.0.0.1 >nul
