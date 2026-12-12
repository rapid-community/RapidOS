function RunAsTI {param ([Parameter(Position=0)]$cmd,[switch]$Exit,[Parameter(ValueFromRemainingArguments)]$xargs)
 $Ex=$Exit.IsPresent-or$xargs-contains'-Exit';$xargs=$xargs|?{$_-ne'-Exit'}
 $wi=[Security.Principal.WindowsIdentity]::GetCurrent();$TI=$wi.User.Value-eq'S-1-5-18'-or$wi.Name-eq'NT SERVICE\TrustedInstaller';$AD=([Security.Principal.WindowsPrincipal]$wi).IsInRole(544)
 $id='RunAsTI'+$PID;$key="Registry::HKU\$($wi.User.Value)\Volatile Environment";$arg='';$rs=$false
 if(!$cmd){if($TI){return};$rs=$true;$arr=[Environment]::GetCommandLineArgs();$i=[array]::IndexOf($arr,'-File');if($i-lt0){$i=[array]::IndexOf($arr,'-f')}
 $csf=Get-PSCallStack|?{$_.ScriptName-and$_.ScriptName-like'*.ps1'}|Select -Last 1;$cs=if($csf){$csf.ScriptName}else{$null}
  if($i -ge 0 -and($i+1)-lt$arr.Count){if(!$cs){$cs=$arr[$i+1]};if(($i+2)-lt$arr.Count){$arg=($arr[($i+2)..($arr.Count-1)]|%{'"'+([string]$_).Replace('"','""')+'"'})-join' '}}
  else{$cp=if($csf){$csf.InvocationInfo.BoundParameters}else{Get-Variable PSBoundParameters -Scope 1 -ValueOnly -EA 0};$ca=if($csf){$csf.InvocationInfo.UnboundArguments}else{Get-Variable args -Scope 1 -ValueOnly -EA 0};if($null-eq$cp){$cp=@{}};if($null-eq$ca){$ca=@()}
  $arg=(@($cp.GetEnumerator()|%{if(($_.Value-is[switch]-and$_.Value.IsPresent)-or($_.Value-eq$true)){"-$($_.Key)"}elseif($_.Value-isnot[switch]-and$_.Value-ne$true-and$_.Value-ne$false){"-$($_.Key) "+'"'+([string]$_.Value).Replace('"','""')+'"'}})+@($ca|%{'"'+([string]$_).Replace('"','""')+'"'})) -join' '}
  if($cs){$cmd='powershell';$arg="-ep bypass -f `"$cs`" $arg"}else{$cmd='powershell';$arg='-ep bypass'}}
 elseif($xargs){$arg=($xargs|%{if($_-like'* *'-and$_-notlike'*"*'-and$_-notlike'[-/]*'){"`"$_`""}else{$_}})-join' '};if($rs-or$Ex){$t=[AppDomain]::CurrentDomain.DefineDynamicAssembly([Reflection.AssemblyName]::new('Z'),1).DefineDynamicModule('Z').DefineType('Z')
 $m=$t.DefinePInvokeMethod('ShowWindow','user32.dll',8214,1,[int],[type[]]([IntPtr],[int]),1,2);$m.SetImplementationFlags(128);$m=$t.DefinePInvokeMethod('GetConsoleWindow','kernel32.dll',8214,1,[IntPtr],[type[]]@(),1,2);$m.SetImplementationFlags(128);$g=$t.CreateType();$j=$g::GetConsoleWindow();$null=$g::ShowWindow($j,0)}
 $V='';'cmd','arg','id','key'|%{$V+="`n`$$_='"+([string](Get-Variable $_ -ValueOnly)).Replace("'","''")+"';"}
 $code=@'
 $I=[int32];$M=[Runtime.InteropServices.Marshal];$P=[IntPtr];$S=[string];$D=@();$T=@();$Z=$P::Size
 $DM=[AppDomain]::CurrentDomain."DefineDynami`cAssembly"(1,1)."DefineDynami`cModule"(1);0..3|%{$D+=$DM."Defin`eType"("AveYo_$_",1179913,[ValueType])};$D+=[uintptr];2..4|%{$D+=$D[$_].MakeByRefType()}
 $F=($S,[Text.StringBuilder],$P,$P,$I,$I,$P,$S,$D[5],$D[6]),([uintptr],$S,$I,$I,$D[7]),([uintptr],$S,$I,$I,[byte[]],$I),($P,$I,$I,$D[7]),($P,$I,[uintptr],$P,[uintptr],$P,$P),$P,$P,[uintptr]
 $list='CreateProcess','RegOpenKeyEx','RegSetValueEx','InitializeProcThreadAttributeList','UpdateProcThreadAttribute','DeleteProcThreadAttributeList','CloseHandle','RegCloseKey'
 $props=[Reflection.FieldInfo[]]@('PreserveSig','SetLastError','CharSet','CallingConvention','EntryPoint','ExactSpelling'|%{[Runtime.InteropServices.DllImportAttribute].GetField($_)})
 # DefinePInvokeMethod keeps its own import flags and ignores DllImportAttribute overrides; DefineMethod applies them
 0..7|%{$9=$D[0].DefineMethod($list[$_],[Reflection.MethodAttributes]'Public,Static',$I,[type[]]$F[$_]);$exe=$list[$_];if($_-lt3){$exe+='W'}
  $9.SetCustomAttribute([Reflection.Emit.CustomAttributeBuilder]::new([Runtime.InteropServices.DllImportAttribute].GetConstructor([type[]]@($S)),[object[]]@($(if($exe.StartsWith('Reg')){'advapi32'}else{'kernel32'})),$props,[object[]]@($true,($_-in 0,3,4,6),[Runtime.InteropServices.CharSet]::Unicode,[Runtime.InteropServices.CallingConvention]::Winapi,$exe,$true)))
  $9.SetImplementationFlags($9.GetMethodImplementationFlags() -bor [Reflection.MethodImplAttributes]::PreserveSig)}
 $DF=($I,$S,$S,$S,$I,$I,$I,$I,$I,$I,$I,$I,[int16],[int16],$P,$P,$P,$P),($D[1],$P),($P,$P,$I,$I)
 1..3|%{$k=$_;$n=1;$DF[$_-1]|%{$null=$D[$k].DefineField('f'+$n++,$_,6)}};0..3|%{$T+=$D[$_].CreateType()}
 function F($1,$2){$T[0].GetMethod($1).Invoke($null,$2)}
 $wi=[Security.Principal.WindowsIdentity]::GetCurrent();$TI=$wi.User.Value-eq'S-1-5-18'-or$wi.Name-eq'NT SERVICE\TrustedInstaller';$As=$null
 if(!$TI){foreach($n in 'TrustedInstaller','winlogon'){$As=@(Get-Process -Name $n -EA 0)[0];if($As){break}
 $null=sc.exe start $n 2>$null;for($k=0;$k-lt60-and!($As=@(Get-Process -Name $n -EA 0)[0]);$k++){Start-Sleep -m 25};if($As){break}}
 if(!$As){Write-Error 'TrustedInstaller unavailable';if($j){$null=$g::ShowWindow($j,1)};return}
 $H=@($P::Zero,$P::Zero);$ready=$false;$Run=$null
 try {$args=[object[]]@($P::Zero,1,0,[uintptr]::Zero);$value=F 'InitializeProcThreadAttributeList' $args
  if(!$value-and$args[3]-ne[uintptr]::Zero){$H[0]=$M::AllocHGlobal($Z);$H[1]=$M::AllocHGlobal([IntPtr]::new([int64]$args[3].ToUInt64()));$M::WriteIntPtr($H[0],$As.Handle);$args[0]=$H[1];$ready=!!(F 'InitializeProcThreadAttributeList' $args)}
  $obj=[Activator]::CreateInstance($T[1]);$obj.f1=10*$Z+32;$info=[Activator]::CreateInstance($T[2]);$info.f1=$obj;$info.f2=$H[1]
  $Run=[object[]]@($null,[Text.StringBuilder]::new("powershell -nop -c iex `$env:R; # $id"),$P::Zero,$P::Zero,0,0x0E080600,$P::Zero,$null,$info,[Activator]::CreateInstance($T[3]))
  $ok=$ready-and(F 'UpdateProcThreadAttribute' @($H[1],0,[uintptr]::new([uint32]0x20000),$H[0],[uintptr]::new([uint32]$Z),$P::Zero,$P::Zero))-and(F 'CreateProcess' $Run)
 } finally {if($ready){$null=F 'DeleteProcThreadAttributeList' @($H[1])};foreach($h in $H){if($h-ne$P::Zero){$M::FreeHGlobal($h)}};if($Run){foreach($h in $Run[9].f1,$Run[9].f2){if($h-ne$P::Zero){$null=F 'CloseHandle' @($h)}}}}
 if(!$ok){Write-Error ([ComponentModel.Win32Exception]::new($M::GetLastWin32Error()));Remove-ItemProperty $key $id -Force -EA 0;if($j){$null=$g::ShowWindow($j,1)}};return};$env:R='';Remove-ItemProperty $key $id -Force -EA 0;$priv=[diagnostics.process]."GetM`ember"('SetPrivilege',42)[0]
 'SeSecurityPrivilege','SeTakeOwnershipPrivilege','SeBackupPrivilege','SeRestorePrivilege'|%{$priv.Invoke($null,@("$_",2))}
 $HKU=[uintptr][uint32]2147483651;$reg=[object[]]@($HKU,'S-1-5-18',8,2,[uintptr]::Zero)
 $exit=F 'RegOpenKeyEx' $reg;if($exit){Write-Error ([ComponentModel.Win32Exception]::new($exit));return};$LNK=$reg[4]
 function L($1,$2,$3){Set-ItemProperty 'HKLM:\SOFTWARE\Classes\AppID\{CDCBCFCA-3CDC-436f-A4E2-0E02075250C2}' 'RunAs' $3
 $b=[Text.Encoding]::Unicode.GetBytes("\Registry\User\$1");$null=F 'RegSetValueEx' @($2,'SymbolicLinkValue',0,6,[byte[]]$b,$b.Length)}
 try{$null=L $key.Split('\')[1] $LNK '';$R=[diagnostics.process]::start($cmd,$arg);if($R){$R.WaitForExit()}}finally{$null=L '.Default' $LNK 'Interactive User';$null=F 'RegCloseKey' @($LNK)}
'@;if($TI-or$AD){$env:R="$V`n$code";try{& ([scriptblock]::Create($code))}catch{if($j){$null=$g::ShowWindow($j,1)};Write-Error $_;return}finally{$env:R=''};if($rs-or$Ex){[Environment]::Exit(0)};return}
 Edit-Registry -Path $key -Name $id -Type MultiString -Value @($V,$code);$a="-nop -c `n$V `$env:R=(Get-Item `$key -EA 0).getvalue(`$id)-join''; iex `$env:R"
 try{(new-object -com shell.application).shellexecute('powershell',$a,'','runas',0)}catch{
 Edit-Registry -Path $key -Name $id -Remove;if($j){$null=$g::ShowWindow($j,1)};Write-Error $_;return};if($rs-or$Ex){[Environment]::Exit(0)}
} # lean & mean snippet by AveYo; refined by RapidOS [haslate]

Export-ModuleMember -Function *