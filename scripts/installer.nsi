Unicode true
!include "MUI2.nsh"
!define APP "Metrolist Flutter"
!define EXE "metrolist_flutter.exe"
!define KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\MetrolistFlutter"
!ifndef Bundle
  !define Bundle "..\build\windows\x64\runner\Release"
!endif

Name "${APP} ${AppVersion}"
BrandingText "${APP} ${AppVersion}"
OutFile "..\build\metrolist-flutter-${AppVersion}.exe"
InstallDir "$LOCALAPPDATA\Programs\Metrolist Flutter"
InstallDirRegKey HKCU "${KEY}" "InstallLocation"
RequestExecutionLevel user
SetCompressor /SOLID lzma
!define MUI_ICON "..\windows\runner\resources\app_icon.ico"
!define MUI_UNICON "..\windows\runner\resources\app_icon.ico"
!define MUI_ABORTWARNING
!define MUI_FINISHPAGE_RUN "$INSTDIR\metrolist_flutter.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Launch Metrolist Flutter"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Section "Metrolist Flutter"
    SetOutPath "$INSTDIR"
    File /r "${Bundle}\*"
    File "..\LICENSE"
    File "..\PLUS_NOTICES.md"
    File "..\README.md"
    WriteUninstaller "$INSTDIR\Uninstall.exe"
    CreateDirectory "$SMPROGRAMS\${APP}"
    CreateShortcut "$SMPROGRAMS\${APP}\${APP}.lnk" "$INSTDIR\${EXE}"
    CreateShortcut "$SMPROGRAMS\${APP}\Uninstall ${APP}.lnk" "$INSTDIR\Uninstall.exe"
    CreateShortcut "$DESKTOP\${APP}.lnk" "$INSTDIR\${EXE}"
    WriteRegStr HKCU "${KEY}" "DisplayName" "${APP}"
    WriteRegStr HKCU "${KEY}" "DisplayVersion" "${AppVersion}"
    WriteRegStr HKCU "${KEY}" "Publisher" "Uzuki-P"
    WriteRegStr HKCU "${KEY}" "InstallLocation" "$INSTDIR"
    WriteRegStr HKCU "${KEY}" "DisplayIcon" "$INSTDIR\${EXE},0"
    WriteRegStr HKCU "${KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
    WriteRegDWORD HKCU "${KEY}" "NoModify" 1
    WriteRegDWORD HKCU "${KEY}" "NoRepair" 1
SectionEnd

Section "Uninstall"
    Delete "$DESKTOP\${APP}.lnk"
    Delete "$SMPROGRAMS\${APP}\${APP}.lnk"
    Delete "$SMPROGRAMS\${APP}\Uninstall ${APP}.lnk"
    RMDir "$SMPROGRAMS\${APP}"
    Delete "$INSTDIR\${EXE}"
    Delete "$INSTDIR\flutter_windows.dll"
    Delete "$INSTDIR\file_selector_windows_plugin.dll"
    Delete "$INSTDIR\native_assets.json"
    Delete "$INSTDIR\LICENSE"
    Delete "$INSTDIR\PLUS_NOTICES.md"
    Delete "$INSTDIR\README.md"
    RMDir /r "$INSTDIR\backend"
    RMDir /r "$INSTDIR\data"
    Delete "$INSTDIR\Uninstall.exe"
    RMDir "$INSTDIR"
    DeleteRegKey HKCU "${KEY}"
SectionEnd
