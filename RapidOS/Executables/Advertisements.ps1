#Requires -RunAsAdministrator

param ([switch]$undo)

$file = 'SettingsExtensions.json'
$path = gci "$env:SystemRoot\SystemApps" -Filter $file -Recurse -EA 0 | ? {$_.FullName -like '*Client.Photon*'} | Select -First 1 -Expand FullName

if (!$path) {
    Write-Host "User is likely on Windows 10. Exiting..."
    exit
}

$bakdir = "$env:SystemRoot\RapidScripts"
$bak = "$bakdir\$file"

# ==============================
# Undo / Restore
# ==============================
if ($undo) {
    Unregister-ScheduledTask -TaskName 'Advertising' -Confirm:$false -EA 0
    del "$env:SystemRoot\RapidScripts\Playbook\Advertising.vbs" -Force -EA 0
    if (!(Test-Path $bak)) {
        Write-Host "Backup not found."
        exit
    }
} else {
    if (!(Test-Path "$env:SystemRoot\System32\Tasks\Advertising")) {
        $vbs = "$env:SystemRoot\RapidScripts\Playbook\Advertising.vbs"
        $run = 'CreateObject("WScript.Shell").Run "powershell.exe -NoP -EP Bypass -File ' + $env:SystemRoot + '\RapidScripts\Playbook\Advertisements.ps1", 0, False'
        mkdir ($vbs | Split-Path) -Force *>$null
        Set-Content $vbs $run -Encoding Default -EA 1
        $act = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument "`"$vbs`""
        $trig = New-ScheduledTaskTrigger -AtStartup
        $prin = New-ScheduledTaskPrincipal -UserId S-1-5-18 -LogonType Service -RunLevel Highest
        Register-ScheduledTask -TaskName 'Advertising' -Action $act -Trigger $trig -Principal $prin -Force
    }

    mkdir $bakdir -Force *>$null

    $ids = 'SubscriptionCard', 'SubscriptionCard_Enterprise', 'CopilotSubscriptionCard',
           'CopilotSubscriptionCard_Enterprise', 'XboxSubscriptionCard',
           'XboxSubscriptionCard_Enterprise', 'SignedOutCard', 'SignedOutCard_SecondPlace',
           'SignedOutCard_Enterprise_AAD', 'HomeSubscriptionHigherRankedCard',
           'SettingsPageYourMicrosoftAccount', 'SettingsPageAccountsPicture',
           'SettingsPageGroupAccounts', 'SettingsPageGroupAccounts_Home',
           'SettingsPageGroupHome', 'SettingsPageHome'

    $raw = [IO.File]::ReadAllText($path)
    $nl = if ($raw.Contains("`r`n")) {"`r`n"} else {"`n"}
    $lines = $raw.Split([string[]]@($nl), [StringSplitOptions]::None)

    $hit = $kind = $n = $hidden = 0
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line -like '*"hiddenPages"*') {
            $hidden = 1
            $hit = $kind = 0
        } elseif ($line -like '*"addedPages"*' -or $line -like '*"addedHomeCards"*' -or $line -like '*"updatedHomeCards"*') {
            $hidden = 0
            $hit = $kind = 0
        }

        if ($line -like '*"cardId"*' -or $line -like '*"pageId"*' -or ($hidden -and $line -like '*"pageGroupId"*')) {
            $hit = $kind = 0
            foreach ($id in $ids) {if ($line -like "*`"$id`"*") {$hit = 1}}
        }

        if ($hit -and $line -like '*"userAccountKind"*') {$kind = 1}

        if ($kind -and $line -like '*"include"*') {
            $idx = $line.IndexOf('[')
            if ($idx -lt 0 -or !$line.TrimEnd().EndsWith(']')) {exit}
            $clean = $line.Substring(0, $idx) + '[]'
            if ($clean -ne $line) {$n++}
            $lines[$i] = $clean
            $kind = 0
        }
    }

    if (!$n) {exit}
    if (!(Test-Path $bak)) {copy $path $bak -Force}
    $new = $lines -join $nl
}

'SystemSettings.exe', 'ShellExperienceHost.exe' | % {taskkill /f /im $_ *>$null}

$acl = Get-Acl $path
try {
    takeown /f $path /a *>$null
    icacls $path /grant *S-1-5-32-544:F /q *>$null
    if ($undo) {copy $bak $path -Force -EA 1} else {[IO.File]::WriteAllText($path, $new, [Text.UTF8Encoding]::new($false))}
} finally {
    $priv = [diagnostics.process].GetMember('SetPrivilege', 42)[0]
    if ($priv) {$priv.Invoke($null, @('SeRestorePrivilege', 2))}
    Set-Acl -Path $path -AclObject $acl -EA 1
}

if ($undo) {Write-Host "Restored original files."} else {Write-Host "Done." -F Green}