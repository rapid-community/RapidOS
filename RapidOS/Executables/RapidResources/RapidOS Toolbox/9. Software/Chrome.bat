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
$reg = 'HKLM\SOFTWARE\Policies\Google\Chrome'
$ublock = {
    $ext = "$reg\ExtensionInstallForcelist"
    $key = Get-Item "Registry::$ext" -EA 0
    if (!$key) {return}
    foreach ($name in $key.GetValueNames()) {
        if ([string]$key.GetValue($name) -like 'ddkjiahejlhfcafbddmgiahcphecmpfh;*') {Edit-Registry -Path $ext -Name $name -Remove}
    }
    $key = Get-Item "Registry::$ext" -EA 0
    if ($key -and !$key.GetValueNames().Count -and !$key.SubKeyCount) {Edit-Registry -Path $ext -Remove}
}

while ($true) {
    cls
    Write-Host 'Chrome Configuration' -F Yellow
    Write-Host
    Write-Host '[1] Install Chrome'
    Write-Host '[2] Tweak Chrome'
    Write-Host '[3] Documentation'
    Write-Host '[Q] Quit'
    Write-Host

    switch ((Read-Host 'Select an option').Trim()) {
        '1' {
            cls
            & "$env:SystemRoot\RapidScripts\Playbook\Software.ps1" -Software Install-Chrome
            $null = Read-Host 'Press Enter to continue'
        }
        '2' {
            $loop = $true
            while ($loop) {
                cls
                Write-Host 'Chrome Tweak Menu' -F Yellow
                Write-Host
                Write-Host '[1] Apply optimizations'
                Write-Host '[2] Remove optimizations'
                Write-Host '[3] Remove uBlock Origin Lite'
                Write-Host '[B] Back'
                Write-Host

                switch ((Read-Host 'Select an option').Trim()) {
                    '1' {
                        cls
                        & "$env:SystemRoot\RapidScripts\Playbook\Software.ps1" -Software Optimize-Chrome
                        $null = Read-Host 'Press Enter to continue'
                    }
                    '2' {
                        foreach ($name in 'PrivacySandboxPromptEnabled', 'UrlKeyedAnonymizedDataCollectionEnabled', 'WebRtcEventLogCollectionAllowed', 'CloudReportingEnabled') {
                            Edit-Registry -Path $reg -Name $name -Remove
                        }
                        & $ublock
                        $key = Get-Item "Registry::$reg" -EA 0
                        if ($key -and !$key.GetValueNames().Count -and !$key.SubKeyCount) {Edit-Registry -Path $reg -Remove}
                        Write-Host 'Removed RapidOS Chrome policy overrides.' -F Green
                        if ((Read-Host 'Re-enable Google Update scheduled tasks? [Y/N]').Trim() -eq 'Y') {
                            Get-ScheduledTask -TaskName '*Google*' -EA 0 | Enable-ScheduledTask -EA 0 *>$null
                            Write-Host 'Google Update scheduled tasks re-enabled.' -F DarkGray
                        }
                        $null = Read-Host 'Press Enter to continue'
                    }
                    '3' {
                        & $ublock
                        Write-Host 'Removed uBlock Origin Lite policy.' -F Green
                        $null = Read-Host 'Press Enter to continue'
                    }
                    'B' {$loop = $false}
                    default {
                        Write-Host 'Invalid choice.' -F Red
                        $null = Read-Host 'Press Enter to continue'
                    }
                }
            }
        }
        '3' {Start-Process 'https://rapid-community.ru/docs/post-installation/browsers/'}
        'Q' {return}
        default {
            Write-Host 'Invalid choice.' -F Red
            $null = Read-Host 'Press Enter to continue'
        }
    }
}