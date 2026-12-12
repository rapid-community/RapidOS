#Requires -RunAsAdministrator

param ([switch]$Pin, [switch]$Awake, [switch]$Release, [int]$Hold)

if ($Awake -or $Release -or $Hold) {
Add-Type @'
using System;using System.ComponentModel;using System.Runtime.InteropServices;using System.Text;using System.Threading;using Microsoft.Win32.SafeHandles;
public static class Sleep {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] private struct SI {public int cb; public string a, b, c; public int d, e, f, g, h, i, j; public uint flags; public short show, r; public IntPtr r2, s1, s2, s3;}
    [StructLayout(LayoutKind.Sequential)] private struct PI {public IntPtr hProcess, hThread; public int pid, tid;}
    [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint f);
    [DllImport("kernel32.dll", SetLastError = true)] static extern SafeWaitHandle OpenProcess(uint a, bool i, int id);
    [DllImport("kernel32.dll", SetLastError = true)] static extern uint WaitForMultipleObjects(uint c, IntPtr[] h, bool a, uint t);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CreateProcessW(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inh, uint f, IntPtr e, string d, ref SI si, out PI pi);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool TerminateProcess(IntPtr h, uint c);
    [DllImport("kernel32.dll", SetLastError = true)] static extern uint WaitForSingleObject(IntPtr h, uint ms);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool CloseHandle(IntPtr h);
    static string name(int id) {return "Local\\sleep." + id;}
    public static void start(int id, string path) {
        bool created;
        using (var stop = new EventWaitHandle(false, EventResetMode.ManualReset, name(id), out created))
        using (var ready = new EventWaitHandle(false, EventResetMode.ManualReset, name(id) + ".ready")) {
            if (!created) {if (!ready.WaitOne(15000)) throw new TimeoutException("The installation sleep guard did not start."); return;}
            string exe = Environment.GetFolderPath(Environment.SpecialFolder.System) + "\\WindowsPowerShell\\v1.0\\powershell.exe";
            var cmd = new StringBuilder("\"" + exe + "\" -NoProfile -ExecutionPolicy Bypass -File \"" + path + "\" -Hold " + id);
            var si = new SI {cb = Marshal.SizeOf(typeof(SI)), flags = 1, show = 0}; PI pi;
            if (!CreateProcessW(exe, cmd, IntPtr.Zero, IntPtr.Zero, false, 0x08000000, IntPtr.Zero, null, ref si, out pi)) throw new Win32Exception(Marshal.GetLastWin32Error());
            CloseHandle(pi.hThread);
            try {if (!ready.WaitOne(15000)) {TerminateProcess(pi.hProcess, 1); WaitForSingleObject(pi.hProcess, 5000); throw new TimeoutException("The installation sleep guard did not start.");}}
            finally {CloseHandle(pi.hProcess);}
        }
    }
    public static void hold(int id) {
        using (var proc = OpenProcess(0x00100000, false, id)) {
            if (proc.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error());
            using (var stop = EventWaitHandle.OpenExisting(name(id)))
            using (var ready = EventWaitHandle.OpenExisting(name(id) + ".ready")) {
                if (SetThreadExecutionState(0x80000003) == 0) throw new InvalidOperationException("The installation sleep request failed.");
                try {ready.Set(); if (WaitForMultipleObjects(2, new[] {proc.DangerousGetHandle(), stop.SafeWaitHandle.DangerousGetHandle()}, false, 0xffffffff) == 0xffffffff) throw new Win32Exception(Marshal.GetLastWin32Error());}
                finally {SetThreadExecutionState(0x80000000);}
            }
        }
    }
    public static void stop(int id) {EventWaitHandle h; if (EventWaitHandle.TryOpenExisting(name(id), out h)) using (h) h.Set();}
}
'@
    if ($Hold) {[Sleep]::hold($Hold); return}
    foreach ($proc in Get-Process -Name 'AME*' -EA 0) {
        if ($proc.SessionId -ne (Get-Process -Id $PID).SessionId) {continue}
        if ($Release) {[Sleep]::stop($proc.Id)} else {[Sleep]::start($proc.Id, $PSCommandPath)}
    }
    return
}

Add-Type @'
using System;using System.Runtime.InteropServices;
public class WinAPI {
    public delegate bool EnumWindowsProc(IntPtr h, IntPtr p);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc e, IntPtr p);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int c);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int cx, int cy, uint f);
}
'@

$script:handles = [Collections.Generic.List[IntPtr]]::new()
$enum = [WinAPI+EnumWindowsProc] {
    param ($h, $p)
    if ([WinAPI]::IsWindowVisible($h)) {
        $sb = [Text.StringBuilder]::new(256)
        [void][WinAPI]::GetWindowText($h, $sb, 256)
        if ($sb.ToString() -like '*AME*') {$script:handles.Add($h)}
    }
    $true
}
[void][WinAPI]::EnumWindows($enum, [IntPtr]::Zero)

$flag = if ($Pin) {[IntPtr]::new(-1)} else {[IntPtr]::new(-2)}
foreach ($h in $script:handles) {[void][WinAPI]::SetWindowPos($h, $flag, 0, 0, 0, 0, 3)}
Write-Host "AME Beta window $(if ($Pin) {'pinned'} else {'unpinned'})"