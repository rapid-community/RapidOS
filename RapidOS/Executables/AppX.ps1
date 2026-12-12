#Requires -RunAsAdministrator

param ([Parameter(Mandatory=$true)][string[]]$Packages)

$ErrorActionPreference = 'Stop'
$sqlite = @'
using System;
using System.Runtime.InteropServices;
[assembly: DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
public static class AppxStateRepository {
    const string Lib = "winsqlite3.dll";
    const long MostRecentlyStaged = 0x400;

    public sealed class PackageState {
        public readonly long Id;
        public readonly long Staged;

        internal PackageState(long id, long staged) {
            Id = id;
            Staged = staged;
        }
    }

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    delegate void Function(IntPtr context, int count, IntPtr values);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    delegate int Row(IntPtr data, int count, IntPtr values, IntPtr names);

    [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)] static extern int sqlite3_open_v2([MarshalAs(UnmanagedType.LPUTF8Str)] string path, out IntPtr db, int flags, IntPtr vfs);
    [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)] static extern int sqlite3_exec(IntPtr db, [MarshalAs(UnmanagedType.LPUTF8Str)] string sql, Row row, IntPtr data, IntPtr error);
    [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)] static extern int sqlite3_busy_timeout(IntPtr db, int ms);
    [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)] static extern int sqlite3_close_v2(IntPtr db);
    [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)] static extern IntPtr sqlite3_errmsg16(IntPtr db);
    [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)] static extern int sqlite3_create_function_v2(IntPtr db, [MarshalAs(UnmanagedType.LPUTF8Str)] string name, int count, int encoding, IntPtr data, Function function, IntPtr step, IntPtr final, IntPtr destroy);
    [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)] static extern void sqlite3_result_int64(IntPtr context, long value);

    static readonly Function JournalEnabled = (ctx, n, v) => sqlite3_result_int64(ctx, 1);
    static readonly Function WorkId = (ctx, n, v) => sqlite3_result_int64(ctx, 0);
    static readonly Function Now = (ctx, n, v) => sqlite3_result_int64(ctx, DateTime.UtcNow.ToFileTimeUtc());

    static void Check(IntPtr db, int result) {if (result != 0) throw new InvalidOperationException("StateRepository SQLite (" + result + "): " + Marshal.PtrToStringUni(sqlite3_errmsg16(db)));}
    static void Register(IntPtr db, string name, Function function) {Check(db, sqlite3_create_function_v2(db, name, 0, 1, IntPtr.Zero, function, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero));}
    static void Exec(IntPtr db, string sql, Row row = null) {Check(db, sqlite3_exec(db, sql, row, IntPtr.Zero, IntPtr.Zero));}

    static long Query(IntPtr db, string sql) {
        long value = 0;
        bool found = false;
        Exec(db, sql, (data, count, values, names) => {
            if (found || count != 1 || !long.TryParse(Marshal.PtrToStringAnsi(Marshal.ReadIntPtr(values)), out value))
                return 1;
            found = true;
            return 0;
        });
        if (!found) throw new InvalidOperationException("Missing value in StateRepository query.");
        return value;
    }

    public static PackageState SetInbox(string path, string package, PackageState restore) {
        IntPtr db;
        int result = sqlite3_open_v2(path, out db, 2, IntPtr.Zero);
        try {
            Check(db, result);
            Check(db, sqlite3_busy_timeout(db, 5000));
            Register(db, "is_srjournal_enabled", JournalEnabled);
            Register(db, "workid", WorkId);
            Register(db, "now", Now);

            string name = "'" + package.Replace("'", "''") + "'";
            Exec(db, "BEGIN IMMEDIATE;");
            if (Query(db, "SELECT COUNT(*) FROM Package WHERE PackageFullName=" + name + " AND _WorkId<>0;") != 0)
                throw new InvalidOperationException("AppX deployment in progress: " + package);

            int inbox = restore == null ? 0 : 1;
            long staged = restore == null ? 0 : restore.Staged;
            string filter = "PackageFullName=" + name + " AND _WorkId=0";
            if (restore == null) filter += " AND IsInbox=1";
            else filter += " AND _PackageID=" + restore.Id + " AND (IsInbox<>1 OR (Flags & " + MostRecentlyStaged + ")<>" + staged + ")";
            long id = Query(db, "SELECT COALESCE((SELECT _PackageID FROM Package WHERE " + filter + "), 0);");
            if (id == 0) return null;

            const string sequence = "SELECT LastValue FROM Sequence WHERE Id=2";
            long next = checked(Query(db, sequence) + 1);
            var previous = new PackageState(id, Query(db, "SELECT Flags & " + MostRecentlyStaged + " FROM Package WHERE _PackageID=" + id + ";"));
            Exec(db, "UPDATE Package SET IsInbox=" + inbox + ", Flags=(Flags & ~" + MostRecentlyStaged + ") | " + staged + " WHERE _PackageID=" + id + ";");
            if (Query(db, sequence) != next || Query(db,
                "SELECT COUNT(*) FROM SRJournal AS j INNER JOIN PackageIdentity AS p ON p._PackageIdentityID=j.PackageIdentity" +
                " WHERE p.PackageFullName=" + name + " AND j._WorkId=0 AND j.ObjectType=1 AND j.Action=2" +
                " AND j.ObjectId=" + id + " AND j.SequenceId=" + next + " AND j.WhenOccurred>0;") != 1)
                throw new InvalidOperationException("StateRepository did not journal the change for " + package);
            Exec(db, "COMMIT;");
            return previous;
        } finally {
            if (db != IntPtr.Zero) sqlite3_close_v2(db);
        }
    }
}
'@

$reg = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore'
$sr = "$env:ProgramData\Microsoft\Windows\AppRepository\StateRepository-Machine.srd"

function Get-Installed {
    param ([string]$type = 'Main,Framework,Resource,Bundle,Optional')
    foreach ($pkg in Get-AppxPackage -AllUsers -PackageTypeFilter $type -EA 1) {
        foreach ($p in $Packages) {
            if ($pkg.Name -like $p -or $pkg.PackageFullName -eq $p -or $pkg.PackageFamilyName -eq $p) {$pkg; break}
        }
    }
}

function Get-Provisioned {
    foreach ($pkg in Get-AppxProvisionedPackage -Online -EA 1) {
        $family = $pkg.DisplayName + '_' + $pkg.PackageName.Split('_')[-1]
        foreach ($p in $Packages) {
            if ($pkg.DisplayName -like $p -or $pkg.PackageName -eq $p -or $family -eq $p) {$pkg; break}
        }
    }
}

function Uninstall {
    param ($pkg, $sid)
    Write-Host "Removing: $($pkg.PackageFullName)" -F DarkGray
    $param = @{Package=$pkg.PackageFullName; EA=1}
    if ($sid) {$param.User = $sid} else {$param.AllUsers = $true}
    try {Remove-AppxPackage @param} catch {Write-Warning $_.Exception.Message}
}

function Wait-Removal {
    param ([string]$full)
    # AllUsers can return an error before its queued per-user operations finish
    $time = [Diagnostics.Stopwatch]::StartNew()
    do {
        $pkg = Get-Installed | ? {$_.PackageFullName -eq $full}
        if ($pkg.PackageUserInformation.InstallState -notcontains 'Installed(pending removal)') {return $pkg}
        Start-Sleep -m 100
    } while ($time.Elapsed.TotalSeconds -lt 30)
    return $pkg
}

function Uninstall-Inbox {
    param ($pkg)
    $full = $pkg.PackageFullName
    $fam = $pkg.PackageFamilyName
    $state = [AppxStateRepository]::SetInbox($sr, $full, $null)
    if (!$state -and $fam) {
        try {Set-NonRemovableAppsPolicy -Online -PackageFamilyName $fam -NonRemovable 0 -EA 1 >$null} catch {Write-Warning $_.Exception.Message}
    }
    $restore = $true
    try {
        Uninstall $pkg
        $item = Wait-Removal $full
        if ($state -and $item) {
            foreach ($user in $item.PackageUserInformation) {
                $sid = $user.UserSecurityId.Sid
                if ($sid -and $user.InstallState -eq 'Installed') {Uninstall $pkg $sid}
            }
            $item = Wait-Removal $full
            if ($item) {
                try {Remove-AppxPackage -Package $full -EA 1} catch {Write-Warning $_.Exception.Message}
                $item = Wait-Removal $full
            }
        }
        $restore = [bool]$item
    } finally {
        if ($restore -and $state) {[AppxStateRepository]::SetInbox($sr, $full, $state) >$null}
    }
    if (!$restore) {
        if ($fam) {Edit-Registry -Path "$reg\Deprovisioned\$fam" -Name '' -Value ''}
        Edit-Registry -Path "$reg\InboxApplications\$full" -Remove
    }
}

foreach ($prov in @(Get-Provisioned)) {
    Write-Host "Deprovisioning: $($prov.PackageName)" -F DarkGray
    try {Remove-AppxProvisionedPackage -Online -PackageName $prov.PackageName -AllUsers -EA 1 >$null} catch {Write-Warning $_.Exception.Message}
}

foreach ($type in 'Bundle', 'Main,Framework,Optional') {
    foreach ($pkg in @(Get-Installed $type)) {
        if ($pkg.NonRemovable) {continue}
        Uninstall $pkg
        if (Wait-Removal $pkg.PackageFullName) {
            try {Remove-AppxPackage -Package $pkg.PackageFullName -EA 1} catch {Write-Warning $_.Exception.Message}
        }
    }
}

$failure = @()
$nonrem = @(Get-Installed | ? {$_.NonRemovable})
if ($nonrem.Count) {
    if ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -ne 'S-1-5-18') {
        $done = "$env:TEMP\appx_ti_$PID.done"
        $ps = $PSCommandPath.Replace("'", "''")
        $dn = $done.Replace("'", "''")
        $list = ($nonrem.Name | Select -Unique | % {"'" + $_.Replace("'", "''") + "'"}) -join ','
        RunAsTI 'powershell' '-EP' 'Bypass' '-C' "try {& '$ps' -Packages @($list)} finally {[IO.File]::WriteAllText('$dn','')}"
        for ($i = 0; $i -lt 240 -and !(Test-Path $done); $i++) {Start-Sleep -m 250}
        del $done -Force -EA 0
    } else {
        Add-Type $sqlite
        foreach ($pkg in $nonrem) {
            try {Uninstall-Inbox $pkg} catch {$failure += "$($pkg.PackageFullName): $($_.Exception.Message)"}
        }
    }
}

$left = @(
    $failure
    foreach ($prov in Get-Provisioned) {"Provisioned AppX package remains: $($prov.PackageName)"}
    foreach ($pkg in Get-Installed) {"Installed AppX package remains: $($pkg.PackageFullName)"}
)
if ($left.Count) {
    Write-Warning ($left -join [Environment]::NewLine)
    exit 1
}