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
function Dir {
    foreach ($p in "$env:LOCALAPPDATA\Mozilla Firefox", "$env:ProgramFiles\Mozilla Firefox", "${env:ProgramFiles(x86)}\Mozilla Firefox") {
        if (Test-Path "$p\firefox.exe") {return $p}
    }
    return $null
}

$remove = {
    param ([bool]$ublock)
    $dir = Dir
    if ($dir) {
        $dest = "$dir\distribution"
        $file = "$dest\policies.json"
        if (Test-Path $file) {
            try {
                $data = Get-Content $file -Raw -Encoding UTF8 -EA 1 | ConvertFrom-Json -EA 1
                $pol = $data.policies
                if ($pol) {
                    if (!$ublock) {
                        foreach ($k in 'DisableTelemetry', 'DisableFirefoxStudies', 'DisablePocket', 'DisableFormHistory', 'CaptivePortal') {$pol.PSObject.Properties.Remove($k)}
                        if ($pol.FirefoxHome) {
                            $pol.FirefoxHome.PSObject.Properties.Remove('SponsoredTopSites')
                            $pol.FirefoxHome.PSObject.Properties.Remove('SponsoredPocket')
                            if (!($pol.FirefoxHome.PSObject.Properties | ? {$_.MemberType -eq 'NoteProperty'})) {$pol.PSObject.Properties.Remove('FirefoxHome')}
                        }
                    }
                    if ($pol.ExtensionSettings) {
                        $pol.ExtensionSettings.PSObject.Properties.Remove('uBlock0@raymondhill.net')
                        if (!($pol.ExtensionSettings.PSObject.Properties | ? {$_.MemberType -eq 'NoteProperty'})) {$pol.PSObject.Properties.Remove('ExtensionSettings')}
                    }
                    if ($pol.PSObject.Properties | ? {$_.MemberType -eq 'NoteProperty'}) {
                        [IO.File]::WriteAllText($file, ($data | ConvertTo-Json -Depth 100 -EA 1), [Text.UTF8Encoding]::new($false))
                    } else {del $file -Force}
                }
            } catch {Write-Warning "Failed to update $file."}
        }
        if ((Test-Path $dest) -and !(gci $dest -Force)) {del $dest -Force}

        if (!$ublock) {
            del "$dir\defaults\pref\local-settings.js" -Force -EA 0
            del "$dir\mozilla.cfg" -Force -EA 0
        }
    }

    if ($ublock) {
        Write-Host 'Removed uBlock Origin policy.' -F Green
        return
    }

    $root = "$env:APPDATA\Mozilla\Firefox\Profiles"
    if (Test-Path $root) {
        if (Get-Process firefox -EA 0) {
            Write-Host 'Close Firefox first to remove profile preferences from prefs.js.' -F Yellow
        } else {
            $utf8 = [Text.UTF8Encoding]::new($false, $true)
            foreach ($item in gci $root -Directory) {
                $prefs = "$($item.FullName)\prefs.js"
                if (!(Test-Path $prefs)) {continue}
                $text = [IO.File]::ReadAllText($prefs, $utf8)
                $start = $text.IndexOf('// Config start')
                $end = $text.IndexOf('// Config end')
                if ($start -ge 0 -and $end -gt $start) {
                    $before = $text.Substring(0, $start).TrimEnd("`r", "`n")
                    $after = $text.Substring($end + '// Config end'.Length).TrimStart("`r", "`n")
                    $next = if ($before -and $after) {"$before`r`n$after"} elseif ($before) {$before} else {$after}
                    [IO.File]::WriteAllText($prefs, $next, $utf8)
                }
            }
        }
    }

    Write-Host 'Removed RapidOS Firefox optimizations.' -F Green
    if ((Read-Host 'Re-enable Firefox scheduled tasks? [Y/N]').Trim() -eq 'Y') {
        Get-ScheduledTask -TaskName '*Firefox*' -EA 0 | Enable-ScheduledTask -EA 0 *>$null
        Write-Host 'Firefox scheduled tasks re-enabled.' -F DarkGray
    }
}

while ($true) {
    cls
    Write-Host 'Firefox Configuration' -F Yellow
    Write-Host
    Write-Host '[1] Install Firefox'
    Write-Host '[2] Tweak Firefox'
    Write-Host '[3] Documentation'
    Write-Host '[Q] Quit'
    Write-Host

    switch ((Read-Host 'Select an option').Trim()) {
        '1' {
            cls
            & "$env:SystemRoot\RapidScripts\Playbook\Software.ps1" -Software Install-Firefox
            $null = Read-Host 'Press Enter to continue'
        }
        '2' {
            $loop = $true
            while ($loop) {
                cls
                Write-Host 'Firefox Tweak Menu' -F Yellow
                Write-Host
                Write-Host '[1] Apply optimizations'
                Write-Host '[2] Remove optimizations'
                Write-Host '[3] Remove uBlock Origin'
                Write-Host '[B] Back'
                Write-Host

                switch ((Read-Host 'Select an option').Trim()) {
                    '1' {
                        cls
                        & "$env:SystemRoot\RapidScripts\Playbook\Software.ps1" -Software Optimize-Firefox
                        $null = Read-Host 'Press Enter to continue'
                    }
                    '2' {& $remove $false; $null = Read-Host 'Press Enter to continue'}
                    '3' {& $remove $true; $null = Read-Host 'Press Enter to continue'}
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