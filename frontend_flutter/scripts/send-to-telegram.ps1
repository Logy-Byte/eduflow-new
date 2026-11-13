<#
.SYNOPSIS
    Sends an EduFlow Flutter Android APK file to a Telegram chat or channel.
.DESCRIPTION
    Requires $env:TELEGRAM_BOT_TOKEN and $env:TELEGRAM_CHAT_ID (or $env:TELEGRAM_CHANNEL_ID).
.PARAMETER ApkPath
    Optional explicit path to the .apk file.
#>
param(
    [string]$ApkPath
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$FlutterDir = Split-Path -Parent $ScriptDir

$BotToken = $env:TELEGRAM_BOT_TOKEN
$ChatId = if ($env:TELEGRAM_CHAT_ID) { $env:TELEGRAM_CHAT_ID } else { $env:TELEGRAM_CHANNEL_ID }

if (-not $BotToken -or -not $ChatId) {
    Write-Error "TELEGRAM_BOT_TOKEN and TELEGRAM_CHAT_ID (or TELEGRAM_CHANNEL_ID) must be set in environment variables."
    exit 1
}

if (-not $ApkPath) {
    $apkSearchDir = Join-Path $FlutterDir "build\app\outputs\flutter-apk"
    if (Test-Path $apkSearchDir) {
        $found = Get-ChildItem -Path $apkSearchDir -Filter "*arm64-v8a*.apk" -Recurse | Select-Object -First 1
        if (-not $found) {
            $found = Get-ChildItem -Path $apkSearchDir -Filter "*release*.apk" -Recurse | Select-Object -First 1
        }
        if ($found) {
            $ApkPath = $found.FullName
        }
    }
}

if (-not $ApkPath -or -not (Test-Path $ApkPath)) {
    Write-Error "No APK file found. Please build the APK first (e.g. flutter build apk --release --split-per-abi) or pass -ApkPath <path>."
    exit 1
}

$apkItem = Get-Item $ApkPath
$apkSizeMB = [math]::Round($apkItem.Length / 1MB, 2)
$timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd HH:mm:ss 'UTC'")

$caption = @"
🎓 <b>EduFlow — School & University OS</b>
📊 <b>File Size:</b> ${apkSizeMB} MB
🕒 <b>Sent At:</b> ${timestamp}
✅ <b>Status:</b> Local Build Dispatched
"@

Write-Host "Sending $ApkPath ($apkSizeMB MB) to Telegram..." -ForegroundColor Cyan

& curl.exe -s -X POST "https://api.telegram.org/bot$BotToken/sendDocument" `
    -F "chat_id=$ChatId" `
    -F "document=@$ApkPath" `
    -F "parse_mode=HTML" `
    -F "caption=$caption"

Write-Host "`nDispatched successfully!" -ForegroundColor Green
