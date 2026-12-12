@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

powershell -c "$lines=Get-Content -LiteralPath $env:script; $idx=$lines.IndexOf(':PS'); iex ($lines[($idx+1)..($lines.Length-1)] -join [Environment]::NewLine)"
echo Done.
pause
exit /b

:PS
$ErrorActionPreference = 'Stop'
$fail = $false
$map = @{
    'SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked' = '{7AD84985-87B4-4a16-BE58-8B72A5B390F7}', '{1d27f844-3a1f-4410-85ac-14651078412d}'
    'SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked' = '{1d27f844-3a1f-4410-85ac-14651078412d}'
}
foreach ($entry in $map.GetEnumerator()) {
    $reg = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($entry.Key, $true)
    if (!$reg) {continue}
    try {foreach ($value in $entry.Value) {$reg.DeleteValue($value, $false)}} finally {$reg.Dispose()}
}

# Stock handler declarations. The CLSID registry itself carries the per-build truth,
# so each restore only verifies that the server still resolves to its system binary
$map = [ordered]@{
    '*\shellex\ContextMenuHandlers\Sharing' = '{f81e9010-6ea4-11ce-a7ff-00aa003ca9f6}', 'ntshrui.dll'
    'Directory\Background\shellex\ContextMenuHandlers\Sharing' = '{f81e9010-6ea4-11ce-a7ff-00aa003ca9f6}', 'ntshrui.dll'
    'Directory\shellex\ContextMenuHandlers\Sharing' = '{f81e9010-6ea4-11ce-a7ff-00aa003ca9f6}', 'ntshrui.dll'
    'Drive\shellex\ContextMenuHandlers\Sharing' = '{f81e9010-6ea4-11ce-a7ff-00aa003ca9f6}', 'ntshrui.dll'
    'LibraryFolder\background\shellex\ContextMenuHandlers\Sharing' = '{f81e9010-6ea4-11ce-a7ff-00aa003ca9f6}', 'ntshrui.dll'
    'UserLibraryFolder\shellex\ContextMenuHandlers\Sharing' = '{f81e9010-6ea4-11ce-a7ff-00aa003ca9f6}', 'ntshrui.dll'
    'Folder\ShellEx\ContextMenuHandlers\Library Location' = '{3dad6c5d-2167-4cae-9914-f99e41c12cfa}', 'shell32.dll'
    'AllFileSystemObjects\ShellEx\ContextMenuHandlers\ModernSharing' = '{e2bf9676-5f8f-435c-97eb-11607a5bedf7}', 'ntshrui.dll'
}
foreach ($entry in $map.GetEnumerator()) {
    $server = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Classes\CLSID\' + $entry.Value[0] + '\InprocServer32')
    if (!$server) {Write-Warning ('Missing CLSID server: ' + $entry.Value[0]); $fail = $true; continue}
    try {
        if ($server.GetValueKind('') -notin 'String', 'ExpandString') {Write-Warning ('Invalid CLSID server type: ' + $entry.Value[0]); $fail = $true; continue}
        $src = [Environment]::ExpandEnvironmentVariables([string]$server.GetValue(''))
    } finally {$server.Dispose()}
    if ($src -ne "$env:SystemRoot\system32\$($entry.Value[1])" -or ![IO.File]::Exists($src)) {Write-Warning ('Unavailable CLSID server: ' + $entry.Value[0]); $fail = $true; continue}
    reg add ('HKLM\SOFTWARE\Classes\' + $entry.Key) /ve /t REG_SZ /d $entry.Value[0] /f *>$null
    if ($LASTEXITCODE) {Write-Warning ('Cannot restore ' + $entry.Key); $fail = $true}
}

# Paint 3D declares its 3D Edit verbs and modern Paint declares the bitmap ShellNew in the package manifest
# re-registering the installed package is the supported way to bring them back
foreach ($name in 'Microsoft.MSPaint', 'Microsoft.Paint') {
    $app = Get-AppxPackage -Name $name -EA 0
    if ($app -and $app.Status -eq 'Ok') {
        $man = "$($app.InstallLocation)\AppxManifest.xml"
        if (![IO.File]::Exists($man)) {Write-Warning "$name manifest is missing."; $fail = $true; continue}
        Add-AppxPackage -Register $man -DisableDevelopmentMode
    }
}

Add-Type @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class ContextMenuResource {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern IntPtr LoadLibraryEx(string path, IntPtr file, uint flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern int LoadString(IntPtr module, uint id, StringBuilder buffer, int length);
    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool FreeLibrary(IntPtr module);
}
'@
# Classic ShellNew exists only while the Win32 binaries do; on appx-era builds the
# entries above belong to Paint's manifest and WordPad is gone from the system
$map = @{
    '.bmp' = @("$env:SystemRoot\system32\mspaint.exe", 59414, '@%SystemRoot%\system32\mspaint.exe,-59414')
    '.rtf' = @("$env:ProgramFiles\Windows NT\Accessories\WORDPAD.EXE", 224, '@%ProgramFiles%\Windows NT\Accessories\WORDPAD.EXE,-224')
}
foreach ($entry in $map.GetEnumerator()) {
    $reg = [Microsoft.Win32.Registry]::ClassesRoot.OpenSubKey($entry.Key + '\ShellNew', $true)
    if (![IO.File]::Exists($entry.Value[0])) {
        # A bare NullFile key is this revert's own leftover from the binary-less era;
        # anything richer belongs to another application and stays
        if ($reg -and $null -ne $reg.GetValue('NullFile') -and $null -eq $reg.GetValue('ItemName') -and $null -eq $reg.GetValue('Data') -and $null -eq $reg.GetValue('FileName') -and $null -eq $reg.GetValue('Command')) {
            $reg.Dispose()
            reg delete ('HKCR\' + $entry.Key + '\ShellNew') /f *>$null
        }
        if ($reg) {$reg.Dispose()}
        continue
    }
    if (!$reg) {$reg = [Microsoft.Win32.Registry]::ClassesRoot.CreateSubKey($entry.Key + '\ShellNew')}
    try {
        foreach ($value in 'Data', 'FileName', 'Command', 'ItemName') {$reg.DeleteValue($value, $false)}
        $reg.SetValue('NullFile', '', 'String')
        $handle = [ContextMenuResource]::LoadLibraryEx($entry.Value[0], [IntPtr]::Zero, 0x60)
        if ($handle -eq [IntPtr]::Zero) {continue}
        try {
            $data = [Text.StringBuilder]::new(1024)
            if ([ContextMenuResource]::LoadString($handle, $entry.Value[1], $data, $data.Capacity) -gt 0 -and ![string]::IsNullOrWhiteSpace($data.ToString())) {$reg.SetValue('ItemName', $entry.Value[2], 'ExpandString')}
        } finally {if (![ContextMenuResource]::FreeLibrary($handle)) {Write-Error 'Cannot release the resource mapping'}}
    } finally {$reg.Dispose()}
}
exit ([int]$fail)