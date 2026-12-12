param (
    [string[]]$Cleanup,
    [string]$Theme,
    [string]$Lockscreen,
    [string]$Wallpaper
)

function Clear-Taskbar {
    Add-Type @'
    using System;
    using System.Runtime.InteropServices;
    using System.Text;
    public static class WinAPI {
        [DllImport("kernel32.dll", CharSet = CharSet.Auto)]
        public static extern IntPtr GetModuleHandle(string lpModuleName);
        [DllImport("user32.dll", CharSet = CharSet.Auto)]
        public static extern int LoadString(IntPtr hInstance, uint uID, StringBuilder lpBuffer, int nBufferMax);
    }
'@ *>$null

    $ids = 'WindowsStore', 'OutlookForWindows', 'OutlookforWindows', 'Copilot', 'OfficeHub'
    $path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Taskband'
    $cloudstore = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\CloudStore\Store'

    $sb = [Text.StringBuilder]::new(255)
    [WinAPI]::LoadString([WinAPI]::GetModuleHandle('shell32.dll'), 5387, $sb, $sb.Capacity) *>$null
    $verb = $sb.ToString()
    if (!$verb) {return}

    # === Unpin from taskbar ===
    $shell = New-Object -ComObject Shell.Application
    $pinned = $shell.NameSpace("$env:APPDATA\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar")

    if ($pinned) {
        $edge = $pinned.Items() | ? {$_.Name -like '*Edge*'}
        if ($edge) {$edge | % {$_.Verbs() | ? {$_.Name -eq $verb} | % {$_.DoIt()}}}
    }

    $taskbar = $shell.NameSpace('shell:::{4234d49b-0245-4df3-b780-3893943456e1}')
    if ($taskbar) {
        $names = 'Store', 'Outlook', 'Copilot', 'Office'
        foreach ($name in $names) {
            $item = $taskbar.Items() | ? {$_.Name -like "*$name*"}
            if ($item) {$item | % {$_.Verbs() | ? {$_.Name -eq $verb} | % {$_.DoIt()}}}
        }
    }

    # === Clean registry ===
    $data = (Get-ItemProperty -Path $path -Name 'Favorites' -EA 0).Favorites
    if ($data) {
        $changed = $false
        foreach ($id in $ids) {
            foreach ($enc in @([Text.Encoding]::Unicode, [Text.Encoding]::ASCII)) {
                $search = $enc.GetBytes($id)
                $replace = $enc.GetBytes(' ' * $id.Length)
                $idx = 0
                
                while (($idx = [Array]::IndexOf($data, $search[0], $idx)) -ge 0) {
                    if ($idx + $search.Length -gt $data.Length) {break}
                    $match = $true
                    for ($j = 1; $j -lt $search.Length; $j++) {
                        if ($data[$idx + $j] -ne $search[$j]) {$match = $false; break}
                    }
                    
                    if ($match) {
                        for ($j = 0; $j -lt $replace.Length; $j++) {$data[$idx + $j] = $replace[$j]}
                        $changed = $true
                        $idx += $replace.Length
                    } else {$idx++}
                }
            }
        }
        if ($changed) {
            Edit-Registry -Path $path -Name 'Favorites' -Type Binary -Value $data
        }
    }

    # === Clean CloudStore ===
    if (Test-Path $cloudstore) {
        foreach ($entry in (gci "$cloudstore\Cache\DefaultAccount" -Recurse -EA 0)) {
            $val = (Get-ItemProperty $entry.PSPath -Name 'Data' -EA 0).Data
            if (!$val) {continue}

            $str = [Text.Encoding]::Unicode.GetString($val)
            foreach ($id in $ids) {
                if ($str -notlike "*$id*") {continue}
                del $entry.PSPath -Recurse -Force -EA 0
                break
            }
        }
    }

    Refresh
}

function Clear-StartMenu {
    taskkill /f /im StartMenuExperienceHost.exe 2>&1 | Out-Null

    $pkg = gci "$env:LOCALAPPDATA\Packages" -Directory -EA 0 | ? {$_.Name -like '*StartMenuExperienceHost*'}
    if ($pkg) {del "$($pkg.FullName)\LocalState\*.bin", "$($pkg.FullName)\TempState\*" -Force -EA 0}

    $build = [int](Get-Specs -Build).Split('.')[0]

    $layout = @"
<LayoutModificationTemplate
  xmlns:defaultlayout="http://schemas.microsoft.com/Start/2014/FullDefaultLayout"
  xmlns:start="http://schemas.microsoft.com/Start/2014/StartLayout"
  xmlns:taskbar="http://schemas.microsoft.com/Start/2014/TaskbarLayout" Version="1"
  xmlns="http://schemas.microsoft.com/Start/2014/LayoutModification">
  <LayoutOptions StartTileGroupCellWidth="6" />
$(if ($build -lt 22000) {'  <DefaultLayoutOverride><StartLayoutCollection><defaultlayout:StartLayout GroupCellWidth="6" /></StartLayoutCollection></DefaultLayoutOverride>'})
  <CustomTaskbarLayoutCollection PinListPlacement="Replace">
    <defaultlayout:TaskbarLayout>
      <taskbar:TaskbarPinList>
        <taskbar:DesktopApp DesktopApplicationLinkPath="%ALLUSERSPROFILE%\Microsoft\Windows\Start Menu\Programs\File Explorer.lnk" />
      </taskbar:TaskbarPinList>
    </defaultlayout:TaskbarLayout>
  </CustomTaskbarLayoutCollection>
</LayoutModificationTemplate>
"@

    $shell = "$env:LOCALAPPDATA\Microsoft\Windows\Shell"
    mkdir $shell -Force *>$null
    del "$shell\TaskBarCloudDefaultLayout.xml" -Force -EA 0
    [IO.File]::WriteAllText("$shell\LayoutModification.xml", $layout, [Text.UTF8Encoding]::new($false))

    gci 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\CloudStore\Store\Cache\DefaultAccount' -Recurse -EA 0 | ? {$_.PSChildName -like '*start.tilegrid*'} | del -Force -Recurse -EA 0
    Edit-Registry -Path 'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Start' -Name 'Config' -Remove
    Edit-Registry -Path 'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\ImmersiveShell\StateStore' -Name 'ResetCache' -Type DWord -Value 1 -NoDefault
}

function Set-Theme {
    $theme = [IO.Path]::GetFullPath($Theme)

    Add-Type @'
    using System;
    using System.Runtime.CompilerServices;
    using System.Runtime.InteropServices;
    public static class ThemeManagerAPI {
        public static void ApplyTheme(string themeFilePath) {
            IThemeManager themeManager = new ThemeManagerClass();
            themeManager.ApplyTheme(themeFilePath);
        }
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        [Guid("D23CC733-5522-406D-8DFB-B3CF5EF52A71")]
        [ComImport]
        public interface ITheme {}
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        [Guid("0646EBBE-C1B7-4045-8FD0-FFD65D3FC792")]
        [ComImport]
        public interface IThemeManager {
            [DispId(1610678272)]
            ITheme CurrentTheme {get;}
            [MethodImpl(MethodImplOptions.InternalCall, MethodCodeType = MethodCodeType.Runtime)]
            void ApplyTheme([MarshalAs(UnmanagedType.BStr)] string themeFilePath);
        }
        [TypeLibType(TypeLibTypeFlags.FCanCreate)]
        [Guid("C04B329E-5823-4415-9C93-BA44688947B0")]
        [ClassInterface(ClassInterfaceType.None)]
        [ComImport]
        public class ThemeManagerClass : IThemeManager {
            [DispId(1610678272)]
            public virtual extern ITheme CurrentTheme {[MethodImpl(MethodImplOptions.InternalCall, MethodCodeType = MethodCodeType.Runtime)] get;}
            [MethodImpl(MethodImplOptions.InternalCall, MethodCodeType = MethodCodeType.Runtime)]
            public virtual extern void ApplyTheme([MarshalAs(UnmanagedType.BStr)] string themeFilePath);
        }
    }
'@ *>$null

    try {
        [ThemeManagerAPI]::ApplyTheme($theme)
    } catch {
        'SystemSettings', 'control' | % {taskkill /f /im "$_.exe" 2>&1 | Out-Null}
        & $theme
    }
    Start-Sleep -s 10

    'SystemSettings', 'control' | % {taskkill /f /im "$_.exe" 2>&1 | Out-Null}
}

function Set-Lockscreen {
    $state = 'HKCU:\SOFTWARE\RapidOS\Installation'
    $valsrc = 'LockScreen_SourceHash'
    $valsys = 'LockScreen_SystemHash'
    if (!(Test-Path $Lockscreen)) {return}

    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $srchash = [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($Lockscreen))).Replace('-', '')

        Add-Type -AssemblyName System.Runtime.WindowsRuntime
        [Windows.Storage.StorageFile, Windows.Storage, ContentType=WindowsRuntime] *>$null
        [Windows.System.UserProfile.LockScreen, Windows.System.UserProfile, ContentType=WindowsRuntime] *>$null
        [Windows.Storage.Streams.DataReader, Windows.Storage.Streams, ContentType=WindowsRuntime] *>$null

        $astaskgen = ([WindowsRuntimeSystemExtensions].GetMethods() | ? {$_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 1})[0]
        $astaskact = ([WindowsRuntimeSystemExtensions].GetMethods() | ? {$_.Name -eq 'AsTask' -and !$_.IsGenericMethod -and $_.GetParameters().Count -eq 1})[0]

        function Get-StreamHash($s) {
            if (!$s) {return $null}
            try {
                $r = [Windows.Storage.Streams.DataReader]::new($s.GetInputStreamAt(0))
                $null = $astaskgen.MakeGenericMethod([uint32]).Invoke($null, @($r.LoadAsync($s.Size))).GetAwaiter().GetResult()
                $b = [byte[]]::new($s.Size); $r.ReadBytes($b); $r.Dispose()
                [BitConverter]::ToString($sha.ComputeHash($b)).Replace('-', '')
            } finally {$s.Dispose()}
        }

        $syshash = try {Get-StreamHash ([Windows.System.UserProfile.LockScreen]::GetImageStream())} catch {$null}
        $last = Get-ItemProperty $state -EA 0
        if ($srchash -eq $last.$valsrc -and $syshash -eq $last.$valsys) {return}

        $temp = "$env:TEMP\$(New-Guid)$([IO.Path]::GetExtension($Lockscreen))"
        copy $Lockscreen $temp -Force
        try {
            $img = $astaskgen.MakeGenericMethod([Windows.Storage.StorageFile]).Invoke($null, @([Windows.Storage.StorageFile]::GetFileFromPathAsync($temp))).GetAwaiter().GetResult()
            $astaskact.Invoke($null, @([Windows.System.UserProfile.LockScreen]::SetImageFileAsync($img))).GetAwaiter().GetResult() *>$null
            $finalhash = try {Get-StreamHash ([Windows.System.UserProfile.LockScreen]::GetImageStream())} catch {$null}
            Edit-Registry -Path $state -Name $valsrc -Value $srchash -NoDefault
            if ($finalhash) {Edit-Registry -Path $state -Name $valsys -Value $finalhash -NoDefault}
        } catch {
            Write-Warning 'Failed to apply lockscreen.'
        } finally {
            del $temp -Force -EA 0
        }
    } finally {$sha.Dispose()}
}

function Set-Wallpaper {
    $path = [IO.Path]::GetFullPath($Wallpaper)

    Add-Type @'
    using System.Runtime.InteropServices;
    public static class WallpaperAPI {
        [DllImport("user32.dll", CharSet = CharSet.Auto)]
        public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
    }
'@ *>$null

    [WallpaperAPI]::SystemParametersInfo(20, 0, $path, 3) *>$null
}

$actions = @()
if ($Cleanup) {$actions += $Cleanup}
if ($Theme -and (Test-Path $Theme)) {$actions += 'Theme'}
if ($Lockscreen -and (Test-Path $Lockscreen)) {$actions += 'Lockscreen'}
if ($Wallpaper -and (Test-Path $Wallpaper)) {$actions += 'Wallpaper'}

foreach ($action in $actions) {
    switch ($action) {
        'Taskbar' {Clear-Taskbar}
        'StartMenu' {Clear-StartMenu}
        'Theme' {Set-Theme}
        'Lockscreen' {Set-Lockscreen}
        'Wallpaper' {Set-Wallpaper}
        default {Write-Host "Error: Invalid argument `"$action`"" -F Red}
    }
}