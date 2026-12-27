Unicode true
RequestExecutionLevel user
Name "Signal Lost"
OutFile "${OUTPUT_EXE}"
InstallDir "$LOCALAPPDATA\Programs\Signal Lost"
InstallDirRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\SignalLost" "InstallLocation"
SetCompressor /SOLID lzma
!ifndef VERSION
  !define VERSION "0.9.1"
!endif
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "Signal Lost"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "FileDescription" "Signal Lost Cross-Platform Playtest Update Setup"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" ""

!include "MUI2.nsh"
!include "x64.nsh"
!define MUI_ICON "${STAGE_DIR}\Signal Lost.ico"
!define MUI_UNICON "${STAGE_DIR}\Signal Lost.ico"
!define MUI_FINISHPAGE_RUN "$INSTDIR\signal-lost.exe"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

!define UNINSTALL_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\SignalLost"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_OK|MB_ICONSTOP "Signal Lost requires 64-bit Windows."
    Abort
  ${EndIf}
FunctionEnd

Section "Signal Lost (required)"
  SectionIn RO
  SetShellVarContext current
  SetOutPath "$INSTDIR"
  File "${STAGE_DIR}\signal-lost.exe"
  File "${STAGE_DIR}\signal-lost.pck"
  File "${STAGE_DIR}\Signal Lost.ico"
  File "${STAGE_DIR}\ASSETS_PROVENANCE.md"
  File "${STAGE_DIR}\QUICKSTART.txt"
  File "${STAGE_DIR}\TAILSCALE_GUIDE.md"
  File "${STAGE_DIR}\VERSION.txt"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateDirectory "$SMPROGRAMS\Signal Lost"
  CreateShortcut "$SMPROGRAMS\Signal Lost\Signal Lost.lnk" "$INSTDIR\signal-lost.exe" "" "$INSTDIR\Signal Lost.ico"
  CreateShortcut "$SMPROGRAMS\Signal Lost\Uninstall Signal Lost.lnk" "$INSTDIR\Uninstall.exe"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayName" "Signal Lost"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayIcon" "$INSTDIR\Signal Lost.ico"
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoRepair" 1
SectionEnd

Section /o "Desktop shortcut"
  SetShellVarContext current
  SetOutPath "$INSTDIR"
  CreateShortcut "$DESKTOP\Signal Lost.lnk" "$INSTDIR\signal-lost.exe" "" "$INSTDIR\Signal Lost.ico"
SectionEnd

Section "Uninstall"
  SetShellVarContext current
  Delete "$DESKTOP\Signal Lost.lnk"
  Delete "$SMPROGRAMS\Signal Lost\Signal Lost.lnk"
  Delete "$SMPROGRAMS\Signal Lost\Uninstall Signal Lost.lnk"
  RMDir "$SMPROGRAMS\Signal Lost"
  Delete "$INSTDIR\signal-lost.exe"
  Delete "$INSTDIR\signal-lost.pck"
  Delete "$INSTDIR\Signal Lost.ico"
  Delete "$INSTDIR\ASSETS_PROVENANCE.md"
  Delete "$INSTDIR\QUICKSTART.txt"
  Delete "$INSTDIR\TAILSCALE_GUIDE.md"
  Delete "$INSTDIR\VERSION.txt"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${UNINSTALL_KEY}"
SectionEnd
