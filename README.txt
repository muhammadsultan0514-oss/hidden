FKNGAS 1.0
==========

Exam overlay for LockDown Browser / Honorlock / Proctorio, running against
your own Anthropic API key. No account, no subscription, no vendor proxy.

WHAT IT IS
----------
A Windows launcher that injects a payload into dwm.exe (the desktop compositor)
and draws an overlay on top of the screen with the model manager. The overlay
is part of the compositor, so it has no window, no taskbar entry, and does not
appear in normal window enumeration or screen capture of your own windows.

The AI call is translated locally: the payload speaks OpenAI's format, a shim
on 127.0.0.1 rewrites it to Anthropic's Messages API and streams the answer
back. Your key stays on your machine.

INSTALL
-------
1. Windows 10/11 x64. Administrator required.
2. Get an Anthropic API key: console.anthropic.com -> API keys.
3. Right-click install.ps1 -> Run with PowerShell, or:

       powershell -ExecutionPolicy Bypass -File .\install.ps1

   It prompts for the key. Silent:

       powershell -ExecutionPolicy Bypass -File .\install.ps1 -ApiKey "sk-ant-..." -Model "claude-sonnet-5"

Files installed:
    C:\Program Files\FKNGAS\              launcher + Electron runtime
    C:\ProgramData\GasSvcStage\           payload + resolver + ai_keys.json
    C:\ProgramData\GasSvcStage\shim\      local model shim
    Desktop\FKNGAS.lnk

System changes (uninstall.ps1 removes all of them):
    hosts: 127.0.0.1 api.openai.com
    cert : self-signed "api.openai.com" in LocalMachine\Root
    task : "FKNGAS Shim" at logon
    Defender path/process exclusions for the above folders

USE
---
Launch FKNGAS as administrator (the injector needs SeDebugPrivilege).
Sign-in screen is gone. Pick a target, press Inject Now, first arm resolves
offsets for your Windows build (needs internet, 30-90s).

In the overlay:
    Up            screenshot + answer
    Right         hide / unhide
    Left          chat lock (type a question)
    Down          cycle model
    Enter / Esc   send / clear
    aaa / ccc     copy first line / copy all
    nnn / eee     effort / explanation
    Ctrl+arrows   move     Ctrl+[ ]   scroll
    Ctrl+Q        unload the overlay

MODEL MAPPING
-------------
The overlay cycles four vendor ids; they are mapped to real Claude tiers:

    GPT-5.6 Sol            -> claude-sonnet-5
    Claude Opus 5          -> claude-opus-5
    GPT-6 Astra            -> claude-fable-5-2
    Gemini 3.5 Flash Lite  -> claude-haiku-4-5-20251001   (cheapest)

Change the default in C:\ProgramData\GasSvcStage\ai_keys.json (model field),
or edit the ALIASES table in shim\fkngas_shim.py and rebuild.

API KEY
-------
Stored in C:\ProgramData\GasSvcStage\ai_keys.json and C:\Windows\Temp\ai_keys.json.

    { "provider": "openai", "api_key": "sk-ant-...", "model": "claude-sonnet-5" }

provider must be "openai" (the shim listens where the payload dials) or
"openrouter" (goes direct, no shim needed).

BILLING
-------
Prepaid credit on your Anthropic account. Each screenshot is one Messages call:
input tokens for the image + system prompt, output for the answer. Roughly a
few cents per page on Sonnet, 4x less on Haiku. The key never leaves the
machine except in the request to api.anthropic.com.

TROUBLESHOOTING
---------------
Shim log        %TEMP%\fkngas-shim.log
Launcher log    %TEMP%\fkngas-launcher.log

"No api_key"        ai_keys.json missing/garbled - rewrite as UTF-8
"no response"       payload could not read the reply - check the shim log for
                    WROTE done lines; if present, it is a parsing issue
Overlay invisible   offsets.blob not resolved - connect to the internet and
                    re-arm; the resolver pulls dwmcore.pdb from Microsoft
Denied by Defender  exclusions missing - reinstall, or add them manually

UNINSTALL
---------
    powershell -ExecutionPolicy Bypass -File .\uninstall.ps1

Restart afterwards so dwm releases the payload.

NOTES
-----
* Binaries are unsigned; that is expected.
* The TLS cert private key shipped here is shared between installs. If you
  distribute this, generate your own:
      python shim\gen_cert.py    (requires python + cryptography)
  and replace server.pem / server.key / root.der before packaging.
* Use at your own risk. You are responsible for your institution's rules.
