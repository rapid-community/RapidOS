# Exit codes:
#   0 = success (or already in target state / delayed restart staged)
#   1 = general failure
#   2 = invalid arguments
#   4 = busy (mutex timeout)
#   5 = Safe Mode / BCD setup failed
#   6 = Defender service / task / verification failed

param (
    [switch]$enable_av,
    [switch]$disable_av,
    [switch]$delayedrestart,
    [switch]$silent,
    [switch]$skipbackup,
    [switch]$forcebackup,
    [ValidateSet('Delayed', 'Standard', 'Removed', 'Enabled', 'Disabled')][string]$tray
)

$interactive = (!$enable_av -and !$disable_av -and !$tray) -and !$silent

if (($enable_av -and $disable_av) -or ($tray -and ($enable_av -or $disable_av))) {
    Write-Error 'Choose a single Defender or tray startup action.'
    exit 2
}

# === Prerequisite ===
& "$env:SystemRoot\RapidScripts\EnvSetup.ps1"

RunAsTI

if ($silent) {
    Add-Type @'
    using System;
    using System.Runtime.InteropServices;
    public static class Silent {
        [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
        [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    }
'@
    $hwnd = [Silent]::GetConsoleWindow()
    if ($hwnd -ne [IntPtr]::Zero) {[Silent]::ShowWindow($hwnd, 0) *>$null}
}

function Choice {
    param ([ValidateRange(0, 9)][int]$Max, [switch]$Back, [int[]]$Keys = @())

    $host.UI.RawUI.FlushInputBuffer()
    while ($true) {
        $key = $host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
        if ($key.ControlKeyState -band 0x0F) {continue}
        $value = $key.VirtualKeyCode
        if ($value -ge 0x61 -and $value -le 0x69) {$value -= 0x30}
        if ($Keys -contains $value) {return $value}
        if ($Back -and ($value -eq 0x51 -or $value -eq 0x1B)) {return 0x51}
        if ($value -ge 0x31 -and $value -lt 0x31 + $Max) {return $value}
    }
}

function DefenderStatus {
    param ([switch]$Preferences)

    if ($Preferences) {
        $value = (Get-ItemProperty 'HKLM:\SOFTWARE\RapidOS\Defender\Preferences' -Name 'Startup' -EA 0).Startup
        if ($null -eq $value) {$value = (Get-ItemProperty 'HKLM:\SOFTWARE\RapidOS\Defender' -Name 'Startup' -EA 0).Startup}
        if ($null -eq $value) {
            $item = Get-ItemProperty 'HKLM:\SOFTWARE\RapidOS\Settings\WindowsSecurity' -EA 0
            $value = $item.Startup
            if ($null -eq $value) {$value = $item.TrayStartup}
        }
        switch ($value) {
            0 {return 'Standard'}
            2 {return 'Removed'}
            default {return 'Delayed'}
        }
    }

    $val = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\WinDefend' -Name 'Start' -EA 0).Start
    $cab = Get-WindowsPackage -Online -EA 0 | ? {$_.PackageName -like '*AntiBlocker*' -or $_.PackageName -like '*Defender*'}
    $rpc = $true
    try {Get-MpComputerStatus -EA 1 >$null} catch {$rpc = $false}

    if ($cab -or $val -eq 4) {$global:status = 'disabled'}
    elseif ($val -lt 4 -and !$rpc -and !$global:safemode) {$global:status = 'corrupted'}
    else {$global:status = 'enabled'}
}

function Startup {
    param ([ValidateSet('Delayed', 'Standard', 'Removed', 'Disabled', 'Enabled', 'Preserve')][string]$Setting)

    $handle = [Threading.Mutex]::new($false, 'Global\Startup')
    $owned = $false
    try {
        try {$owned = $handle.WaitOne(30000)} catch [Threading.AbandonedMutexException] {$owned = $true}
        if (!$owned) {throw [TimeoutException]::new('Another Windows Security startup change is still running. Try again.')}

        $reg = 'HKLM:\SOFTWARE\RapidOS\Defender'
        if ($setting -eq 'Preserve') {
            Edit-Registry -Path ($reg + '\Preferences') -Name 'Startup' -Type DWord -Value ([array]::IndexOf(@('Standard', 'Delayed', 'Removed'), (DefenderStatus -Preferences))) -EA 1
            return 0
        }
        $enabled = $setting -eq 'Enabled'
        $disabled = $setting -eq 'Disabled'
        if ($enabled) {$setting = DefenderStatus -Preferences}
        if ($setting -eq 'Delayed') {
            $act = New-ScheduledTaskAction -Execute ($env:SystemRoot + '\System32\SecurityHealthSystray.exe')
            $trig = New-CimInstance -CimClass (Get-CimClass MSFT_TaskLogonTrigger Root/Microsoft/Windows/TaskScheduler -EA 1) -ClientOnly -Property @{Enabled = $true; Delay = 'PT15S'}
            if ($enabled) {$trig = @($trig, (New-ScheduledTaskTrigger -Once -At (Get-Date).AddSeconds(15)))}
            $prin = New-ScheduledTaskPrincipal -GroupId 'S-1-5-32-545'
            $set = New-ScheduledTaskSettingsSet -MultipleInstances Parallel -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
            Register-ScheduledTask -TaskName 'SecurityHealthSystray' -TaskPath '\' -Action $act -Trigger $trig -Principal $prin -Settings $set -Description 'Starts the Windows Security notification icon 15 seconds after sign-in.' -Force -EA 1 >$null
        }

        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' -Name 'SecurityHealth' -Remove -EA 0
        foreach ($item in (gci Registry::HKU -EA 0)) {
            if ($item.PSChildName.EndsWith('_Classes')) {continue}
            Edit-Registry -Path ('HKU\' + $item.PSChildName + '\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run') -Name 'SecurityHealth' -Remove -EA 0
        }

        if ($setting -ne 'Delayed') {
            $task = Get-ScheduledTask -TaskPath '\' -EA 0 | ? {$_.TaskName -eq 'SecurityHealthSystray'}
            if ($task) {$task | Unregister-ScheduledTask -Confirm:$false -EA 1}
        }
        switch ($setting) {
            'Standard' {
                Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' -Name 'SecurityHealth' -Type ExpandString -Value '%windir%\system32\SecurityHealthSystray.exe' -EA 1
            }
            default {
                Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' -Name 'SecurityHealth' -Remove -EA 1
            }
        }
        $value = if ($disabled) {DefenderStatus -Preferences} else {$setting}
        Edit-Registry -Path ($reg + '\Preferences') -Name 'Startup' -Type DWord -Value ([array]::IndexOf(@('Standard', 'Delayed', 'Removed'), $value)) -EA 1
        if (($enabled -or $disabled) -and (Get-ItemProperty $reg -Name 'Executed' -EA 0).Executed) {
            foreach ($value in ((Get-Item $reg -EA 0).GetValueNames() | ? {$_ -ne 'CurrentLogDir'})) {Edit-Registry -Path $reg -Name $value -Remove -EA 0}
        }
    } finally {
        if ($owned) {$handle.ReleaseMutex()}
        $handle.Dispose()
    }
    switch ($setting) {
        'Delayed' {Write-Host "`n15 seconds after sign-in. Protection settings stay the same."}
        'Standard' {Write-Host "`nStandard Windows startup at sign-in. Protection settings stay the same."}
        'Removed' {Write-Host "`nNo automatic icon startup. Protection settings stay the same."}
    }
    return 0
}

if ($tray) {
    try {[Environment]::Exit((Startup $tray))}
    catch [TimeoutException] {Write-Error $_.Exception.Message; [Environment]::Exit(4)}
    catch {Write-Error $_.Exception.Message; [Environment]::Exit(6)}
}

$global:safemode = Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\SafeBoot\Option'
if (!$silent -and !$global:safemode) {
    Add-Type @'
    using System;
    using System.Runtime.InteropServices;
    public static class ConsoleManager {
        [DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int nStdHandle);
        [DllImport("kernel32.dll")] public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);
        [DllImport("kernel32.dll")] public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);
        public static void QuickEditOFF() {IntPtr h = GetStdHandle(-10); uint m; if (GetConsoleMode(h, out m)) SetConsoleMode(h, (m | 0x80U) & ~0x40U);}
        public static void QuickEditON() {IntPtr h = GetStdHandle(-10); uint m; if (GetConsoleMode(h, out m)) SetConsoleMode(h, (m | 0x40U) & ~0x80U);}
    }
'@
    function QuickEditOFF {[ConsoleManager]::QuickEditOFF()}
    function QuickEditON {[ConsoleManager]::QuickEditON()}
} else {function QuickEditOFF {}; function QuickEditON {}}

function AdjustDesign {
    Add-Type @'
    using System;
    using System.Runtime.InteropServices;
    public static class ConsoleDesign {
        [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
        [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr hWnd, int X, int Y, int nWidth, int nHeight, bool bRepaint);
        [DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int nStdHandle);
        [DllImport("kernel32.dll")] public static extern bool SetCurrentConsoleFontEx(IntPtr hConsoleOutput, bool bMaximumWindow, ref CONSOLE_FONT_INFO_EX lpConsoleCurrentFontEx);
        [DllImport("user32.dll", CharSet=CharSet.Auto, SetLastError=true)] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

        [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
        public struct CONSOLE_FONT_INFO_EX {
            public uint cbSize; public uint nFont; public COORD dwFontSize; public int FontFamily; public int FontWeight;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string FaceName;
        }
        [StructLayout(LayoutKind.Sequential)] public struct COORD {public short X; public short Y;}
        [StructLayout(LayoutKind.Sequential)] public struct RECT {public int Left; public int Top; public int Right; public int Bottom;}

        public const int STD_OUTPUT_HANDLE = -11;
        public static void ResizeWindow(int w, int h) {MoveWindow(GetConsoleWindow(), 0, 0, w, h, true);}
        public static void SetConsoleFont(string name, short size) {
            CONSOLE_FONT_INFO_EX info = new CONSOLE_FONT_INFO_EX();
            info.cbSize = (uint)Marshal.SizeOf(typeof(CONSOLE_FONT_INFO_EX));
            info.FaceName = name; info.dwFontSize = new COORD {X = size, Y = size}; info.FontFamily = 54; info.FontWeight = 400;
            SetCurrentConsoleFontEx(GetStdHandle(STD_OUTPUT_HANDLE), false, ref info);
        }
    }
'@ *>$null
    Add-Type -AssemblyName System.Windows.Forms
    $host.PrivateData.WarningBackgroundColor = "Black"
    $host.PrivateData.ErrorBackgroundColor = "Black"
    $host.PrivateData.VerboseBackgroundColor = "Black"
    $host.PrivateData.DebugBackgroundColor = "Black"
    $host.UI.RawUI.BackgroundColor = [ConsoleColor]::Black
    $host.UI.RawUI.ForegroundColor = [ConsoleColor]::White

    QuickEditOFF
    [ConsoleDesign]::ResizeWindow(850, 550)
    [ConsoleDesign]::SetConsoleFont("Consolas", 16)
    $hwnd = [ConsoleDesign]::GetConsoleWindow()
    $rect = [ConsoleDesign+RECT]::new()
    [ConsoleDesign]::GetWindowRect($hwnd, [ref]$rect) *>$null

    $sw = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Width
    $sh = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Height
    $ww = $rect.Right - $rect.Left
    $wh = $rect.Bottom - $rect.Top
    $newX = [Math]::Max(0, [Math]::Round(($sw - $ww) / 2))
    $newY = [Math]::Max(0, [Math]::Round(($sh - $wh) / 2))
    [ConsoleDesign]::MoveWindow($hwnd, $newX, $newY, $ww, $wh, $true) *>$null
}

function Write-Block {
    param (
        [int]$Indent = 0,
        [string]$Content = '',
        [string]$Title = '',
        [string]$Description = '',
        [int]$TitleWidth = 24,
        [string]$LeftBracket = '[',
        [string]$RightBracket = ']',
        [string]$Separator = ' | ',
        [string]$BracketColor = 'Green',
        [string]$ContentColor = 'White',
        [string]$TextColor = 'White',
        [switch]$Prompt
    )
    if (!$Content -and !$Prompt) {return}
    if ($Prompt) {
        if (!$Content) {$Content = '?'}
        if (!$PSBoundParameters.ContainsKey('BracketColor')) {$BracketColor = 'Yellow'}
        if (!$PSBoundParameters.ContainsKey('TextColor')) {$TextColor = $BracketColor}
        if (!$PSBoundParameters.ContainsKey('Indent')) {$Indent = 2}
        Write-Host
    }

    $spaces = ' ' * $Indent
    $line = if ($Description) {"{0,-$TitleWidth}" -f $Title + $Separator + $Description} else {$Title}
    $plain = "$spaces$LeftBracket$Content$RightBracket $line"

    $bg = try {$host.UI.RawUI.BackgroundColor} catch {[ConsoleColor]::Black}
    if ([int]$bg -lt 0) {$bg = [ConsoleColor]::Black}

    if (![Console]::IsOutputRedirected -and !$script:logging) {
        $host.UI.Write([ConsoleColor]$TextColor, $bg, $spaces)
        $host.UI.Write([ConsoleColor]$BracketColor, $bg, $LeftBracket)
        $host.UI.Write([ConsoleColor]$ContentColor, $bg, $Content)
        $host.UI.Write([ConsoleColor]$BracketColor, $bg, $RightBracket)
        $host.UI.WriteLine([ConsoleColor]$TextColor, $bg, " $line")
    } else {
        $color = if ($ContentColor -ne 'White') {$ContentColor} else {$TextColor}
        Write-Host $plain -F $color
    }
    if (!$Prompt) {return}

    if (![Console]::IsOutputRedirected) {
        $host.UI.Write([ConsoleColor]::DarkGray, $bg, "$spaces    Press ")
        $host.UI.Write([ConsoleColor]::Green, $bg, '[Y]')
        $host.UI.Write([ConsoleColor]::DarkGray, $bg, '/')
        $host.UI.Write([ConsoleColor]::Red, $bg, '[N]')
        $host.UI.Write([ConsoleColor]::DarkGray, $bg, ': ')
    } else {
        Write-Host "$spaces    Press [Y]/[N]: " -F DarkGray -NoNewline
    }
    $host.UI.RawUI.FlushInputBuffer()
    while ($true) {
        $k = $host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
        if ($k.VirtualKeyCode -eq 0x59) {Write-Host 'Yes' -F Green; Write-Host ''; return $true}
        if ($k.VirtualKeyCode -eq 0x4E) {Write-Host 'No' -F Red; Write-Host ''; return $false}
    }
}

function Init-Log {
    $reg = 'HKLM:\SOFTWARE\RapidOS\Defender'
    $dir = (Get-ItemProperty $reg -Name 'CurrentLogDir' -EA 0).CurrentLogDir
    if (!$dir -or !(Test-Path $dir)) {
        $dir = "$env:SystemRoot\RapidScripts\DefenderSwitcher\$(Get-Date -Format 'yyyy-MM-dd_HH-mm-ss')"
        mkdir $dir -Force *>$null
        Edit-Registry -Path $reg -Name 'CurrentLogDir' -Value $dir
    }
    Start-Transcript -Path "$dir\DefenderSwitcher.log" -Append -Force *>$null
    $script:logging = $true
}

function MainMenu {
    while ($true) {
        cls
        DefenderStatus
        Write-Host "`n`n`n`n"
        Write-Host '         ______________________________________________________________' -F DarkGray
        Write-Host
        Write-Host '                               Defender Switcher'
        Write-Host
        Write-Host "                                Current Status:" -F Yellow
if($status -eq "enabled"){
        Write-Host "                          Windows Defender is ENABLED" -F Green}
elseif($status -eq "corrupted"){
        Write-Host "                         Windows Defender is CORRUPTED" -F Yellow}
else{   Write-Host "                          Windows Defender's DISABLED" -F Red}
        Write-Host '               __________________________________________________' -F DarkGray
        Write-Host
        Write-Block -Content '1' -Title 'Enable Defender' -Description 'Restore protection' -Indent 15
        Write-Block -Content '2' -Title 'Disable Defender' -Description 'Turn off protection' -Indent 15
        Write-Host
        Write-Block -Content '3' -Title 'Notification icon' -Description 'Choose startup timing' -Indent 15
        Write-Block -Content '4' -Title 'Information' -Description 'Credits and links' -Indent 15
        Write-Block -Content '5' -Title 'Exit' -Description 'Close program' -Indent 15
        Write-Host
        Write-Host '               __________________________________________________' -F DarkGray
        Write-Host
        Write-Host '              Choose a menu option using your keyboard [1,2,3,4,5] :' -F Green
        Write-Host
        Write-Host '         ______________________________________________________________' -F DarkGray

        QuickEditOFF
        switch (Choice 5) {
            0x31 {EnableDefender}
            0x32 {DisableDefender}
            0x33 {Settings}
            0x34 {ShowInformation}
            0x35 {return}
        }
    }
}

function Settings {
    while ($true) {
        cls
        $value = DefenderStatus -Preferences
        Write-Host "`n`n`n"
        Write-Host '         ______________________________________________________________' -F DarkGray
        Write-Host
        Write-Host '                               Defender Switcher'
        Write-Host
        Write-Host '               Windows Security notification icon' -F Yellow
        Write-Host
        Write-Host "               Saved method: $value"
        Write-Host
        Write-Host '               Delayed startup gives its services time to initialize.' -F DarkGray
        Write-Host '               Your antivirus protection settings stay the same.' -F DarkGray
        Write-Host
        Write-Block -Content '1' -Title 'Start after 15 seconds' -Description 'RapidOS default' -Indent 15
        Write-Block -Content '2' -Title 'Start at sign-in' -Description 'Windows default' -Indent 15
        Write-Block -Content '3' -Title 'Remove icon startup' -Description 'No automatic launch' -Indent 15
        Write-Host
        Write-Block -Content 'b' -Title 'But why?' -Indent 15
        Write-Block -Content 'q' -Title 'Back to the main menu' -Indent 15
        Write-Host
        Write-Host '               __________________________________________________' -F DarkGray
        Write-Host
        Write-Host '               Choose an option [1,2,3,b,q]. Esc also goes back.' -F Green
        Write-Host
        Write-Host '         ______________________________________________________________' -F DarkGray

        QuickEditOFF
        $option = Choice 3 -Back -Keys 0x42
        if ($option -eq 0x51) {return}
        if ($option -eq 0x42) {
            cls
            Write-Host "`n`n`n"
            Write-Host '         ______________________________________________________________' -F DarkGray
            Write-Host
            Write-Host '                               Defender Switcher'
            Write-Host
            Write-Host '           But why?' -F Yellow
            Write-Host
            Write-Host '           The icon and protection services start separately.'
            Write-Host "           With RapidOS's faster startup, the icon can open before"
            Write-Host '           the services finish initializing and show temporary warnings.'
            Write-Host
            Write-Host '           RapidOS starts the icon 15 seconds after sign-in.'
            Write-Host '           This gives its services time to start.'
            Write-Host
            Write-Host '           This changes when the icon appears.'
            Write-Host '           Your antivirus protection settings stay the same.'
            Write-Host
            Write-Host '           Choose Start at sign-in to use the standard Windows method.' -F DarkGray
            Write-Host
            Write-Host '               __________________________________________________' -F DarkGray
            Write-Host
            Write-Block -Content 'q' -Title 'Back to icon settings' -Indent 15
            Write-Host '               Press Q or Esc to go back.' -F Green
            Write-Host
            Write-Host '         ______________________________________________________________' -F DarkGray
            Choice 0 -Back >$null
            continue
        }
        $setting = switch ($option) {0x31 {'Delayed'} 0x32 {'Standard'} 0x33 {'Removed'}}
        try {Startup $setting} catch {Write-Block -Content 'ERROR' -Title $_.Exception.Message -ContentColor Red}
        pause
    }
}

function ShowInformation {
    cls
    Write-Host "`n`n"
    Write-Host '         ______________________________________________________________' -F DarkGray
    Write-Host
    Write-Host '                               Defender Switcher'
    Write-Host
    Write-Host '               Credits' -F Yellow
    Write-Host
    Write-Block -Content '1' -Title 'Achilles Script' -Description 'Defender tools' -Indent 15
    Write-Block -Content '2' -Title "AveYo's launcher" -Description 'TI elevation' -Indent 15
    Write-Block -Content '3' -Title 'MAS project' -Description 'Console layout' -Indent 15
    Write-Host
    Write-Host '               __________________________________________________' -F DarkGray
    Write-Host
    Write-Host '               Project links' -F Yellow
    Write-Host
    Write-Block -Content '4' -Title 'Defender Switcher' -Description 'Wistful memory' -Indent 15
    Write-Block -Content '5' -Title 'RapidOS discord' -Description 'Community' -Indent 15
    Write-Block -Content '6' -Title 'RapidOS website' -Description 'Guides and downloads' -Indent 15
    Write-Host
    Write-Host '               __________________________________________________' -F DarkGray
    Write-Host
    Write-Block -Content 'q' -Title 'Back to the main menu' -Indent 15
    Write-Host
    Write-Host '               Choose an option [1,2,3,4,5,6,q]. Esc also goes back.' -F Green
    Write-Host
    Write-Host '         ______________________________________________________________' -F DarkGray

    while ($true) {
        switch (Choice 6 -Back) {
            0x31 {Start-Process 'https://github.com/lz57005/AchillesScript'}
            0x32 {Start-Process 'https://github.com/AveYo/LeanAndMean'}
            0x33 {Start-Process 'https://github.com/massgravel/Microsoft-Activation-Scripts'}
            0x34 {Start-Process 'https://github.com/instead1337/Defender-Switcher'}
            0x35 {Start-Process 'https://discord.rapid-community.ru'}
            0x36 {Start-Process 'https://rapid-community.ru'}
            0x51 {return}
        }
    }
}

function EnableDefender {
    cls
    DefenderStatus
    switch ($status) {
        "enabled" {
            Write-Block -Content "INFO" -Title "Defender is already enabled."
        }
        default {
            QuickEditON
            Safeboot -Enable $true
        }
    }
    if ($interactive) {
        pause
        return
    } else {
        [Environment]::Exit(0)
    }
}

function DisableDefender {
    cls
    DefenderStatus
    switch ($status) {
        "disabled" {
            Write-Block -Content "INFO" -Title "Defender is already disabled."
        }
        default {
            QuickEditON
            Safeboot -Enable $false
        }
    }
    if ($interactive) {
        pause
        return
    } else {
        [Environment]::Exit(0)
    }
}

function Safeboot {
    param (
        [Parameter(Mandatory=$true)]
        [bool]$Enable
    )

    if ($Enable) {
        $av_param = "-enable_av"
        $verb_ing = "Enabling"
        $verb_ed = "enabled"
        $verb_base = "enable"
    } else {
        $av_param = "-disable_av"
        $verb_ing = "Disabling"
        $verb_ed = "disabled"
        $verb_base = "disable"
    }

    try {[void](Startup 'Preserve')} catch {Write-Warning $_.Exception.Message}

    $reg = 'HKLM:\SOFTWARE\RapidOS\Defender'
    $work = "$env:SystemRoot\RapidScripts\DefenderSwitcher"

    if (!$global:safemode) {
        if (Test-Path $reg) {
            $entry = (Get-ItemProperty -Path $reg -Name "SafeBootGuid" -EA 0).SafeBootGuid
            if ($entry) {
                bcdedit /enum $entry *>$null
                if ($LASTEXITCODE -eq 0) {
                    Write-Block -Content "INFO" -Title "$verb_ing Microsoft Defender will take effect after restart."
                    Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\WindowsUpdate\CommitStatus' -Name 'NoCommit' -Type DWord -Value 1
                    if ($interactive) {
                        if (Write-Block -Prompt -Title 'Restart system now?') {shutdown /r /f /t 0} else {return}
                    } elseif (!$delayedrestart) {shutdown /r /f /t 0}
                    [Environment]::Exit(0)
                }
            }

            $config = Get-ItemProperty -Path $reg -EA 0
            if ($config.SvcName) {
                Edit-Registry -Path "HKLM\SYSTEM\CurrentControlSet\Control\SafeBoot\Minimal\$($config.SvcName)" -Remove
                sc.exe delete $config.SvcName *>$null
                del "$work\$($config.SvcName).exe" -Force *>$null
            }
            foreach ($value in (Get-Item $reg).GetValueNames()) {Edit-Registry -Path $reg -Name $value -Remove}
        }
    }

    Init-Log

    if (!$global:safemode) {
        Write-Block -Content "INFO" -Title "Preparing..."

        # === Configuration ===
        mkdir -Force -Path $work *>$null
        $backup = "$work\backup.json"
        if ($Enable) {
            $apply = 0
            if (Test-Path $backup) {
                $valid = Test-Path "$backup.valid"
                $time = (Get-Item $backup).LastWriteTime.ToString('yyyy-MM-dd HH:mm')

                if ($forcebackup) {
                    $apply = 1
                } elseif (!$skipbackup -and $interactive) {
                    $color = if ($valid) {'Green'} else {'Yellow'}
                    $tail = if ($valid) {''} else {' (saved during broken state)'}
                    $apply = [int](Write-Block -Prompt -Title "Apply Defender backup from ${time}${tail}?" -BracketColor $color)
                } elseif (!$skipbackup) {
                    $apply = [int]$valid
                    if (!$valid) {Write-Block -Content 'WARNING' -Title "Won't apply backup, it was saved during a broken state." -ContentColor 'Yellow'}
                }
            }
            Edit-Registry -Path $reg -Name 'ApplyBackup' -Type DWord -Value $apply
        } else {
            DefenderStatus
            $valid = $status -eq 'enabled'
            $found = Test-Path $backup
            $write = $false

            if (!$skipbackup) {
                if (!$found -and ($valid -or $forcebackup)) {
                    $write = $true
                } elseif (!$found) {
                    Write-Block -Content 'WARNING' -Title "Defender is $status, no backup made." -ContentColor 'Yellow'
                } elseif ($forcebackup -and !$valid -and (Test-Path "$backup.valid")) {
                    if ($interactive) {
                        Write-Block -Content 'WARNING' -Title "You already have a saved backup of a working Defender. Overwriting it now will replace it with the current $status state and you'll lose the clean restore point." -ContentColor 'Yellow'
                        $write = Write-Block -Prompt -Title 'Overwrite anyway?'
                    } else {
                        Write-Block -Content 'WARNING' -Title "Kept old backup, current Defender is $status." -ContentColor 'Yellow'
                    }
                } elseif ($forcebackup) {
                    $write = $true
                }
            }

            if ($write) {
                del $backup, "$backup.valid" -EA 0
                $paths = @(
                    'HKLM\SYSTEM\CurrentControlSet\Control\Ubpm'
                    'HKLM\SYSTEM\CurrentControlSet\Control\WMI\Autologger\DefenderApiLogger'
                    'HKLM\SYSTEM\CurrentControlSet\Control\WMI\Autologger\DefenderAuditLogger'
                    'HKLM\SYSTEM\CurrentControlSet\Services\KslD'
                    'HKLM\SYSTEM\CurrentControlSet\Services\MDCoreSvc'
                    'HKLM\SYSTEM\CurrentControlSet\Services\MsSecCore'
                    'HKLM\SYSTEM\CurrentControlSet\Services\MsSecFlt'
                    'HKLM\SYSTEM\CurrentControlSet\Services\MsSecWfp'
                    'HKLM\SYSTEM\CurrentControlSet\Services\SecurityHealthService'
                    'HKLM\SYSTEM\CurrentControlSet\Services\Sense'
                    'HKLM\SYSTEM\CurrentControlSet\Services\SgrmAgent'
                    'HKLM\SYSTEM\CurrentControlSet\Services\SgrmBroker'
                    'HKLM\SYSTEM\CurrentControlSet\Services\WdBoot'
                    'HKLM\SYSTEM\CurrentControlSet\Services\WdDevFlt'
                    'HKLM\SYSTEM\CurrentControlSet\Services\WdFilter'
                    'HKLM\SYSTEM\CurrentControlSet\Services\WdNisDrv'
                    'HKLM\SYSTEM\CurrentControlSet\Services\WdNisSvc'
                    'HKLM\SYSTEM\CurrentControlSet\Services\webthreatdefsvc'
                    'HKLM\SYSTEM\CurrentControlSet\Services\webthreatdefusersvc'
                    'HKLM\SYSTEM\CurrentControlSet\Services\WinDefend'
                    'HKLM\SYSTEM\CurrentControlSet\Services\wscsvc'
                    'HKLM\SYSTEM\CurrentControlSet\Services\wtd'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppHost'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Audit'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Attachments'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Associations'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WTDS'
                    'HKLM\SOFTWARE\Policies\Microsoft\Edge'
                    'HKLM\SOFTWARE\Policies\Microsoft\MicrosoftEdge\PhishingFilter'
                    'HKLM\SOFTWARE\Policies\Microsoft\MRT'
                    'HKLM\SOFTWARE\Policies\Microsoft\Windows\System'
                    'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender Security Center'
                    'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender'
                    'HKLM\SOFTWARE\Microsoft\RemovalTools\MpGears'
                    'HKLM\SYSTEM\CurrentControlSet\Policies\EarlyLaunch'
                    'HKLM\SOFTWARE\Microsoft\Windows Defender'
                    'HKLM\SOFTWARE\Microsoft\Security Center'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-Security-Adminless\Operational'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-Security-Audit-Configuration-Client\Operational'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-Security-EnterpriseData-FileRevocationManager\Operational'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-Security-LessPrivilegedAppContainer\Operational'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-Security-Netlogon\Operational'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-Security-SPP-UX-GenuineCenter-Logging\Operational'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-Security-SPP-UX-Notifications\ActionCenter'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-Security-UserConsentVerifier\Audit'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-SecurityMitigationsBroker\Operational'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-SENSE\Operational'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-SenseIR\Operational'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-WDAG-PolicyEvaluator-CSP\Operational'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-WDAG-PolicyEvaluator-GP\Operational'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-Windows Defender\Operational'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-Windows Defender\WHC'
                    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-Windows Firewall With Advanced Security\ConnectionSecurity'
                )
                Export-RegState -Path $paths -JsonPath $backup
                if ($valid) {New-Item "$backup.valid" -Force *>$null}
            }
        }

        $random = (New-Guid).ToString('N').Substring(0, 16)
        $exe = "$work\$random.exe"
        $obj = "Global\$random"

        Edit-Registry -Path $reg -Name "SyncMutex" -Value $obj
        Edit-Registry -Path $reg -Name "SvcName" -Value $random

        $timeout = ''; $displaybootmenu = ''
        foreach ($line in (bcdedit /enum '{bootmgr}' 2>$null)) {
            $parts = $line.Split([char[]]" `t", 2, [StringSplitOptions]::RemoveEmptyEntries)
            if ($parts.Count -ne 2) {continue}
            if ($parts[0] -eq 'timeout' -and !$timeout) {$timeout = $parts[1].Trim()}
            elseif ($parts[0] -eq 'displaybootmenu' -and !$displaybootmenu) {$displaybootmenu = $parts[1].Trim()}
        }

        $defaultguid = ''
        foreach ($line in (bcdedit /v 2>$null)) {
            $parts = $line.Split([char[]]" `t", 2, [StringSplitOptions]::RemoveEmptyEntries)
            if ($parts.Count -ne 2 -or $parts[0] -ne 'default') {continue}
            $guid = [Guid]::Empty
            if ([Guid]::TryParse($parts[1].Trim(), [ref]$guid)) {$defaultguid = '{' + $guid + '}'; break}
        }

        if (!$timeout) {$timeout = 30}
        if (!$displaybootmenu) {$displaybootmenu = 'DELETE'}
        Edit-Registry -Path $reg -Name "Timeout" -Type DWord -Value $timeout
        Edit-Registry -Path $reg -Name "DisplayBootMenu" -Value $displaybootmenu
        if ($defaultguid) {Edit-Registry -Path $reg -Name "DefaultGuid" -Value $defaultguid}

        $guid = ''
        $copy = cmd /c 'bcdedit /copy {current} /d "Safe Mode"' 2>$null | ? {$_ -like '*{????????-????-????-????-????????????}*'} | Select -First 1
        if (!$copy) {$copy = cmd /c 'bcdedit /copy {default} /d "Safe Mode"' 2>$null | ? {$_ -like '*{????????-????-????-????-????????????}*'} | Select -First 1}
        if ($copy) {
            $guid = '{' + $copy.Split('{')[-1].Split('}')[0] + '}'
            $parsed = [Guid]::Empty
            if (![Guid]::TryParse($guid, [ref]$parsed)) {$guid = ''}
        }
        if (!$guid) {
            Write-Block -Content "ERROR" -Title "Safe boot configuration failed." -ContentColor "Red"
            if ($interactive) {return} else {[Environment]::Exit(5)}
        }
        Edit-Registry -Path $reg -Name "SafeBootGuid" -Value $guid

        # === BCD setup ===
        bcdedit /set $guid safeboot minimal 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) {bcdedit /set safeboot minimal 2>&1 | Out-Null}
        if ($LASTEXITCODE -ne 0) {
            Write-Block -Content "ERROR" -Title "Failed to enable safe boot." -ContentColor "Red"
            if ($interactive) {return} else {[Environment]::Exit(5)}
        }

        bcdedit /set $guid device partition=$env:SystemDrive 2>&1 | Out-Null
        bcdedit /set $guid osdevice partition=$env:SystemDrive 2>&1 | Out-Null

        bcdedit /set "{bootmgr}" bootstatuspolicy IgnoreAllFailures 2>&1 | Out-Null
        bcdedit /set $guid bootstatuspolicy IgnoreAllFailures 2>&1 | Out-Null
        bcdedit /set $guid bootmenupolicy Legacy 2>&1 | Out-Null
        bcdedit /set $guid quietboot Yes 2>&1 | Out-Null
        bcdedit /set $guid bootux Disabled 2>&1 | Out-Null

        bcdedit /bootsequence $guid 2>&1 | Out-Null
        bcdedit /timeout 0 2>&1 | Out-Null

        # === Scripts & Service ===
        $script = $PSCommandPath
        $ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
        $arg = "-EP Bypass -File `"$script`" $av_param"
        $cmd = "`"$ps`" $arg"
        $literal = $arg.Replace('"', '""')

        $code = @'
using System; using System.Runtime.InteropServices; using System.ServiceProcess; using System.Threading; using Microsoft.Win32;
namespace Checker {
public sealed class Service : ServiceBase {
    const string Root = @"HKEY_LOCAL_MACHINE\SOFTWARE\RapidOS\Defender";
    const int PollMs = 500, ProbeMs = 500;
    static readonly TimeSpan AppearTimeout = TimeSpan.FromMinutes(2), TotalTimeout = TimeSpan.FromMinutes(15), RelaunchDelay = TimeSpan.FromSeconds(10);
    public Service() {ServiceName = "{{svc}}"; AutoLog = true;}
    public static void Main() {ServiceBase.Run(new Service());}
    protected override void OnStart(string[] args) {new Thread(RunCheck) {IsBackground = true}.Start();}
    void RunCheck() {
        if (Registry.GetValue(@"HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\SafeBoot\Option", "OptionValue", null) == null) {Stop(); return;}
        string mtx = (string)Registry.GetValue(Root, "SyncMutex", ""), cmd = @"{{cmd}}";
        if (string.IsNullOrEmpty(mtx) || string.IsNullOrEmpty(cmd)) {Stop(); return;}
        DateTime appearBy = DateTime.UtcNow + AppearTimeout, stopBy = DateTime.UtcNow + TotalTimeout, nextLaunch = DateTime.MinValue, now; Mutex h;
        while ((now = DateTime.UtcNow) < stopBy) {
            if (Done()) {Stop(); return;}
            try {if (Mutex.TryOpenExisting(mtx, out h)) using (h) {
                    bool owned = false; try {
                        try {owned = h.WaitOne(ProbeMs);} catch (AbandonedMutexException) {owned = true;}
                        if (owned && now >= nextLaunch && !Done()) {Launch(cmd); nextLaunch = now + RelaunchDelay;}
                    } finally {if (owned) try {h.ReleaseMutex();} catch {}}
                }
                else if (now >= appearBy && now >= nextLaunch) {Launch(cmd); nextLaunch = now + RelaunchDelay;}
            } catch {} Thread.Sleep(PollMs);
        } Stop();
    }
    static bool Done() {return Registry.GetValue(Root, "Executed", null) != null;}
    static void Launch(string cmd) {ShellExecuteW(IntPtr.Zero, "open", Environment.ExpandEnvironmentVariables(@"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"), cmd, null, 0);}
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern IntPtr ShellExecuteW(IntPtr hwnd, string op, string file, string param, string dir, int show);
}}
'@
        $code = $code.Replace('{{svc}}', $random).Replace('{{cmd}}', $literal)
        try {
            Add-Type $code -OutputAssembly $exe -ReferencedAssemblies 'System', 'System.ServiceProcess' -EA 1
            sc.exe delete $random 2>&1 | Out-Null
            sc.exe create $random type= own start= auto error= ignore obj= "LocalSystem" binPath= "$exe" 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) {throw [ComponentModel.Win32Exception]::new($LASTEXITCODE)}
            reg add "HKLM\SYSTEM\CurrentControlSet\Control\SafeBoot\Minimal\$random" /ve /t REG_SZ /d "Service" /f 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) {throw 'Safe boot service registration failed.'}
        } catch {
            Write-Block -Content "ERROR" -Title $_.Exception.Message -ContentColor "Red"

            Edit-Registry -Path "HKLM\SYSTEM\CurrentControlSet\Control\SafeBoot\Minimal\$random" -Remove
            sc.exe delete $random 2>&1 | Out-Null
            del $exe -Force *>$null
            if ($displaybootmenu -eq "DELETE") {bcdedit /deletevalue "{bootmgr}" displaybootmenu 2>&1 | Out-Null} else {bcdedit /set "{bootmgr}" displaybootmenu $displaybootmenu 2>&1 | Out-Null}
            bcdedit /timeout $timeout 2>&1 | Out-Null
            bcdedit /default $defaultguid 2>&1 | Out-Null
            bcdedit /delete $guid /f 2>&1 | Out-Null

            foreach ($value in (Get-Item $reg).GetValueNames()) {Edit-Registry -Path $reg -Name $value -Remove}

            if ($interactive) {return} else {[Environment]::Exit(5)}
        }

        Edit-Registry -Path "HKLM\SYSTEM\Setup" -Name "SetupType" -Type DWord -Value 1
        Edit-Registry -Path "HKLM\SYSTEM\Setup" -Name "CmdLine" -Type String -Value $cmd
        Edit-Registry -Path "HKLM\SYSTEM\CurrentControlSet\Control\SafeBoot\Minimal\WinDefend" -Remove

        $bde = Get-BitLockerVolume -MountPoint $env:SystemDrive -EA 0
        if ($bde -and $bde.ProtectionStatus -eq 'On') {
            manage-bde.exe -protectors -disable $env:SystemDrive -RebootCount 2 2>&1 | Out-Null
        }

        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\WindowsUpdate\CommitStatus' -Name 'NoCommit' -Type DWord -Value 1

        if ($interactive -and !$delayedrestart) {
            Write-Block -Content "INFO" -Title "Rebooting in 5 sec..."
            Start-Sleep -s 5
        }

        if (!$delayedrestart) {
            shutdown /r /f /t 0
        } else {
            Write-Block -Content "INFO" -Title "$verb_ing Microsoft Defender will take effect after restart."
            Start-Sleep -s 2
            if ($interactive) {return} else {[Environment]::Exit(0)}
        }
    }
    else {
        # === Cleanup & Restore ===
        $hash = (Get-ItemProperty -Path $reg -Name "SyncMutex" -EA 0).SyncMutex
        $handle = $null; $owned = $false

        if ($hash) {
            $created = $false; $handle = [Threading.Mutex]::new($true, $hash, [ref]$created); $owned = $created
            if (!$owned) {try {$owned = $handle.WaitOne(30000)} catch [Threading.AbandonedMutexException] {$owned = $true}}
            if (!$owned) {
                $handle.Dispose()
                [Environment]::Exit(4)
            }
        }

        $exit = 0
        try {
            if ((Get-ItemProperty -Path $reg -Name "Executed" -EA 0).Executed) {return}

            Write-Block -Content "INFO" -Title "Restoring boot configuration..."
            Edit-Registry -Path "HKLM\SYSTEM\Setup" -Name "SetupType" -Type DWord -Value 0
            Edit-Registry -Path "HKLM\SYSTEM\Setup" -Name "CmdLine" -Type String -Value ""
            Edit-Registry -Path "HKLM\SYSTEM\Setup" -Name "SystemSetupInProgress" -Type DWord -Value 0
            Edit-Registry -Path "HKLM\SYSTEM\Setup" -Name "SetupShutdownRequired" -Type DWord -Value 1
            Edit-Registry -Path "HKLM\SYSTEM\CurrentControlSet\Control\SafeBoot\Minimal\WinDefend" -Name "" -Value "Service"

            bcdedit /deletevalue safeboot 2>&1 | Out-Null
            if (Test-Path $reg) {
                $config = Get-ItemProperty -Path $reg
                $random = $config.SvcName
                $exe = "$work\$random.exe"

                bcdedit /timeout $config.Timeout 2>&1 | Out-Null
                bcdedit /default $config.DefaultGuid 2>&1 | Out-Null
                bcdedit /delete $config.SafeBootGuid /f 2>&1 | Out-Null
                if ($config.DisplayBootMenu -eq "DELETE") {
                    bcdedit /deletevalue "{bootmgr}" displaybootmenu 2>&1 | Out-Null
                } else {
                    bcdedit /set "{bootmgr}" displaybootmenu $config.DisplayBootMenu 2>&1 | Out-Null
                }
            } else {
                bcdedit /timeout 15 2>&1 | Out-Null
                bcdedit /deletevalue "{bootmgr}" displaybootmenu 2>&1 | Out-Null
            }

            if ($Enable) {
                ProcessDefender -Enable $true
            } else {
                ProcessDefender -Disable $true
            }

            if ($random) {
                if ($exe) {Edit-Registry -Path "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce" -Name "DefenderCleanup" -Value "cmd /c del /f /q `"$exe`" & reg delete `"HKLM\SOFTWARE\Microsoft\WindowsUpdate\CommitStatus`" /v NoCommit /f"}

                # Task Scheduler is not running in safe mode
                $setting = if ($Enable) {'Enabled'} else {'Disabled'}
                Edit-Registry -Path "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce" -Name "tray" -Value "powershell -EP Bypass -Win 1 -File `"$env:SystemRoot\RapidScripts\Playbook\Defender.ps1`" -tray $setting"

                sc.exe stop $random 2>&1 | Out-Null
                Edit-Registry -Path "HKLM\SYSTEM\CurrentControlSet\Control\SafeBoot\Minimal\$random" -Remove
                sc.exe delete $random 2>&1 | Out-Null
            }

            Edit-Registry -Path $reg -Name "Executed" -Value "1"

            DefenderStatus
            switch ($status) {
                "$verb_ed" {
                    Write-Block -Content "INFO" -Title "Defender has been $verb_ed."
                }
                default {
                    $exit = 6
                    Write-Block -Content "ERROR" -Title "Failed to $verb_base Defender." -ContentColor "Red"
                }
            }
        } catch {
            $exit = 6
            Write-Block -Content "ERROR" -Title $_.Exception.Message -ContentColor "Red"
            if (!$silent) {pause}
        } finally {
            if ($owned -and $handle) {$handle.ReleaseMutex()}
            if ($handle) {$handle.Dispose()}
            [Environment]::Exit($exit)
        }
    }
}

function ProcessDefender {
    param ([switch]$Enable, [switch]$Disable)

    # === Variables ===
    $work = "$env:SystemRoot\RapidScripts\DefenderSwitcher"
    $backup = "$work\backup.json"
    $src = "$env:ProgramFiles\Windows Defender"
    $dest = "$env:ProgramFiles\Windows Defender Advanced Threat Protection\Classification"
    $sys = "$env:SystemRoot\System32"
    $map = @{
        'WinDefend' = 2; 'MDCoreSvc' = 2; 'WdNisSvc' = 3; 'Sense' = 3
        'webthreatdefsvc' = 3; 'webthreatdefusersvc' = 2; 'WdNisDrv' = 3
        'WdBoot' = 0; 'WdDevFlt' = 1; 'WdFilter' = 0
        'SgrmBroker' = 2; 'SgrmAgent' = 0; 'MsSecWfp' = 3
        'MsSecFlt' = 3; 'MsSecCore' = 0; 'wtd' = 2; 'KslD' = 3
    }
    $list = 'shellext.dll', 'AMMonitoringProvider.dll', 'DefenderCSP.dll', 'MpOAV.dll', 'MpProvider.dll', 'MpUxAgent.dll', 'MsMpCom.dll', 'ProtectionManagement.dll'
    $list2 = 'cmicarabicwordbreaker.dll', 'korwbrkr.dll', 'mce.dll', 'upe.dll'
    $list3 = 'ieapfltr.dll', 'ThreatResponseEngine.dll', 'webthreatdefsvc.dll'
    $proc = 'SecurityHealthService.exe', 'SecurityHealthSystray.exe', 'SecurityHealthHost.exe'
    $log = 'DefenderApiLogger', 'DefenderAuditLogger'
    $tasks = 'Cache Maintenance', 'Cleanup', 'Scheduled Scan', 'Verification', 'Update'
    $fw = 'HKLM\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\RestrictedServices\Static\System'
    $sc = 'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender Security Center'
    $pol = 'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender'
    $wd = 'HKLM\SOFTWARE\Microsoft\Windows Defender'
    $rules = @{
        'WebThreatDefSvc_Allow_In' = 'v2.0|Action=Allow|Dir=In|App=%SystemRoot%\system32\svchost.exe|Svc=WebThreatDefSvc|LPort=443|Protocol=6|Name=Allow WebThreatDefSvc to receive from port 443|'
        'WebThreatDefSvc_Allow_Out' = 'v2.0|Action=Allow|Dir=Out|App=%SystemRoot%\system32\svchost.exe|Svc=WebThreatDefSvc|RPort=443|Protocol=6|Name=Allow WebThreatDefSvc to send to port 443|'
        'WebThreatDefSvc_Block_In' = 'v2.0|Action=Block|Dir=In|App=%SystemRoot%\system32\svchost.exe|Svc=WebThreatDefSvc|Name=Block inbound traffic to WebThreatDefSvc|'
        'WebThreatDefSvc_Block_Out' = 'v2.0|Action=Block|Dir=Out|App=%SystemRoot%\system32\svchost.exe|Svc=WebThreatDefSvc|Name=Block outbound traffic to WebThreatDefSvc|'
        'WindowsDefender-1' = 'v2.0|Action=Allow|Active=TRUE|Dir=Out|Protocol=6|App=%ProgramFiles%\Windows Defender\MsMpEng.exe|Svc=WinDefend|Name=Allow Out TCP traffic from WinDef|'
        'WindowsDefender-2' = 'v2.0|Action=Block|Active=TRUE|Dir=In|App=%ProgramFiles%\Windows Defender\MsMpEng.exe|Svc=WinDefend|Name=Block All In traffic to WinDef|'
        'WindowsDefender-3' = 'v2.0|Action=Block|Active=TRUE|Dir=Out|App=%ProgramFiles%\Windows Defender\MsMpEng.exe|Svc=WinDefend|Name=Block All Out traffic from WinDef|'
    }
    $channels = @(
        'Microsoft-Windows-Security-Adminless\Operational'
        'Microsoft-Windows-Security-Audit-Configuration-Client\Operational'
        'Microsoft-Windows-Security-EnterpriseData-FileRevocationManager\Operational'
        'Microsoft-Windows-Security-LessPrivilegedAppContainer\Operational'
        'Microsoft-Windows-Security-Netlogon\Operational'
        'Microsoft-Windows-Security-SPP-UX-GenuineCenter-Logging\Operational'
        'Microsoft-Windows-Security-SPP-UX-Notifications\ActionCenter'
        'Microsoft-Windows-Security-UserConsentVerifier\Audit'
        'Microsoft-Windows-SecurityMitigationsBroker\Operational'
        'Microsoft-Windows-SENSE\Operational'
        'Microsoft-Windows-SenseIR\Operational'
        'Microsoft-Windows-WDAG-PolicyEvaluator-CSP\Operational'
        'Microsoft-Windows-WDAG-PolicyEvaluator-GP\Operational'
        'Microsoft-Windows-Windows Defender\Operational'
        'Microsoft-Windows-Windows Defender\WHC'
        'Microsoft-Windows-Windows Firewall With Advanced Security\ConnectionSecurity'
    )

    # === Enable Defender ===
    if ($Enable) {
        $obj = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\WinDefend' -Name 'ImagePath' -EA 0
        if ($obj) {
            $path = Split-Path $obj.ImagePath.Trim('"')
            if (Test-Path "$path\off.exe") {
                move "$path\off.exe" "$path\MpCmdRun.exe" -Force 2>&1 | Out-Null
            }
        }

        Write-Block -Content 'INFO' -Title 'Configuring services...'
        foreach ($entry in $map.GetEnumerator()) {Edit-Registry -Path "HKLM\SYSTEM\CurrentControlSet\Services\$($entry.Key)" -Name 'Start' -Type DWord -Value $entry.Value}

        Write-Block -Content 'INFO' -Title 'Registering DLLs...'
        foreach ($dll in $list) {regsvr32 /s "$src\$dll" 2>&1 | Out-Null}
        if (Test-Path $dest) {foreach ($dll in $list2) {regsvr32 /s "$dest\$dll" 2>&1 | Out-Null}}
        foreach ($dll in $list3) {regsvr32 /s "$sys\$dll" 2>&1 | Out-Null}

        Write-Block -Content 'INFO' -Title 'Restoring components...'
        Edit-Registry -Path 'HKLM\SYSTEM\CurrentControlSet\Control\Ubpm' -Name 'CriticalMaintenance_DefenderCleanup' -Type String -Value 'NT Task\Microsoft\Windows\Windows Defender\Windows Defender Cleanup'
        Edit-Registry -Path 'HKLM\SYSTEM\CurrentControlSet\Control\Ubpm' -Name 'CriticalMaintenance_DefenderVerification' -Type String -Value 'NT Task\Microsoft\Windows\Windows Defender\Windows Defender Verification'
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Svchost' -Name 'WebThreatDefense' -Type MultiString -Value 'webthreatdefsvc'
        foreach ($l in $log) {Edit-Registry -Path "HKLM\SYSTEM\CurrentControlSet\Control\WMI\Autologger\$l" -Name 'Start' -Type DWord -Value 1}
        foreach ($ch in $channels) {Edit-Registry -Path "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\$ch" -Name 'Enabled' -Type DWord -Value 1}
        foreach ($rule in $rules.GetEnumerator()) {Edit-Registry -Path $fw -Name $rule.Key -Type String -Value $rule.Value}

        Edit-Registry -Path 'HKLM\SYSTEM\CurrentControlSet\Services\WdFilter\Instances\WdFilter Instance' -Name 'Altitude' -Value '328010'
        Edit-Registry -Path "$wd\Features" -Name 'TamperProtection' -Type DWord -Value 1
        Edit-Registry -Path "$wd\Features" -Name 'TamperProtectionSource' -Type DWord -Value 5
        Edit-Registry -Path 'HKLM\SYSTEM\CurrentControlSet\Control\CI\Policy' -Name 'VerifiedAndReputablePolicyState' -Remove

        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WTDS\FeatureFlags' -Name 'TelemetryCallsEnabled' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WTDS\Components' -Name 'ServiceEnabled' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WTDS\Components' -Name 'NotifyUnsafeApp' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WTDS\Components' -Name 'NotifyPasswordReuse' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WTDS\Components' -Name 'NotifyMalicious' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WTDS\Components' -Name 'CaptureThreatWindow' -Remove

        @(
            'HKLM\SOFTWARE\Policies\Microsoft\Edge'
            'HKLM\SOFTWARE\Policies\Microsoft\MicrosoftEdge\PhishingFilter'
            'HKLM\SOFTWARE\Policies\Microsoft\MRT'
            'HKLM\SOFTWARE\Policies\Microsoft\Windows\System'
            'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Attachments'
            'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Associations'
            'HKLM\SOFTWARE\Policies\Microsoft\Windows\WTDS\Components'
            "$sc\Device security"
            "$pol\Device Control"
            "$pol\Exclusions"
            "$pol\Features"
            "$pol\MpEngine"
            "$pol\NIS"
            "$pol\Policy Manager"
            "$pol\Real-Time Protection"
            "$pol\Remediation"
            "$pol\Reporting"
            "$pol\Scan"
            "$pol\Signature Updates"
            "$pol\Spynet"
            "$pol\UX Configuration"
        ) | % {Edit-Registry -Path $_ -Remove}

        Edit-Registry -Path $pol -Name 'DisableLocalAdminMerge' -Remove
        Edit-Registry -Path $pol -Name 'DisableRoutinelyTakingAction' -Remove
        Edit-Registry -Path $pol -Name 'AllowFastServiceStartup' -Remove
        Edit-Registry -Path $pol -Name 'PUAProtection' -Remove
        Edit-Registry -Path $pol -Name 'RandomizeScheduleTaskTimes' -Remove
        Edit-Registry -Path $pol -Name 'ServiceKeepAlive' -Remove
        Edit-Registry -Path 'HKLM\SYSTEM\CurrentControlSet\Policies\EarlyLaunch' -Name 'DriverLoadPolicy' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\RemovalTools\MpGears' -Remove

        Edit-Registry -Path $wd -Name 'ProductStatus' -Type DWord -Value 0
        Edit-Registry -Path $wd -Name 'ProductType' -Type DWord -Value 2
        Edit-Registry -Path $wd -Name 'PUAProtection' -Type DWord -Value 1
        Edit-Registry -Path $wd -Name 'SmartLockerMode' -Remove
        Edit-Registry -Path "$wd\CoreService" -Name 'DisableCoreService1DSTelemetry' -Type DWord -Value 0
        Edit-Registry -Path "$wd\CoreService" -Name 'DisableCoreServiceECSIntegration' -Type DWord -Value 0
        Edit-Registry -Path "$wd\CoreService" -Name 'MdDisableResController' -Type DWord -Value 0
        Edit-Registry -Path "$wd\Real-Time Protection" -Name 'DisableAsyncScanOnOpen' -Remove
        Edit-Registry -Path "$wd\Real-Time Protection" -Name 'DisableRealtimeMonitoring' -Remove
        Edit-Registry -Path "$wd\Real-Time Protection" -Name 'DpaDisabled' -Type DWord -Value 0
        Edit-Registry -Path "$wd\Scan" -Name 'DisableArchiveScanning' -Remove
        Edit-Registry -Path "$wd\Scan" -Name 'DisableEmailScanning' -Remove
        Edit-Registry -Path "$wd\Scan" -Name 'DisableRemovableDriveScanning' -Remove
        Edit-Registry -Path "$wd\Scan" -Name 'DisableScanningMappedNetworkDrivesForFullScan' -Remove
        Edit-Registry -Path "$wd\Scan" -Name 'DisableScanningNetworkFiles' -Remove
        Edit-Registry -Path "$wd\Scan" -Name 'AvgCPULoadFactor' -Remove
        Edit-Registry -Path "$wd\Scan" -Name 'LowCpuPriority' -Remove
        Edit-Registry -Path "$wd\Spynet" -Name 'MAPSconcurrency' -Type DWord -Value 1
        Edit-Registry -Path "$wd\Threats\ThreatSeverityDefaultAction" -Name '1' -Remove
        Edit-Registry -Path "$wd\Threats\ThreatSeverityDefaultAction" -Name '2' -Remove
        Edit-Registry -Path "$wd\Threats\ThreatSeverityDefaultAction" -Name '4' -Remove
        Edit-Registry -Path "$wd\Threats\ThreatSeverityDefaultAction" -Name '5' -Remove

        Edit-Registry -Path "$sc\Notifications" -Name 'DisableNotifications' -Remove
        Edit-Registry -Path "$sc\Virus and threat protection" -Name 'UILockdown' -Remove
        if ((DefenderStatus -Preferences) -eq 'Standard') {
            Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' -Name 'SecurityHealth' -Type ExpandString -Value '%windir%\system32\SecurityHealthSystray.exe'
        } else {Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' -Name 'SecurityHealth' -Remove}

        Write-Block -Content 'INFO' -Title 'Enabling SmartScreen...'
        Edit-Registry -Path "$pol\SmartScreen" -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer' -Name 'SmartScreenEnabled' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Classes\exefile\shell\open' -Name 'NoSmartScreen' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Classes\exefile\shell\runas' -Name 'NoSmartScreen' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Classes\exefile\shell\runasuser' -Name 'NoSmartScreen' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer' -Name 'AicEnabled' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Audit' -Name 'ProcessCreationIncludeCmdLine_Enabled' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppHost' -Name 'EnableWebContentEvaluation' -Type DWord -Value 1
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppHost' -Name 'PreventOverride' -Type DWord -Value 0

        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Security Center' -Name 'AntiVirusOverride' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Security Center' -Name 'FirewallOverride' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Security Center' -Name 'FirstRunDisabled' -Remove

        $sids = @(gci Registry::HKU | ? {$_.PSChildName -like 'S-1-5-21-*' -and $_.PSChildName -notlike '*_Classes'}) + (Get-Item 'Registry::HKU\.DEFAULT')
        foreach ($sid in $sids) {
            $id = $sid.PSChildName
            $path = "Registry::HKU\$id\SOFTWARE\Microsoft\Windows\CurrentVersion\AppHost"
            Edit-Registry -Path $path -Name 'EnableWebContentEvaluation' -Type DWord -Value 1
            Edit-Registry -Path $path -Name 'PreventOverride' -Type DWord -Value 0

            $path2 = "Registry::HKU\$id\SOFTWARE\Microsoft\Windows Security Health\State"
            Edit-Registry -Path $path2 -Name 'AppAndBrowser_StoreAppsSmartScreenOff' -Type DWord -Value 0
            Edit-Registry -Path $path2 -Name 'AppAndBrowser_EdgeSmartScreenOff' -Type DWord -Value 0
            Edit-Registry -Path $path2 -Name 'AppAndBrowser_PuaSmartScreenOff' -Remove
            Edit-Registry -Path $path2 -Name 'AccountProtection_MicrosoftAccountConnectionState' -Remove

            $pAtt = "Registry::HKU\$id\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Attachments"
            $pAss = "Registry::HKU\$id\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Associations"
            Edit-Registry -Path $pAtt -Name 'SaveZoneInformation' -Remove
            Edit-Registry -Path $pAtt -Name 'HideZoneInfoOnProperties' -Remove
            Edit-Registry -Path $pAss -Name 'LowRiskFileTypes' -Remove

            Edit-Registry -Path "Registry::HKU\$id\SOFTWARE\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.SecurityAndMaintenance" -Name 'Enabled' -Remove
        }

        Write-Block -Content 'INFO' -Title 'Enabling scheduled tasks...'
        foreach ($task in $tasks) {
            $file = "$env:SystemRoot\System32\Tasks\Microsoft\Windows\Windows Defender\Windows Defender $task"
            $json = "$work\$task.json"
            $xml = "$work\$task.xml"

            Import-RegState -JsonPath $json
            move $xml $file -Force -EA 0
            del $json -Force -EA 0
        }

        foreach ($p in $proc) {
            $ifeo = "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$p\PerfOptions"
            'CpuPriorityClass', 'IoPriority', 'PagePriority', 'EcoQoS', 'WorkingSetLimitInKB' | % {Edit-Registry -Path $ifeo -Name $_ -Remove}
        }

        if ((Get-ItemProperty 'HKLM:\SOFTWARE\RapidOS\Defender' -Name 'ApplyBackup' -EA 0).ApplyBackup -eq 1 -and (Test-Path $backup)) {
            Write-Block -Content 'INFO' -Title 'Restoring Defender backup...'
            Import-RegState -JsonPath $backup
        }
    }

    # === Disable Defender ===
    if ($Disable) {
        $obj = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\WinDefend' -Name 'ImagePath' -EA 0
        if ($obj) {
            $path = Split-Path $obj.ImagePath.Trim('"')
            if (Test-Path "$path\MpCmdRun.exe") {
                move "$path\MpCmdRun.exe" "$path\off.exe" -Force 2>&1 | Out-Null
            }
        }

        Write-Block -Content 'INFO' -Title 'Applying registry changes...'
        foreach ($svc in $map.Keys) {
            Edit-Registry -Path "HKLM\SYSTEM\CurrentControlSet\Services\$svc" -Name 'Start' -Type DWord -Value 4
            Edit-Registry -Path "HKLM\SYSTEM\CurrentControlSet\Services\$svc" -Name 'FailureActions' -Type Binary -Value ([byte[]]::new(24))
        }

        Edit-Registry -Path 'HKLM\SYSTEM\CurrentControlSet\Control\Ubpm' -Name 'CriticalMaintenance_DefenderCleanup' -Remove
        Edit-Registry -Path 'HKLM\SYSTEM\CurrentControlSet\Control\Ubpm' -Name 'CriticalMaintenance_DefenderVerification' -Remove

        Edit-Registry -Path 'HKLM\SOFTWARE\Policies\Microsoft\MRT' -Name 'DontOfferThroughWUAU' -Type DWord -Value 1
        Edit-Registry -Path 'HKLM\SOFTWARE\Policies\Microsoft\MRT' -Name 'DontReportInfectionInformation' -Type DWord -Value 1

        Edit-Registry -Path 'HKLM\SYSTEM\CurrentControlSet\Services\WdFilter\Instances\WdFilter Instance' -Name 'Altitude' -Remove
        Edit-Registry -Path "$wd\Features" -Name 'TamperProtection' -Type DWord -Value 4
        Edit-Registry -Path "$wd\Features" -Name 'TamperProtectionSource' -Type DWord -Value 2
        Edit-Registry -Path 'HKLM\SYSTEM\CurrentControlSet\Control\CI\Policy' -Name 'VerifiedAndReputablePolicyState' -Type DWord -Value 0

        Edit-Registry -Path "$sc\Device security" -Name 'UILockdown' -Type DWord -Value 1
        Edit-Registry -Path "$sc\Notifications" -Name 'DisableNotifications' -Type DWord -Value 1
        Edit-Registry -Path "$sc\Virus and threat protection" -Name 'UILockdown' -Type DWord -Value 1

        Edit-Registry -Path $pol -Name 'DisableLocalAdminMerge' -Type DWord -Value 1
        Edit-Registry -Path $pol -Name 'DisableRoutinelyTakingAction' -Type DWord -Value 1
        Edit-Registry -Path $pol -Name 'AllowFastServiceStartup' -Type DWord -Value 0
        Edit-Registry -Path $pol -Name 'PUAProtection' -Type DWord -Value 0
        Edit-Registry -Path $pol -Name 'RandomizeScheduleTaskTimes' -Type DWord -Value 0
        Edit-Registry -Path $pol -Name 'ServiceKeepAlive' -Type DWord -Value 0

        Edit-Registry -Path "$pol\Exclusions" -Name 'DisableAutoExclusions' -Type DWord -Value 1
        Edit-Registry -Path "$pol\Features" -Name 'DeviceControlEnabled' -Type DWord -Value 0
        Edit-Registry -Path "$pol\Features" -Name 'PassiveRemediation' -Type DWord -Value 0
        Edit-Registry -Path "$pol\Features" -Name 'TDTFeatureEnabled' -Type DWord -Value 0

        $nis = "$pol\NIS"
        Edit-Registry -Path $nis -Name 'DisableDatagramProcessing' -Type DWord -Value 1
        Edit-Registry -Path $nis -Name 'DisableProtocolRecognition' -Type DWord -Value 1
        Edit-Registry -Path "$nis\Consumers\IPS" -Name 'DisableSignatureRetirement' -Type DWord -Value 1

        $rtp = "$pol\Real-Time Protection"
        Edit-Registry -Path $rtp -Name 'DisableBehaviorMonitoring' -Type DWord -Value 1
        Edit-Registry -Path $rtp -Name 'DisableIOAVProtection' -Type DWord -Value 1
        Edit-Registry -Path $rtp -Name 'DisableOnAccessProtection' -Type DWord -Value 1
        Edit-Registry -Path $rtp -Name 'DisableRawWriteNotification' -Type DWord -Value 1
        Edit-Registry -Path $rtp -Name 'DisableRealtimeMonitoring' -Type DWord -Value 1
        Edit-Registry -Path $rtp -Name 'DisableScanOnRealtimeEnable' -Type DWord -Value 1
        Edit-Registry -Path $rtp -Name 'DisableScriptScanning' -Type DWord -Value 1

        $rep = "$pol\Reporting"
        Edit-Registry -Path $rep -Name 'DisableEnhancedNotifications' -Type DWord -Value 1
        Edit-Registry -Path $rep -Name 'DisableGenericRePorts' -Type DWord -Value 1

        $scan = "$pol\Scan"
        Edit-Registry -Path $scan -Name 'DisableArchiveScanning' -Type DWord -Value 1
        Edit-Registry -Path $scan -Name 'DisableCatchupFullScan' -Type DWord -Value 1
        Edit-Registry -Path $scan -Name 'DisableCatchupQuickScan' -Type DWord -Value 1
        Edit-Registry -Path $scan -Name 'DisableEmailScanning' -Type DWord -Value 1
        Edit-Registry -Path $scan -Name 'DisableHeuristics' -Type DWord -Value 1
        Edit-Registry -Path $scan -Name 'DisablePackedExeScanning' -Type DWord -Value 1
        Edit-Registry -Path $scan -Name 'DisableRemovableDriveScanning' -Type DWord -Value 1
        Edit-Registry -Path $scan -Name 'DisableReparsePointScanning' -Type DWord -Value 1
        Edit-Registry -Path $scan -Name 'DisableRestorePoint' -Type DWord -Value 1
        Edit-Registry -Path $scan -Name 'DisableScanningMappedNetworkDrivesForFullScan' -Type DWord -Value 1
        Edit-Registry -Path $scan -Name 'DisableScanningNetworkFiles' -Type DWord -Value 1

        $sig = "$pol\Signature Updates"
        Edit-Registry -Path $sig -Name 'DisableScanOnUpdate' -Type DWord -Value 1
        Edit-Registry -Path $sig -Name 'DisableScheduledSignatureUpdateOnBattery' -Type DWord -Value 1
        Edit-Registry -Path $sig -Name 'DisableUpdateOnStartupWithoutEngine' -Type DWord -Value 1

        $spy = "$pol\Spynet"
        Edit-Registry -Path $spy -Name 'DisableBlockAtFirstSeen' -Type DWord -Value 1
        Edit-Registry -Path $spy -Name 'SpynetReporting' -Type DWord -Value 0
        Edit-Registry -Path $spy -Name 'SubmitSamplesConsent' -Type DWord -Value 2

        Edit-Registry -Path 'HKLM\SYSTEM\CurrentControlSet\Policies\EarlyLaunch' -Name 'DriverLoadPolicy' -Type DWord -Value 7

        Edit-Registry -Path $wd -Name 'ProductStatus' -Type DWord -Value 2
        Edit-Registry -Path $wd -Name 'ProductType' -Type DWord -Value 0
        Edit-Registry -Path $wd -Name 'PUAProtection' -Type DWord -Value 0
        Edit-Registry -Path $wd -Name 'SmartLockerMode' -Type DWord -Value 0
        Edit-Registry -Path "$wd\CoreService" -Name 'DisableCoreService1DSTelemetry' -Type DWord -Value 1
        Edit-Registry -Path "$wd\CoreService" -Name 'DisableCoreServiceECSIntegration' -Type DWord -Value 1
        Edit-Registry -Path "$wd\CoreService" -Name 'MdDisableResController' -Type DWord -Value 1
        Edit-Registry -Path "$wd\Spynet" -Name 'MAPSconcurrency' -Type DWord -Value 0
        Edit-Registry -Path "$wd\Spynet" -Name 'SubmitSamplesConsent' -Type DWord -Value 0
        Edit-Registry -Path "$wd\Threats\ThreatSeverityDefaultAction" -Name '1' -Type String -Value '9'
        Edit-Registry -Path "$wd\Threats\ThreatSeverityDefaultAction" -Name '2' -Type String -Value '9'
        Edit-Registry -Path "$wd\Threats\ThreatSeverityDefaultAction" -Name '4' -Type String -Value '9'
        Edit-Registry -Path "$wd\Threats\ThreatSeverityDefaultAction" -Name '5' -Type String -Value '9'

        Write-Block -Content 'INFO' -Title 'Unregistering DLLs...'
        foreach ($dll in $list) {regsvr32 /u /s "$src\$dll" 2>&1 | Out-Null}
        if (Test-Path $dest) {foreach ($dll in $list2) {regsvr32 /u /s "$dest\$dll" 2>&1 | Out-Null}}
        foreach ($dll in $list3) {regsvr32 /u /s "$sys\$dll" 2>&1 | Out-Null}

        Write-Block -Content 'INFO' -Title 'Disabling SmartScreen...'
        Edit-Registry -Path "$pol\SmartScreen" -Name 'ConfigureAppInstallControl' -Type String -Value 'Anywhere'
        Edit-Registry -Path "$pol\SmartScreen" -Name 'ConfigureAppInstallControlEnabled' -Type DWord -Value 1
        Edit-Registry -Path 'HKLM\SOFTWARE\Policies\Microsoft\Windows\System' -Name 'EnableSmartScreen' -Type DWord -Value 0
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer' -Name 'SmartScreenEnabled' -Value 'Off'
        Edit-Registry -Path 'HKLM\SOFTWARE\Policies\Microsoft\Edge' -Name 'SmartScreenEnabled' -Type DWord -Value 0
        Edit-Registry -Path 'HKLM\SOFTWARE\Policies\Microsoft\Edge' -Name 'SmartScreenPuaEnabled' -Type DWord -Value 0
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Attachments' -Name 'SaveZoneInformation' -Type DWord -Value 1
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Attachments' -Name 'HideZoneInfoOnProperties' -Type DWord -Value 1
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Associations' -Name 'LowRiskFileTypes' -Type String -Value '.exe;.bat;.cmd;.vbs;.msi;.reg;.ps1'

        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppHost' -Name 'EnableWebContentEvaluation' -Type DWord -Value 0
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppHost' -Name 'PreventOverride' -Type DWord -Value 0
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WTDS\FeatureFlags' -Name 'TelemetryCallsEnabled' -Type DWord -Value 0

        $sids = @(gci Registry::HKU | ? {$_.PSChildName -like 'S-1-5-21-*' -and $_.PSChildName -notlike '*_Classes'}) + (Get-Item 'Registry::HKU\.DEFAULT')
        foreach ($sid in $sids) {
            $id = $sid.PSChildName
            $path = "Registry::HKU\$id\SOFTWARE\Microsoft\Windows\CurrentVersion\AppHost"
            Edit-Registry -Path $path -Name 'EnableWebContentEvaluation' -Type DWord -Value 0
            Edit-Registry -Path $path -Name 'PreventOverride' -Type DWord -Value 0

            $path2 = "Registry::HKU\$id\SOFTWARE\Microsoft\Windows Security Health\State"
            Edit-Registry -Path $path2 -Name 'AppAndBrowser_StoreAppsSmartScreenOff' -Type DWord -Value 1
            Edit-Registry -Path $path2 -Name 'AppAndBrowser_EdgeSmartScreenOff' -Type DWord -Value 1
            Edit-Registry -Path $path2 -Name 'AppAndBrowser_PuaSmartScreenOff' -Type DWord -Value 1
            Edit-Registry -Path $path2 -Name 'AccountProtection_MicrosoftAccountConnectionState' -Type DWord -Value 1

            $pAtt = "Registry::HKU\$id\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Attachments"
            $pAss = "Registry::HKU\$id\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Associations"
            Edit-Registry -Path $pAtt -Name 'SaveZoneInformation' -Type DWord -Value 1
            Edit-Registry -Path $pAtt -Name 'HideZoneInfoOnProperties' -Type DWord -Value 1
            Edit-Registry -Path $pAss -Name 'LowRiskFileTypes' -Type String -Value '.exe;.bat;.cmd;.vbs;.msi;.reg;.ps1'

            Edit-Registry -Path "Registry::HKU\$id\SOFTWARE\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.SecurityAndMaintenance" -Name 'Enabled' -Type DWord -Value 0
        }

        Edit-Registry -Path 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WTDS\Components' -Name 'ServiceEnabled' -Type DWord -Value 0
        Edit-Registry -Path 'HKLM\SOFTWARE\Classes\exefile\shell\open' -Name 'NoSmartScreen' -Type String -Value ''
        Edit-Registry -Path 'HKLM\SOFTWARE\Classes\exefile\shell\runas' -Name 'NoSmartScreen' -Type String -Value ''
        Edit-Registry -Path 'HKLM\SOFTWARE\Classes\exefile\shell\runasuser' -Name 'NoSmartScreen' -Type String -Value ''
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer' -Name 'AicEnabled' -Type DWord -Value 0

        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Security Center' -Name 'AntiVirusOverride' -Type DWord -Value 1
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Security Center' -Name 'FirewallOverride' -Type DWord -Value 1
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Security Center' -Name 'FirstRunDisabled' -Type DWord -Value 1

        Write-Block -Content 'INFO' -Title 'Disabling scheduled tasks...'
        foreach ($task in $tasks) {
            $reg1 = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\TaskCache\Tree\Microsoft\Windows\Windows Defender\Windows Defender $task"
            $id = (Get-ItemProperty $reg1 -Name Id -EA 0).Id
            if (!$id) {continue}

            $reg2 = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\TaskCache\Tasks\$id"
            $file = "$env:SystemRoot\System32\Tasks\Microsoft\Windows\Windows Defender\Windows Defender $task"
            $json = "$work\$task.json"
            $xml = "$work\$task.xml"

            Export-RegState -Path $reg1, $reg2 -JsonPath $json
            copy $file $xml -Force -EA 0

            Edit-Registry -Path $reg1 -Remove
            Edit-Registry -Path $reg2 -Remove
            del $file -Force -EA 0
        }

        Write-Block -Content 'INFO' -Title 'Disabling logs and firewall rules...'
        foreach ($l in $log) {Edit-Registry -Path "HKLM\SYSTEM\CurrentControlSet\Control\WMI\Autologger\$l" -Name 'Start' -Type DWord -Value 0}
        foreach ($ch in $channels) {Edit-Registry -Path "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\$ch" -Name 'Enabled' -Type DWord -Value 0}
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Svchost' -Name 'WebThreatDefense' -Remove
        foreach ($key in $rules.Keys) {Edit-Registry -Path $fw -Name $key -Remove}

        Write-Block -Content 'INFO' -Title 'Cleaning up leftover data...'
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows Security Health\State\Persist' -Remove
        del "$env:ProgramData\Microsoft\Windows Defender\Scans\mpenginedb.db" -Force 2>&1 | Out-Null
        del "$env:ProgramData\Microsoft\Windows Defender\Scans\History\Service" -Recurse -Force 2>&1 | Out-Null

        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' -Name 'SecurityHealth' -Remove

        foreach ($p in $proc) {
            $ifeo = "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$p\PerfOptions"
            Edit-Registry -Path $ifeo -Name 'CpuPriorityClass' -Type DWord -Value 1
            Edit-Registry -Path $ifeo -Name 'IoPriority' -Type DWord -Value 0
            Edit-Registry -Path $ifeo -Name 'PagePriority' -Type DWord -Value 0
            Edit-Registry -Path $ifeo -Name 'EcoQoS' -Type DWord -Value 1
            Edit-Registry -Path $ifeo -Name 'WorkingSetLimitInKB' -Type DWord -Value 65536
        }
    }

    # === Refresh Defender state ===
    if (Test-Path "$env:SystemRoot\System32\deviceenroller.exe") {& "$env:SystemRoot\System32\deviceenroller.exe" /ConfigRefresh /o 'enterprise' *>$null}
    Add-Type "using System; using System.Runtime.InteropServices; public class WNF {[DllImport(`"ntdll.dll`")] public static extern int NtUpdateWnfStateData(ref ulong sn, IntPtr buf, int len, IntPtr tid, IntPtr es, int mts, int cs);}"
    try {$data = 0x13920028A3BCF075; $null = [WNF]::NtUpdateWnfStateData([ref]$data, [IntPtr]::Zero, 0, [IntPtr]::Zero, [IntPtr]::Zero, 0, 0)} catch {}
    sc.exe control WinDefend paramchange 2>&1 | Out-Null
}

if ($enable_av) {EnableDefender}
elseif ($disable_av) {DisableDefender}
elseif ($interactive) {AdjustDesign; MainMenu}