# ==============================
# Diagnostics
# ==============================
function Defender {
    Write-Host "Checking Microsoft Defender..."
    $issues = @()

    $gpo = @{
        "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender" = "DisableAntiSpyware"
        "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Real-Time Protection" = "DisableRealtimeMonitoring", "DisableBehaviorMonitoring", "DisableOnAccessProtection", "DisableScanOnRealtimeEnable"
    }
    foreach ($path in $gpo.Keys) {
        $reg = Get-ItemProperty $path -EA 0
        $gpo[$path] | % {if ($reg.$_ -eq 1) {$issues += "GPO: $_"}}
    }

    "WinDefend", "WdFilter", "WdNisSvc", "WdNisDrv", "WdBoot", "SecurityHealthService", "wscsvc" | % {
        $r = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$_" -Name Start -EA 0
        if ($r.Start -eq 4) {$issues += "Disabled: $_"}
    }

    $policy = Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" -Name "SettingsPageVisibility" -EA 0
    if ($policy -and $policy.SettingsPageVisibility -like 'hide:*' -and ($policy.SettingsPageVisibility.Substring(5).Split(';') -contains 'windowsdefender')) {
        $issues += "Settings page hidden via UI policy."
    }

    if ($issues) {
        Write-Host "Defender modifications detected:"
        $issues | % {Write-Host "- $_"}
    } else {
        Write-Host "Microsoft Defender is enabled."
    }
}

function EventLogs {
    $dir = "$env:SystemRoot\RapidScripts"
    $out = "$dir\EventLog.log"
    $logs = "System", "Application", "Setup"
    $reg = "HKLM:\SYSTEM\CurrentControlSet\Services\EventLog"

    if (!(Test-Path $reg)) {
        Write-Host "EventLog service not found. Event logging wont work."
        return
    }
    $start = Get-ItemProperty $reg -Name Start -EA 0
    if ($start.Start -eq 4) {Edit-Registry -Path $reg -Name Start -Type DWord -Value 3}
    Start-Service EventLog *>$null

    $all = foreach ($log in $logs) {
        "--- $log ---"
        $entry = Get-WinEvent -FilterHashtable @{LogName = $log; Level = 2} -EA 0
        if ($entry) {
            $entry | % {"[$($_.TimeCreated)] [$log] EventID:$($_.Id) Source:$($_.ProviderName)`r`n$($_.Message)`r`n"}
        } else {
            "[No error events found]"
        }
    }
    $all | Out-File $out -Encoding UTF8
}

function PendingReboot {
    $wua = New-Object -ComObject Microsoft.Update.SystemInfo -EA 0
    $pending = ($wua -and $wua.RebootRequired) -or (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired" -EA 0)
    if ($wua) {[Runtime.InteropServices.Marshal]::ReleaseComObject($wua) *>$null}
    if ($pending) {
        Write-Host "A reboot is pending."
        $ru = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('0J7QttC40LTQsNGO0YLRgdGPINC+0LHQvdC+0LLQu9C10L3QuNGPLCDQv9C10YDQtdC30LDQv9GD0YHRgtC40YLQtSDQn9CaINC00LvRjyDQv9GA0L7QtNC+0LvQttC10L3QuNGPLg=='))
        MessageBox -EN 'A reboot is pending, restart your PC to continue.' -RU $ru
        exit 1
    }
    $false
}

function Specifications {
    $info = @(Get-Specs)
    $info | % {Write-Host $_}
    $os = $info | ? {$_ -like "OS:*"}
    $rawbuild = Get-Specs -Build
    $build = if ($rawbuild) {([string]$rawbuild).Split('.')[0]} else {''}
    $builds = "19045", "22621", "22631", "26100", "26200", "26300"

    $state = if (Test-Path 'HKLM:\SOFTWARE\RapidOS') {'installed'} else {'not installed'}
    Write-Host "RapidOS: $state"

    if ($build -notin $builds) {
        Write-Host "Unsupported Windows build detected ($build)."
        $ru = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('0KPRgdGC0LDQvdC+0LLQutCwINC90LUg0LzQvtC20LXRgiDQsdGL0YLRjCDQv9GA0L7QtNC+0LvQttC10L3QsC4g0JLQsNGI0LAg0LLQtdGA0YHQuNGPIFdpbmRvd3Mg0L3QtSDQv9C+0LTQtNC10YDQttC40LLQsNC10YLRgdGPIFJhcGlkT1MgKCRidWlsZCku')).Replace('$build', $build)
        MessageBox -EN "Installation cannot proceed. Your Windows version is not supported by RapidOS ($build)." -RU $ru -Type Error
        exit 1
    }

    if ($os -like "*Home*") {
        Write-Host "Windows Home detected."
        $ru = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('UmFwaWRPUyDQvtGE0LjRhtC40LDQu9GM0L3QviDQvdC1INC/0L7QtNC00LXRgNC20LjQstCw0LXRgiBXaW5kb3dzIEhvbWUsINCy0L7Qt9C80L7QttC90Ysg0L7RiNC40LHQutC4INC4INC90LXRgdGC0LDQsdC40LvRjNC90LDRjyDRgNCw0LHQvtGC0LAsINC/0YDQvtC00L7Qu9C20LjRgtGMPw=='))
        if (!(MessageBox -EN 'RapidOS is not officially supported on Windows Home. Unstable behavior or errors may occur. Do you want to continue?' -RU $ru -Type Question -YesNo)) {
            exit 1
        }
    }
}

function Tweakers {
    Write-Host "Checking for third-party tweakers..."

    $tweakers = @{
        Windows10Debloater  = "$env:SystemDrive\Temp\Windows10Debloater"
        Win10BloatRemover   = "$env:TEMP\.net\Win10BloatRemover"
        "Bloatware Removal" = {gci "$env:SystemDrive\BRU\Bloatware-Removal*.log" -EA 0}
        "Ghost Toolbox"     = "$env:SystemRoot\System32\migwiz\dlmanifests\run.ghost.cmd"
        "Win 10 Tweaker"    = "HKCU:\SOFTWARE\Win 10 Tweaker"
        BoosterX            = @("$env:ProgramFiles\GameModeX\GameModeX.exe", "HKCU:\SOFTWARE\BoosterX")
        "Defender Control"  = "$env:APPDATA\Defender Control"
        "Defender Switch"   = "$env:ProgramData\DSW"
        "WinterOS Tweaker"  = {gci "$env:SystemRoot\WinterOS*" -EA 0}
        WinCry              = "$env:SystemRoot\TempCleaner.exe"
        WinClean            = "$env:ProgramFiles\WinClean Plus Apps"
        KirbyOS             = "$env:ProgramData\KirbyOS"
        PCNP                = "HKCU:\SOFTWARE\PCNP"
        Tron                = "$env:SystemDrive\logs\tron"
        Hone                = "$env:LOCALAPPDATA\Programs\Hone"
        AutoSettingsPS      = {Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows Defender\Exclusions\Paths" -EA 0 | % {$_ | Get-Member -MemberType NoteProperty | ? {$_.Name -like "*AutoSettingsPS*"}}}
        Flibustier          = {Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\.NETFramework\Performance" -EA 0 | Get-Member -MemberType NoteProperty | ? {$_.Name -like "*flibustier*"}}
        Winpilot            = {(Get-ItemProperty "HKCU:\SOFTWARE\Classes\Local Settings\Software\Microsoft\Windows\Shell\MuiCache" -EA 0).PSObject.Properties.Value -contains "Winpilot"}
        Bloatynosy          = {(Get-ItemProperty "HKCU:\SOFTWARE\Classes\Local Settings\Software\Microsoft\Windows\Shell\MuiCache" -EA 0).PSObject.Properties.Value -contains "BloatynosyNue"}
        "xd-AntiSpy"        = {(Get-ItemProperty "HKCU:\SOFTWARE\Classes\Local Settings\Software\Microsoft\Windows\Shell\MuiCache" -EA 0).PSObject.Properties.Value -contains "xd-AntiSpy"}
        "Modern Tweaker"    = {(Get-ItemProperty "HKCU:\SOFTWARE\Classes\Local Settings\Software\Microsoft\Windows\Shell\MuiCache" -EA 0).PSObject.Properties.Value -contains "Modern Tweaker"}
        winutil             = {Get-CimInstance -Namespace root/cimv2/power -ClassName Win32_PowerPlan -EA 0 | ? {$_.ElementName -like "*ChrisTitus*"}}
        ChlorideOS          = {Get-Volume -EA 0 | ? {$_.FileSystemLabel -eq "ChlorideOS"}}
        ZOICWARE            = {Test-Path "$env:SystemDrive\_FOLDERMUSTBEONCDRIVE" -EA 0}
    }

    $found = @()

    function OS([string]$text) {
        if ($text -cmatch '\b([A-Za-z][A-Za-z0-9]*OS)\b' -and $Matches[1] -notin 'BIOS', 'CMOS', 'DOS', 'MSDOS', 'OS') {return $Matches[1]}
    }

    $checks = @{
        registry = {
            $local = @()
            $paths = @(
                @{Path = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion"; Prop = "RegisteredOrganization"},
                @{Path = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation"; Prop = "Model"}
            )
            foreach ($item in $paths) {
                if (!(Test-Path $item.Path)) {continue}
                $val = (Get-ItemProperty $item.Path -EA 0).($item.Prop)
                $match = OS $val
                if ($match) {$local += $match}
            }
            return ($local | Select -Unique)
        }
        bcd = {
            $local = @()
            $out = bcdedit /enum ALL 2>$null
            if ($LASTEXITCODE -eq 0) {
                foreach ($line in $out) {
                    $parts = $line.Split([char[]]" `t", 2, [StringSplitOptions]::RemoveEmptyEntries)
                    if ($parts.Count -ne 2 -or $parts[0] -ne 'description') {continue}
                    $match = OS $parts[1].Trim()
                    if ($match) {$local += $match}
                }
                return ($local | Select -Unique)
            }
            return @()
        }
        power = {
            $local = @()
            $plans = Get-CimInstance -Namespace root/cimv2/power -ClassName Win32_PowerPlan -EA 0
            if ($plans) {
                foreach ($plan in $plans) {
                    $match = OS $plan.ElementName
                    if ($match) {$local += $match}
                }
                return ($local | Select -Unique)
            }
            return @()
        }
    }
    $ame = {
        $applied = gci 'HKLM:\SOFTWARE\AME\Playbooks\Applied' -EA 0
        foreach ($k in $applied) {
            $name = [string](Get-ItemProperty $k.PSPath -EA 0).Name
            if ($name.Trim()) {return $name}
        }
    }

    foreach ($name in $tweakers.Keys) {
        $check = $tweakers[$name]
        switch ($check.GetType().Name) {
            ScriptBlock {
                if (& $check) {$found += $name}
            }
            Object[] {
                foreach ($path in $check) {
                    if (Test-Path $path) {$found += $name; break}
                }
            }
            default {
                if (Test-Path $check) {$found += $name}
            }
        }
    }
    $detected = @()
    foreach ($key in $checks.Keys) {
        & $checks.$key | % {$detected += $_}
    }
    $amefound = & $ame
    if ($amefound -and ($found -notcontains $amefound)) {$found += $amefound}
    $unique = $detected | ? {$_ -and $_.Trim()} | Select -Unique
    foreach ($os in $unique) {
        if ($found -notcontains $os) {$found += $os}
    }
    
    $found = $found | ? {$_ -ne "RapidOS"} | Select -Unique
    if ($found.Count) {
        $found | % {Write-Host "Found: $_"}
        $list = $found -join ', '
        $ru = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('0J3QsNC50LTQtdC90Ysg0YHRgtC+0YDQvtC90L3QuNC1INGC0LLQuNC60LggKCRsaXN0KSwg0YDQtdC60L7QvNC10L3QtNGD0LXRgtGB0Y8g0YPRgdGC0LDQvdC+0LLQutCwINC90LAg0YfQuNGB0YLRg9GOINGB0LjRgdGC0LXQvNGDLCDQv9GA0L7QtNC+0LvQttC40YLRjD8=')).Replace('$list', $list)
        if (!(MessageBox -EN "Third-party tweaks detected ($list). We recommend installing RapidOS on a clean system. Do you want to continue?" -RU $ru -Type Question -YesNo)) {
            exit 1
        }
    }
}

# ==============================
# Repairs
# ==============================
function ComponentStore {
    $state = (Repair-WindowsImage -Online -CheckHealth).ImageHealthState
    switch ($state) {
        "Healthy" {Write-Host "Component Store is healthy."; return}
        "Repairable" {
            Write-Host "Component Store is repairable, attempting restore..."
            Repair-WindowsImage -Online -RestoreHealth
            $state = (Repair-WindowsImage -Online -CheckHealth).ImageHealthState
            if ($state -ne "Healthy") {Write-Host "Repair failed."}
        }
        "NonRepairable" {
            Write-Host "Component Store is broken."
            $ru = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('0KXRgNCw0L3QuNC70LjRidC1INC60L7QvNC/0L7QvdC10L3RgtC+0LIg0L3QtSDQv9C+0LTQu9C10LbQuNGCINCy0L7RgdGB0YLQsNC90L7QstC70LXQvdC40Y4sINGA0LXQutC+0LzQtdC90LTRg9C10YLRgdGPINC/0LXRgNC10YPRgdGC0LDQvdC+0LLQuNGC0YwgV2luZG93cywg0L/RgNC+0LTQvtC70LbQuNGC0Yw/'))
            if (!(MessageBox -EN 'The component store is non-repairable. We recommend reinstalling Windows and NOT continuing the setup. Do you want to continue?' -RU $ru -Type Error -YesNo)) {
                exit 1
            }
        }
    }
}

function ExternalBlocks {
    # ==============================
    # Remove 3rd-party firewall rules
    # ==============================
    Write-Host "Removing third-party firewall rules..."

    $rules = Get-NetFirewallRule -DisplayName "Block.MSFT*", "Blocker MicrosoftTelemetry*", "Blocker MicrosoftExtra*", "windowsSpyBlocker*" -EA 0
    if ($rules) {
        $rules | Remove-NetFirewallRule -EA 0
        Write-Host "Removed firewall rules blocking MS services"
    } else {
        Write-Host "No telemetry firewall rules found`n"
    }

    # ==============================
    # Clean 3rd-party hosts' entries
    # ==============================
    Write-Host "Removing third-party hosts..."

    $path = "$env:SystemRoot\System32\drivers\etc\hosts"
    $hosts = Get-Content $path -Force -EA 1
    if (!($hosts | ? {$_.TrimStart() -and !$_.TrimStart().StartsWith('#')})) {
        Write-Host "Hosts file is empty or has no active entries"
        return
    }

    $sources = @(
        "https://raw.githubusercontent.com/crazy-max/WindowsSpyBlocker/master/data/hosts/extra.txt",
        "https://raw.githubusercontent.com/crazy-max/WindowsSpyBlocker/master/data/hosts/extra_v6.txt",
        "https://raw.githubusercontent.com/crazy-max/WindowsSpyBlocker/master/data/hosts/spy.txt",
        "https://raw.githubusercontent.com/crazy-max/WindowsSpyBlocker/master/data/hosts/spy_v6.txt",
        "https://raw.githubusercontent.com/crazy-max/WindowsSpyBlocker/master/data/hosts/update.txt",
        "https://raw.githubusercontent.com/crazy-max/WindowsSpyBlocker/master/data/hosts/update_v6.txt",
        "https://raw.githubusercontent.com/schrebra/Windows.10.DNS.Block.List/main/hosts.txt"
    )
    $list = @()
    foreach ($src in $sources) {
        $data = (Invoke-WebRequest -Uri $src -UseBasicParsing -EA 0).Content
        if ($data) {$list += $data.Split([char[]]"`r`n", [StringSplitOptions]::RemoveEmptyEntries)}
    }
    if (!$list.Count) {
        Write-Host "Failed to download block lists"
        return
    }

    $map = @{}
    foreach ($line in $list) {
        $parts = $line.Split('#')[0].Trim().Split([char[]]" `t", [StringSplitOptions]::RemoveEmptyEntries)
        $net = [Net.IPAddress]::None
        if ($parts.Count -lt 2 -or ![Net.IPAddress]::TryParse($parts[0], [ref]$net)) {continue}
        if ($net.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetwork -and $parts[0] -cne $net.ToString()) {continue}
        for ($i = 1; $i -lt $parts.Count; $i++) {$map["$net $($parts[$i])"] = $true}
    }
    $clean = @()
    $found = $false
    foreach ($line in $hosts) {
        $entry = $line.Split('#', 2)
        $parts = $entry[0].Trim().Split([char[]]" `t", [StringSplitOptions]::RemoveEmptyEntries)
        $net = [Net.IPAddress]::None
        if ($parts.Count -lt 2 -or ![Net.IPAddress]::TryParse($parts[0], [ref]$net)) {$clean += $line; continue}
        if ($net.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetwork -and $parts[0] -cne $net.ToString()) {$clean += $line; continue}
    
        $arr = @()
        for ($i = 1; $i -lt $parts.Count; $i++) {
            if ($map.ContainsKey("$net $($parts[$i])")) {$found = $true}
            else {$arr += $parts[$i]}
        }
        if ($arr.Count -eq $parts.Count - 1) {$clean += $line; continue}
        $value = if ($arr.Count) {$parts[0] + ' ' + ($arr -join ' ')} else {''}
        if ($entry.Count -gt 1) {
            if ($value) {$value += ' '}
            $value += '#' + $entry[1]
        }
        if ($value) {$clean += $value}
    }

    if ($found) {
        $clean | Set-Content -Path $path -Encoding Default -Force -EA 1
        Write-Host "Cleaned third-party entries from hosts file"
    } else {
        Write-Host "No blocked entries found in hosts file"
    }
}

Export-ModuleMember -Function *