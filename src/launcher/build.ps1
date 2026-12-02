# Builds Addon Mockery Forever.exe (into the Addon Mockery Forever folder, two up from src\launcher) from Launcher.cs with
# Windows' own C# compiler. Rerun after changing Launcher.cs. No downloads.
$ErrorActionPreference = "Stop"
$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $csc)) { $csc = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe" }
$here = $PSScriptRoot
$out = Join-Path (Split-Path (Split-Path $here -Parent) -Parent) "Addon Mockery Forever.exe"
$icon = Join-Path $here "icon.ico"
$iconArg = if (Test-Path $icon) { "/win32icon:$icon" } else { "" }
& $csc /nologo /target:winexe /optimize+ "/out:$out" $iconArg /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Core.dll (Join-Path $here "Launcher.cs")
if ($LASTEXITCODE -ne 0) { throw "csc failed ($LASTEXITCODE)" }
"built $out"
