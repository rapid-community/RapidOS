@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

powershell -c "$lines=Get-Content -LiteralPath $env:script; $idx=$lines.IndexOf(':PS'); iex ($lines[($idx+1)..($lines.Length-1)] -join [Environment]::NewLine)"
exit /b

:PS
while ($true) {
    cls
    Write-Host 'Vivaldi Configuration' -F Yellow
    Write-Host
    Write-Host '[1] Install Vivaldi'
    Write-Host '[2] Documentation'
    Write-Host '[Q] Quit'
    Write-Host

    switch ((Read-Host 'Select an option').Trim()) {
        '1' {
            cls
            & "$env:SystemRoot\RapidScripts\Playbook\Software.ps1" -Software Install-Vivaldi
            $null = Read-Host 'Press Enter to continue'
        }
        '2' {Start-Process 'https://rapid-community.ru/docs/post-installation/browsers/'}
        'Q' {return}
        default {
            Write-Host 'Invalid choice.' -F Red
            $null = Read-Host 'Press Enter to continue'
        }
    }
}