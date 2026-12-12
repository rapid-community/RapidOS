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
$ublock = {
    param ([string]$root)
    $ext = "$root\SOFTWARE\Policies\Microsoft\Edge\ExtensionInstallForcelist"
    $key = Get-Item "Registry::$ext" -EA 0
    if (!$key) {return}
    foreach ($name in $key.GetValueNames()) {
        if ([string]$key.GetValue($name) -like 'odfafepnkmbhccpbejgmiehpchacaeak*') {Edit-Registry -Path $ext -Name $name -Remove}
    }
    $key = Get-Item "Registry::$ext" -EA 0
    if ($key -and !$key.GetValueNames().Count -and !$key.SubKeyCount) {Edit-Registry -Path $ext -Remove}
}

while ($true) {
    cls
    Write-Host 'Edge Configuration' -F Yellow
    Write-Host
    Write-Host '[1] Install Edge'
    Write-Host '[2] Tweak Edge'
    Write-Host '[3] Documentation'
    Write-Host '[Q] Quit'
    Write-Host

    switch ((Read-Host 'Select an option').Trim()) {
        '1' {
            cls
            & "$env:SystemRoot\RapidScripts\Playbook\Software.ps1" -Software Install-Edge
            $null = Read-Host 'Press Enter to continue'
        }
        '2' {
            $loop = $true
            while ($loop) {
                cls
                Write-Host 'Edge Tweak Menu' -F Yellow
                Write-Host
                Write-Host '[1] Apply optimizations'
                Write-Host '[2] Remove optimizations'
                Write-Host '[3] Remove uBlock Origin'
                Write-Host '[B] Back'
                Write-Host

                switch ((Read-Host 'Select an option').Trim()) {
                    '1' {
                        cls
                        & "$env:SystemRoot\RapidScripts\Playbook\Software.ps1" -Software Optimize-Edge
                        $null = Read-Host 'Press Enter to continue'
                    }
                    '2' {
                        $reg = 'HKLM\SOFTWARE\Policies\Microsoft\Edge'
                        $names = @(
                            'StartupBoostEnabled', 'MicrosoftEdgeInsiderPromotionEnabled',
                            'BingAdsSuppression', 'ShowMicrosoftRewards',
                            'BackgroundModeEnabled', 'WebWidgetAllowed',
                            'EdgeAssetDeliveryServiceEnabled', 'DiagnosticData',
                            'WalletDonationEnabled', 'SpotlightExperiencesAndRecommendationsEnabled',
                            'PromotionalTabsEnabled', 'NewTabPageHideDefaultTopSites',
                            'PersonalizationReportingEnabled', 'NewTabPagePrerenderEnabled',
                            'NewTabPageQuickLinksEnabled', 'ShowAcrobatSubscriptionButton',
                            'HideFirstRunExperience', 'ConfigureDoNotTrack',
                            'UserFeedbackAllowed', 'ShowRecommendationsEnabled',
                            'AlternateErrorPagesEnabled', 'NewTabPageAppLauncherEnabled',
                            'EdgeCollectionsEnabled', 'NewTabPageContentEnabled'
                        )
                        foreach ($name in $names) {Edit-Registry -Path $reg -Name $name -Remove}
                        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft' -Name 'DoNotUpdateToEdgeWithChromium' -Remove
                        & $ublock 'HKCU'
                        & $ublock 'HKLM'

                        $key = Get-Item "Registry::$reg" -EA 0
                        if ($key -and $null -ne $key.GetValue('SyncDisabled', $null)) {
                            if ((Read-Host 'Remove Edge SyncDisabled policy (set by Synchronization)? [Y/N]').Trim() -eq 'Y') {
                                Edit-Registry -Path $reg -Name 'SyncDisabled' -Remove
                            }
                        }
                        $startup = 'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
                        $skey = Get-Item "Registry::$startup" -EA 0
                        if ($skey) {
                            foreach ($name in $skey.GetValueNames()) {
                                if ($name -like '*Edge*') {Edit-Registry -Path $startup -Name $name -Remove}
                            }
                        }
                        $key = Get-Item "Registry::$reg" -EA 0
                        if ($key -and !$key.GetValueNames().Count -and !$key.SubKeyCount) {Edit-Registry -Path $reg -Remove}
                        Write-Host 'Removed RapidOS Microsoft Edge policies.' -F Green
                        if ((Read-Host 'Re-enable Microsoft Edge scheduled tasks? [Y/N]').Trim() -eq 'Y') {
                            Get-ScheduledTask -TaskName '*Edge*' -EA 0 | Enable-ScheduledTask -EA 0 *>$null
                            Write-Host 'Microsoft Edge scheduled tasks re-enabled.' -F DarkGray
                        }
                        $null = Read-Host 'Press Enter to continue'
                    }
                    '3' {
                        & $ublock 'HKCU'
                        & $ublock 'HKLM'
                        Write-Host 'Removed uBlock Origin policy.' -F Green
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