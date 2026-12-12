param (
    [string[]]$Software,
    [ValidateSet('Install', 'Download')]
    [string]$Mode = 'Install',
    [switch]$DeleteProfiles
)

if ($PSVersionTable.PSVersion.Major -eq 5) {$Script:ProgressPreference = 'SilentlyContinue'}
$PSDefaultParameterValues['Invoke-WebRequest:UseBasicParsing'] = $true

function BrowserLink($browser, $key) {
    try {
        if (!$script:links) {$script:links = Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/rapid-community/RapidOS/links/browsers.json' -EA 1 | ConvertFrom-Json -EA 1}
        return [string]$script:links.$browser.$key
    } catch {return $null}
}

function Install-Browser {
    param (
        [switch]$Brave,
        [switch]$Vivaldi,
        [switch]$Firefox,
        [switch]$Chrome,
        [switch]$Edge,
        [switch]$Helium,
        [switch]$Thorium,
        [switch]$Mercury,
        [ValidateSet('Install', 'Download')]
        [string]$Mode = 'Install'
    )

    if (!(Test-Internet)) {Write-Host 'Internet connection required.' -F Red; $script:fail = 1; return}

    function Download($urls, $out) {
        $list = @($urls | ? {$_} | Select -Unique)
        for ($i = 0; $i -lt 3; $i++) {
            foreach ($u in $list) {
                del $out -Force -EA 0
                try {Invoke-WebRequest -Uri $u -OutFile $out -EA 1; return $true} catch {del $out -Force -EA 0}
            }
            Start-Sleep -s 10
        }
        Write-Host 'Download failed.' -F Red
        $script:fail = 1
        return $false
    }

    function Setup($file, $arglist, [int[]]$ok = @(0, 3010)) {
        $proc = Start-Process -FilePath $file -ArgumentList $arglist -PassThru -Wait -EA 0
        if (!$proc -or $null -eq $proc.ExitCode -or $proc.ExitCode -notin $ok) {
            Write-Warning "Installer failed ($($proc.ExitCode))."
            $script:fail = 1
            return $false
        }
        return $true
    }

    $temp = $env:TEMP
    $download = "$env:SystemRoot\RapidScripts\Deferred"
    if ($Mode -eq 'Download') {mkdir $download -Force *>$null}

    switch ($true) {
        $Brave {
            Write-Host "--- Install Brave Browser ---" -F Green
            $arch = Get-Specs -Arch
            $name = if ($arch -eq 'arm64') {'BraveBrowserStandaloneSetupArm64.exe'} else {'BraveBrowserStandaloneSetup.exe'}
            $exe = "$temp\$name"

            if (!(Test-Path $exe) -or $Mode -eq 'Download') {
                Write-Host "Downloading Brave..." -F DarkGray
                $src1 = if ($arch -eq 'arm64') {'https://laptop-updates.brave.com/latest/winarm64'} else {'https://laptop-updates.brave.com/latest/winx64'}
                $src2 = "https://github.com/brave/brave-browser/releases/latest/download/$name"
                if (!(Download @($src1, $src2, (BrowserLink 'brave' $arch)) $exe)) {return}
            }

            if ($Mode -eq 'Download') {copy $exe "$download\$name" -Force; Write-Host "Done."; return}

            Write-Host "Installing Brave..." -F DarkGray
            if (Setup $exe @('/silent', '/install')) {Write-Host "Done."}
        }

        $Vivaldi {
            Write-Host "--- Install Vivaldi ---" -F Green
            $arch = Get-Specs -Arch
            $pattern = if ($arch -eq 'arm64') {'href="(https://downloads\.vivaldi\.com/stable/Vivaldi\.[\d.]+\.arm64\.exe)"'} else {'href="(https://downloads\.vivaldi\.com/stable/Vivaldi\.[\d.]+\.x64\.exe)"'}
            $url = try {if ((Invoke-WebRequest -Uri 'https://vivaldi.com/download/' -EA 1).Content -match $pattern) {$Matches[1]}} catch {$null}
            $fallback = BrowserLink 'vivaldi' $arch
            if (!$url) {$url = $fallback}
            if (!$url) {Write-Host 'Failed to parse Vivaldi download link.' -F Red; $script:fail = 1; return}

            $name = Split-Path -Path $url -Leaf
            $exe = "$temp\$name"

            if (!(Test-Path $exe) -or $Mode -eq 'Download') {
                Write-Host "Downloading Vivaldi..." -F DarkGray
                if (!(Download @($url, $fallback) $exe)) {return}
            }

            if ($Mode -eq 'Download') {copy $exe "$download\$name" -Force; Write-Host "Done."; return}

            Write-Host "Installing Vivaldi..." -F DarkGray
            if (Setup $exe @('--vivaldi-silent', '--do-not-launch-chrome')) {Write-Host "Done."}
        }

        $Chrome {
            Write-Host "--- Install Google Chrome ---" -F Green
            $arch = Get-Specs -Arch
            $name = if ($arch -eq 'arm64') {'googlechromestandaloneenterprise_Arm64.msi'} else {'googlechromestandaloneenterprise64.msi'}
            $exe = "$temp\$name"

            if (!(Test-Path $exe) -or $Mode -eq 'Download') {
                Write-Host "Downloading Chrome..." -F DarkGray
                if (!(Download @("https://dl.google.com/dl/chrome/install/$name", (BrowserLink 'chrome' $arch)) $exe)) {return}
            }

            if ($Mode -eq 'Download') {copy $exe "$download\$name" -Force; Write-Host "Done."; return}

            Write-Host "Installing Chrome..." -F DarkGray
            if (Setup 'msiexec.exe' "/i `"$exe`" /qn /norestart" @(0, 1638, 3010)) {Write-Host "Done."}
        }

        $Firefox {
            Write-Host "--- Install Mozilla Firefox ---" -F Green
            $arch = Get-Specs -Arch
            $src = if ($arch -eq 'arm64') {'https://download.mozilla.org/?product=firefox-latest-ssl&os=win64-aarch64'} else {'https://download.mozilla.org/?product=firefox-latest-ssl&os=win64'}
            $name = 'FirefoxSetup.exe'
            $exe = "$temp\$name"

            if (!(Test-Path $exe) -or $Mode -eq 'Download') {
                Write-Host "Downloading Firefox..." -F DarkGray
                if (!(Download @($src, (BrowserLink 'firefox' $arch)) $exe)) {return}
            }

            if ($Mode -eq 'Download') {copy $exe "$download\$name" -Force; Write-Host "Done."; return}

            Write-Host "Installing Firefox..." -F DarkGray
            if (Setup $exe @('/S', '/ALLUSERS=1')) {Write-Host "Done."}
        }

        $Edge {
            Write-Host "--- Install Microsoft Edge ---" -F Green
            $arch = Get-Specs -Arch
            $name = 'EdgeSetup.msi'
            $exe = "$temp\$name"

            $data = Invoke-WebRequest -Uri 'https://edgeupdates.microsoft.com/api/products' -EA 0 | ConvertFrom-Json -EA 0
            $entry = ($data | ? Product -eq 'Stable').Releases | ? {$_.Platform -eq 'Windows' -and $_.Architecture -eq $arch -and $_.Artifacts.Count -ne 0} | Select -First 1
            $fallback = BrowserLink 'edge' $arch
            $ver = if ($entry) {$entry.ProductVersion} else {''}
            $src = if ($entry) {$entry.Artifacts[0].Location} else {$fallback}
            if (!$src) {Write-Host 'Failed to fetch Edge version.' -F Red; $script:fail = 1; return}

            if (!(Test-Path $exe) -or $Mode -eq 'Download') {
                Write-Host "Downloading Microsoft Edge $ver..." -F DarkGray
                if (!(Download @($src, $fallback) $exe)) {return}
            }

            if ($Mode -eq 'Download') {copy $exe "$download\$name" -Force; Write-Host "Done."; return}

            Write-Host "Installing Microsoft Edge..." -F DarkGray
            if (Setup 'msiexec.exe' "/i `"$exe`" /quiet /norestart" @(0, 1638, 3010)) {Write-Host "Done."}
        }

        $Helium {
            Write-Host "--- Install Helium Browser ---" -F Green
            $arch = Get-Specs -Arch
            $src = try {(ParseGit -Repo 'imputnet/helium-windows' -Latest).Assets | ? {$_ -like "*_${arch}-installer.exe"} | Select -First 1} catch {$null}
            $fallback = BrowserLink 'helium' $arch
            if (!$src) {$src = $fallback}
            if (!$src) {Write-Host 'Failed to locate Helium installer.' -F Red; $script:fail = 1; return}

            $name = Split-Path $src -Leaf
            $exe = "$temp\$name"

            if (!(Test-Path $exe) -or $Mode -eq 'Download') {
                Write-Host "Downloading Helium..." -F DarkGray
                if (!(Download @($src, $fallback) $exe)) {return}
            }

            if ($Mode -eq 'Download') {copy $exe "$download\$name" -Force; Write-Host "Done."; return}

            Write-Host "Installing Helium..." -F DarkGray
            if (Setup $exe @('/S', '/SYSTEM')) {Write-Host "Done."}
        }

        $Thorium {
            Write-Host "--- Install Thorium Browser ---" -F Green
            $arch = Get-Specs -Arch
            $key = if ($arch -eq 'arm64') {'arm64'} else {CpuInstructions -Best}
            $pattern = if ($key -eq 'arm64') {'*ARM64*installer.exe'} else {"*_${key}_*installer.exe"}
            $git = $null
            foreach ($repo in 'gz83/thorium', 'Alex313031/Thorium-Win') {
                try {$git = (ParseGit -Repo $repo -Limit 30).Assets | ? {$_ -like $pattern} | Select -First 1} catch {}
                if ($git) {break}
            }
            $fallback = BrowserLink 'thorium' $key
            $primary = if ($git) {$git} else {$fallback}
            if (!$primary) {Write-Host 'Failed to locate Thorium installer.' -F Red; $script:fail = 1; return}

            $name = Split-Path $primary -Leaf
            $exe = "$temp\$name"

            if (!(Test-Path $exe) -or $Mode -eq 'Download') {
                Write-Host "Downloading Thorium..." -F DarkGray
                if (!(Download @($git, $fallback) $exe)) {return}
            }

            if ($Mode -eq 'Download') {copy $exe "$download\$name" -Force; Write-Host "Done."; return}

            Write-Host "Installing Thorium..." -F DarkGray
            if (Setup $exe @('--silent', '--do-not-launch-chrome', '--system-level')) {Write-Host "Done."}
        }

        $Mercury {
            Write-Host "--- Install Mercury Browser ---" -F Green
            if ((Get-Specs -Arch) -eq 'arm64') {Write-Host 'Mercury browser has no Windows ARM64 release.' -F Red; $script:fail = 1; return}
            $cpu = CpuInstructions -Best
            $git = try {(ParseGit -Repo 'Alex313031/Mercury' -Limit 10).Assets | ? {$_ -like "*_win64_$($cpu)_installer.exe"} | Select -First 1} catch {$null}
            $fallback = BrowserLink 'mercury' $cpu
            $primary = if ($git) {$git} else {$fallback}
            if (!$primary) {Write-Host 'Failed to locate Mercury installer.' -F Red; $script:fail = 1; return}

            $name = Split-Path $primary -Leaf
            $exe = "$temp\$name"

            Write-Host "Downloading Mercury..." -F DarkGray
            if (!(Download @($git, $fallback) $exe)) {return}

            if ($Mode -eq 'Download') {copy $exe "$download\$name" -Force; Write-Host "Done."; return}

            Write-Host "Installing Mercury..." -F DarkGray
            if (Setup $exe @('/S')) {
                Get-ScheduledTask | ? {$_.TaskName -like "*Mercury*"} | Disable-ScheduledTask *>$null
                Write-Host "Done."
            }
        }
    }
}

function Optimize-Browser {
    param ([switch]$Edge, [switch]$Brave, [switch]$Firefox, [switch]$Chrome)

    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

    function Merge ($dest, $src) {
        if (!$dest) {return}
        foreach ($prop in $src.PSObject.Properties) {
            $key = $prop.Name; $val = $prop.Value
            if ($dest.PSObject.Properties[$key]) {
                if ($val -is [pscustomobject] -and $dest.$key -is [pscustomobject]) {Merge $dest.$key $val}
                else {$dest.$key = $val}
            } else {
                $dest | Add-Member -Name $key -Value $val -MemberType NoteProperty
            }
        }
    }

    function Write-Config($path, $cfg) {
        $utf8 = [Text.UTF8Encoding]::new($false)
        if (Test-Path $path) {
            try {
                $existing = Get-Content $path -Raw -Encoding UTF8 -EA 1 | ConvertFrom-Json
                Merge $existing $cfg
                [IO.File]::WriteAllText($path, ($existing | ConvertTo-Json -Depth 10), $utf8)
                return
            } catch {}
        }
        [IO.File]::WriteAllText($path, ($cfg | ConvertTo-Json -Depth 10), $utf8)
    }

    if ($Edge) {
        Write-Host "Setting up Edge..."

        if ($admin) {
            # === Privacy & QoL policies ===
            $cfg = @{
                "StartupBoostEnabled"                  = 0; "MicrosoftEdgeInsiderPromotionEnabled" = 0
                "BingAdsSuppression"                   = 1; "ShowMicrosoftRewards"                 = 0
                "BackgroundModeEnabled"                = 0; "WebWidgetAllowed"                     = 0
                "EdgeAssetDeliveryServiceEnabled"      = 0; "DiagnosticData"                       = 0
                "WalletDonationEnabled"                = 0; "SpotlightExperiencesAndRecommendationsEnabled" = 0
                "PromotionalTabsEnabled"               = 0; "NewTabPageHideDefaultTopSites"        = 0
                "PersonalizationReportingEnabled"      = 0; "NewTabPagePrerenderEnabled"           = 0
                "NewTabPageQuickLinksEnabled"          = 0; "ShowAcrobatSubscriptionButton"        = 0
                "HideFirstRunExperience"               = 1; "ConfigureDoNotTrack"                  = 1
                "UserFeedbackAllowed"                  = 0; "ShowRecommendationsEnabled"           = 0
                "AlternateErrorPagesEnabled"           = 0; "NewTabPageAppLauncherEnabled"         = 0
                "EdgeCollectionsEnabled"               = 0; "NewTabPageContentEnabled"             = 0
            }

            $edgekey = "HKLM\SOFTWARE\Policies\Microsoft\Edge"
            $mskey = "HKLM\SOFTWARE\Microsoft"
            $extpath = "HKLM\SOFTWARE\Policies\Microsoft\Edge\ExtensionInstallForcelist"
            $extval = "odfafepnkmbhccpbejgmiehpchacaeak"

            foreach ($setting in $cfg.GetEnumerator()) {
                Edit-Registry -Path $edgekey -Name $setting.Key -Type DWord -Value $setting.Value
            }

            Edit-Registry -Path $mskey -Name "DoNotUpdateToEdgeWithChromium" -Type DWord -Value 1
            Edit-Registry -Path $extpath -Name 1 -Value $extval
        }
        
        # === Disable Edge tasks ===
        Get-ScheduledTask | ? {$_.TaskName -like "*Edge*"} | Disable-ScheduledTask *>$null
        Get-CimInstance Win32_StartupCommand | ? {$_.Name -like "*Edge*"} | % {Edit-Registry -Path "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run" -Name $_.Name -Type Binary -Value ([byte[]](0x03,0,0,0,0,0,0,0))}

        Write-Host "Done."
    }

    if ($Brave) {
        Write-Host "Setting up Brave..."

        # === Paths ===
        $dir = "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data"
        $prefs = "$dir\Default\Preferences"
        $state = "$dir\Local State"

        del "$env:ProgramFiles\BraveSoftware\Brave-Browser\Application\initial_preferences" -Force 2>&1 | Out-Null
        mkdir "$dir\Default" -Force *>$null

        # === Setup preferences ===
        $cfg = @'
{
  "brave": {
    "brave_vpn": {"show_button": false},
    "ai_chat": {
      "context_menu_enabled": false,
      "show_toolbar_button": false,
      "toolbar_button_opens_full_page": false
    },
    "new_tab_page": {
      "hide_all_widgets": true,
      "show_brave_news": false,
      "show_stats": false,
      "show_together": false,
      "show_brave_vpn": false
    },
    "p3a": {"enabled": false, "notice_acknowledged": true},
    "rewards": {
      "inline_tip_buttons_enabled": false,
      "show_brave_rewards_button_in_location_bar": false
    },
    "show_side_panel_button": false,
    "sidebar": {
      "sidebar_show_option": 3
    },
    "stats": {"reporting_enabled": false},
    "wallet": {"show_wallet_icon_on_toolbar": false},
    "webtorrent_enabled": false,
    "shields": {"advanced_view_enabled": true},
    "enable_window_closing_confirm": false
  },
  "browser": {
    "first_run_finished": true,
    "has_seen_welcome_page": true,
    "enable_window_closing_confirm": false
  },
  "enable_do_not_track": true,
  "media_router": {
    "enable_media_router": false
  },
  "user_experience_metrics": {"reporting_enabled": false},
  "privacy_sandbox": {
    "m1": {
      "ad_measurement_enabled": false,
      "fledge_enabled": false,
      "topics_enabled": false
    }
  },
  "profile": {
    "content_settings": {
      "exceptions": {
        "cosmeticFiltering": {
          "*,*": {"last_modified": "13393343067023163", "setting": 2},
          "*https://firstparty": {"last_modified": "13393343067023139", "setting": 2}
        },
        "shieldsAds": {"*,*": {"last_modified": "13393343067023092", "setting": 2}}
      }
    },
    "safety_hub_menu_notifications": {
      "extensions": {"isCurrentlyActive": false},
      "passwords": {"isCurrentlyActive": false},
      "safe-browsing": {"isCurrentlyActive": false},
      "unused-site-permissions": {"isCurrentlyActive": false}
    }
  }
}
'@ | ConvertFrom-Json

        Write-Config $prefs $cfg

        # === Setup local state ===
        $cfg = @'
{
  "background_mode": {"enabled": false},
  "brave": {
    "p3a": {"enabled": false},
    "stats": {"reporting_enabled": false}
  },
  "p3a": {"enabled": false},
  "stats": {"reporting_enabled": false},
  "user_experience_metrics": {"reporting_enabled": false}
}
'@ | ConvertFrom-Json

        Write-Config $state $cfg

        # === Privacy policies ===
        if ($admin) {
            $policies = @{
                "SafeBrowsingExtendedReportingEnabled"    = 0
                "SafeBrowsingSurveysEnabled"              = 0
                "UrlKeyedAnonymizedDataCollectionEnabled" = 0
                "FeedbackSurveysEnabled"                  = 0
                "DomainReliabilityAllowed"                = 0
                "PrivacySandboxPromptEnabled"             = 0
                "CloudReportingEnabled"                   = 0
                "CloudProfileReportingEnabled"            = 0
                "UserFeedbackAllowed"                     = 0
                "UrlKeyedMetricsAllowed"                  = 0
                "LegacyTechReportAllowlist"               = 0
            }

            foreach ($setting in $policies.GetEnumerator()) {
                Edit-Registry -Path "HKLM\SOFTWARE\Policies\BraveSoftware\Brave" -Name $setting.Key -Type DWord -Value $setting.Value
            }
        }

        # === Disable tasks ===
        Get-ScheduledTask | ? {$_.TaskName -like "*Brave*"} | Disable-ScheduledTask *>$null
        Get-CimInstance Win32_StartupCommand | ? {$_.Name -like "*brave*"} | % {Edit-Registry -Path "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run" -Name $_.Name -Type Binary -Value ([byte[]](0x03,0,0,0,0,0,0,0))}

        Write-Host "Done."
    }

    if ($Firefox) {
        if (!$admin) {Write-Host "This action requires admin privileges"; return}
        Write-Host "Setting up Firefox..."

        # === Locate firefox ===
        $paths = "$env:LOCALAPPDATA\Mozilla Firefox", "$env:ProgramFiles\Mozilla Firefox", "${env:ProgramFiles(x86)}\Mozilla Firefox"
        $exe = $null
        foreach ($p in $paths) {if (Test-Path "$p\firefox.exe") {$exe = "$p\firefox.exe"; break}}
        if (!$exe) {return}
        $install = Split-Path $exe -Parent

        $policies = @'
{
  "policies": {
    "DisableTelemetry": true,
    "DisableFirefoxStudies": true,
    "DisablePocket": true,
    "DisableFormHistory": true,
    "CaptivePortal": false,
    "FirefoxHome": {
      "SponsoredTopSites": false,
      "SponsoredPocket": false
    },
    "ExtensionSettings": {
      "uBlock0@raymondhill.net": {
        "install_url": "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi",
        "installation_mode": "normal_installed"
      }
    }
  }
}
'@
        $policies = $policies | ConvertFrom-Json
        $dist = "$install\distribution"
        mkdir $dist -Force 2>&1 | Out-Null

        Write-Config "$dist\policies.json" $policies

        # === Define settings ===
        $keys = @(
            'browser.startup.page', 'browser.aboutConfig.showWarning', 'browser.fixup.alternate.enabled',
            'browser.search.suggest.enabled', 'browser.sessionstore.privacy_level', 'browser.shell.checkDefaultBrowser',
            'browser.urlbar.quicksuggest.enabled', 'browser.urlbar.speculativeConnect.enabled', 'browser.urlbar.trimURLs',
            'dom.security.https_only_mode', 'browser.tabs.crashReporting.sendReport', 'network.predictor.enabled',
            'network.prefetch-next', 'browser.bookmarks.editDialog.maxRecentFolders', 'browser.bookmarks.max_backups',
            'browser.bookmarks.showMobileBookmarks', 'browser.download.autohideButton', 'browser.download.folderList',
            'browser.pagethumbnails.capturing_disabled', 'browser.search.context.loadInBackground', 'browser.startup.preXulSkeletonUI',
            'browser.tabs.tabMinWidth', 'browser.tabs.warnOnClose', 'browser.tabs.warnOnCloseOtherTabs',
            'browser.tabs.warnOnOpen', 'browser.urlbar.autoFill', 'browser.newtabpage.activity-stream.asrouter.userprefs.cfr.addons',
            'browser.newtabpage.activity-stream.asrouter.userprefs.cfr.features', 'privacy.trackingprotection.enabled',
            'privacy.trackingprotection.socialtracking.enabled', 'browser.contentblocking.category'
        )
        $vals = @(
            3, $false, $false,
            $false, 2, $false,
            $false, $false, $false,
            $true, $false, $false,
            $false, 12, 2,
            $true, $false, 2,
            $true, $true, $false,
            120, $false, $false,
            $false, $false, $false,
            $false, $true,
            $true, 'strict'
        )

        # === AutoConfig ===
        $cfg = "// Firefox AutoConfig`n"
        for ($i = 0; $i -lt $keys.Count; $i++) {
            $v = $vals[$i]
            $fmt = if ($v -is [bool]) {$v.ToString().ToLower()} elseif ($v -is [int]) {$v} else {"`"$v`""}
            $cfg += "defaultPref(`"$($keys[$i])`", $fmt);`n"
        }

        mkdir "$install\defaults\pref" -Force 2>&1 | Out-Null

        $js = "pref(`"general.config.filename`", `"mozilla.cfg`");`npref(`"general.config.obscure_value`", 0);"
        $ascii = [Text.ASCIIEncoding]::new()

        [IO.File]::WriteAllText("$install\defaults\pref\local-settings.js", $js, $ascii)
        [IO.File]::WriteAllText("$install\mozilla.cfg", $cfg, $ascii)

        # === Profile injection ===
        $profdir = "$env:APPDATA\Mozilla\Firefox\Profiles"
        if ((Test-Path $profdir) -and !(Get-Process firefox -EA 0)) {
            $mark1 = '// Config start'
            $mark2 = '// Config end'

            $block = "`n$mark1`n"
            for ($i = 0; $i -lt $keys.Count; $i++) {
                $v = $vals[$i]
                $fmt = if ($v -is [bool]) {$v.ToString().ToLower()} elseif ($v -is [int]) {$v} else {"`"$v`""}
                $block += "user_pref(`"$($keys[$i])`", $fmt);`n"
            }
            $block += "$mark2`n"

            $utf8 = [Text.UTF8Encoding]::new($false)
            foreach ($prof in gci $profdir -Directory -EA 0) {
                $prefs = "$($prof.FullName)\prefs.js"
                if (!(Test-Path $prefs)) {continue}

                $content = [IO.File]::ReadAllText($prefs, $utf8)
                $start = $content.IndexOf($mark1)
                if ($start -ge 0) {
                    $end = $content.IndexOf($mark2, $start)
                    $after = if ($end -ge 0) {$content.Substring($end + $mark2.Length).TrimStart("`r`n")} else {''}
                    $content = $content.Substring(0, $start).TrimEnd("`r`n")
                    if ($after) {$content = "$content`n$after"}
                }
                [IO.File]::WriteAllText($prefs, $content.TrimEnd("`r`n") + $block, $utf8)
            }
        }

        # === Disable tasks ===
        Get-ScheduledTask | ? {$_.TaskName -like "*Firefox*"} | Disable-ScheduledTask -EA 0 *>$null

        Write-Host "Done."
    }

    if ($Chrome) {
        Write-Host "Setting up Chrome..."

        # === Paths ===
        $dir = "$env:LOCALAPPDATA\Google\Chrome\User Data"
        $prefs = "$dir\Default\Preferences"
        $state = "$dir\Local State"

        del "$env:ProgramFiles\Google\Chrome\Application\initial_preferences" -Force 2>&1 | Out-Null
        mkdir "$dir\Default" -Force *>$null

        # === Setup preferences ===
        $cfg = @'
{
  "ntp": {
    "num_personal_suggestions": 2
  },
  "privacy_sandbox": {
    "m1": {
      "ad_measurement_enabled": false,
      "fledge_enabled": false,
      "topics_enabled": false,
      "row_notice_acknowledged": true
    }
  },
  "privacy_guide": {
    "viewed": true
  },
  "browser": {
    "has_seen_welcome_page": true,
    "default_browser_infobar_declined_count": 1
  },
  "feature_notifications_enabled": false
}
'@ | ConvertFrom-Json

        Write-Config $prefs $cfg

        # === Setup local state ===
        $cfg = @'
{
  "background_mode": {
    "enabled": false
  },
  "browser": {
    "first_run_finished": true,
    "default_browser_declined_count": 3,
    "pin_infobar_times_shown": 1
  },
  "feature_notifications_enabled": false,
  "profile": {
    "info_cache": {
      "Default": {
        "enterprise_label": ""
      }
    }
  },
  "user_experience_metrics": {
    "reporting_enabled": false
  }
}
'@ | ConvertFrom-Json

        Write-Config $state $cfg

        # === Privacy policies ===
        if ($admin) {
            $policies = @{
                "PrivacySandboxPromptEnabled"             = 0
                "UrlKeyedAnonymizedDataCollectionEnabled" = 0
                "WebRtcEventLogCollectionAllowed"         = 0
                "CloudReportingEnabled"                   = 0
            }

            foreach ($setting in $policies.GetEnumerator()) {
                Edit-Registry -Path "HKLM\SOFTWARE\Policies\Google\Chrome" -Name $setting.Key -Type DWord -Value $setting.Value
            }

            Edit-Registry -Path "HKLM\SOFTWARE\Policies\Google\Chrome\ExtensionInstallForcelist" -Name 1 -Value "ddkjiahejlhfcafbddmgiahcphecmpfh;https://clients2.google.com/service/update2/crx"
        }

        # === Disable tasks ===
        Get-ScheduledTask | ? {$_.TaskName -like "*Google*"} | Disable-ScheduledTask *>$null

        Write-Host "Done."
    }
}

<# Disabled placeholder, needs fixing #>
function Install-NET3.5 {
    Write-Host "--- Install .NET Framework 3.5 ---" -F Green

    $status = Get-WindowsOptionalFeature -Online -FeatureName NetFx3 -EA 0
    if ($status.State -in 'Enabled', 'EnablePending') {Write-Host ".NET Framework 3.5 is already installed."; return}
    if (!(Test-Internet)) {Write-Host "Internet connection required." -F Red; return}

    $arch = switch (Get-Specs -Arch) {
        'arm64' {'arm64'}
        'x64' {'amd64'}
        default {Write-Host 'Unsupported architecture.' -F Red; return}
    }

    Write-Host "Enabling feature..." -F DarkGray
    foreach ($svc in 'cryptsvc', 'bits', 'wuauserv', 'TrustedInstaller') {Start-Service -Name $svc -EA 0}
    Enable-WindowsOptionalFeature -Online -FeatureName NetFx3 -All -NoRestart -EA 0 *>$null

    $status = Get-WindowsOptionalFeature -Online -FeatureName NetFx3 -EA 0
    if ($status.State -notin 'Enabled', 'EnablePending') {
        $build = [int](Get-Specs -Build).Split('.')[0]
        $file = switch ($build) {
            19045 {'19045'}
            22621 {'22621'}
            22631 {'22631'}
            {$_ -in 26100, 26200, 26300} {'26100-26300'}
            default {Write-Host "Unsupported build ($build)." -F Red; return}
        }
        $src = "https://download.rapid-community.ru/files/components/NetFx3_${arch}_${file}.cab"
        $dir = $env:TEMP
        $cab = "$dir\Microsoft-Windows-NetFx3-OnDemand-Package~31bf3856ad364e35~${arch}~~.cab"
        del $cab -Force -EA 0
        Invoke-WebRequest -Uri $src -OutFile $cab -EA 1
        Add-WindowsPackage -Online -PackagePath $cab -NoRestart -IgnoreCheck -EA 0 *>$null
        $status = Get-WindowsOptionalFeature -Online -FeatureName NetFx3 -EA 0
        if ($status.State -notin 'Enabled', 'EnablePending') {
            Enable-WindowsOptionalFeature -Online -FeatureName NetFx3 -All -NoRestart -LimitAccess -Source $dir -EA 1 *>$null
        }
    }

    $status = Get-WindowsOptionalFeature -Online -FeatureName NetFx3 -EA 0
    if ($status.State -eq 'Enabled') {Write-Host "Done."}
    elseif ($status.State -eq 'EnablePending') {Write-Host "Done. Restart required."}
    else {Write-Host 'Failed to enable .NET Framework 3.5.' -F Red}
}

function Install-DirectX {
    Write-Host "--- Install DirectX ---" -F Green

    if (!(Test-Internet)) {Write-Host "Internet connection required." -F Red; return}

    $temp = $env:TEMP
    $exe = "$temp\directx_Jun2010_redist.exe"
    $extract = "$temp\directx"

    Write-Host "Downloading DirectX package..." -F DarkGray
    Invoke-WebRequest -Uri 'https://download.microsoft.com/download/8/4/A/84A35BF1-DAFE-4AE8-82AF-AD2AE20B6B14/directx_Jun2010_redist.exe' -OutFile $exe -EA 0

    Write-Host "Extracting files..." -F DarkGray
    Start-Process -FilePath $exe -ArgumentList "/Q /C /T:`"$extract`"" -Win 1 -Wait -EA 0

    Write-Host "Installing DirectX..." -F DarkGray
    Start-Process -FilePath "$extract\DXSETUP.exe" -ArgumentList '/silent' -Win 1 -Wait -EA 0

    Write-Host "Done."
}

function Install-VCRedist {
    Write-Host "--- Install Visual C++ Redistributables ---" -F Green

    if (!(Test-Internet)) {Write-Host "Internet connection required." -F Red; return}

    $temp = "$env:SystemRoot\Temp"

    Write-Host "Downloading packages..." -F DarkGray
    Invoke-WebRequest -Uri 'https://download.microsoft.com/download/8/B/4/8B42259F-5D70-43F4-AC2E-4B208FD8D66A/vcredist_x86.exe' -OutFile "$temp\vcredist2005_x86.exe" -EA 0
    Invoke-WebRequest -Uri 'https://download.microsoft.com/download/8/B/4/8B42259F-5D70-43F4-AC2E-4B208FD8D66A/vcredist_x64.exe' -OutFile "$temp\vcredist2005_x64.exe" -EA 0
    Invoke-WebRequest -Uri 'https://download.microsoft.com/download/5/D/8/5D8C65CB-C849-4025-8E95-C3966CAFD8AE/vcredist_x86.exe' -OutFile "$temp\vcredist2008_x86.exe" -EA 0
    Invoke-WebRequest -Uri 'https://download.microsoft.com/download/5/D/8/5D8C65CB-C849-4025-8E95-C3966CAFD8AE/vcredist_x64.exe' -OutFile "$temp\vcredist2008_x64.exe" -EA 0
    Invoke-WebRequest -Uri 'https://download.microsoft.com/download/1/6/5/165255E7-1014-4D0A-B094-B6A430A6BFFC/vcredist_x86.exe' -OutFile "$temp\vcredist2010_x86.exe" -EA 0
    Invoke-WebRequest -Uri 'https://download.microsoft.com/download/1/6/5/165255E7-1014-4D0A-B094-B6A430A6BFFC/vcredist_x64.exe' -OutFile "$temp\vcredist2010_x64.exe" -EA 0
    Invoke-WebRequest -Uri 'https://download.microsoft.com/download/1/6/B/16B06F60-3B20-4FF2-B699-5E9B7962F9AE/VSU_4/vcredist_x86.exe' -OutFile "$temp\vcredist2012_x86.exe" -EA 0
    Invoke-WebRequest -Uri 'https://download.microsoft.com/download/1/6/B/16B06F60-3B20-4FF2-B699-5E9B7962F9AE/VSU_4/vcredist_x64.exe' -OutFile "$temp\vcredist2012_x64.exe" -EA 0
    Invoke-WebRequest -Uri 'https://download.microsoft.com/download/2/e/6/2e61cfa4-993b-4dd4-91da-3737cd5cd6e3/vcredist_x86.exe' -OutFile "$temp\vcredist2013_x86.exe" -EA 0
    Invoke-WebRequest -Uri 'https://download.microsoft.com/download/2/e/6/2e61cfa4-993b-4dd4-91da-3737cd5cd6e3/vcredist_x64.exe' -OutFile "$temp\vcredist2013_x64.exe" -EA 0
    Invoke-WebRequest -Uri 'https://aka.ms/vs/17/release/vc_redist.x86.exe' -OutFile "$temp\vcredist2015_2017_2019_2022_x86.exe" -EA 0
    Invoke-WebRequest -Uri 'https://aka.ms/vs/17/release/vc_redist.x64.exe' -OutFile "$temp\vcredist2015_2017_2019_2022_x64.exe" -EA 0

    Write-Host "Installing..." -F DarkGray
    Start-Process -FilePath "$temp\vcredist2005_x86.exe" -ArgumentList '/Q /C:"msiexec /i vcredist.msi /qn /norestart"' -Wait -Win 1 -EA 0
    Start-Process -FilePath "$temp\vcredist2005_x64.exe" -ArgumentList '/Q /C:"msiexec /i vcredist.msi /qn /norestart"' -Wait -Win 1 -EA 0
    Start-Process -FilePath "$temp\vcredist2008_x86.exe" -ArgumentList '/q' -Wait -Win 1 -EA 0
    Start-Process -FilePath "$temp\vcredist2008_x64.exe" -ArgumentList '/q' -Wait -Win 1 -EA 0
    Start-Process -FilePath "$temp\vcredist2010_x86.exe" -ArgumentList '/quiet /norestart' -Wait -Win 1 -EA 0
    Start-Process -FilePath "$temp\vcredist2010_x64.exe" -ArgumentList '/quiet /norestart' -Wait -Win 1 -EA 0
    Start-Process -FilePath "$temp\vcredist2012_x86.exe" -ArgumentList '/quiet /norestart' -Wait -Win 1 -EA 0
    Start-Process -FilePath "$temp\vcredist2012_x64.exe" -ArgumentList '/quiet /norestart' -Wait -Win 1 -EA 0
    Start-Process -FilePath "$temp\vcredist2013_x86.exe" -ArgumentList '/quiet /norestart' -Wait -Win 1 -EA 0
    Start-Process -FilePath "$temp\vcredist2013_x64.exe" -ArgumentList '/quiet /norestart' -Wait -Win 1 -EA 0
    Start-Process -FilePath "$temp\vcredist2015_2017_2019_2022_x86.exe" -ArgumentList '/quiet /norestart' -Wait -Win 1 -EA 0
    Start-Process -FilePath "$temp\vcredist2015_2017_2019_2022_x64.exe" -ArgumentList '/quiet /norestart' -Wait -Win 1 -EA 0

    Write-Host "Done."
}

function Install-MediaExtensions {
    Write-Host "--- Install HEIF & HEVC ---" -F Green

    if (!(Test-Internet)) {Write-Host "Internet connection required." -F Red; return}
    if (!(Get-AppxPackage -Name 'Microsoft.Windows.Photos' -EA 0)) {Write-Host 'Photos app missing.' -F DarkGray; return}

    $fe3 = 'https://fe3cr.delivery.mp.microsoft.com/ClientWebService/client.asmx'
    $arch = if ((Get-Specs -Arch) -eq 'arm64') {'ARM64'} else {'AMD64'}
    $apps = [ordered]@{'Microsoft.HEIFImageExtension' = '9PMMSR1CGPWG'; 'Microsoft.HEVCVideoExtension' = '9N4WGH0Z6VHQ'}
    $soap = {
        param ($u, $a, $b)
        $t0 = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        $t1 = (Get-Date).ToUniversalTime().AddMinutes(5).ToString('yyyy-MM-ddTHH:mm:ssZ')
        $xml = "<s:Envelope xmlns:a=`"http://www.w3.org/2005/08/addressing`" xmlns:s=`"http://www.w3.org/2003/05/soap-envelope`"><s:Header><a:Action s:mustUnderstand=`"1`">http://www.microsoft.com/SoftwareDistribution/Server/ClientWebService/$a</a:Action><a:MessageID>urn:uuid:$([guid]::NewGuid())</a:MessageID><a:To s:mustUnderstand=`"1`">$u</a:To><o:Security s:mustUnderstand=`"1`" xmlns:o=`"http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd`"><u:Timestamp xmlns:u=`"http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd`"><u:Created>$t0</u:Created><u:Expires>$t1</u:Expires></u:Timestamp><wuws:WindowsUpdateTicketsToken wsu:id=`"ClientMSA`" xmlns:wsu=`"http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd`" xmlns:wuws=`"http://schemas.microsoft.com/msus/2014/10/WindowsUpdateAuthorization`"><TicketType Name=`"AAD`" Version=`"1.0`" Policy=`"MBI_SSL`"><User></User></TicketType></wuws:WindowsUpdateTicketsToken></o:Security></s:Header><s:Body>$b</s:Body></s:Envelope>"
        [xml](Invoke-WebRequest $u -Method Post -ContentType 'application/soap+xml; charset=utf-8' -Body $xml -EA 1).Content
    }

    $cats = @{}; $ce = $null; $ck = $null
    try {
        $dc = Invoke-RestMethod "https://displaycatalog.mp.microsoft.com/v7.0/products?bigIds=$($apps.Values -join ',')&market=US&languages=en-us" -EA 1
        foreach ($p in $dc.Products) {$cats[$p.ProductId] = $p.DisplaySkuAvailabilities[0].Sku.Properties.Packages[0].FulfillmentData.WuCategoryId}
        $t0 = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        $cr = & $soap $fe3 'GetCookie' "<GetCookie xmlns=`"http://www.microsoft.com/SoftwareDistribution/Server/ClientWebService`"><oldCookie><Expiration>$t0</Expiration></oldCookie><lastChange>$t0</lastChange><currentTime>$t0</currentTime><protocolVersion>1.81</protocolVersion></GetCookie>"
        $ce = $cr.GetElementsByTagName('Expiration')[0].InnerText
        $ck = $cr.GetElementsByTagName('EncryptedData')[0].InnerText
    } catch {}

    foreach ($name in $apps.Keys) {
        try {
            if (Get-AppxPackage -Name $name -EA 0) {Write-Host "`"$name`" already installed." -F DarkGray; continue}

            $url = $null; $cat = $cats[$apps[$name]]
            if ($cat -and $ck) {
                try {
                    $dev = "E:BranchReadinessLevel=CBB&amp;FlightRing=Retail&amp;InstallLanguage=en-US&amp;OSUpgType=CleanInstall&amp;InstallationType=Client&amp;OSSkuId=48&amp;App=WU&amp;OSArchitecture=$arch&amp;DeviceFamily=Windows.Desktop"
                    $sync = "<SyncUpdates xmlns=`"http://www.microsoft.com/SoftwareDistribution/Server/ClientWebService`"><cookie><Expiration>$ce</Expiration><EncryptedData>$ck</EncryptedData></cookie><parameters><ExpressQuery>false</ExpressQuery><InstalledNonLeafUpdateIDs><int>1</int><int>2</int><int>3</int><int>11</int><int>19</int><int>2359974</int><int>5169044</int><int>8788830</int><int>23110993</int><int>23110994</int><int>23110995</int><int>23110996</int><int>23110999</int><int>23111000</int><int>23111001</int><int>23111002</int><int>23111003</int><int>23111004</int></InstalledNonLeafUpdateIDs><SkipSoftwareSync>false</SkipSoftwareSync><NeedTwoGroupOutOfScopeUpdates>true</NeedTwoGroupOutOfScopeUpdates><FilterAppCategoryIds><CategoryIdentifier><Id>$cat</Id></CategoryIdentifier></FilterAppCategoryIds><TreatAppCategoryIdsAsInstalled>true</TreatAppCategoryIdsAsInstalled><AlsoPerformRegularSync>false</AlsoPerformRegularSync><ComputerSpec></ComputerSpec><ExtendedUpdateInfoParameters><XmlUpdateFragmentTypes><XmlUpdateFragmentType>Extended</XmlUpdateFragmentType></XmlUpdateFragmentTypes><Locales><string>en-US</string></Locales></ExtendedUpdateInfoParameters><ClientPreferredLanguages><string>en-US</string></ClientPreferredLanguages><ProductsParameters><SyncCurrentVersionOnly>false</SyncCurrentVersionOnly><DeviceAttributes>$dev</DeviceAttributes><CallerAttributes>Interactive=1;IsSeeker=1;Acquisition=1;caller=Acquisition;</CallerAttributes><Products></Products></ProductsParameters></parameters></SyncUpdates>"
                    $r1 = & $soap $fe3 'SyncUpdates' $sync
                    $best = $r1.GetElementsByTagName('UpdateInfo') | % {
                        $x = [xml]("<root>$($_.Xml)</root>")
                        $m = $x.SelectSingleNode('//AppxMetadata[@IsAppxBundle="true"]')
                        if ($m -and $m.PackageMoniker -like "$name*_neutral_*") {
                            $id = $x.SelectSingleNode('//UpdateIdentity')
                            [pscustomobject]@{Ver = [version]$m.PackageMoniker.Split('_')[1]; Id = $id.UpdateID; Rev = $id.RevisionNumber}
                        }
                    } | Sort-Object Ver -Descending | Select-Object -First 1

                    if ($best) {
                        $ext = "<GetExtendedUpdateInfo2 xmlns=`"http://www.microsoft.com/SoftwareDistribution/Server/ClientWebService`"><updateIDs><UpdateIdentity><UpdateID>$($best.Id)</UpdateID><RevisionNumber>$($best.Rev)</RevisionNumber></UpdateIdentity></updateIDs><infoTypes><XmlUpdateFragmentType>FileUrl</XmlUpdateFragmentType></infoTypes><deviceAttributes>$dev</deviceAttributes></GetExtendedUpdateInfo2>"
                        $r2 = & $soap "$fe3/secured" 'GetExtendedUpdateInfo2' $ext
                        $url = $r2.GetElementsByTagName('Url') | % {$_.InnerText} | ? {$_ -like 'http://tlu.dl.delivery.mp.microsoft.com/*'} | Select-Object -First 1
                    }
                } catch {}
            }

            if (!$url) {$url = "https://download.rapid-community.ru/files/extensions/$name.appxbundle"}

            $file = "$env:TEMP\$name.appxbundle"
            del $file -Force -EA 0

            Write-Host "Downloading $name.appxbundle..." -F DarkGray
            Invoke-WebRequest -Uri $url -OutFile $file -EA 1

            Write-Host "Installing $name..." -F DarkGray
            Add-AppxPackage -Path $file -EA 1
        } catch {
            Write-Host $_.Exception.Message -F Red
        }
    }

    Write-Host "Done."
}

function WinAPI {
    Add-Type @'
    using System;
    using System.ComponentModel;
    using System.Diagnostics;
    using System.IO;
    using System.Runtime.InteropServices;
    using System.Text;

    namespace WinAPI {
        public static class DeleteFiles {
            [StructLayout(LayoutKind.Sequential)]
            private struct IO_COUNTERS {
                public ulong ReadOperationCount, WriteOperationCount, OtherOperationCount;
                public ulong ReadTransferCount, WriteTransferCount, OtherTransferCount;
            }
            [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
            public static extern bool MoveFileEx(string lpExistingFileName, string lpNewFileName, int dwFlags);
            [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
            public static extern IntPtr GetModuleHandle(string lpModuleName);
            [DllImport("user32.dll", CharSet = CharSet.Unicode)]
            public static extern int LoadString(IntPtr hInstance, uint uID, StringBuilder lpBuffer, int nBufferMax);
            [DllImport("shell32.dll", ExactSpelling = true)]
            public static extern void SHChangeNotify(uint wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);
            [DllImport("cldapi.dll", CharSet = CharSet.Unicode)]
            public static extern int CfUnregisterSyncRoot(string SyncRootPath);
            [DllImport("cldapi.dll")]
            private static extern int CfSetPinState(IntPtr FileHandle, int PinState, int PinFlags, IntPtr Overlapped);
            [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
            private static extern IntPtr CreateFileW(string lpFileName, uint dwDesiredAccess, uint dwShareMode, IntPtr lpSecurityAttributes, uint dwCreationDisposition, uint dwFlagsAndAttributes, IntPtr hTemplateFile);
            [DllImport("kernel32.dll", SetLastError = true)]
            private static extern bool CloseHandle(IntPtr hObject);
            [DllImport("kernel32.dll", SetLastError = true)]
            private static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, int dwProcessId);
            [DllImport("kernel32.dll", SetLastError = true)]
            private static extern bool GetProcessIoCounters(IntPtr hProcess, out IO_COUNTERS lpIoCounters);

            private static string LongPath(string p, bool force = false) {
                if (string.IsNullOrEmpty(p) || p.StartsWith(@"\\?\", StringComparison.Ordinal)) return p;
                if (!force && p.Length < 248) return p;
                if (p.Length < 248) p = Path.GetFullPath(p);
                if (p.StartsWith(@"\\", StringComparison.Ordinal)) return @"\\?\UNC\" + p.Substring(2);
                return @"\\?\" + p;
            }

            public static bool MarkFileDelete(string src) {return MoveFileEx(LongPath(src), null, 4);}

            public static void Purge(string path) {
                if (string.IsNullOrEmpty(path)) return;
                string lp = LongPath(path, true);
                try {
                    FileAttributes a = File.GetAttributes(lp);
                    bool isDir = (a & FileAttributes.Directory) != 0;
                    bool isReparse = (a & FileAttributes.ReparsePoint) != 0;
                    if (isDir && !isReparse) {
                        string[] entries = Directory.GetFileSystemEntries(lp);
                        for (int i = 0; i < entries.Length; i++) Purge(entries[i]);
                    }
                    if (!isReparse && (a & FileAttributes.ReadOnly) != 0) File.SetAttributes(lp, FileAttributes.Normal);
                    if (isDir) Directory.Delete(lp, false); else File.Delete(lp);
                } catch (FileNotFoundException) {return;}
                catch (DirectoryNotFoundException) {return;}
                catch (IOException) {MarkFileDelete(path);}
                catch (UnauthorizedAccessException) {MarkFileDelete(path);}
            }

            public static int PinItem(string path) {
                IntPtr h = CreateFileW(LongPath(path), 0x00000180u, 7, IntPtr.Zero, 3, 0x02000000u, IntPtr.Zero);
                if (h == new IntPtr(-1)) return unchecked((int)(0x80070000u | (uint)Marshal.GetLastWin32Error()));
                try {return CfSetPinState(h, 1, 0, IntPtr.Zero);}
                finally {CloseHandle(h);}
            }

            public static long GetProviderIoBytes() {
                long sum = 0;
                foreach (string name in new[] {"OneDrive", "OneDrive.Sync.Service"}) {
                    Process[] procs;
                    try {procs = Process.GetProcessesByName(name);}
                    catch (InvalidOperationException) {continue;}
                    catch (Win32Exception) {continue;}
                    foreach (Process p in procs) {
                        try {
                            IntPtr hp = OpenProcess(0x1000u, false, p.Id);
                            if (hp == IntPtr.Zero) continue;
                            try {
                                IO_COUNTERS io;
                                if (GetProcessIoCounters(hp, out io)) sum += unchecked((long)(io.ReadTransferCount + io.WriteTransferCount + io.OtherTransferCount));
                            } finally {CloseHandle(hp);}
                        } finally {p.Dispose();}
                    }
                }
                return sum;
            }
        }
    }
'@ *>$null
}

function Uninstall-Edge {
    param ([switch]$DeleteProfiles)

    Write-Host '--- Uninstall Microsoft Edge ---' -F Green
    WinAPI

    $appguid = '{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}'
    $pdfid = '{3A84F9C2-6164-485C-A7D9-4B27F8AC009E}'
    $bhoid = '{1FD49718-1D00-4B19-AF5F-070AF6D5D54C}'
    $uwp = "$env:SystemRoot\SystemApps\Microsoft.MicrosoftEdge_8wekyb3d8bbwe"
    $pf86 = if (${env:ProgramFiles(x86)}) {${env:ProgramFiles(x86)}} else {$env:ProgramFiles}
    $sysroots = @("$pf86\Microsoft\Edge", "$env:ProgramFiles\Microsoft\Edge") | Select -Unique
    $appx = 'Microsoft.MicrosoftEdge', 'Microsoft.MicrosoftEdge.Stable', 'Microsoft.MicrosoftEdgeDevToolsClient', 'Microsoft.Edge.GameAssist'
    $procs = 'msedge', 'msedge_proxy', 'pwahelper', 'elevation_service', 'notification_helper', 'ie_to_edge_stub', 'platform_experiences_helper', 'EdgeGameAssist'

    $runproc = {
        param ([string]$file, [string]$arglist, [int]$ms)
        try {
            $proc = Start-Process -FilePath $file -ArgumentList $arglist -PassThru -Win 1 -EA 1
            if (!$proc) {return -1}
            if (!$proc.WaitForExit($ms)) {
                taskkill /f /t /pid $proc.Id *>$null
                return -2
            }
            $proc.ExitCode
        } catch {return -1}
    }

    # Filter by name before .Path to avoid Win32Exception on protected PIDs while sparing WebView2, EdgeCore, and Dev/Beta/Canary
    $stopedge = {
        Stop-Service -Name 'MicrosoftEdgeElevationService' -Force -EA 0
        foreach ($p in (Get-Process -Name ($procs + 'setup') -EA 0)) {
            $ppath = try {$p.Path} catch [ComponentModel.Win32Exception] {$null} catch [InvalidOperationException] {$null}
            if ($p.ProcessName -eq 'setup') {
                if ($ppath -and $ppath -like '*\Microsoft\Edge\*') {taskkill /f /pid $p.Id *>$null}
            } elseif (!$ppath -or ($ppath -notlike '*\EdgeWebView\*' -and $ppath -notlike '*\EdgeCore\*' -and $ppath -notlike '*\Edge SxS\*' -and $ppath -notlike '*\Edge Dev\*' -and $ppath -notlike '*\Edge Beta\*')) {
                taskkill /f /pid $p.Id *>$null
            }
        }
    }

    $psreg = {param ([string]$p) if ($p.StartsWith('Registry::', 'OrdinalIgnoreCase')) {$p} else {"Registry::$p"}}

    $cursid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $userdirs = [Collections.Generic.List[string]]::new()
    foreach ($prof in @(Get-CimInstance Win32_UserProfile -EA 0)) {
        if (!$prof.Special -and $prof.LocalPath -and (Test-Path -LiteralPath $prof.LocalPath) -and $userdirs -notcontains $prof.LocalPath) {
            $userdirs.Add($prof.LocalPath)
        }
    }
    if ($env:USERPROFILE -and (Test-Path -LiteralPath $env:USERPROFILE) -and $userdirs -notcontains $env:USERPROFILE) {$userdirs.Add($env:USERPROFILE)}

    # WebView2 Runtime and EdgeUpdate register MSI GUIDs too; match Stable Edge only
    $msi = [Collections.Generic.List[string]]::new()
    foreach ($root in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
                      'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
                      'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
                      'HKCU:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall') {
        foreach ($entry in @(gci $root -EA 0)) {
            if ($entry.PSChildName -notlike '{????????-????-????-????-????????????}') {continue}
            $props = Get-ItemProperty $entry.PSPath -EA 0
            $dn = [string]$props.DisplayName
            if (($dn -eq 'Microsoft Edge' -or ($dn -like 'Microsoft Edge*' -and $dn -notmatch 'WebView|Update|Dev|Beta|Canary|SxS')) -and
                [string]$props.UninstallString -like '*MsiExec.exe*' -and $msi -notcontains $entry.PSChildName) {
                $msi.Add($entry.PSChildName)
            }
        }
    }

    # ClientState\UninstallArguments holds --msi and --channel=stable flags needed by setup.exe
    $uninst = [Collections.Generic.List[hashtable]]::new()
    foreach ($csp in "HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\ClientState\$appguid",
                     "HKLM:\SOFTWARE\Microsoft\EdgeUpdate\ClientState\$appguid",
                     "HKCU:\SOFTWARE\Microsoft\EdgeUpdate\ClientState\$appguid") {
        $cs = Get-ItemProperty $csp -EA 0
        if ($cs.UninstallString) {
            $exe = [Environment]::ExpandEnvironmentVariables(([string]$cs.UninstallString).Trim().Trim('"'))
            if ($exe -and (Test-Path -LiteralPath $exe)) {$uninst.Add(@{exe = $exe; args = [string]$cs.UninstallArguments})}
        }
    }
    foreach ($ukey in 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft Edge',
                      'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft Edge',
                      'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft Edge') {
        $up = Get-ItemProperty $ukey -EA 0
        if ($up.UninstallString -and $up.UninstallString -notlike '*MsiExec.exe*' -and ([string]$up.UninstallString) -match '"?([^"]+?setup\.exe)"?\s*(.*)$') {
            $exe = [Environment]::ExpandEnvironmentVariables($Matches[1].Trim())
            if ($exe -and (Test-Path -LiteralPath $exe)) {$uninst.Add(@{exe = $exe; args = $Matches[2].Trim()})}
        }
    }

    $approots = [Collections.Generic.List[string]]::new()
    foreach ($sr in $sysroots) {$approots.Add("$sr\Application")}
    foreach ($pd in $userdirs) {$approots.Add("$pd\AppData\Local\Microsoft\Edge\Application")}
    foreach ($ar in $approots) {
        if (!(Test-Path -LiteralPath $ar)) {continue}
        foreach ($vd in @(gci -LiteralPath $ar -Directory -EA 0)) {
            $item = "$($vd.FullName)\Installer\setup.exe"
            if (Test-Path -LiteralPath $item) {
                $level = if ($item -notlike '*\AppData\Local\*') {'--system-level'} else {'--user-level'}
                $uninst.Add(@{exe = $item; args = "--uninstall --msedge $level --channel=stable --verbose-logging"})
            }
        }
    }

    $checkappx = {
        foreach ($pkg in @(Get-AppxPackage -AllUsers -EA 0)) {if ($pkg.Name -in $appx) {return $true}}
        foreach ($prov in @(Get-AppxProvisionedPackage -Online -EA 0)) {if ($prov.DisplayName -in $appx) {return $true}}
        return $false
    }
    $hasappx = & $checkappx
    $hasdirs = $false
    foreach ($sr in $sysroots) {if (Test-Path -LiteralPath $sr) {$hasdirs = $true; break}}
    if (!$hasdirs) {
        foreach ($pd in $userdirs) {
            $target = if ($DeleteProfiles) {"$pd\AppData\Local\Microsoft\Edge"} else {"$pd\AppData\Local\Microsoft\Edge\Application"}
            if (Test-Path -LiteralPath $target) {$hasdirs = $true; break}
        }
    }
    $hasreg = (Test-Path "HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\$appguid") -or
              (Test-Path "HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\ClientState\$appguid") -or
              (Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Services\MicrosoftEdgeElevationService')

    if (!$msi.Count -and !$uninst.Count -and !$hasappx -and !$hasdirs -and !$hasreg) {
        Write-Host 'Edge likely already uninstalled.' -F DarkGray
        return
    }

    Write-Host 'Stopping Edge...' -F DarkGray
    $wasrunning = @()
    foreach ($s in 'edgeupdate', 'edgeupdatem') {
        $svc = Get-Service -Name $s -EA 0
        if ($svc -and $svc.Status -eq 'Running') {
            $wasrunning += $s
            Stop-Service -Name $s -Force -EA 0
        }
    }

    try {
        & $stopedge

        $sb = [Text.StringBuilder]::new(255)
        [WinAPI.DeleteFiles]::LoadString([WinAPI.DeleteFiles]::GetModuleHandle('shell32.dll'), 5387, $sb, $sb.Capacity) *>$null
        $verb = $sb.ToString()
        $tbdir = "$env:APPDATA\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar"
        $tblinks = @()
        if ($verb) {
            $shell = New-Object -ComObject Shell.Application -EA 0
            if ($shell) {
                $unpinned = $false
                try {
                    foreach ($ns in $tbdir, 'shell:::{4234d49b-0245-4df3-b780-3893943456e1}') {
                        if ($ns -eq $tbdir -and !(Test-Path -LiteralPath $tbdir)) {continue}
                        $folder = $shell.NameSpace($ns)
                        if (!$folder) {continue}
                        foreach ($it in @($folder.Items())) {
                            $tp = if ($ns -eq $tbdir -and $it.IsLink) {$it.GetLink.Path} else {''}
                            $match = if ($ns -eq $tbdir) {
                                (($it.Name -in 'Microsoft Edge', 'Microsoft Edge.lnk') -and $tp -notlike '*\Edge SxS\*') -or ($tp -like '*\Microsoft\Edge\*' -and $tp -like '*msedge.exe')
                            } else {
                                $it.Path -eq 'MSEdge' -or ($it.Name -eq 'Microsoft Edge' -and $it.Path -notmatch 'Canary|Dev|Beta')
                            }
                            if (!$match) {continue}
                            foreach ($v in @($it.Verbs())) {
                                if ($v.Name -eq $verb) {$v.DoIt(); $unpinned = $true}
                            }
                            if ($ns -eq $tbdir) {$tblinks += $it.Path}
                        }
                    }
                    if ($unpinned) {Start-Sleep -m 250}
                } finally {[Runtime.InteropServices.Marshal]::FinalReleaseComObject($shell) *>$null}
            }
        }

        $failmsi = @()
        if ($msi.Count -or $uninst.Count) {
            Write-Host 'Uninstalling Edge...' -F DarkGray
            # MicrosoftEdge key is TI-owned; RunAsTI spawns async from admin, so poll for completion
            $runti = {
                param ([string[]]$cmdargs, [scriptblock]$done)
                RunAsTI @cmdargs
                for ($i = 0; $i -lt 50 -and !(& $done); $i++) {Start-Sleep -m 100}
            }

            $wureg = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\MicrosoftEdge'
            $wubak = $null
            $wukey = Get-Item "Registry::$wureg" -EA 0
            if ($wukey) {
                $wubak = $wukey.GetValue('WindowsUpdateApplied', $null)
                $wukey.Dispose()
            }

            $haduwp = Test-Path $uwp; $uwpcreated = $false
            try {
                if ($null -ne $wubak -and $wubak -ne 0) {
                    & $runti @('reg', 'delete', $wureg, '/v', 'WindowsUpdateApplied', '/f') {$null -eq (Get-ItemProperty "Registry::$wureg" -Name 'WindowsUpdateApplied' -EA 0)}
                }
                if (!(Test-Path "$uwp\MicrosoftEdge.exe")) {
                    try {
                        if (!$haduwp) {[IO.Directory]::CreateDirectory($uwp) *>$null}
                        [IO.File]::WriteAllBytes("$uwp\MicrosoftEdge.exe", [byte[]]@())
                        $uwpcreated = $true
                    } catch {
                        Write-Warning "Legacy UWP stub skipped: $($_.Exception.Message)"
                    }
                }

                # msiexec spawns setup.exe from System32 so Gate 1 passes even in EEA where direct setup.exe exits 532
                foreach ($id in $msi) {
                    if ((& $runproc 'msiexec.exe' "/qn /X$id REBOOT=ReallySuppress /norestart" 120000) -ne 0) {$failmsi += $id}
                }

                $ran = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                $sysgate = $false
                foreach ($u in $uninst) {
                    $issys = $u.exe -notlike '*\AppData\Local\*'
                    if (($issys -and $sysgate) -or !(Test-Path -LiteralPath $u.exe) -or !$ran.Add($u.exe)) {continue}
                    $fullargs = $u.args.Trim()
                    if ($fullargs -notlike '*--force-uninstall*') {$fullargs = "$fullargs --force-uninstall".Trim()}
                    if ($DeleteProfiles -and $fullargs -notlike '*--delete-profile*') {$fullargs = "$fullargs --delete-profile".Trim()}
                    $ex = & $runproc $u.exe $fullargs 120000
                    if ($issys -and $ex -in 93, 532) {$sysgate = $true}
                }
            } finally {
                if ($null -ne $wubak -and $wubak -ne 0) {
                    & $runti @('reg', 'add', $wureg, '/v', 'WindowsUpdateApplied', '/t', 'REG_DWORD', '/d', ([string][int]$wubak), '/f') {$null -ne (Get-ItemProperty "Registry::$wureg" -Name 'WindowsUpdateApplied' -EA 0)}
                }
                if ($uwpcreated) {
                    del "$uwp\MicrosoftEdge.exe" -Force -EA 0
                    if (!$haduwp -and (Test-Path $uwp) -and !(gci $uwp -Force -EA 0)) {del $uwp -Force -Recurse -EA 0}
                }
            }
        }

        if ($hasappx -and ($msi.Count -or $uninst.Count)) {$hasappx = & $checkappx}
        if ($hasappx) {
            Write-Host 'Removing AppX packages...' -F DarkGray
            try {
                $global:LASTEXITCODE = 0
                & "$env:SystemRoot\RapidScripts\Playbook\AppX.ps1" -Packages $appx
                if ($LASTEXITCODE) {Write-Warning "AppX removal failed ($LASTEXITCODE)."}
            } catch {Write-Warning $_.Exception.Message}
        }

        Write-Host 'Cleaning registry and files...' -F DarkGray
        foreach ($sr in $sysroots) {
            $peh = "$sr\Application\PlatformExperiencesHelper\platform_experiences_helper.exe"
            if (Test-Path -LiteralPath $peh) {& $runproc $peh 'uninstall' 20000 *>$null}
        }
        & $stopedge

        foreach ($sr in $sysroots) {[WinAPI.DeleteFiles]::Purge($sr)}
        foreach ($pd in $userdirs) {
            $loc = "$pd\AppData\Local\Microsoft\Edge"
            if ($DeleteProfiles) {
                [WinAPI.DeleteFiles]::Purge($loc)
            } elseif (Test-Path -LiteralPath $loc) {
                [WinAPI.DeleteFiles]::Purge("$loc\Application")
                [WinAPI.DeleteFiles]::Purge("$loc\Temp")
                if (!(gci -LiteralPath $loc -Force -EA 0)) {[WinAPI.DeleteFiles]::Purge($loc)}
            }
        }

        $links = @(
            "$([Environment]::GetFolderPath('CommonDesktopDirectory'))\Microsoft Edge.lnk",
            "$([Environment]::GetFolderPath('CommonStartMenu'))\Microsoft Edge.lnk",
            "$([Environment]::GetFolderPath('CommonPrograms'))\Microsoft Edge.lnk"
        ) + $tblinks
        foreach ($pd in $userdirs) {
            $links += "$pd\Desktop\Microsoft Edge.lnk",
                      "$pd\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Microsoft Edge.lnk",
                      "$pd\AppData\Roaming\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar\Microsoft Edge.lnk"
        }
        foreach ($lnk in ($links | Select -Unique)) {[WinAPI.DeleteFiles]::Purge($lnk)}

        sc.exe delete MicrosoftEdgeElevationService *>$null

        # Guard shared extensions so third-party PDF previewers, protocol redirectors, WebView2, EdgeCore, and Dev/Beta/Canary survive
        $rmowned = {
            param ([string]$classroot)
            $pdfshell = "$classroot\.pdf\ShellEx\{8895b1c6-b41f-4c1c-a562-0d564250836f}"
            $k = Get-Item (& $psreg $pdfshell) -EA 0
            if ($k) {
                $def = $k.GetValue('', $null)
                $k.Dispose()
                if ($def -eq $pdfid) {Edit-Registry -Path $pdfshell -Remove}
            }
            foreach ($cid in $pdfid, '{B54934CD-71A6-4698-BDC2-AFEA5B86504C}') {
                foreach ($sub in "CLSID\$cid", "WOW6432Node\CLSID\$cid") {
                    $cp = "$classroot\$sub"
                    if (Test-Path (& $psreg $cp)) {
                        $sv = (Get-ItemProperty (& $psreg "$cp\InprocServer32") -Name '(default)' -EA 0).'(default)'
                        if (!$sv -or (($sv -like '*\Microsoft\Edge\*' -or $sv -like '*msedge*') -and $sv -notlike '*\EdgeWebView\*' -and $sv -notlike '*\EdgeCore\*' -and $sv -notlike '*\Edge SxS\*' -and $sv -notlike '*\Edge Dev\*' -and $sv -notlike '*\Edge Beta\*')) {
                            Edit-Registry -Path $cp -Remove
                        }
                    }
                }
            }
            $proto = "$classroot\microsoft-edge"
            if (Test-Path (& $psreg $proto)) {
                $cmd = (Get-ItemProperty (& $psreg "$proto\shell\open\command") -Name '(default)' -EA 0).'(default)'
                if (!$cmd -or (($cmd -like '*\Microsoft\Edge\*' -or $cmd -like '*msedge.exe*') -and $cmd -notlike '*\EdgeWebView\*' -and $cmd -notlike '*\EdgeCore\*' -and $cmd -notlike '*\Edge SxS\*' -and $cmd -notlike '*\Edge Dev\*' -and $cmd -notlike '*\Edge Beta\*')) {Edit-Registry -Path $proto -Remove}
            }
        }

        $rmtoasts = {
            param ([string]$toastpath)
            $tk = Get-Item (& $psreg $toastpath) -EA 0
            if ($tk) {
                $vnames = $tk.GetValueNames()
                $tk.Dispose()
                foreach ($vn in $vnames) {
                    if ($vn -like 'MSEdgeHTM_*' -or $vn -like 'MSEdgePDF_*' -or $vn -like 'MSEdgeMHT_*') {Edit-Registry -Path $toastpath -Name $vn -Remove}
                }
            }
        }

        $progmap = [ordered]@{
            MSEdgeHTM = '.htm', '.html', '.shtml', '.svg', '.xht', '.xhtml', '.webp', '.xml'
            MSEdgePDF = '.pdf'
            MSEdgeMHT = '.mht', '.mhtml'
        }

        foreach ($reg in "HKLM\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\$appguid",
                         "HKLM\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\ClientState\$appguid",
                         "HKLM\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\ClientStateMedium\$appguid",
                         "HKLM\SOFTWARE\Microsoft\EdgeUpdate\Clients\$appguid",
                         "HKLM\SOFTWARE\Microsoft\EdgeUpdate\ClientState\$appguid",
                         'HKLM\SOFTWARE\Microsoft\Edge',
                         'HKLM\SOFTWARE\WOW6432Node\Microsoft\Edge',
                         'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft Edge',
                         'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft Edge',
                         'HKLM\SOFTWARE\Clients\StartMenuInternet\Microsoft Edge',
                         'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\msedge.exe',
                         'HKLM\SOFTWARE\Microsoft\Internet Explorer\Low Rights\ElevationPolicy\{c9abcf16-8dc2-4a95-bae3-24fd98f2ed29}',
                         'HKLM\SOFTWARE\WOW6432Node\Microsoft\Internet Explorer\Low Rights\ElevationPolicy\{c9abcf16-8dc2-4a95-bae3-24fd98f2ed29}',
                         'HKLM\SOFTWARE\Microsoft\Internet Explorer\ProtocolExecute\microsoft-edge',
                         'HKLM\SOFTWARE\WOW6432Node\Microsoft\Internet Explorer\ProtocolExecute\microsoft-edge',
                         "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Browser Helper Objects\$bhoid",
                         "HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Explorer\Browser Helper Objects\$bhoid",
                         "HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Ext\PreApproved\$bhoid",
                         'HKLM\SOFTWARE\Microsoft\Active Setup\Installed Components\{9459C573-B17A-45AE-9F64-1857B5D58CEE}',
                         'HKLM\SOFTWARE\WOW6432Node\Microsoft\Active Setup\Installed Components\{9459C573-B17A-45AE-9F64-1857B5D58CEE}',
                         'HKLM\SYSTEM\CurrentControlSet\Services\EventLog\Application\Edge',
                         'HKLM\SOFTWARE\Microsoft\MediaPlayer\ShimInclusionList\msedge.exe',
                         'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Kernel\Resources\Microsoft.MicrosoftEdge_8wekyb3d8bbwe',
                         'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppCapabilities\Client\Microsoft.MicrosoftEdge_8wekyb3d8bbwe',
                         'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\Capabilities\microsoftEdge',
                         'HKLM\SOFTWARE\Classes\CLSID\{1FCBE96C-1697-43AF-9140-2897C7C69767}',
                         'HKLM\SOFTWARE\Classes\AppID\{1FCBE96C-1697-43AF-9140-2897C7C69767}',
                         'HKLM\SOFTWARE\Classes\CLSID\{628ACE20-B77A-456F-A88D-547DB6CEEDD5}',
                         'HKLM\SOFTWARE\Classes\WOW6432Node\CLSID\{628ACE20-B77A-456F-A88D-547DB6CEEDD5}',
                         'HKLM\SOFTWARE\Classes\AppID\{628ACE20-B77A-456F-A88D-547DB6CEEDD5}',
                         'HKLM\SOFTWARE\Classes\MSEdgeHTM',
                         'HKLM\SOFTWARE\Classes\MSEdgePDF',
                         'HKLM\SOFTWARE\Classes\MSEdgeMHT',
                         'HKLM\SOFTWARE\Classes\AppID\ie_to_edge_bho.dll',
                         'HKLM\SOFTWARE\Classes\AppID\{31575964-95F7-414B-85E4-0E9A93699E13}',
                         "HKLM\SOFTWARE\Classes\CLSID\$bhoid",
                         "HKLM\SOFTWARE\Classes\WOW6432Node\CLSID\$bhoid",
                         'HKLM\SOFTWARE\Classes\ie_to_edge_bho.IEToEdgeBHO',
                         'HKLM\SOFTWARE\Classes\ie_to_edge_bho.IEToEdgeBHO.1',
                         'HKLM\SOFTWARE\Classes\CLSID\{4A749F25-A9E2-4CBE-9859-CF7B15255E14}',
                         'HKLM\SOFTWARE\Classes\WOW6432Node\CLSID\{4A749F25-A9E2-4CBE-9859-CF7B15255E14}',
                         'HKLM\SOFTWARE\Classes\CLSID\{7D6FA3E8-2A3B-4C7D-9F4A-8B2E5C9A7F12}',
                         'HKLM\SOFTWARE\Classes\WOW6432Node\CLSID\{7D6FA3E8-2A3B-4C7D-9F4A-8B2E5C9A7F12}',
                         'HKLM\SOFTWARE\Classes\AppID\{7D6FA3E8-2A3B-4C7D-9F4A-8B2E5C9A7F12}',
                         'HKLM\SOFTWARE\Classes\WOW6432Node\AppID\{7D6FA3E8-2A3B-4C7D-9F4A-8B2E5C9A7F12}') {
            Edit-Registry -Path $reg -Remove
        }

        & $rmowned 'HKLM\SOFTWARE\Classes'
        & $rmtoasts 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\ApplicationAssociationToasts'

        Edit-Registry -Path 'HKLM\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate' -Name 'GameAssistInstalled' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\RegisteredApplications' -Name 'Microsoft Edge' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Internet Explorer\Main\EnterpriseMode' -Name 'MSEdgePath' -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Ext\CLSID' -Name $bhoid -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\PreviewHandlers' -Name $pdfid -Remove

        # AdapterLocations stores the Edge install path as a value name rather than a subkey
        $adapath = 'HKLM\SOFTWARE\Microsoft\Internet Explorer\EdgeIntegration\AdapterLocations'
        $adak = Get-Item "Registry::$adapath" -EA 0
        if ($adak) {
            $adavalues = $adak.GetValueNames()
            $adak.Dispose()
            foreach ($av in $adavalues) {
                if ($av -like '*\Microsoft\Edge\*' -or $av -like '*\Microsoft\Edge') {Edit-Registry -Path $adapath -Name $av -Remove}
            }
        }

        foreach ($e in $progmap.GetEnumerator()) {
            foreach ($ext in $e.Value) {Edit-Registry -Path "HKLM\SOFTWARE\Classes\$ext\OpenWithProgIds" -Name $e.Key -Remove}
        }

        $cleanuser = {
            param ([string]$ur, [string]$uc)
            foreach ($uk in "$ur\SOFTWARE\Microsoft\EdgeUpdate\Clients\$appguid",
                            "$ur\SOFTWARE\Microsoft\EdgeUpdate\ClientState\$appguid",
                            "$ur\SOFTWARE\Microsoft\Edge",
                            "$ur\SOFTWARE\Microsoft\Active Setup\Installed Components\{9459C573-B17A-45AE-9F64-1857B5D58CEE}",
                            "$ur\SOFTWARE\WOW6432Node\Microsoft\Active Setup\Installed Components\{9459C573-B17A-45AE-9F64-1857B5D58CEE}",
                            "$ur\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft Edge",
                            "$ur\SOFTWARE\Clients\StartMenuInternet\Microsoft Edge",
                            "$ur\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\msedge.exe") {
                Edit-Registry -Path $uk -Remove -EA 0
            }
            Edit-Registry -Path "$ur\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name 'TaskbarMigratedBrowserPin' -Remove
            Edit-Registry -Path "$ur\SOFTWARE\RegisteredApplications" -Name 'Microsoft Edge' -Remove
            Edit-Registry -Path "$ur\SOFTWARE\Microsoft\EdgeUpdate" -Name 'GameAssistInstalled' -Remove
            & $rmtoasts "$ur\SOFTWARE\Microsoft\Windows\CurrentVersion\ApplicationAssociationToasts"
            $runpath = "$ur\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"
            $rk = Get-Item (& $psreg $runpath) -EA 0
            if ($rk) {
                $rvals = @{}
                foreach ($rn in $rk.GetValueNames()) {
                    if ($rn -like 'MicrosoftEdgeAutoLaunch_*') {$rvals[$rn] = [string]$rk.GetValue($rn, '')}
                }
                $rk.Dispose()
                foreach ($kv in $rvals.GetEnumerator()) {
                    $rv = $kv.Value
                    if (!$rv -or (($rv -like '*\Microsoft\Edge\*' -or $rv -like '*msedge.exe*') -and $rv -notlike '*\EdgeWebView\*' -and $rv -notlike '*\EdgeCore\*' -and $rv -notlike '*\Edge SxS\*' -and $rv -notlike '*\Edge Dev\*' -and $rv -notlike '*\Edge Beta\*')) {
                        Edit-Registry -Path $runpath -Name $kv.Key -Remove
                    }
                }
            }

            $croots = @("$ur\SOFTWARE\Classes")
            if ($uc) {$croots += $uc}
            foreach ($cr in ($croots | Select -Unique)) {
                foreach ($ck in "$cr\MSEdgeHTM", "$cr\MSEdgePDF", "$cr\MSEdgeMHT",
                                "$cr\CLSID\{1FCBE96C-1697-43AF-9140-2897C7C69767}",
                                "$cr\AppID\{1FCBE96C-1697-43AF-9140-2897C7C69767}",
                                "$cr\CLSID\{628ACE20-B77A-456F-A88D-547DB6CEEDD5}",
                                "$cr\WOW6432Node\CLSID\{628ACE20-B77A-456F-A88D-547DB6CEEDD5}",
                                "$cr\AppID\{628ACE20-B77A-456F-A88D-547DB6CEEDD5}",
                                "$cr\CLSID\{4A749F25-A9E2-4CBE-9859-CF7B15255E14}",
                                "$cr\CLSID\{7D6FA3E8-2A3B-4C7D-9F4A-8B2E5C9A7F12}",
                                "$cr\AppID\{7D6FA3E8-2A3B-4C7D-9F4A-8B2E5C9A7F12}") {
                    Edit-Registry -Path $ck -Remove
                }
                & $rmowned $cr
                foreach ($e in $progmap.GetEnumerator()) {
                    foreach ($ext in $e.Value) {Edit-Registry -Path "$cr\$ext\OpenWithProgIds" -Name $e.Key -Remove}
                }
            }
        }

        # Invoke-Profile mounts offline user hives and UsrClass.dat, but skips Users\Default outside AME
        & $cleanuser 'HKCU' 'HKCU\SOFTWARE\Classes'
        Invoke-Profile -All -Action {
            if ($_.SID -eq $cursid) {return}
            & $cleanuser $_.RegKey $_.ClassKey
        }
        $defhive = "$env:SystemDrive\Users\Default\NTUSER.DAT"
        if (!(Test-Path 'Registry::HKU\AME_UserHive_Default') -and (Test-Path -LiteralPath $defhive)) {
            reg load 'HKU\Def' $defhive *>$null
            if ($LASTEXITCODE -eq 0) {
                try {& $cleanuser 'Registry::HKU\Def' $null} finally {
                    [GC]::Collect()
                    [GC]::WaitForPendingFinalizers()
                    reg unload 'HKU\Def' *>$null
                }
            }
        }

        # UPGRADINGPRODUCTCODE=1 skips CallUninstaller in Edge MSI when setup.exe already exited non-zero (1603)
        foreach ($id in $failmsi) {
            & $runproc 'msiexec.exe' "/qn /X$id UPGRADINGPRODUCTCODE=1 REBOOT=ReallySuppress /norestart" 120000 *>$null
        }

        # IsEdgeStableUninstalled=1 suppresses UA/WU auto-reinstall without blocking manual reinstall or WebView2
        Edit-Registry -Path 'HKLM\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate' -Name 'IsEdgeStableUninstalled' -Type DWord -Value 1
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft' -Name 'DoNotUpdateToEdgeWithChromium' -Type DWord -Value 1

        [WinAPI.DeleteFiles]::SHChangeNotify(0x08000000, 0x1000, [IntPtr]::Zero, [IntPtr]::Zero)
        if ((Get-ItemProperty 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'ShowCopilotButton' -EA 0).ShowCopilotButton -eq 1) {Refresh}
    } finally {
        if ($wasrunning.Count -gt 0 -and (Test-Path "$pf86\Microsoft\EdgeWebView")) {
            foreach ($s in $wasrunning) {Start-Service -Name $s -EA 0}
        }
    }

    $edgebins = [Collections.Generic.List[string]]::new()
    foreach ($sr in $sysroots) {$edgebins.Add("$sr\Application\msedge.exe")}
    foreach ($pd in $userdirs) {$edgebins.Add("$pd\AppData\Local\Microsoft\Edge\Application\msedge.exe")}
    $left = @()
    foreach ($bin in ($edgebins | Select -Unique)) {if (Test-Path -LiteralPath $bin) {$left += $bin}}
    if ($left) {
        $pfro = ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name 'PendingFileRenameOperations' -EA 0).PendingFileRenameOperations) -join "`n"
        $blocked = $false
        foreach ($bin in $left) {if ($pfro -notlike "*$bin*") {$blocked = $true; break}}
        if ($blocked) {Write-Warning 'Failed to remove Microsoft Edge.'; $script:fail = 1; return}
        Write-Host 'Scheduled remaining locked Edge files for removal on reboot.' -F DarkGray
    }

    Write-Host "`nDone."
}

function Uninstall-OneDrive {
    Write-Host '--- Uninstall OneDrive ---' -F Green
    WinAPI

    # gci -Recurse follows junctions and descends into offline cloud directories in PS 5.1
    $walk = {
        param ([string]$root, [bool]$strict = $false, [bool]$skipcloud = $false)
        $stack = [Collections.Generic.Stack[string]]::new()
        $stack.Push($root)
        while ($stack.Count -gt 0) {
            $cur = $stack.Pop()
            $ea = if ($strict) {'Stop'} else {'SilentlyContinue'}
            foreach ($item in @(gci -LiteralPath $cur -Force -EA $ea)) {
                $item
                if ($item.PSIsContainer -and !$item.LinkType -and !($skipcloud -and ([int]$item.Attributes -band $mask))) {$stack.Push($item.FullName)}
            }
        }
    }

    # 0x441000 = OFFLINE (0x1000) | RECALL_ON_OPEN (0x40000) | RECALL_ON_DATA_ACCESS (0x400000)
    $mask = 0x441000
    $meta = 'desktop.ini', 'thumbs.db', '.849C9593-D756-4E56-8D6E-42412F2A707B'
    $profs = @(Get-CimInstance Win32_UserProfile -EA 0 | ? {!$_.Special -and $_.LocalPath -and (Test-Path -LiteralPath $_.LocalPath)})
    $userdirs = [Collections.Generic.List[string]]::new()
    foreach ($prof in $profs) {$userdirs.Add($prof.LocalPath)}
    if ($userdirs -notcontains $env:USERPROFILE) {$userdirs.Add($env:USERPROFILE)}

    $nsids = [Collections.Generic.List[string]]@('{018D5C66-4533-4307-9B53-224DE2ED1FE6}')
    $clsids = [Collections.Generic.List[string]]@(
        '{018D5C66-4533-4307-9B53-224DE2ED1FE6}', '{04271989-C4D2-4848-8E14-411AC6DFB4E7}',
        '{224EA662-A618-479D-9B73-8C2A803875FD}', '{E31EA727-12ED-4702-820C-4B6445F28E1A}',
        '{148168D7-94EF-42C1-A220-04C9C9A7DF8C}', '{021E4F06-9DCC-49AD-88CF-ECC2DA314C8A}',
        '{07CA83F0-DF06-4E67-89DD-E80924A49512}', '{0827D883-485C-4D62-BA2C-A332DBF3D4B0}',
        '{1BF42E4C-4AF4-4CFD-A1A0-CF2960B8F63E}', '{1F80F4F0-5D28-40D3-A252-4D3662D5E4BA}',
        '{20894375-46AE-46E2-BAFD-CB38975CDCE6}', '{2DECDA10-F265-4B42-9F2A-4C8BF8C0081D}',
        '{2E7C0A19-0438-41E9-81E3-3AD3D64F55BA}', '{389510B7-9E58-40D7-98BF-60B911CB0EA9}',
        '{3A308EFE-656D-46BB-9963-0A41C0D6BCA2}', '{4410DC33-BC7C-496B-AA84-4AEA3EEE75F7}',
        '{544C4C52-DE0B-4D14-9510-21745381D5CA}', '{5999E1EE-711E-48D2-9884-851A709F543D}',
        '{5AB7172C-9C11-405C-8DD5-AF20F3606282}', '{6BB93B4E-44D8-40E2-BD97-42DBCF18A40F}',
        '{71DCE5D6-4B57-496B-AC21-CD5B54EB93FD}', '{7AE67172-9863-42B1-8750-2B85084FD8E8}',
        '{7AFDFDDB-F914-11E4-8377-6C3BE50D980C}', '{7B37E4E2-C62F-4914-9620-8FB5062718CC}',
        '{82CA8DE3-01AD-4CEA-9D75-BE4C51810A9E}', '{94269C4E-071A-4116-90E6-52E557067E4E}',
        '{9489FEB2-1925-4D01-B788-6D912C70F7F2}', '{9AA2F32D-362A-42D9-9328-24A483E2CCC3}',
        '{9BE266B4-A97C-486E-B993-EAEBAA798D69}', '{A0396A93-DC06-4AEF-BEE9-95FFCCAEF20E}',
        '{A3CA1CF4-5F3E-4AC0-91B9-0D3716E1EAC3}', '{A78ED123-AB77-406B-9962-2A5D9D2F7F30}',
        '{A926714B-7BFC-4D08-A035-80021395FFA8}', '{AB807329-7324-431B-8B36-DBD581F56E0B}',
        '{BBACC218-34EA-4666-9D7A-C78F2274A524}', '{C5FF006E-2AE9-408C-B85B-2DFDD5449D9C}',
        '{CB3D0F55-BC2C-4C1A-85ED-23ED75B5106B}', '{F241C880-6982-4CE5-8CF7-7085BA96DA5A}',
        '{F37369D9-1C22-40A0-A997-0B4D5F7B6637}', '{F8071786-1FD0-4A66-81A1-3CBE29274458}'
    )
    $typelibs = '{082D3FEC-D0D0-4DF6-A988-053FECE7B884}', '{4B1C80DA-FA45-468F-B42B-46496BDBE0C5}',
                '{638805C3-4BA3-4AC8-8AAC-71A0BA2BC284}', '{909A6CCD-6810-46C4-89DF-05BE7EB61E6C}',
                '{A195846E-1536-4ACD-A720-9DB32D3AD239}', '{ACFD4668-354A-402D-B931-92ED73EE280B}',
                '{BAE13F6C-0E2A-4DEB-AA46-B8F55319347C}', '{C9F3F6BB-3172-4CD8-9EB7-37C9BE601C87}'
    $clskeys = 'odopen', 'grvopen', 'ms-onedrive-photos', 'msonedrivesyncserviceclient', 'OneDrive.CameraRoll.Import',
               'AppID\OneDrive.EXE', 'AppID\SkyDrive.EXE', 'AppID\{EEABD3A3-784D-4334-AAFC-BB13234F17CF}',
               'BannerNotificationHandler.BannerNotificationHandler', 'BannerNotificationHandler.BannerNotificationHandler.1',
               'OOBERequestHandler.OOBERequestHandler', 'OOBERequestHandler.OOBERequestHandler.1',
               'FileSyncClient.FileSyncClient', 'FileSyncClient.FileSyncClient.1',
               'FileSyncClient.AutoPlayHandler', 'FileSyncClient.AutoPlayHandler.1',
               'OneDrive.SyncFileInformationProvider', 'OneDrive.SyncFileInformationProvider.1',
               'SkyDriveClient.SkyDriveClient', 'SkyDriveClient.SkyDriveClient.1',
               'SkyDrive.SyncFileInformationProvider', 'SkyDrive.SyncFileInformationProvider.1',
               'SyncEngineEnumeratorProvider.SyncEngineEnumeratorProvider', 'SyncEngineEnumeratorProvider.SyncEngineEnumeratorProvider.1',
               'SyncEngineFileInfoProvider.SyncEngineFileInfoProvider', 'SyncEngineFileInfoProvider.SyncEngineFileInfoProvider.1',
               'SyncEngineStorageProviderHandlerProxy.SyncEngineStorageProviderHandlerProxy',
               'SyncEngineStorageProviderHandlerProxy.SyncEngineStorageProviderHandlerProxy.1',
               'StorageProviderUriSource.StorageProviderUriSource', 'StorageProviderUriSource.StorageProviderUriSource.1',
               '*\shellex\ContextMenuHandlers\ FileSyncEx', 'Directory\shellex\ContextMenuHandlers\ FileSyncEx',
               'Directory\Background\shellex\ContextMenuHandlers\ FileSyncEx', 'IE.AssocFile.URL\shellex\ContextMenuHandlers\ FileSyncEx',
               'lnkfile\shellex\ContextMenuHandlers\ FileSyncEx',
               '*\shellex\ContextMenuHandlers\ SkyDriveEx', 'Directory\shellex\ContextMenuHandlers\ SkyDriveEx',
               'Directory\Background\shellex\ContextMenuHandlers\ SkyDriveEx'

    $normpath = {
        param ([string]$raw)
        if (!$raw) {return $null}
        try {
            if (![IO.Path]::IsPathRooted($raw)) {return $null}
            [IO.Path]::GetFullPath($raw).TrimEnd('\')
        } catch {$null}
    }

    $getroots = {
        param ([string]$psroot, [string]$profdir, [bool]$procenv)
        $list = [Collections.Generic.List[string]]::new()
        foreach ($dir in @(gci -LiteralPath $profdir -Directory -EA 0 | ? {$_.Name -eq 'OneDrive' -or $_.Name -like 'OneDrive *'})) {
            $p = & $normpath $dir.FullName
            if ($p -and $list -notcontains $p) {$list.Add($p)}
        }
        $envkey = Get-Item "$psroot\Environment" -EA 0
        foreach ($name in 'OneDrive', 'OneDriveConsumer', 'OneDriveCommercial') {
            $v = if ($envkey) {[string]$envkey.GetValue($name)} else {$null}
            if (!$v -and $procenv) {$v = [Environment]::GetEnvironmentVariable($name)}
            $p = & $normpath $v
            if ($p -and $list -notcontains $p) {$list.Add($p)}
        }
        if ($envkey) {$envkey.Dispose()}
        foreach ($acct in @(gci "$psroot\SOFTWARE\Microsoft\OneDrive\Accounts" -EA 0)) {
            $props = Get-ItemProperty $acct.PSPath -EA 0
            $p = & $normpath $props.UserFolder
            if ($p -and $list -notcontains $p) {$list.Add($p)}
            $id = $props.NamespaceRootId
            if ($id) {
                if ($clsids -notcontains $id) {$clsids.Add($id)}
                if ($nsids -notcontains $id) {$nsids.Add($id)}
            }
            $acct.Dispose()
        }
        $list
    }

    $cursid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $getsnap = {
        param ([string]$psroot, [string]$profdir, [bool]$procenv, [string]$sid)
        $roots = & $getroots $psroot $profdir $procenv
        $penv = @{}
        $envkey = Get-Item "$psroot\Environment" -EA 0
        foreach ($name in 'OneDrive', 'OneDriveConsumer', 'OneDriveCommercial') {
            $v = if ($envkey) {[string]$envkey.GetValue($name)} else {$null}
            if (!$v -and $procenv) {$v = [Environment]::GetEnvironmentVariable($name)}
            if ($v) {$penv[$name] = $v}
        }
        if ($envkey) {$envkey.Dispose()}
        foreach ($srm in @(Get-Item 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\SyncRootManager\OneDrive!*' -EA 0)) {
            $ns = [string]$srm.GetValue('NamespaceCLSID')
            if ($ns) {
                if ($clsids -notcontains $ns) {$clsids.Add($ns)}
                if ($nsids -notcontains $ns) {$nsids.Add($ns)}
            }
            $root = $srm.OpenSubKey('UserSyncRoots')
            if ($root) {
                foreach ($name in $root.GetValueNames()) {
                    $p = & $normpath ([string]$root.GetValue($name))
                    if ($p -and (($sid -and $name -eq $sid) -or $p.StartsWith($profdir + '\', 'OrdinalIgnoreCase')) -and $roots -notcontains $p) {$roots.Add($p)}
                }
                $root.Dispose()
            }
            $srm.Dispose()
        }
        @{roots = @($roots); env = $penv}
    }

    # Invoke-Profile mounts offline hives under temporary names, so snapshots are keyed by SID
    $profmap = @{}
    $profmap[$cursid] = & $getsnap 'HKCU:' $env:USERPROFILE $true $cursid
    if ($profs.Count -gt 1 -or ($profs.Count -eq 1 -and $profs[0].SID -ne $cursid)) {
        Invoke-Profile -All -Action {
            if (!$_.SID -or $_.SID -eq $cursid -or !$_.ProfileDir) {return}
            $profmap[$_.SID] = & $getsnap $_.RegKey $_.ProfileDir $false $_.SID
        }
    }
    $curroots = $profmap[$cursid].roots

    # Direct hydration hits cldflt timeouts on large files; pinning lets OneDrive.exe download them itself
    $online = [bool](Get-Process -Name 'OneDrive' -EA 0) -and (Test-Internet)
    $items = @()
    foreach ($od in $curroots) {
        if (!(Test-Path -LiteralPath $od)) {continue}
        $items += @(& $walk $od $false (!$online) | ? {([int]$_.Attributes -band $mask) -and $_.Name -notin $meta})
    }
    if ($items.Count -gt 0 -and !$online) {
        Write-Warning "$($items.Count) cloud-only files couldn't download (offline or OneDrive not running); keeping them in place."
    } elseif ($items.Count -gt 0) {
        $remsize = [long]0
        foreach ($item in $items) {if (!$item.PSIsContainer) {$remsize += $item.Length}}
        $pending = $items.Count
        $sztxt = if ($remsize -ge 1MB) {" ($([math]::Round($remsize / 1MB, 1)) MB left)"} else {''}
        Write-Host "OneDrive is downloading $pending cloud $(if ($pending -eq 1) {'file'} else {'files'})$sztxt..." -F DarkGray

        $pinned = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $pinok = 0; $pinerr = 0
        foreach ($item in $items) {
            if ($pinned.Add($item.FullName)) {
                $hr = [WinAPI.DeleteFiles]::PinItem($item.FullName)
                if ($hr -eq 0) {$pinok++} else {$pinerr = $hr}
            }
        }
        if ($pinok -eq 0 -and $pinerr -ne 0) {
            $code = '0x{0:X8}' -f ($pinerr -band 0xFFFFFFFF)
            Write-Warning "$pending cloud-only files failed to pin ($code); keeping them in place."
        } else {
            $i = 0; $stall = 0; $odup = $true; $prevcnt = $pending; $prevremsize = $remsize
            $previo = [WinAPI.DeleteFiles]::GetProviderIoBytes()
            while ($i -lt 600) {
                Start-Sleep -s 3
                $i++
                $odup = [bool](Get-Process -Name 'OneDrive' -EA 0)
                if (!$odup) {
                    Write-Warning "$pending cloud-only files couldn't download (OneDrive stopped); keeping them in place."
                    break
                }
                $cur = @()
                foreach ($od in $curroots) {
                    if (!(Test-Path -LiteralPath $od)) {continue}
                    $cur += @(& $walk $od $false $false | ? {([int]$_.Attributes -band $mask) -and $_.Name -notin $meta})
                }
                $pending = $cur.Count
                if ($pending -eq 0) {break}
                $remsize = [long]0; $newpin = 0
                foreach ($item in $cur) {
                    if (!$item.PSIsContainer) {$remsize += $item.Length}
                    if (([int]$item.Attributes -band 0x80000) -eq 0 -and $pinned.Add($item.FullName)) {
                        if ([WinAPI.DeleteFiles]::PinItem($item.FullName) -eq 0) {$newpin++}
                    }
                }
                $curio = [WinAPI.DeleteFiles]::GetProviderIoBytes()
                if ($curio -lt $previo) {$previo = $curio}
                $ioinc = ($curio - $previo) -ge 262144
                $changed = $pending -lt $prevcnt -or $remsize -lt $prevremsize
                if ($changed -or $ioinc -or $newpin -gt 0) {
                    $stall = 0
                    if ($ioinc) {$previo = $curio}
                } else {$stall++}
                $prevcnt = $pending; $prevremsize = $remsize
                if ($i % 5 -eq 0) {
                    $sztxt = if ($remsize -ge 1MB) {" ($([math]::Round($remsize / 1MB, 1)) MB left)"} else {''}
                    Write-Host "OneDrive is downloading $pending cloud $(if ($pending -eq 1) {'file'} else {'files'})$sztxt..." -F DarkGray
                }
                if ($stall -ge 20) {
                    Write-Warning "$pending cloud-only files timed out with no progress; keeping them in place."
                    break
                }
            }
            if ($i -ge 600 -and $pending -gt 0 -and $stall -lt 20 -and $odup) {
                Write-Warning "$pending cloud-only files still downloading after 30 min; keeping them in place."
            }
        }
    }

    Write-Host 'Stopping OneDrive...' -F DarkGray
    foreach ($svc in 'OneDrive Updater Service', 'OneDriveUpdaterService', 'FileSyncHelper') {
        Stop-Service -Name $svc -Force -EA 0
        sc.exe delete $svc *>$null
    }
    $procs = 'FileCoAuth.exe', 'OneDrive.exe', 'OneDrive.App.exe', 'OneDriveSetup.exe',
             'OneDriveStandaloneUpdater.exe', 'OneDriveUpdaterService.exe', 'FileSyncHelper.exe',
             'OneDrive.Sync.Service.exe', 'Microsoft.SharePoint.exe', 'OneDriveWidgetHost.exe',
             'OneDriveLauncher.exe', 'OneDriveFileLauncher.exe', 'OneDrivePatcher.exe', 'OneDriveActionHelper.exe'
    foreach ($proc in $procs) {taskkill /f /im $proc *>$null}

    Write-Host 'Uninstalling OneDrive...' -F DarkGray
    $hasperuser = (Test-Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe') -or
                  (Test-Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\ODPhotosOneDriveSetup.exe') -or
                  (Test-Path "$env:LOCALAPPDATA\Microsoft\OneDrive\OneDrive.exe")
    $hasall = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe') -or
              (Test-Path 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe') -or
              (Test-Path "$env:ProgramFiles\Microsoft OneDrive") -or
              (Test-Path "${env:ProgramFiles(x86)}\Microsoft OneDrive")
    $exes = [Collections.Generic.List[string]]::new()
    foreach ($key in 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe',
                     'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\ODPhotosOneDriveSetup.exe',
                     'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe',
                     'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\ODPhotosOneDriveSetup.exe',
                     'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe',
                     'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\ODPhotosOneDriveSetup.exe') {
        $cmd = (Get-ItemProperty $key -EA 0).UninstallString
        if ($cmd -match '"?([^"]+?OneDriveSetup\.exe)"?') {
            $p = & $normpath $Matches[1]
            if ($p -and (Test-Path -LiteralPath $p) -and $exes -notcontains $p) {$exes.Add($p)}
        }
    }
    $paths = @(
        "${env:ProgramFiles(x86)}\Microsoft OneDrive\OneDriveSetup.exe",
        "${env:ProgramFiles(x86)}\Microsoft OneDrive\*\OneDriveSetup.exe",
        "$env:ProgramFiles\Microsoft OneDrive\OneDriveSetup.exe",
        "$env:ProgramFiles\Microsoft OneDrive\*\OneDriveSetup.exe"
    )
    foreach ($u in $userdirs) {
        $paths += "$u\AppData\Local\Microsoft\OneDrive\OneDriveSetup.exe"
        $paths += "$u\AppData\Local\Microsoft\OneDrive\*\OneDriveSetup.exe"
    }
    foreach ($file in @(gci $paths -EA 0)) {
        $p = & $normpath $file.FullName
        if ($p -and $exes -notcontains $p) {$exes.Add($p)}
    }
    $runwait = {
        param ([string]$bin, [string[]]$argv)
        $p = Start-Process $bin -ArgumentList $argv -PassThru -EA 0
        if ($p -and !$p.WaitForExit(120000)) {taskkill /f /t /pid $p.Id *>$null}
        $n = 0
        while ((Get-Process -Name 'OneDriveSetup' -EA 0) -and $n -lt 30) {
            Start-Sleep -s 1
            $n++
        }
    }
    $ranuser = $false; $ranall = $false; $sysbin = $null
    foreach ($exe in $exes) {
        if (!(Test-Path -LiteralPath $exe)) {continue}
        $owner = $profs | ? {$exe.StartsWith($_.LocalPath + '\', 'OrdinalIgnoreCase')} | Select -First 1
        if ($owner) {
            if ($owner.SID -eq $cursid) {
                & $runwait $exe @('/uninstall', '/silent')
                $ranuser = $true
            } else {
                & $runwait $exe @('/uninstall', '/silent', '/peruser', "/cusid:$($owner.SID)")
            }
        } else {
            $issys = $exe.StartsWith("$env:SystemRoot\", 'OrdinalIgnoreCase')
            if (!$issys -or (!$ranall -and $hasall)) {
                & $runwait $exe @('/uninstall', '/allusers', '/silent')
                $ranall = $true
            }
            if ($issys -and $hasperuser -and !$ranuser) {
                & $runwait $exe @('/uninstall', '/silent')
                $ranuser = $true
            }
        }
    }
    if ((!$ranall -and $hasall) -or ($hasperuser -and !$ranuser)) {
        $sysbin = "$env:SystemRoot\SysWOW64\OneDriveSetup.exe", "$env:SystemRoot\System32\OneDriveSetup.exe" | ? {Test-Path $_} | Select -First 1
        if ($sysbin) {
            if (!$ranall -and $hasall) {& $runwait $sysbin @('/uninstall', '/allusers', '/silent')}
            if ($hasperuser -and !$ranuser) {& $runwait $sysbin @('/uninstall', '/silent')}
        }
    }
    if ($exes.Count -gt 0 -or $sysbin) {
        $i = 0
        while ((Get-Process -Name 'OneDriveSetup', 'OneDrive', 'FileCoAuth' -EA 0) -and $i -lt 30) {
            Start-Sleep -s 1
            $i++
        }
        foreach ($proc in $procs) {taskkill /f /im $proc *>$null}
    }

    Get-AppxPackage -AllUsers *OneDrive* -EA 0 | Remove-AppxPackage -AllUsers -EA 0
    foreach ($pkg in @(Get-AppxProvisionedPackage -Online -EA 0 | ? {$_.DisplayName -like '*OneDrive*'})) {
        Remove-AppxProvisionedPackage -Online -PackageName $pkg.PackageName -EA 0 *>$null
    }

    $exp = ([Diagnostics.Process]::GetCurrentProcess().SessionId -gt 0) -and [bool](Get-Process explorer -EA 0)
    if ($exp) {taskkill /f /im explorer.exe *>$null}

    try {

    Write-Host 'Removing shell DLLs...' -F DarkGray
    $dlldirs = @("$env:ProgramFiles\Microsoft OneDrive", "${env:ProgramFiles(x86)}\Microsoft OneDrive")
    foreach ($u in $userdirs) {$dlldirs += "$u\AppData\Local\Microsoft\OneDrive"}
    foreach ($d in $dlldirs) {
        if (!(Test-Path -LiteralPath $d)) {continue}
        foreach ($dll in @(gci -LiteralPath $d -Filter 'FileSyncShell*.dll' -Recurse -Force -EA 0)) {
            regsvr32.exe /u /s $dll.FullName *>$null
            del -LiteralPath $dll.FullName -Force -EA 0
            if (Test-Path -LiteralPath $dll.FullName) {[WinAPI.DeleteFiles]::MarkFileDelete($dll.FullName) *>$null}
        }
    }

    # Delete the HKLM namespace CLSID before the profile loop; if TrustedInstaller keeps it, hide the icon per user
    Edit-Registry -Path 'HKLM\SOFTWARE\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}' -Remove
    Edit-Registry -Path 'HKLM\SOFTWARE\Classes\WOW6432Node\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}' -Remove
    $pin64 = Test-Path 'HKLM:\SOFTWARE\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}'
    $pin32 = Test-Path 'HKLM:\SOFTWARE\Classes\WOW6432Node\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}'

    Write-Host 'Restoring user folders...' -F DarkGray
    $stock = @{
        'Desktop'                                = '%USERPROFILE%\Desktop'
        '{B4BFCC3A-DB2C-424C-B029-7FE99A87C641}' = '%USERPROFILE%\Desktop'
        '{754AC886-DF64-4CBA-86B5-F7FBF4FBCEF5}' = '%USERPROFILE%\Desktop'
        'Personal'                               = '%USERPROFILE%\Documents'
        '{FDD39AD0-238F-46AF-ADB4-6C85480369C7}' = '%USERPROFILE%\Documents'
        '{F42EE2D3-909F-4907-8871-4C22FC0BF756}' = '%USERPROFILE%\Documents'
        'My Pictures'                            = '%USERPROFILE%\Pictures'
        '{33E28130-4E1E-4676-835A-98395C3BC3BB}' = '%USERPROFILE%\Pictures'
        '{0DDD015D-B06C-45D5-8C4C-F59713854639}' = '%USERPROFILE%\Pictures'
        'My Video'                               = '%USERPROFILE%\Videos'
        '{18989B1D-99B5-455B-841C-AB7C74E4DDFC}' = '%USERPROFILE%\Videos'
        '{35286A68-3C57-41A1-BBB1-0EAE73D76C95}' = '%USERPROFILE%\Videos'
        'My Music'                               = '%USERPROFILE%\Music'
        '{4BD8D571-6D19-48D3-BE97-422220080E43}' = '%USERPROFILE%\Music'
        '{A0C69A99-21C8-4671-8703-7934162FCF1D}' = '%USERPROFILE%\Music'
        '{B7BEDE81-DF94-4682-A7D8-57A52620B86F}' = '%USERPROFILE%\Pictures\Screenshots'
        '{AB5FB87B-7CE2-4F83-915D-550846C9537B}' = '%USERPROFILE%\Pictures\Camera Roll'
        '{3B193882-D3AD-4eab-965A-69829D1FB59F}' = '%USERPROFILE%\Pictures\Saved Pictures'
    }
    $kfm = @{
        '{24D89E24-2F19-4534-9DDE-6A6671FBB8FE}' = '%USERPROFILE%\Documents'
        '{339719B5-8C47-4894-94C2-D8F77ADD44A6}' = '%USERPROFILE%\Pictures'
        '{767E6811-49CB-4273-87C2-20F355E1085B}' = '%USERPROFILE%\Pictures\Camera Roll'
        '{C3F2459E-80D6-45DC-BFEF-1F769F2BE730}' = '%USERPROFILE%\Music'
        '{A52BBA46-E9E1-435f-B3D9-28DAA648C0F6}' = ''
    }
    $inimap = @{
        '%USERPROFILE%\Desktop'   = '@%SystemRoot%\system32\shell32.dll,-21769', '%SystemRoot%\system32\imageres.dll,-183'
        '%USERPROFILE%\Documents' = '@%SystemRoot%\system32\shell32.dll,-21770', '%SystemRoot%\system32\imageres.dll,-112'
        '%USERPROFILE%\Pictures'  = '@%SystemRoot%\system32\shell32.dll,-21779', '%SystemRoot%\system32\imageres.dll,-113'
        '%USERPROFILE%\Videos'    = '@%SystemRoot%\system32\shell32.dll,-21791', '%SystemRoot%\system32\imageres.dll,-189'
        '%USERPROFILE%\Music'     = '@%SystemRoot%\system32\shell32.dll,-21790', '%SystemRoot%\system32\imageres.dll,-108'
    }

    $expand = {
        param ([string]$raw, [string]$profdir, [hashtable]$profenv, [bool]$procenv = $false)
        $res = $raw
        foreach ($kv in $profenv.GetEnumerator()) {
            if ($kv.Value) {$res = [regex]::Replace($res, [regex]::Escape("%$($kv.Key)%"), $kv.Value.Replace('$', '$$'), 'IgnoreCase')}
        }
        $res = [regex]::Replace($res, '%USERPROFILE%', $profdir.Replace('$', '$$'), 'IgnoreCase')
        $res = [regex]::Replace($res, '%LOCALAPPDATA%', "$profdir\AppData\Local".Replace('$', '$$'), 'IgnoreCase')
        $res = [regex]::Replace($res, '%APPDATA%', "$profdir\AppData\Roaming".Replace('$', '$$'), 'IgnoreCase')
        if (!$procenv -and $res -like '*%OneDrive*') {return $null}
        $res = [Environment]::ExpandEnvironmentVariables($res)
        if ($res -match '%(OneDrive|OneDriveConsumer|OneDriveCommercial)%') {return $null}
        $res
    }

    $move = {
        param ([string]$raw, [string]$clean, [string]$label, [string]$profdir, [hashtable]$profenv, [bool]$procenv)
        $src = & $normpath (& $expand $raw $profdir $profenv $procenv)
        $dest = & $normpath (& $expand $clean $profdir $profenv $procenv)
        if (!$src -or !$dest) {return $false}
        if ($dest.StartsWith($src + '\', 'OrdinalIgnoreCase')) {
            Write-Warning "Skipped ${src}: destination sits inside source."
            return $false
        }
        mkdir $dest -Force *>$null
        if ((Test-Path -LiteralPath $src) -and $src -ne $dest) {
            if ((Get-Item -LiteralPath $src -Force -EA 0).LinkType) {
                Write-Warning "Left $src in OneDrive because folder is a link."
                return $false
            }
            $tree = @(& $walk $src $false $true)
            if ($tree | ? {([int]$_.Attributes -band $mask) -and $_.Name -notin $meta} | Select -First 1) {
                Write-Warning "Left $src in OneDrive because cloud-only files are still inside."
                return $false
            }
            # Copy first, then delete matched files so a locked file or failed robocopy leaves source intact
            robocopy $src $dest /e /xj /xo /r:1 /w:1 /mt:8 /copy:dat /dcopy:dt /xf desktop.ini thumbs.db /np *>$null
            $exit = $LASTEXITCODE
            if ($exit -ge 8 -or ($exit -band 4)) {
                Write-Warning "Copy failed for $label (robocopy $exit); keeping its OneDrive path."
                return $false
            }
            $pre = $src.Length + 1
            foreach ($f in $tree) {
                if ($f.PSIsContainer -or $f.Name -in 'desktop.ini', 'thumbs.db') {continue}
                $df = Get-Item -LiteralPath "$dest\$($f.FullName.Substring($pre))" -Force -EA 0
                if ($df -and $df.Length -eq $f.Length -and $df.LastWriteTimeUtc -eq $f.LastWriteTimeUtc) {del -LiteralPath $f.FullName -Force -EA 0}
            }
            $rmdirs = [Collections.Generic.List[string]]::new()
            foreach ($d in @($tree | ? {$_.PSIsContainer -and !$_.LinkType} | Sort-Object {$_.FullName.Length} -Descending)) {$rmdirs.Add($d.FullName)}
            $rmdirs.Add($src)
            foreach ($d in $rmdirs) {
                $sub = @(gci -LiteralPath $d -Force -EA 0)
                if (!($sub | ? {$_.PSIsContainer -or $_.LinkType -or $_.Name -notin $meta})) {
                    foreach ($f in $sub) {del -LiteralPath $f.FullName -Force -EA 0}
                    del -LiteralPath $d -Force -EA 0
                }
            }
        }
        if ($inimap.Contains($clean)) {
            $ini = "$dest\desktop.ini"
            $broken = (Test-Path -LiteralPath $ini) -and ((Get-Content -LiteralPath $ini -Raw -EA 0) -like '*OneDrive*')
            if (!(Test-Path -LiteralPath $ini) -or $broken) {
                $text = "[.ShellClassInfo]`r`nLocalizedResourceName=$($inimap[$clean][0])`r`nIconResource=$($inimap[$clean][1])`r`n"
                if (Test-Path -LiteralPath $ini) {[IO.File]::SetAttributes($ini, 'Normal')}
                [IO.File]::WriteAllText($ini, $text, [Text.Encoding]::Unicode)
                attrib.exe +s +h $ini *>$null
            }
        }
        attrib.exe +r $dest *>$null
        foreach ($d in gci -LiteralPath $dest -Directory -Force -EA 0) {
            if (Test-Path -LiteralPath "$($d.FullName)\desktop.ini") {attrib.exe +r $d.FullName *>$null}
        }
        return $true
    }

    $cleanprof = {
        param ([string]$regroot, [string]$clsroot, [string]$profdir, [bool]$procenv, [string]$sid)
        $psroot = if ($regroot -eq 'HKCU') {'HKCU:'} else {$regroot}
        $snap = if ($sid) {$profmap[$sid]} else {$null}
        $profroots = if ($snap) {$snap.roots} else {@()}
        if ($profdir) {
            $profenv = if ($snap) {$snap.env} else {@{}}
            if (!$profroots.Count) {$profroots = @(& $getroots $psroot $profdir $procenv)}

            $usf = "$regroot\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders"
            $sf  = "$regroot\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders"
            $reg = Get-Item "$psroot\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders" -EA 0
            if ($reg) {
                try {
                    # Deepest paths go first; moving Pictures before Screenshots or Camera Roll would strand nested folders
                    $entries = foreach ($val in $reg.GetValueNames()) {
                        $raw = [string]$reg.GetValue($val, '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                        $expraw = & $normpath (& $expand $raw $profdir $profenv $procenv)
                        [pscustomobject]@{val = $val; raw = $raw; exp = $expraw}
                    }
                    foreach ($entry in @($entries | Sort-Object {if ($_.exp) {$_.exp.Length} else {0}} -Descending)) {
                        $val = $entry.val; $raw = $entry.raw; $expraw = $entry.exp
                        $mroot = if ($expraw) {$profroots | ? {$expraw -eq $_ -or $expraw.StartsWith("$_\", 'OrdinalIgnoreCase')} | Select -First 1} else {$null}
                        $isod = [bool]$mroot -or ($raw -match '^%(OneDrive|OneDriveConsumer|OneDriveCommercial)%(\\|$)' -or $raw -match '^%USERPROFILE%\\OneDrive( [^\\]+)?(\\|$)')
                        if ($kfm.Contains($val)) {
                            $clean = $kfm[$val]
                            if ($clean -and $isod) {
                                if (!(& $move $raw $clean $val $profdir $profenv $procenv)) {continue}
                            }
                            Edit-Registry -Path $usf -Name $val -Remove
                            Edit-Registry -Path $sf -Name $val -Remove
                            continue
                        }
                        if (!$isod) {continue}
                        if ($stock.Contains($val)) {$clean = $stock[$val]}
                        else {
                            if ($mroot) {
                                if ($expraw.Length -le $mroot.Length) {continue}
                                $clean = "$profdir\" + $expraw.Substring($mroot.Length + 1)
                            } elseif ($raw -match '^%(OneDrive|OneDriveConsumer|OneDriveCommercial)%\\(.+)$') {
                                $clean = "%USERPROFILE%\$($Matches[2])"
                            } elseif ($raw -match '^%USERPROFILE%\\OneDrive(?: [^\\]+)?\\(.+)$') {
                                $clean = "%USERPROFILE%\$($Matches[1])"
                            } else {continue}
                            if (!$clean) {continue}
                            if ($clean.StartsWith($profdir, 'OrdinalIgnoreCase') -and ($clean.Length -eq $profdir.Length -or $clean[$profdir.Length] -eq '\')) {
                                $clean = '%USERPROFILE%' + $clean.Substring($profdir.Length)
                            }
                        }
                        if (!(& $move $raw $clean $val $profdir $profenv $procenv)) {continue}
                        $dest = & $expand $clean $profdir $profenv $procenv
                        Edit-Registry -Path $usf -Name $val -Type ExpandString -Value $clean -NoDefault
                        Edit-Registry -Path $sf -Name $val -Value $dest -NoDefault
                    }
                } finally {$reg.Dispose()}
            }

            foreach ($od in $profroots) {
                $od = & $normpath $od
                $pnorm = & $normpath $profdir
                if (!$od -or !$pnorm -or $od -eq $pnorm -or $pnorm.StartsWith($od + '\', 'OrdinalIgnoreCase')) {
                    if ($od) {Write-Warning "Skipped ${od}: destination sits inside source."}
                    continue
                }
                if (!(Test-Path -LiteralPath $od)) {continue}
                if ((Get-Item -LiteralPath $od -Force -EA 0).LinkType) {
                    Write-Warning "Kept ${od}: folder is a link."
                    continue
                }
                try {$tree = @(& $walk $od $true $true)} catch {
                    Write-Warning "Kept ${od}: read failed ($($_.Exception.Message))."
                    continue
                }
                if ($tree | ? {([int]$_.Attributes -band $mask) -and $_.Name -notin $meta} | Select -First 1) {
                    Write-Host "Kept $od (cloud-only files inside)."
                    continue
                }
                $content = @($tree | ? {(!$_.PSIsContainer -or $_.LinkType) -and $_.Name -notin $meta})
                [WinAPI.DeleteFiles]::CfUnregisterSyncRoot($od) *>$null
                if ($content) {Write-Host "Kept $od (has local files)."}
                else {[WinAPI.DeleteFiles]::Purge($od)}
            }
        }

        foreach ($name in 'OneDrive', 'OneDriveConsumer', 'OneDriveCommercial') {Edit-Registry -Path "$regroot\Environment" -Name $name -Remove}
        foreach ($name in 'OneDrive', 'OneDriveSetup', 'Microsoft.Lists') {
            Edit-Registry -Path "$regroot\SOFTWARE\Microsoft\Windows\CurrentVersion\Run" -Name $name -Remove
            Edit-Registry -Path "$regroot\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run" -Name $name -Remove
        }
        foreach ($id in $nsids) {Edit-Registry -Path "$regroot\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel" -Name $id -Remove}
        Edit-Registry -Path "$regroot\SOFTWARE\Microsoft\Internet Explorer\Main\FeatureControl\FEATURE_BROWSER_EMULATION" -Name 'OneDrive.exe' -Remove
        foreach ($item in @(gci "$psroot\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\BannerStore" -EA 0 | ? {$_.PSChildName -like 'OneDrive!*' -or $_.PSChildName -like 'SkyDrive!*'})) {
            Edit-Registry -Path $item.Name -Remove
            $item.Dispose()
        }
        foreach ($key in "$regroot\SOFTWARE\Microsoft\OneDrive",
                         "$regroot\SOFTWARE\WOW6432Node\Microsoft\OneDrive",
                         "$regroot\SOFTWARE\Microsoft\Nucleus",
                         "$regroot\SOFTWARE\WOW6432Node\Microsoft\Nucleus",
                         "$regroot\SOFTWARE\Microsoft\SkyDrive",
                         "$regroot\SOFTWARE\WOW6432Node\Microsoft\SkyDrive",
                         "$regroot\SOFTWARE\SyncEngines\Providers\OneDrive",
                         "$regroot\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StorageProvider\OneDrive",
                         "$regroot\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\OneDriveFileLauncher.exe",
                         "$regroot\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe",
                         "$regroot\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\ODPhotosOneDriveSetup.exe") {
            Edit-Registry -Path $key -Remove
        }

        foreach ($clsid in $clsids) {
            Edit-Registry -Path "$regroot\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\$clsid" -Remove
            Edit-Registry -Path "$regroot\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\$clsid" -Remove
        }
        $clstargets = @()
        if ($clsroot) {$clstargets += $clsroot}
        if ($regroot -ne 'HKCU') {$clstargets += "$regroot\SOFTWARE\Classes"}
        foreach ($cr in $clstargets) {
            foreach ($clsid in $clsids) {
                Edit-Registry -Path "$cr\CLSID\$clsid" -Remove
                Edit-Registry -Path "$cr\WOW6432Node\CLSID\$clsid" -Remove
            }
            if ($pin64) {Edit-Registry -Path "$cr\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}" -Name 'System.IsPinnedToNameSpaceTree' -Type DWord -Value 0}
            if ($pin32) {Edit-Registry -Path "$cr\WOW6432Node\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}" -Name 'System.IsPinnedToNameSpaceTree' -Type DWord -Value 0}
            foreach ($tl in $typelibs) {Edit-Registry -Path "$cr\TypeLib\$tl" -Remove}
            foreach ($key in $clskeys) {Edit-Registry -Path "$cr\$key" -Remove}
        }
    }

    & $cleanprof 'HKCU' 'HKCU\SOFTWARE\Classes' $env:USERPROFILE $true $cursid
    Invoke-Profile -All -Action {
        if ($_.SID -eq $cursid) {return}
        & $cleanprof $_.RegKey $_.ClassKey $_.ProfileDir $false $_.SID
    }

    $defhive = "$env:SystemDrive\Users\Default\NTUSER.DAT"
    if (!(Test-Path 'Registry::HKU\AME_UserHive_Default') -and (Test-Path $defhive)) {
        reg load 'HKU\Def' $defhive *>$null
        if ($LASTEXITCODE -eq 0) {
            try {& $cleanprof 'Registry::HKU\Def' $null $null $false $null} finally {
                [GC]::Collect()
                [GC]::WaitForPendingFinalizers()
                reg unload 'HKU\Def' *>$null
            }
        }
    }

    Write-Host 'Cleaning registry and tasks...' -F DarkGray
    foreach ($name in 'OneDrive', 'OneDriveSetup', 'Microsoft.Lists') {
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' -Name $name -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run' -Name $name -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' -Name $name -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32' -Name $name -Remove
        Edit-Registry -Path 'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' -Name $name -Remove
    }
    foreach ($base in 'HKLM\SOFTWARE\Microsoft\Active Setup\Installed Components',
                      'HKLM\SOFTWARE\WOW6432Node\Microsoft\Active Setup\Installed Components') {
        foreach ($item in @(gci "Registry::$base" -EA 0 | ? {(Get-ItemProperty $_.PSPath -EA 0).StubPath -like '*OneDrive*'})) {Edit-Registry -Path $item.Name -Remove}
    }
    foreach ($clsid in $clsids) {
        Edit-Registry -Path "HKLM\SOFTWARE\Classes\CLSID\$clsid" -Remove
        Edit-Registry -Path "HKLM\SOFTWARE\Classes\WOW6432Node\CLSID\$clsid" -Remove
        Edit-Registry -Path "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\$clsid" -Remove
        Edit-Registry -Path "HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\$clsid" -Remove
    }
    foreach ($tl in $typelibs) {Edit-Registry -Path "HKLM\SOFTWARE\Classes\TypeLib\$tl" -Remove}
    foreach ($base in 'SOFTWARE', 'SOFTWARE\WOW6432Node') {
        foreach ($item in @(gci "HKLM:\$base\Microsoft\Windows\CurrentVersion\Explorer\ShellIconOverlayIdentifiers" -EA 0 | ? {$_.PSChildName -like '*OneDrive*' -or $_.PSChildName -like '*SkyDrive*'})) {
            Edit-Registry -Path "HKLM\$base\Microsoft\Windows\CurrentVersion\Explorer\ShellIconOverlayIdentifiers\$($item.PSChildName)" -Remove
        }
    }
    foreach ($item in @(gci 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\SyncRootManager' -EA 0 | ? {$_.PSChildName -like 'OneDrive!*' -or $_.PSChildName -like 'SkyDrive!*'})) {
        Edit-Registry -Path $item.Name -Remove
    }
    foreach ($base in 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Update\TargetingInfo\DynamicInstalled',
                      'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Update\TargetingInfo\PersistentDynamicInstalled') {
        foreach ($item in @(gci "Registry::$base" -EA 0 | ? {$_.PSChildName -like 'onedrive.*'})) {Edit-Registry -Path $item.Name -Remove}
    }
    foreach ($key in 'HKLM\SOFTWARE\Microsoft\OneDrive',
                     'HKLM\SOFTWARE\WOW6432Node\Microsoft\OneDrive',
                     'HKLM\SOFTWARE\Microsoft\Nucleus',
                     'HKLM\SOFTWARE\WOW6432Node\Microsoft\Nucleus',
                     'HKLM\SOFTWARE\Microsoft\SkyDrive',
                     'HKLM\SOFTWARE\WOW6432Node\Microsoft\SkyDrive',
                     'HKLM\SOFTWARE\Policies\Microsoft\Windows\OneDrive',
                     'HKLM\SOFTWARE\WOW6432Node\Policies\Microsoft\Windows\OneDrive',
                     'HKLM\SOFTWARE\Policies\Microsoft\OneDrive',
                     'HKLM\SOFTWARE\WOW6432Node\Policies\Microsoft\OneDrive',
                     'HKLM\SOFTWARE\SyncEngines\Providers\OneDrive',
                     'HKLM\SOFTWARE\WOW6432Node\SyncEngines\Providers\OneDrive',
                     'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StorageProvider\OneDrive',
                     'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Explorer\StorageProvider\OneDrive',
                     'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\AutoplayHandlers\Handlers\OneDriveAutoPlay',
                     'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\OneDriveFileLauncher.exe',
                     'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\App Paths\OneDriveFileLauncher.exe',
                     'Registry::HKU\.DEFAULT\SOFTWARE\Microsoft\OneDrive',
                     'Registry::HKU\.DEFAULT\SOFTWARE\WOW6432Node\Microsoft\OneDrive',
                     'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe',
                     'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\ODPhotosOneDriveSetup.exe',
                     'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe',
                     'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\ODPhotosOneDriveSetup.exe') {
        Edit-Registry -Path $key -Remove
    }
    foreach ($key in $clskeys) {Edit-Registry -Path "HKLM\SOFTWARE\Classes\$key" -Remove}
    foreach ($img in 'OneDrive.exe', 'OneDriveSetup.exe', 'OneDriveStandaloneUpdater.exe') {
        Edit-Registry -Path "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$img" -Name 'Debugger' -Remove
    }
    foreach ($task in @(Get-ScheduledTask -EA 0 | ? {$_.TaskName -like '*OneDrive*' -or $_.TaskPath -like '*OneDrive*' -or $_.TaskName -like '*SkyDrive*' -or $_.TaskPath -like '*SkyDrive*'})) {
        Unregister-ScheduledTask -TaskName $task.TaskName -TaskPath $task.TaskPath -Confirm:$false -EA 0
    }

    Write-Host 'Cleaning leftover files...' -F DarkGray
    $junk = [Collections.Generic.List[string]]@(
        "$env:ProgramData\Microsoft OneDrive",
        "$env:ProgramFiles\Microsoft OneDrive",
        "${env:ProgramFiles(x86)}\Microsoft OneDrive"
    )
    foreach ($u in $userdirs) {
        $junk.Add("$u\AppData\Local\Microsoft\OneDrive")
        $junk.Add("$u\AppData\Local\OneDrive")
    }
    foreach ($dir in $junk) {[WinAPI.DeleteFiles]::Purge($dir)}

    foreach ($sysexe in "$env:SystemRoot\System32\OneDriveSetup.exe", "$env:SystemRoot\SysWOW64\OneDriveSetup.exe") {
        if ((Test-Path $sysexe) -and (Get-Acl $sysexe -EA 0).Owner -ne 'NT SERVICE\TrustedInstaller') {
            del $sysexe -Force -EA 0
        }
    }

    del "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\OneDrive.lnk" -Force -EA 0
    foreach ($u in $userdirs) {
        del -LiteralPath "$u\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\OneDrive.lnk" -Force -EA 0
        del -LiteralPath "$u\Desktop\OneDrive.lnk" -Force -EA 0
    }

    } finally {
        if ($exp -and !(Get-Process explorer -EA 0)) {
            Start-Process "$env:SystemRoot\explorer.exe"
            Start-Sleep -s 1
        }
        [WinAPI.DeleteFiles]::SHChangeNotify(0x08000000, 0x1000, [IntPtr]::Zero, [IntPtr]::Zero)
    }

    Write-Host "`nDone."
}

function Uninstall-PCHealthCheck {
    Write-Host "--- Uninstall PC Health Check ---" -F Green

    try {
        $roots = @(
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
        )
        $apps = Get-ItemProperty $roots -EA 0 | ? {$_.DisplayName -like '*PC Health Check*'}
        foreach ($app in $apps) {
            $id = $app.PSChildName
            if ($id -like '{*}') {
                $proc = Start-Process msiexec.exe -ArgumentList "/x $id /quiet /norestart" -PassThru -Wait -EA 0
                if (!$proc -or $proc.ExitCode -notin 0, 1605, 3010) {
                    Write-Warning "msiexec failed ($($proc.ExitCode))."
                    $script:fail = 1
                }
            }
        }
    } finally {
        Edit-Registry -Path "HKLM\SOFTWARE\Microsoft\PCHC" -Name "PreviousUninstall" -Type DWord -Value 1 -EA 1
    }

    Write-Host "Done."
}

function Uninstall-InstallationAssistant {
    Write-Host "--- Remove Windows Installation Assistant ---" -F Green

    Write-Host "Searching for installation assistant..." -F DarkGray
    $dir = "${env:ProgramFiles(x86)}\WindowsInstallationAssistant"
    $exe = "$dir\Windows10UpgraderApp.exe"

    if (Test-Path $exe) {
        Start-Process $exe -ArgumentList "/SunValley /ForceUninstall" -Wait
        del $dir -Recurse -Force *>$null
        Write-Host "Removal successful." -F DarkGray
    } else {
        Write-Host "Windows Installation Assistant not found." -F DarkGray
    }

    Write-Host "Done."
}

$script:fail = 0
foreach ($arg in $Software) {
    try {
    switch ($arg) {
        # === Microsoft Edge ===
        "Install-Edge" {Install-Browser -Edge -Mode $Mode}
        "Remove-Edge" {Uninstall-Edge -DeleteProfiles:$DeleteProfiles}
        "Optimize-Edge" {Optimize-Browser -Edge}

        # === OneDrive ===
        "Remove-OneDrive" {Uninstall-OneDrive}

        # === PC Health Check ===
        "Remove-PCHealthCheck" {Uninstall-PCHealthCheck}

        # === Windows Installation Assistant ===
        "Remove-InstallationAssistant" {Uninstall-InstallationAssistant}

        # === HEVC & HEIF Extensions ===
        "Install-MediaExtensions" {Install-MediaExtensions}

        # === Brave Browser ===
        "Install-Brave" {Install-Browser -Brave -Mode $Mode}
        "Optimize-Brave" {Optimize-Browser -Brave}

        # === Vivaldi Browser ===
        "Install-Vivaldi" {Install-Browser -Vivaldi -Mode $Mode}

        # === Firefox Browser ===
        "Install-Firefox" {Install-Browser -Firefox -Mode $Mode}
        "Optimize-Firefox" {Optimize-Browser -Firefox}

        # === Chrome Browser ===
        "Install-Chrome" {Install-Browser -Chrome -Mode $Mode}
        "Optimize-Chrome" {Optimize-Browser -Chrome}

        # === Helium Browser ===
        "Install-Helium" {Install-Browser -Helium -Mode $Mode}

        # === Thorium Browser ===
        "Install-Thorium" {Install-Browser -Thorium -Mode $Mode}

        # === Mercury Browser ===
        "Install-Mercury" {Install-Browser -Mercury -Mode $Mode}

        # === .NET Framework 3.5 ===
        "Install-NET3.5" {Install-NET3.5}

        # === DirectX ===
        "Install-DirectX" {Install-DirectX}

        # === VC++ 2005-2022 ===
        "Install-VCRedist" {Install-VCRedist}

        default {
            Write-Host "Error: Invalid argument `"$arg`"" -F Red
            $script:fail = 1
        }
    }
    } catch {
        Write-Host $_.Exception.Message -F Red
        $script:fail = 1
    }
}
exit $script:fail