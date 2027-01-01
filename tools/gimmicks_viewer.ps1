# The gimmick viewer (tests/drivers/gimmicks_viewer.lua): one Mega Evolution, Primal Reversion,
# Ultra Burst, Z-Move and Terastallization (yours and a Gym Leader's) in a real battle, with keys to step through them.
#   .\tools\gimmicks_viewer.ps1                       # Emerald
#   .\tools\gimmicks_viewer.ps1 -Game firered -Start 4
#   .\tools\gimmicks_viewer.ps1 -Engine D:\gen1recomp -Love "C:\Program Files\LOVE\love.exe"
# The engine must load this mod (its mods\national_dex_gen3 linked to this folder) and have the game
# imported. It starts a throwaway new game: nothing is saved (quick save / load are off), and the
# Power-Up Look you pick with End is put back when the window closes.
param(
  [string]$Game = "emerald",
  [string]$Start = "",
  [string]$Engine = (Join-Path $PSScriptRoot "..\..\..\gen1recomp"),
  [string]$Love = "C:\Program Files\LOVE\lovec.exe"
)
$engine = (Resolve-Path $Engine).Path
if (-not (Test-Path (Join-Path $engine "mods\national_dex_gen3\tests\drivers\gimmicks_viewer.lua"))) {
  Write-Error "The engine at $engine does not load this mod (mods\national_dex_gen3)."
  exit 1
}
$env:POKEPORT_GAME = $Game
$env:POKEPORT_VERSION = $Game
$env:POKEPORT_DRIVER = "mods/national_dex_gen3/tests/drivers/gimmicks_viewer.lua"
$env:POKEPORT_DRIVER_PACED = "1"
$env:VIEWER_START = $Start
$shots = Join-Path $env:TEMP "woobledex-gimmicks"
New-Item -ItemType Directory -Force $shots | Out-Null
$env:SHOT_DIR = $shots   # (its log and F12 screenshots)
Push-Location $engine
try { & $Love . } finally {
  Pop-Location
  Remove-Item Env:POKEPORT_DRIVER, Env:POKEPORT_DRIVER_PACED, Env:VIEWER_START, Env:SHOT_DIR -ErrorAction SilentlyContinue
}
