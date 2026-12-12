@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

powershell -c "$lines=Get-Content -LiteralPath $env:script; $idx=$lines.IndexOf(':PS'); iex ($lines[($idx+1)..($lines.Length-1)] -join [Environment]::NewLine)"
exit /b

:PS
Write-Host '--- Install Windows 7 Games ---' -F Green

if (!(Test-Internet)) {
    Write-Host 'Internet connection required.' -F Red
    pause
    exit 1
}

$downloads = "$env:USERPROFILE\Downloads"
$zip = "$downloads\Windows7Games_for_Windows_11_10_8.zip"
$dest = "$downloads\Windows7Games"
$url = 'https://win7games.com/download/Windows7Games_for_Windows_11_10_8.zip'

if ($PSVersionTable.PSVersion.Major -eq 5) {$Script:ProgressPreference = 'SilentlyContinue'}
Write-Host 'Downloading package...' -F DarkGray
del $zip -Force -EA 0
curl.exe -fLs -A 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)' -e 'https://win7games.com/' $url -o $zip
if (!(Test-Path $zip) -or ((Get-Item $zip -EA 0).Length -lt 1024)) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $url -OutFile $zip -Headers @{'User-Agent' = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'; 'Referer' = 'https://win7games.com/'} -UseBasicParsing -EA 0
}
if (!(Test-Path $zip) -or ((Get-Item $zip -EA 0).Length -lt 1024)) {
    Write-Host 'Download failed.' -F Red
    pause
    exit 1
}

Write-Host 'Extracting...' -F DarkGray
Expand-Archive -Path $zip -DestinationPath $dest -Force -EA 0

$exe = gci $dest -Filter *.exe -Recurse -EA 0 | Select -First 1
if (!$exe) {
    Write-Host 'Installer not found in archive.' -F Red
    pause
    exit 1
}

Write-Host 'Starting installer...' -F DarkGray
Start-Process -FilePath $exe.FullName
Write-Host 'Done.'
pause
exit 0