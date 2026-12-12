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
while ($true) {
    cls
    Write-Host 'Brave Configuration' -F Yellow
    Write-Host
    Write-Host '[1] Install Brave'
    Write-Host '[2] Tweak Brave'
    Write-Host '[3] Documentation'
    Write-Host '[Q] Quit'
    Write-Host

    switch ((Read-Host 'Select an option').Trim()) {
        '1' {
            cls
            & "$env:SystemRoot\RapidScripts\Playbook\Software.ps1" -Software Install-Brave
            $null = Read-Host 'Press Enter to continue'
        }
        '2' {
            $loop = $true
            while ($loop) {
                cls
                Write-Host 'Brave Tweak Menu' -F Yellow
                Write-Host
                Write-Host '[1] Apply optimizations'
                Write-Host '[2] Remove optimizations'
                Write-Host '[B] Back'
                Write-Host

                switch ((Read-Host 'Select an option').Trim()) {
                    '1' {
                        cls
                        & "$env:SystemRoot\RapidScripts\Playbook\Software.ps1" -Software Optimize-Brave
                        $null = Read-Host 'Press Enter to continue'
                    }
                    '2' {
                        $reg = 'HKLM\SOFTWARE\Policies\BraveSoftware\Brave'
                        $names = @(
                            'SafeBrowsingExtendedReportingEnabled', 'SafeBrowsingSurveysEnabled',
                            'UrlKeyedAnonymizedDataCollectionEnabled', 'FeedbackSurveysEnabled',
                            'DomainReliabilityAllowed', 'PrivacySandboxPromptEnabled',
                            'CloudReportingEnabled', 'CloudProfileReportingEnabled',
                            'UserFeedbackAllowed', 'UrlKeyedMetricsAllowed',
                            'LegacyTechReportAllowlist'
                        )
                        foreach ($name in $names) {Edit-Registry -Path $reg -Name $name -Remove}
                        $startup = 'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
                        $skey = Get-Item "Registry::$startup" -EA 0
                        if ($skey) {
                            foreach ($name in $skey.GetValueNames()) {
                                if ($name -like '*brave*') {Edit-Registry -Path $startup -Name $name -Remove}
                            }
                        }
                        $key = Get-Item "Registry::$reg" -EA 0
                        if ($key -and !$key.GetValueNames().Count -and !$key.SubKeyCount) {Edit-Registry -Path $reg -Remove}
                        Write-Host 'Removed RapidOS Brave policy overrides.' -F Green
                        if ((Read-Host 'Re-enable Brave scheduled tasks? [Y/N]').Trim() -eq 'Y') {
                            Get-ScheduledTask -TaskName '*Brave*' -EA 0 | Enable-ScheduledTask -EA 0 *>$null
                            Write-Host 'Brave scheduled tasks re-enabled.' -F DarkGray
                        }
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