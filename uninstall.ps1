#requires -RunAsAdministrator
<#
  FKNGAS 1.0 - uninstaller. Removes launcher, payload, shim, cert, hosts entry,
  scheduled task, shortcut and Defender exclusions.
#>
$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell -Verb RunAs -ArgumentList @("-NoExit", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"")
    exit
}

$appDir   = "C:\Program Files\FKNGAS"
$stageDir = "C:\ProgramData\GasSvcStage"
$taskName = "FKNGAS Shim"
$hosts    = Join-Path $env:SystemRoot "System32\drivers\etc\hosts"

Write-Host "[*] Stopping"
Get-Process -Name fkngas, fkngas_shim -ErrorAction SilentlyContinue | Stop-Process -Force
Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500

Write-Host "[*] hosts"
$lines = Get-Content $hosts | Where-Object { $_ -notmatch "fkngas" }
Set-Content -Path $hosts -Value $lines -Encoding ASCII
ipconfig /flushdns | Out-Null

Write-Host "[*] cert"
Get-ChildItem Cert:\LocalMachine\Root | Where-Object { $_.Subject -like "*CN=api.openai.com*" } |
    ForEach-Object { Remove-Item -Path $_.PSPath -Force -ErrorAction SilentlyContinue }

Write-Host "[*] Defender exclusions"
try {
    Remove-MpPreference -ExclusionPath $appDir -ErrorAction SilentlyContinue
    Remove-MpPreference -ExclusionPath $stageDir -ErrorAction SilentlyContinue
} catch {}

Write-Host "[*] Files"
Remove-Item $appDir -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item $stageDir -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $env:TEMP "gasovl_64.dll") -Force -ErrorAction SilentlyContinue

Write-Host "[*] Shortcut"
foreach ($desk in @([Environment]::GetFolderPath("Desktop"), (Join-Path $env:PUBLIC "Desktop"))) {
    Remove-Item (Join-Path $desk "FKNGAS.lnk") -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "[OK] Removed. Restart for the dwm payload to fully clear." -ForegroundColor Green
