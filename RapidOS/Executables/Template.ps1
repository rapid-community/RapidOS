#Requires -RunAsAdministrator

$dll = "RapidResources\YamlDotNet.dll"
if (!(Test-Path $dll)) {return}
Add-Type -Path $dll

function Yaml {
    param ([Parameter(Position = 0)]$source)

    $parse = {
        param ($item)
        switch ($item.GetType().Name) {
            'YamlMappingNode' {
                $map = [ordered]@{}
                foreach ($entry in $item) {$map.($entry.Key.Value) = & $parse $entry.Value}
                return $map
            }
            'YamlSequenceNode' {
                $arr = foreach ($entry in $item) {& $parse $entry}
                return , @($arr)
            }
            'YamlScalarNode' {
                $val = $item.Value
                if ($null -eq $val) {return $null}
                $digits = if ($val.StartsWith('-')) {$val.Substring(1)} else {$val}
                if ($item.Tag -eq 'tag:yaml.org,2002:int' -or ($digits -and !$digits.Trim('0123456789'))) {return [int64]$val}
                if ($item.Tag -eq 'tag:yaml.org,2002:bool' -or $val -in 'true', 'false', 'yes', 'no', 'on', 'off') {
                    return $val -in 'true', 'yes', 'on'
                }
                return $val
            }
            default {return $item}
        }
    }

    if (!$source) {return}
    $reader = if ($source -is [IO.TextReader]) {$source} else {[IO.File]::OpenText([string]$source)}
    try {
        $stream = [YamlDotNet.RepresentationModel.YamlStream]::new()
        $stream.Load([IO.TextReader]$reader)
        if ($stream.Documents.Count -gt 0) {return & $parse $stream.Documents[0].RootNode}
    }
    finally {
        $reader.Close()
    }
}

function Track {
    param (
        [Parameter(Position = 0)][string]$path,
        [Parameter(Position = 1)][AllowEmptyString()][string]$name
    )
    if ([string]::IsNullOrWhiteSpace($path)) {return}
    $norm = $path.Trim()
    if ($norm.StartsWith('Registry::', 'OrdinalIgnoreCase')) {$norm = $norm.Substring(10)}
    if ($norm.StartsWith('HKCU:\', 'OrdinalIgnoreCase')) {$norm = 'HKCU\' + $norm.Substring(6)}
    if (!$norm.StartsWith('HKCU\', 'OrdinalIgnoreCase')) {return}
    $key = $norm.Substring(5).Trim('\')
    if (!$key -or $key.StartsWith('SOFTWARE\Classes\', 'OrdinalIgnoreCase')) {return}
    if (!$script:keys.ContainsKey($key)) {
        $script:keys[$key] = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    }
    [void]$script:keys[$key].Add($name)
}

function Scan {
    param ([Parameter(Position = 0)][string]$cmd)
    if ([string]::IsNullOrWhiteSpace($cmd)) {return}

    $ast = [Management.Automation.Language.Parser]::ParseInput($cmd, [ref]$null, [ref]$null)
    $vars = @{}
    foreach ($a in $ast.FindAll({$args[0] -is [Management.Automation.Language.AssignmentStatementAst]}, $true)) {
        if ($a.Left -is [Management.Automation.Language.VariableExpressionAst] -and $a.Right.Expression -is [Management.Automation.Language.StringConstantExpressionAst]) {
            $vars[$a.Left.VariablePath.UserPath] = $a.Right.Expression.Value
        }
    }

    foreach ($c in $ast.FindAll({$args[0] -is [Management.Automation.Language.CommandAst]}, $true)) {
        $el = $c.CommandElements
        $exe = $c.GetCommandName()
        if ($exe -in 'Edit-Registry', 'Set-ItemProperty') {
            $p = $null; $n = $null; $rem = $false
            for ($i = 1; $i -lt $el.Count; $i++) {
                if ($el[$i] -is [Management.Automation.Language.CommandParameterAst]) {
                    $pn = $el[$i].ParameterName
                    if ($pn -in 'Remove', 'NoDefault') {$rem = $true; break}
                    if ($pn -in 'Path', 'Name') {
                        $arg = if ($el[$i].Argument) {$el[$i].Argument} elseif (($i + 1) -lt $el.Count) {$el[++$i]}
                        $v = if ($arg -is [Management.Automation.Language.StringConstantExpressionAst]) {$arg.Value}
                             elseif ($arg -is [Management.Automation.Language.VariableExpressionAst]) {$vars[$arg.VariablePath.UserPath]}
                        if ($pn -eq 'Path') {$p = $v} else {$n = $v}
                    }
                }
            }
            if (!$rem -and $null -ne $p -and $null -ne $n) {Track $p $n}
        } elseif ($exe -eq 'reg' -and $el.Count -ge 4 -and $el[1].Value -eq 'add') {
            $p = if ($el[2] -is [Management.Automation.Language.StringConstantExpressionAst]) {$el[2].Value}
                 elseif ($el[2] -is [Management.Automation.Language.VariableExpressionAst]) {$vars[$el[2].VariablePath.UserPath]}
            for ($i = 3; $i -lt $el.Count - 1; $i++) {
                if ($el[$i].Value -eq '/v') {
                    $arg = $el[$i + 1]
                    $n = if ($arg -is [Management.Automation.Language.StringConstantExpressionAst]) {$arg.Value}
                         elseif ($arg -is [Management.Automation.Language.VariableExpressionAst]) {$vars[$arg.VariablePath.UserPath]}
                    if ($null -ne $p -and $null -ne $n) {Track $p $n}
                    break
                }
            }
        }
    }
}

$script:keys = [Collections.Generic.Dictionary[string, Collections.Generic.HashSet[string]]]::new([StringComparer]::OrdinalIgnoreCase)
$src = "$PSScriptRoot\..\Configuration"
$mount = 'Registry::HKU\AME_UserHive_Default'
$opts = Get-Options
$build = [int](Get-Specs -Build).Split('.')[0]

if (!(Test-Path $mount) -or !(Test-Path $src)) {return}

foreach ($item in gci $src -Filter *.yml -Recurse) {
    $data = Yaml $item.FullName
    if (!$data.actions) {continue}

    foreach ($entry in $data.actions) {
        if ($entry.builds) {
            $matched = $false
            foreach ($rule in @($entry.builds)) {
                $text = [string]$rule
                if ($text.StartsWith('>=')) {if ($build -ge [int]$text.Substring(2)) {$matched = $true; break}}
                elseif ($text.StartsWith('<=')) {if ($build -le [int]$text.Substring(2)) {$matched = $true; break}}
                elseif ($text.StartsWith('>')) {if ($build -gt [int]$text.Substring(1)) {$matched = $true; break}}
                elseif ($text.StartsWith('<')) {if ($build -lt [int]$text.Substring(1)) {$matched = $true; break}}
                elseif ($build -eq [int]$text.TrimStart('=')) {$matched = $true; break}
            }
            if (!$matched) {continue}
        }

        if ($entry.option) {
            $opt = [string]$entry.option
            if ($opt.StartsWith('!')) {if ($opts -contains $opt.Substring(1)) {continue}}
            elseif ($opts -notcontains $opt) {continue}
        }

        if ($entry.options) {
            $found = $false
            foreach ($opt in $entry.options) {
                $val = [string]$opt
                if (!$val) {continue}
                if ($val.StartsWith('!')) {if ($opts -notcontains $val.Substring(1)) {$found = $true; break}}
                elseif ($opts -contains $val) {$found = $true; break}
            }
            if (!$found) {continue}
        }

        switch ($entry.oobe) {
            $false {continue}
            $true {}
            'only' {}
            default {if ($entry.iso -eq $true -or $entry.iso -eq 'only') {continue}}
        }

        if ($entry.path -and $entry.Contains('value') -and $entry.operation -ne 'delete') {
            foreach ($val in $entry.path) {Track $val ([string]$entry.value)}
        }
        if ($entry.command) {Scan ([string]$entry.command)}
    }
}

$user = $env:USERNAME
$sid = (Get-ItemProperty 'HKLM:\SOFTWARE\RapidOS\Installation' -Name 'SetupUser' -EA 0).SetupUser
$profiles = Get-CimInstance Win32_UserProfile -EA 0

$targets = [Collections.Generic.List[hashtable]]::new()
$targets.Add(@{Path = $mount; Loaded = $true; Tag = $null})

$dirs = gci "$env:SystemDrive\Users" -Directory -EA 0 | ? {$_.Name -ne $user -and $_.Name -notin 'Default', 'Public', 'All Users', 'Default User', 'WDAGUtilityAccount' -and $_.Name -notlike 'defaultuser*'}
$types = @{String = 'REG_SZ'; ExpandString = 'REG_EXPAND_SZ'; DWord = 'REG_DWORD'; QWord = 'REG_QWORD'; Binary = 'REG_BINARY'; MultiString = 'REG_MULTI_SZ'}

try {
    foreach ($d in $dirs) {
        $dir = $d.FullName
        $wp = $profiles | ? {$_.LocalPath -eq $dir}

        if ($wp -and ($wp.Special -or $wp.SID -eq $sid)) {continue}

        if ($wp -and $wp.Loaded) {
            $targets.Add(@{Path = ("Registry::HKU\" + $wp.SID); Loaded = $true; Tag = $null})
        }
        else {
            $hive = $dir + '\NTUSER.DAT'
            if (!(Test-Path $hive)) {continue}
            $tag = 'TPL_' + [guid]::NewGuid().Guid.Substring(0, 8)
            reg load "HKU\$tag" "$hive" *>$null
            if ($LASTEXITCODE -ne 0) {continue}
            $targets.Add(@{Path = ("Registry::HKU\$tag"); Loaded = $false; Tag = $tag})
        }
    }

    Edit-Registry -Path "HKCU:\SOFTWARE\RapidOS\Deferred" -Remove -NoDefault
    foreach ($t in $targets) {
        if ($t.Path -eq $mount) {continue}
        Edit-Registry -Path "$($t.Path)\SOFTWARE\RapidOS\Deferred" -Remove
    }

    foreach ($entry in $script:keys.GetEnumerator()) {
        $key = $entry.Key
        $sk = Get-Item "HKCU:\$key" -EA 0
        if (!$sk) {continue}

        try {
            $present = [Collections.Generic.HashSet[string]]::new([string[]]$sk.GetValueNames(), [StringComparer]::OrdinalIgnoreCase)
            if (!$present.Count) {continue}

            $names = @(foreach ($n in $entry.Value) {if ($present.Contains($n)) {$n}})
            if (!$names.Count) {continue}

            foreach ($t in $targets) {
                $regdest = $t.Path + '\' + $key
                $dk = Get-Item $regdest -EA 0
                $dp = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                if ($dk) {foreach ($vn in $dk.GetValueNames()) {[void]$dp.Add($vn)}}
                try {
                    foreach ($name in $names) {
                        $data = $sk.GetValue($name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                        $kind = $sk.GetValueKind($name).ToString()
                        if ($dk -and $dp.Contains($name)) {
                            $cur = $dk.GetValue($name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                            if ($dk.GetValueKind($name).ToString() -eq $kind) {
                                $same = if ($kind -eq 'Binary') {[Linq.Enumerable]::SequenceEqual([byte[]]$cur, [byte[]]$data)}
                                        elseif ($kind -eq 'MultiString') {[Linq.Enumerable]::SequenceEqual([string[]]$cur, [string[]]$data)}
                                        else {[string]$cur -ceq [string]$data}
                                if ($same) {continue}
                            }
                        }
                        try {
                            Edit-Registry -Path $regdest -Name $name -Type $kind -Value $data -EA 1
                        } catch {
                            $rt = $types[$kind]
                            if ($rt) {
                                $raw = switch ($kind) {
                                    'Binary' {([BitConverter]::ToString([byte[]]$data)).Replace('-', '')}
                                    'MultiString' {([string[]]$data) -join '\0'}
                                    'DWord' {[BitConverter]::ToUInt32([BitConverter]::GetBytes([int]$data), 0).ToString([Globalization.CultureInfo]::InvariantCulture)}
                                    'QWord' {[BitConverter]::ToUInt64([BitConverter]::GetBytes([long]$data), 0).ToString([Globalization.CultureInfo]::InvariantCulture)}
                                    default {[string]$data}
                                }
                                $rp = $regdest.Substring(10)
                                if ($name -eq '') {reg add $rp /ve /t $rt /d $raw /f *>$null} else {reg add $rp /v $name /t $rt /d $raw /f *>$null}
                                if ($LASTEXITCODE -eq 0) {continue}
                            }
                            $val = if ($data -is [byte[]]) {'<binary>'} else {[string]$data}
                            if ($val.Length -gt 40) {$val = $val.Substring(0, 40) + '...'}
                            Write-Warning "$regdest\$name ($kind=$val) - $($_.Exception.Message)"
                        }
                    }
                } finally {if ($dk) {$dk.Dispose()}}
            }
        } finally {$sk.Dispose()}
    }
}
finally {
    foreach ($t in $targets) {
        if (!$t.Loaded -and $t.Tag) {
            [GC]::Collect()
            [GC]::WaitForPendingFinalizers()
            reg unload "HKU\$($t.Tag)" *>$null
        }
    }
}