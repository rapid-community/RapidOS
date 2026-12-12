#Requires -RunAsAdministrator

param (
    [Parameter(Mandatory = $true, HelpMessage = 'Available options: Configure-DeviceInterrupts, Configure-Adapters, Configure-Drives, Configure-Audio')]
    [string[]]$Device
)

# === Check for VMs ===
if (Test-VM) {return}

function MessageSignaledInterrupt {
    $targets = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

    # === GPU ===
    $gpus = Get-CimInstance -ClassName Win32_PnPEntity -Filter "PNPDeviceID LIKE 'PCI\\%' AND ClassGuid='{4d36e968-e325-11ce-bfc1-08002be10318}' AND ConfigManagerErrorCode=0" -EA 0
    foreach ($gpu in $gpus) {[void]$targets.Add($gpu.PNPDeviceID)}

    # === USB ===
    $usb = Get-CimInstance -ClassName Win32_USBController -Filter "PNPDeviceID LIKE 'PCI\\%' AND ConfigManagerErrorCode!=22" -EA 0
    foreach ($u in $usb) {[void]$targets.Add($u.PNPDeviceID)}

    # === Audio ===
    $audio = Get-CimInstance -ClassName Win32_PnPEntity -Filter "PNPDeviceID LIKE 'PCI\\%' AND Service='HDAudBus' AND ConfigManagerErrorCode=0" -EA 0
    foreach ($a in $audio) {[void]$targets.Add($a.PNPDeviceID)}

    foreach ($id in $targets) {
        $msi = "HKLM\SYSTEM\CurrentControlSet\Enum\$id\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties"
        Edit-Registry -Path $msi -Name 'MSISupported' -Type DWord -Value 1
    }
}

function NetConfig {
    # ==============================
    # Variables
    # ==============================
    $laptop = Test-Laptop
    $val = if ($laptop) {'1'} else {'0'}
    $reg = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4D36E972-E325-11CE-BFC1-08002BE10318}'

    # ==============================
    # Adapters
    # ==============================
    $adapters = gci $reg -EA 0 | ? {$_.PSChildName -match '^\d{4}$'}
    $targets = @(foreach ($adapter in $adapters) {
        $path = "$reg\$($adapter.PSChildName)"
        $data = Get-ItemProperty -Path $path -EA 0
        $dev = $data.MatchingDeviceId
        if ([string]::IsNullOrWhiteSpace($dev) -or !$dev.StartsWith('PCI\', 'OrdinalIgnoreCase')) {continue}
        if ($dev -match 'VEN_([0-9A-F]{4})') {
            [pscustomobject]@{Path = $path; Id = $Matches[1].ToUpper()}
        }
    })
    if ($targets) {Export-RegState -Path @($targets.Path) -JsonPath "$env:SystemRoot\RapidScripts\Adapters.json"}
    foreach ($target in $targets) {
        $path = $target.Path
        $id = $target.Id

        # === Cleanup ===
        Edit-Registry -Path $path -Name '*SpeedDuplex' -Remove
        Edit-Registry -Path $path -Name 'SpeedDuplex' -Remove

        # ==============================
        # NDIS
        # ==============================
        # === Common ===
        $config = @{
            "*DeviceSleepOnDisconnect"="0"; "*EncapsulatedPacketTaskOffload"="1";
            "*EncapsulatedPacketTaskOffloadNvgre"="1"; "*EncapsulatedPacketTaskOffloadVxlan"="1";
            "*FlowControl"="0"; "*IPChecksumOffloadIPv4"="3"; "*IPsecOffloadV1IPv4"="3";
            "*IPsecOffloadV2"="3"; "*IPsecOffloadV2IPv4"="3"; "*LsoV1IPv4"="1";
            "*PMARPOffload"="1"; "*PMNSOffload"="1"; "*PMWiFiRekeyOffload"="1";
            "*PacketDirect"="1"; "*RscIPv4"="0"; "*RscIPv6"="0";
            "*TCPChecksumOffloadIPv4"="3"; "*TCPChecksumOffloadIPv6"="3";
            "*TCPUDPChecksumOffloadIPv4"="3"; "*TCPUDPChecksumOffloadIPv6"="3";
            "*UDPChecksumOffloadIPv4"="3"; "*UDPChecksumOffloadIPv6"="3";
            "*UdpRsc"="1"; "*UsoIPv4"="1"; "*UsoIPv6"="1"; "ForceRscEnabled"="0";
            "*EEE"="0"; "EEELinkAdvertisement"="0"
        }
        $str = @{"EnableGreenEthernet"="0"}

        # === Vendor ===
        switch ($id) {
            '8086' { # INTEL
                $map = @{
                    "*InterruptModeration"=$val; "*LsoV2IPv4"="1"; "*LsoV2IPv6"="1";
                    "*WakeOnMagicPacket"="0"; "*WakeOnPattern"="0"; "EnablePME"="0"; "LogLinkStateEvent"="0";
                    "WaitAutoNegComplete"="0"; "WakeOnLink"="0"; "DMACoalescing"="0";
                    "WakeFromS5"="0"; "WakeOn"="0"; "LinkNegotiationProcess"="0"; "WaitForValidPhyIDRead"="0";
                    "SleepWhileWaiting"="0"; "EnableETW"="0"; "OBFFEnabled"="0"; "I218DisablePLLShut"="1";
                    "I218DisablePLLShutGiga"="1"; "I219DisableK1Off"="1"; "ForceLtrValue"="0";
                    "EnableWakeOnManagmentOnTCO"="0"; "EnablePHYFlexibleSpeed"="0"; "EnablePHYWakeUp"="0";
                    "EnableD0PHYFlexibleSpeed"="0"; "EnableSavePowerNow"="0"; "SipsEnabled"="0"; "WakeOnFastStartup"="0";
                    "EnableD3ColdInS0"="0"; "*SSIdleTimeout"="0"; "SSIdleTimeoutMS"="0"; "LatencyToleranceReporting"="0";
                    "*VMQ"="0"; "VMQSupported"="0"; "EnableAdaptiveQueuing"="0"; "EnableCoalesce"="0"; "AllowFlowControlFrames"="0";
                    "StoreBadPackets"="0"; "*StoreBadPackets"="0"; "EnableTss"="1"; "*PriorityVLANTag"="0"
                }
                # === Desktop ===
                if (!$laptop) {
                    $map += @{
                        "DynamicLTR"="0";
                        "*ModernStandbyWoLMagicPacket"="0"; "*SelectiveSuspend"="0"; "EnableModernStandby"="0";
                        "EnablePowerManagement"="0"; "ForceWakeFromMagicPacketOnModernStandby"="0";
                        "EnableDisconnectedStandby"="0"; "*EnableDynamicPowerGating"="0";
                        "*NicAutoPowerSaver"="0"; "AutoPowerSaveModeEnabled"="0"; "DisableIntelRST"="1"
                    }
                }
                $config += $map
            }
            '10EC' { # REALTEK
                $map = @{
                    "*InterruptModeration"=$val; "*LsoV2IPv4"="0"; "*LsoV2IPv6"="0";
                    "*VMQ"="0"; "VMQSupported"="0"; "EnableAdaptiveQueuing"="0";
                    "EnableCoalesce"="0"; "AllowFlowControlFrames"="0"; "StoreBadPackets"="0";
                    "*StoreBadPackets"="0"; "EnableTss"="1"; "*PriorityVLANTag"="0";
                    "*WakeOnMagicPacket"="0"; "*WakeOnPattern"="0"; "*JumboPacket"="1514";
                    "*SSIdleTimeout"="0"; "*SSIdleTimeoutScreenOff"="0"; "CLKREQ"="0"; "EEEPlus"="0";
                    "EPSDRT"="0"; "PnPCapabilities"="24"
                }
                $str += @{"S5WakeOnLan"="0"; "WolShutdownLinkSpeed"="2"; "AdvancedEEE"="0"; "GPPSW"="0"; "GigaLite"="0"}
                # === Desktop ===
                if (!$laptop) {
                    $map += @{
                        "DynamicLTR"="0";
                        "*IdleRestriction"="1"; "*SelectiveSuspend"="0"; "*ModernStandbyWoLMagicPacket"="0";
                        "ASPM"="0"; "EnableAspm"="0"
                    }
                    $str += @{"PowerSavingMode"="0"; "PowerDownPll"="0"}
                }
                $config += $map
            }
            '15B3' { # MELLANOX
                $map = @{
                    "*InterruptModeration"=$val; "*LsoV2IPv4"="1"; "*LsoV2IPv6"="1";
                    "*SelectiveSuspend"="0"; "*NicAutoPowerSaver"="0"; "*JumboPacket"="1514"; "WakeOnPattern"="0";
                    "WakeOnMagicPacket"="0"; "FwTracerEnabled"="0"; "VfCpuMonEnable"="0"; "VFAllowedRelaxedOrdering"="0";
                    "*QOS"="0"; "AllowPacketDirect"="1"; "EnableGpuDirect"="1"; "RxIntModeration"="0";
                    "ThreadedDpcEnable"="0"; "TxIntModeration"="0"; "TxThreadedDpcEnable"="0"; "EnableCmAntiSpoofing"="0"
                }
                $config += $map
            }
            '11AB' { # MARVELL
                $map = @{
                    "*InterruptModeration"=$val; "*NicAutoPowerSaver"="0"; "*JumboPacket"="1514";
                    "WakeFromPowerOff"="0"; "WakeOnLink"="0"; "WakeOnPing"="0"; "WakeOnPattern"="0"; "WakeOnMagicPacket"="0"
                }
                if (!$laptop) {$map += @{"ThermalMonitoring"="0"}}
                $config += $map
            }
        }

        # === Apply ===
        foreach ($key in $config.Keys) {
            $type = if ($key.StartsWith('*')) {'String'} else {'DWord'}
            Edit-Registry -Path $path -Name $key -Type $type -Value $config[$key]
        }
        foreach ($key in $str.Keys) {
            Edit-Registry -Path $path -Name $key -Value $str[$key]
        }
    }

    # === Coalescing ===
    Set-NetOffloadGlobalSetting -ReceiveSegmentCoalescing Disable
    Set-NetOffloadGlobalSetting -PacketCoalescingFilter Disable
}

function DrivesConfiguration {
    try {
        $letter = $env:SystemDrive.Substring(0, 1)
        $disk = Get-Partition -DriveLetter $letter -EA 1 | Get-Disk -EA 1
        $pd = $disk | Get-PhysicalDisk -EA 1
    } catch {
        Write-Host "System drive media type is unconfirmed. $_"
        return
    }

    Add-Type @'
    using System;
    using System.Runtime.InteropServices;
    public class Media {
        [StructLayout(LayoutKind.Sequential)]
        struct QUERY {public int PropertyId; public int QueryType;}
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern IntPtr CreateFile(string name, uint access, uint share, IntPtr sec, uint mode, uint flags, IntPtr template);
        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool DeviceIoControl(IntPtr dev, uint ioctl, byte[] inBuf, uint inLen, byte[] outBuf, uint outLen, ref uint returned, IntPtr overlapped);
        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool CloseHandle(IntPtr h);
        public static int NoSeekPenalty(string device) {
            IntPtr h = CreateFile(device, 0, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
            if (h == IntPtr.Zero) {return -1;}
            if (h.ToInt64() == -1) {return -1;}
            try {
                byte[] q = new byte[16];
                BitConverter.GetBytes((int)7).CopyTo(q, 0);
                byte[] outBuf = new byte[12];
                uint returned = 0;
                if (!DeviceIoControl(h, 0x2D1400, q, (uint)q.Length, outBuf, (uint)outBuf.Length, ref returned, IntPtr.Zero)) {return -1;}
                if (BitConverter.ToBoolean(outBuf, 8)) {return 0;}
                return 1;
            } finally {CloseHandle(h);}
        }
    }
'@

    $ssd = if ($disk -and $pd -and @($disk).Count -eq 1 -and @($pd).Count -eq 1 -and
        $disk.BusType -notin 'RAID', 'Spaces', 'Virtual', 'File Backed Virtual' -and
        $pd.BusType -notin 'RAID', 'Spaces', 'Virtual', 'File Backed Virtual') {
        if ($pd.BusType -eq 'NVMe') {$true}
        else {
            switch ($pd.MediaType) {
                'SSD' {$true}
                {$_ -in 'HDD', 'SCM'} {$false}
                default {
                    $penalty = [Media]::NoSeekPenalty('\\.\PhysicalDrive' + $disk.Number)
                    if ($penalty -eq 1) {$true} elseif ($penalty -eq 0) {$false}
                }
            }
        }
    }

    # ==============================
    # Apply if the drive is an SSD
    # ==============================
    if ($ssd) {
        Write-Host "Configuring SSD..."

        # === Hibernation by device type ===
        if (!(Test-Laptop)) {
            powercfg /h off
            Edit-Registry -Path 'HKLM\SOFTWARE\Policies\Microsoft\Windows\System' -Name 'HiberbootEnabled' -Type DWord -Value 0
            Edit-Registry -Path 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -Name 'HiberbootEnabled' -Type DWord -Value 0
            Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\FlyoutMenuSettings' -Name 'ShowHibernateOption' -Type DWord -Value 0
            Edit-Registry -Path 'HKLM\SYSTEM\CurrentControlSet\Control\Power' -Name 'HibernateEnabled' -Type DWord -Value 0
        } else {
            powercfg /h /type reduced
        }

        # === Enable TRIM support ===
        fsutil behavior set disabledeletenotify 0 *>$null

        Disable-ScheduledTask -TaskPath "\Microsoft\Windows\Data Integrity Scan\" -TaskName "Data Integrity Scan" *>$null
    } else {
        Write-Host $(if ($null -eq $ssd) {'System drive type unknown; SSD settings skipped.'} else {"System drive is $($pd.MediaType); SSD settings skipped."})
        if ($null -eq $ssd) {return}
    }

    # === Optimize system drive ===
    Get-Volume -DriveLetter $letter | Optimize-Volume
}

function AudioPowerSettings {
    if (Test-Laptop) {return}

    $reg = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e96c-e325-11ce-bfc1-08002be10318}'
    $val = [byte[]](0x00, 0x00, 0x00, 0x00)

    $entries = gci $reg -EA 0 | ? {$_.PSChildName -match '^\d{4}$'}
    foreach ($entry in $entries) {
        $path = "$reg\$($entry.PSChildName)\PowerSettings"
        if (!(Test-Path $path)) {continue}

        Edit-Registry -Path $path -Name 'ConservationIdleTime' -Type Binary -Value $val
        Edit-Registry -Path $path -Name 'PerformanceIdleTime' -Type Binary -Value $val
    }
}

foreach ($arg in $Device) {
    switch ($arg) {
        "Configure-DeviceInterrupts" {MessageSignaledInterrupt}
        "Configure-Adapters" {NetConfig}
        "Configure-Drives" {DrivesConfiguration}
        "Configure-Audio" {AudioPowerSettings}
        default {Write-Host "Error: Invalid argument `"$arg`"" -F Red}
    }
}