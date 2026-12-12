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
$backup = "$env:ProgramData\RapidOS\Security\winrm-listeners.json"
$resource = 'winrm/config/Listener'
if (!(Test-Path $backup)) {
    Write-Host "Backup not found: $backup" -F Red
    pause
    exit 1
}

$saved = @(ConvertFrom-Json (Get-Content $backup -Raw))
$current = @(Get-WSManInstance -ResourceURI $resource -Enumerate -EA 0)

foreach ($item in $saved) {
    $sel = @{Address = $item.Address; Transport = $item.Transport}
    $vals = @{}
    foreach ($k in 'Hostname','Port','Enabled','URLPrefix','CertificateThumbprint') {
        if ($item.$k) {$vals[$k] = $item.$k}
    }
    if ($current | ? {$_.Address -eq $sel.Address -and $_.Transport -eq $sel.Transport}) {
        Set-WSManInstance -ResourceURI $resource -SelectorSet $sel -ValueSet $vals >$null
    } else {
        New-WSManInstance -ResourceURI $resource -SelectorSet $sel -ValueSet $vals >$null
    }
}

if (($current | ? {$_.Address -eq '*' -and $_.Transport -eq 'HTTPS'}) -and !($saved | ? {$_.Address -eq '*' -and $_.Transport -eq 'HTTPS'})) {
    if ((Read-Host 'Remove RapidOS wildcard HTTPS listener? [y/N]').Trim().ToLowerInvariant() -eq 'y') {
        Remove-WSManInstance -ResourceURI $resource -SelectorSet @{Address = '*'; Transport = 'HTTPS'}
    }
}

Write-Host $(if ($saved.Count) {'WinRM listeners restored.'} else {'No pre-install WinRM listeners were recorded.'})
pause
exit 0