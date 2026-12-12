@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

reg delete "HKCR\*\shellex\ContextMenuHandlers\Sharing" /f > nul 2>&1
for %%k in (
    "HKCR\.bmp\ShellNew"
    "HKCR\.rtf\ShellNew"
    "HKCR\Directory\Background\shellex\ContextMenuHandlers\Sharing"
    "HKCR\Directory\shellex\ContextMenuHandlers\Sharing"
    "HKCR\Drive\shellex\ContextMenuHandlers\Sharing"
    "HKCR\LibraryFolder\background\shellex\ContextMenuHandlers\Sharing"
    "HKCR\UserLibraryFolder\shellex\ContextMenuHandlers\Sharing"
    "HKCR\Folder\ShellEx\ContextMenuHandlers\Library Location"
    "HKCR\AllFileSystemObjects\ShellEx\ContextMenuHandlers\ModernSharing"
    "HKCR\SystemFileAssociations\.3mf\Shell\3D Edit"
    "HKCR\SystemFileAssociations\.bmp\Shell\3D Edit"
    "HKCR\SystemFileAssociations\.fbx\Shell\3D Edit"
    "HKCR\SystemFileAssociations\.gif\Shell\3D Edit"
    "HKCR\SystemFileAssociations\.jfif\Shell\3D Edit"
    "HKCR\SystemFileAssociations\.jpe\Shell\3D Edit"
    "HKCR\SystemFileAssociations\.jpeg\Shell\3D Edit"
    "HKCR\SystemFileAssociations\.jpg\Shell\3D Edit"
    "HKCR\SystemFileAssociations\.png\Shell\3D Edit"
    "HKCR\SystemFileAssociations\.tif\Shell\3D Edit"
    "HKCR\SystemFileAssociations\.tiff\Shell\3D Edit"
) do reg delete %%k /f > nul 2>&1

reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked" /v "{7AD84985-87B4-4a16-BE58-8B72A5B390F7}" /t REG_SZ /d "" /f > nul 2>&1
reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked" /v "{1d27f844-3a1f-4410-85ac-14651078412d}" /t REG_SZ /d "" /f > nul 2>&1
reg add "HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked" /v "{1d27f844-3a1f-4410-85ac-14651078412d}" /t REG_SZ /d "" /f > nul 2>&1

echo Done.
pause
exit /b 0