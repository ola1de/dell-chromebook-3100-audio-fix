; Dell Chromebook 3100 (Fleex) - One-Click Audio Fix v2.1
; One-click fix pack built by Omotoso Omotayo Olawande - github.com/ola1de
; Driver: ferrellsl/Chromebook-SOF-Audio 0.6.6 (open source, unmodified)
Unicode True
SetCompressor /SOLID lzma
RequestExecutionLevel admin

!include "MUI2.nsh"
!include "FileFunc.nsh"
!include "LogicLib.nsh"
!include "x64.nsh"

Name "Dell Chromebook 3100 Audio Fix"
BrandingText "Built by Omotoso Omotayo Olawande - github.com/ola1de"
OutFile "Dell3100-Audio-Fix-OneClick-v2.1-24Dec2026.exe"
InstallDir "$PROGRAMFILES64\Dell3100 Audio Fix"
VIProductVersion "2.1.0.0"
VIAddVersionKey "ProductName" "Dell Chromebook 3100 Audio Fix"
VIAddVersionKey "CompanyName" "Omotoso Omotayo Olawande"
VIAddVersionKey "FileDescription" "One-click audio fix for Dell Chromebook 3100 (Fleex) on Windows - driver Chromebook-SOF-Audio 0.6.6"
VIAddVersionKey "FileVersion" "2.1.0.0"
VIAddVersionKey "LegalCopyright" "Fix pack: Omotoso Omotayo Olawande. Driver: ferrellsl/Chromebook-SOF-Audio (MIT and bundled licences)."

Var Mode
Var EngineExit
Var PowerShell

!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "Fix the sound on your Dell Chromebook 3100"
!define MUI_WELCOMEPAGE_TEXT "One click. No zip, no scripts to run by hand.$\r$\n$\r$\nThis installs the free open-source Chromebook-SOF-Audio 0.6.6 driver (speakers, headphone jack, microphones) and forces every part of it on, so Windows cannot silently keep the old driver that gives no sound.$\r$\n$\r$\nWhat happens:$\r$\n1. It checks your Chromebook first and changes nothing if it does not match.$\r$\n2. A black window shows every step. When it asks, restart.$\r$\n3. After the restart it opens again by itself and finishes, then checks the speakers and plays a test tone.$\r$\n$\r$\nBefore you start: Secure Boot must be OFF in the MrChromebox firmware (ESC at the rabbit splash). The driver is test-signed, so Windows will show a Test Mode watermark, and Memory Integrity will be turned off if it is on - both are required for this free driver. A log is saved to your Desktop either way.$\r$\n$\r$\nBuilt by Omotoso Omotayo Olawande - github.com/ola1de$\r$\nFor Coffee (BTC): bc1qylg5s8eta989ltn6ggyvrqfk0ptjztv3h5q3ty"
!define MUI_FINISHPAGE_TITLE "Check the black window"
!define MUI_FINISHPAGE_TEXT "The fix ran in the black window and saved its log to your Desktop as Dell3100-Audio-Fix-Log.txt.$\r$\n$\r$\nIf it asked for a restart, restart now - after the restart the fix opens again by itself to finish (click Yes if Windows asks). If nothing opens after the restart, run this .exe again and it will continue.$\r$\n$\r$\nIf sound still fails, send Muse the Desktop log file instead of reinstalling.$\r$\n$\r$\nBuilt by Omotoso Omotayo Olawande - github.com/ola1de"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_LANGUAGE "English"

Function .onInit
  SetShellVarContext all
  SetRegView 64
  ; v2.0 bug: this 32-bit installer launched 32-bit PowerShell (System32
  ; redirection), where pnputil does not exist and 64-bit driver installs
  ; fail with 0xE0000235. Always launch the real 64-bit PowerShell.
  StrCpy $PowerShell "$WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
  IfFileExists "$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe" 0 +2
    StrCpy $PowerShell "$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
  StrCpy $Mode "Install"
  ${GetParameters} $R0
  ${If} $R0 == "/finish"
    StrCpy $Mode "Finish"
  ${ElseIf} $R0 == "/verify"
    StrCpy $Mode "Verify"
  ${ElseIf} $R0 == "/uninstall"
    StrCpy $Mode "Uninstall"
  ${ElseIf} $R0 == "/diagnose"
    StrCpy $Mode "Diagnose"
  ${EndIf}
FunctionEnd

Section "Audio Fix" SecMain
  SetOutPath "$INSTDIR"
  File "Fix-Audio.ps1"
  File "README.txt"
  SetOutPath "$INSTDIR\payload"
  File /r "payload\*.*"
  SetOutPath "$INSTDIR"
  ; Keep a persistent copy of this single exe so it can continue after restart
  ClearErrors
  CopyFiles /SILENT "$EXEPATH" "$INSTDIR\Dell3100-Audio-Fix.exe"
  ClearErrors
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Dell3100AudioFix" "DisplayName" "Dell Chromebook 3100 Audio Fix"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Dell3100AudioFix" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Dell3100AudioFix" "Publisher" "Omotoso Omotayo Olawande"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Dell3100AudioFix" "DisplayVersion" "2.1"
  DetailPrint "Running the audio fix ($Mode). Watch the black window - it shows every step..."
  ExecWait '"$PowerShell" -NoProfile -ExecutionPolicy Bypass -File "$INSTDIR\Fix-Audio.ps1" -Mode $Mode -ExePath "$INSTDIR\Dell3100-Audio-Fix.exe" -PayloadDir "$INSTDIR\payload"' $EngineExit
  DetailPrint "Audio fix finished with code $EngineExit. Log: Desktop\Dell3100-Audio-Fix-Log.txt"
SectionEnd

Section "Uninstall"
  SetRegView 64
  StrCpy $PowerShell "$WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
  IfFileExists "$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe" 0 +2
    StrCpy $PowerShell "$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
  ExecWait '"$PowerShell" -NoProfile -ExecutionPolicy Bypass -File "$INSTDIR\Fix-Audio.ps1" -Mode Uninstall -ExePath "$INSTDIR\Dell3100-Audio-Fix.exe" -PayloadDir "$INSTDIR\payload"' $EngineExit
  DeleteRegValue HKLM "Software\Microsoft\Windows\CurrentVersion\RunOnce" "Dell3100AudioFix"
  DeleteRegKey HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Dell3100AudioFix"
  RMDir /r "$INSTDIR"
SectionEnd
