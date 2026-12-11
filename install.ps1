#requires -RunAsAdministrator
<#
  FKNGAS 1.0 - installer
  ---------------------------------------------------------------------------
  Installs the overlay launcher, the local model shim, the TLS cert and the
  hosts redirect, then asks for YOUR Anthropic API key.

  Run:
      powershell -ExecutionPolicy Bypass -File .\install.ps1
      powershell -ExecutionPolicy Bypass -File .\install.ps1 -ApiKey "sk-ant-..." -Model "claude-sonnet-5"

  Requirements: Windows 10/11 x64, administrator. No Python needed.
#>
param(
    [string]$ApiKey = "",
    [string]$Model = "claude-sonnet-5"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

# ---- self-elevate -----------------------------------------------------------
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "[*] Elevating..."
    $args = @("-NoExit", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"")
    if ($ApiKey) { $args += @("-ApiKey", "`"$ApiKey`"", "-Model", "`"$Model`"") }
    Start-Process powershell -Verb RunAs -ArgumentList $args
    exit
}

$appDir   = "C:\Program Files\FKNGAS"
$stageDir = "C:\ProgramData\GasSvcStage"
$shimDir  = Join-Path $stageDir "shim"
$taskName = "FKNGAS Shim"
$hosts    = Join-Path $env:SystemRoot "System32\drivers\etc\hosts"

Write-Host ""
Write-Host "  FKNGAS 1.0" -ForegroundColor Cyan
Write-Host "  ----------" -ForegroundColor Cyan
Write-Host ""

# ---- stop everything -------------------------------------------------------
Write-Host "[*] Stopping running components"
Get-Process -Name fkngas, fkngas_shim -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 700

# ---- files -----------------------------------------------------------------
Write-Host "[*] Launcher      -> $appDir"
New-Item -ItemType Directory -Force -Path $appDir | Out-Null
Copy-Item (Join-Path $root "app\*") $appDir -Recurse -Force

Write-Host "[*] Payload       -> $stageDir"
New-Item -ItemType Directory -Force -Path $stageDir | Out-Null
Copy-Item (Join-Path $root "drivers\*") $stageDir -Recurse -Force

Write-Host "[*] Shim          -> $shimDir"
New-Item -ItemType Directory -Force -Path $shimDir | Out-Null
Copy-Item (Join-Path $root "shim\*") $shimDir -Recurse -Force

# ---- api key ---------------------------------------------------------------
if (-not $ApiKey) {
    Write-Host ""
    Write-Host "  Paste your Anthropic API key (console.anthropic.com -> API keys)." -ForegroundColor Yellow
    Write-Host "  Leave blank to fill in later at $stageDir\ai_keys.json" -ForegroundColor Yellow
    $ApiKey = Read-Host "  API key"
}
Write-Host ""
Write-Host "  Model: $Model"

$keys = [ordered]@{ provider = "openai"; api_key = $ApiKey; model = $Model } | ConvertTo-Json -Depth 4
foreach ($dir in @($stageDir, $shimDir, (Join-Path $env:SystemRoot "Temp"))) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $f = Join-Path $dir "ai_keys.json"
    Set-Content -Path $f -Value $keys -Encoding UTF8
    try {
        $acl = Get-Acl $f
        $acl.SetAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
            "$env:USERDOMAIN\$env:USERNAME", "FullControl", "Allow")))
        Set-Acl -Path $f -AclObject $acl
    } catch {}
}

# ---- hosts -----------------------------------------------------------------
Write-Host "[*] hosts: api.openai.com -> 127.0.0.1"
Copy-Item $hosts "$hosts.fkngas.bak" -Force -ErrorAction SilentlyContinue
$lines = Get-Content $hosts -ErrorAction SilentlyContinue | Where-Object { $_ -notmatch "fkngas" }
Set-Content -Path $hosts -Value $lines -Encoding ASCII
Add-Content -Path $hosts -Value "`r`n# fkngas" -Encoding ASCII
Add-Content -Path $hosts -Value "127.0.0.1 api.openai.com # fkngas" -Encoding ASCII
ipconfig /flushdns | Out-Null

# ---- cert ------------------------------------------------------------------
Write-Host "[*] Trusting local cert"
Import-Certificate -FilePath (Join-Path $shimDir "root.der") -CertStoreLocation Cert:\LocalMachine\Root | Out-Null

# ---- task ------------------------------------------------------------------
Write-Host "[*] Logon task"
Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
$action = New-ScheduledTaskAction -Execute (Join-Path $shimDir "fkngas_shim.exe") -WorkingDirectory $shimDir
$trigger = New-ScheduledTaskTrigger -AtLogOn
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero)
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Highest
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal | Out-Null
Start-ScheduledTask -TaskName $taskName

# ---- shortcut --------------------------------------------------------------
Write-Host "[*] Desktop shortcut"
$desk = [Environment]::GetFolderPath("Desktop")
$ws = New-Object -ComObject WScript.Shell
$lnk = $ws.CreateShortcut((Join-Path $desk "FKNGAS.lnk"))
$lnk.TargetPath = Join-Path $appDir "fkngas.exe"
$lnk.WorkingDirectory = $appDir
$lnk.IconLocation = Join-Path $appDir "resources\app.asar.unpacked\assets\fkngas.ico,0"
$lnk.Save()

# ---- defender --------------------------------------------------------------
Write-Host "[*] Defender exclusions"
try {
    Add-MpPreference -ExclusionPath $appDir -ErrorAction SilentlyContinue
    Add-MpPreference -ExclusionPath $stageDir -ErrorAction SilentlyContinue
    foreach ($p in @("fkngas.exe", "gasinj.exe", "dwmresolv.exe", "gasovl_64.dll", "fkngas_shim.exe")) {
        Add-MpPreference -ExclusionProcess (Join-Path $stageDir $p) -ErrorAction SilentlyContinue
    }
    Add-MpPreference -ExclusionProcess (Join-Path $appDir "fkngas.exe") -ErrorAction SilentlyContinue
} catch {}

# ---- verify ----------------------------------------------------------------
Start-Sleep -Seconds 3
Write-Host ""
$l443  = Get-NetTCPConnection -LocalPort 443  -State Listen -ErrorAction SilentlyContinue
$l8787 = Get-NetTCPConnection -LocalPort 8787 -State Listen -ErrorAction SilentlyContinue
Write-Host ("  shim :443   : " + $(if ($l443)  { "LISTENING" } else { "not listening" }))
Write-Host ("  shim :8787  : " + $(if ($l8787) { "LISTENING" } else { "not listening" }))
Write-Host ("  launcher    : " + $appDir + "\fkngas.exe")
Write-Host ""
if ($l443 -and $ApiKey) {
    Write-Host "  [OK] Installed." -ForegroundColor Green
} elseif (-not $ApiKey) {
    Write-Host "  [OK] Installed. Add your key to $stageDir\ai_keys.json" -ForegroundColor Yellow
} else {
    Write-Host "  [!] Shim not listening - check $env:TEMP\fkngas-shim.log" -ForegroundColor Yellow
}
Write-Host ""
Write-Host "  Launch: FKNGAS on the Desktop, or:"
Write-Host "          Start-Process '$appDir\fkngas.exe' -Verb RunAs"
Write-Host ""
Write-Host "  Uninstall: .\uninstall.ps1"
Write-Host ""
