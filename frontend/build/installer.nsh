; ===========================================================================
;  Instalador NSIS de WPS5 (electron-builder)
;
;  Requisitos cubiertos:
;   1) Nombre visible "WPS5"; la carpeta de datos de usuario en AppData se
;      mantiene como "FifhtStation" (definida en electron/main.js), por lo que
;      los juegos, perfiles y configuracion de los usuarios existentes no se
;      pierden al cambiar el productName.
;   2) Actualizacion sobre instalaciones previas (FifthStation UI o WPS5):
;      customInit elige una $INSTDIR que contenga "WPS5" (evita anidar
;      "...\FifthStation UI\WPS5"), customInstall borra accesos y ejecutables
;      heredados de FifthStation UI, y customCheckAppRunning cierra la app
;      vieja si sigue abierta. AppData se conserva (deleteAppDataOnUninstall
;      = false en package.json).
;   3) Aspecto mejorado: tema oscuro coordinado, BrandingText de cabecera y
;      paginas de bienvenida y finalizacion con marca, usando los bitmaps de
;      cabecera/lateral ya configurados en package.json.
; ===========================================================================

; ── Tema MUI (definir antes de las paginas del instalador) ──────────────────
!include nsDialogs.nsh
!include WinMessages.nsh
!ifndef MUI_BGCOLOR
  !define MUI_BGCOLOR "120E18"
!endif
!ifndef MUI_TEXTCOLOR
  !define MUI_TEXTCOLOR "FFFFFF"
!endif
!ifndef MUI_INSTFILESPAGE_COLORS
  !define MUI_INSTFILESPAGE_COLORS "FFFFFF 120E18"
!endif
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE_3LINES
!define MUI_FINISHPAGE_TITLE_3LINES

; ── Cierre forzado de WPS5 y sus procesos auxiliares ───────────────────────
; Causa del error "No se puede cerrar WPS5":
;  - El filtro anterior '/FI "USERNAME eq %USERNAME%"' de taskkill exige el
;    formato DOMINIO\usuario; con solo el nombre no coincide con ningun
;    proceso, asi que NO mataba nada (y el 2>NUL ocultaba el mensaje).
;  - Faltaba /T: los procesos hijos (backend de la tienda, GPU/renderer,
;    etc.) quedaban vivos.
;  - xinput-watcher.exe y windows-media-sessions-backend.exe son procesos
;    auxiliares que bloquean archivos de la carpeta de instalacion si la app
;    se cierra de forma abrupta.
; Se hacen dos pasadas con espera para cubrir procesos que tardan en morir.
!macro WPS5KillAppProcesses
  nsExec::Exec 'taskkill /F /T /IM "WPS5.exe"'
  Pop $R1
  nsExec::Exec 'taskkill /F /T /IM "FifthStation UI.exe"'
  Pop $R1
  nsExec::Exec 'taskkill /F /IM "xinput-watcher.exe"'
  Pop $R1
  nsExec::Exec 'taskkill /F /IM "windows-media-sessions-backend.exe"'
  Pop $R1
  Sleep 1500
  nsExec::Exec 'taskkill /F /T /IM "WPS5.exe"'
  Pop $R1
  nsExec::Exec 'taskkill /F /T /IM "FifthStation UI.exe"'
  Pop $R1
  Sleep 1000
!macroend

; ── Limpieza propia de la version anterior ─────────────────────────────────
; Por que: el mensaje "No se puede cerrar WPS5 ... Reintentar" de
; electron-builder tambien sale cuando el DESINSTALADOR DE LA VERSION VIEJA
; termina con un codigo distinto de 0 (se ejecuta en modo silencioso /S), aunque
; no haya ningun proceso abierto. Ese desinstalador ya esta en el equipo del
; usuario y no se puede modificar. Para no depender de el, antes de que
; electron-builder lo busque:
;   1) se borra la carpeta de la instalacion previa (solo si contiene
;      WPS5.exe o FifthStation UI.exe, para no tocar carpetas ajenas), y
;   2) se elimina su entrada de desinstalacion del registro, de modo que
;      electron-builder no lo invoque.
; Los datos de usuario (AppData\FifhtStation) no se tocan. Esto se hace aqui
; (inicio de la instalacion real) y no en customInit para no borrar nada si el
; usuario cancela el asistente antes de instalar.
; Solo se declara en el instalador: en la pasada del desinstalador no se usa y
; NSIS lanzaria "warning 6001" (que electron-builder trata como error).
!ifndef BUILD_UNINSTALLER
  Var WPS5OldInstDir
  Var WPS5ShellProfile
  Var WPS5DesktopRadio
  Var WPS5ShellRadio
!endif

!macro WPS5PreCleanOldInstall
  ${If} $WPS5OldInstDir != ""
    ${If} ${FileExists} "$WPS5OldInstDir\WPS5.exe"
    ${OrIf} ${FileExists} "$WPS5OldInstDir\FifthStation UI.exe"
      RMDir /r "$WPS5OldInstDir"
    ${EndIf}
  ${EndIf}

  ${If} $INSTDIR != "$WPS5OldInstDir"
    ${If} ${FileExists} "$INSTDIR\WPS5.exe"
    ${OrIf} ${FileExists} "$INSTDIR\FifthStation UI.exe"
      RMDir /r "$INSTDIR"
    ${EndIf}
  ${EndIf}

  DeleteRegKey HKCU "${UNINSTALL_REGISTRY_KEY}"
  DeleteRegKey HKLM "${UNINSTALL_REGISTRY_KEY}"
  !ifdef UNINSTALL_REGISTRY_KEY_2
    DeleteRegKey HKCU "${UNINSTALL_REGISTRY_KEY_2}"
    DeleteRegKey HKLM "${UNINSTALL_REGISTRY_KEY_2}"
  !endif
  ClearErrors
!macroend

!macro WPS5EnsureExplorerForCurrentSession
  !ifdef BUILD_UNINSTALLER
    Call un.WPS5EnsureExplorerForCurrentSession
  !else
    Call WPS5EnsureExplorerForCurrentSession
  !endif
!macroend

; ── Marca de cabecera ──────────────────────────────────────────────────────
; Sobreescribe el BrandingText por defecto de electron-builder
; ("${PRODUCT_NAME} ${VERSION}") mostrando solo "WPS5".
!macro customHeader
  BrandingText "WPS5"
!macroend

; ── Pagina de bienvenida (instalador) ──────────────────────────────────────
!macro customWelcomePage
  !define MUI_WELCOMEPAGE_TITLE "Bem-vindo ao WPS5"
  !define MUI_WELCOMEPAGE_TEXT "Este assistente vai instalar ou atualizar o WPS5.$\r$\n$\r$\nSe houver uma versao anterior, ela sera substituida. Seus jogos, perfis e configuracoes em AppData serao mantidos.$\r$\n$\r$\nClique em Avancar para continuar."
  !insertmacro MUI_PAGE_WELCOME
!macroend

; ── Pagina de bienvenida (desinstalador) ───────────────────────────────────
!macro customUnWelcomePage
  !define MUI_WELCOMEPAGE_TITLE "Desinstalar o WPS5"
  !define MUI_WELCOMEPAGE_TEXT "Este assistente vai desinstalar o WPS5.$\r$\n$\r$\nSeus dados em AppData serao mantidos para que voce possa reinstalar o app sem perder a biblioteca ou as configuracoes.$\r$\n$\r$\nClique em Avancar para continuar."
  !insertmacro MUI_UNPAGE_WELCOME
!macroend

; ── Pagina de finalizacion con marca y opcion de iniciar la app ────────────
!macro customFinishPage
  Page custom WPS5ShellProfilePage WPS5ShellProfileLeave
  !define MUI_FINISHPAGE_TITLE "O WPS5 esta pronto"
  !define MUI_FINISHPAGE_TEXT "A instalacao ou atualizacao foi concluida.$\r$\n$\r$\nSeus dados em AppData foram mantidos. A troca do shell entra em vigor no proximo login do Windows."
  !define MUI_FINISHPAGE_RUN
  !define MUI_FINISHPAGE_RUN_TEXT "Iniciar o WPS5 agora"
  !define MUI_FINISHPAGE_RUN_FUNCTION "StartApp"
  Function StartApp
    StrCpy $1 ""
    ${if} ${isUpdated}
      StrCpy $1 "--updated"
    ${endif}
    ${If} $WPS5ShellProfile == "shell"
      ${If} $1 == ""
        StrCpy $1 "--shell"
      ${Else}
        StrCpy $1 "$1 --shell"
      ${EndIf}
    ${EndIf}
    ${StdUtils.ExecShellAsUser} $0 "$launchLink" "open" "$1"
  FunctionEnd
  !insertmacro MUI_PAGE_FINISH
!macroend

; ── Deteccion de instalacion previa y ajuste de $INSTDIR ───────────────────
; Si ya hay una instalacion previa (mismo appId) reutiliza su ubicacion. Si el
; nombre de carpeta antiguo no contiene "WPS5", usa la carpeta hermana WPS5:
; asi electron-builder no anida "...\FifthStation UI\WPS5" al comprobar
; APP_FILENAME. La copia vieja se desinstala por GUID/appId; los datos de
; AppData se conservan.
!macro customInit
  StrCpy $R9 ""

  ${If} $perUserInstallationFolder != ""
    StrCpy $R9 "$perUserInstallationFolder"
  ${ElseIf} $perMachineInstallationFolder != ""
    StrCpy $R9 "$perMachineInstallationFolder"
  ${EndIf}

  ${If} $R9 == ""
    ${If} ${FileExists} "$LOCALAPPDATA\Programs\WPS5\WPS5.exe"
      StrCpy $R9 "$LOCALAPPDATA\Programs\WPS5"
    ${ElseIf} ${FileExists} "$LOCALAPPDATA\Programs\FifthStation UI\FifthStation UI.exe"
      StrCpy $R9 "$LOCALAPPDATA\Programs\FifthStation UI"
    ${ElseIf} ${FileExists} "$LOCALAPPDATA\Programs\FifthStationUI\FifthStation UI.exe"
      StrCpy $R9 "$LOCALAPPDATA\Programs\FifthStationUI"
    ${ElseIf} ${FileExists} "$PROGRAMFILES\FifthStation UI\FifthStation UI.exe"
      StrCpy $R9 "$PROGRAMFILES\FifthStation UI"
    ${ElseIf} ${FileExists} "$PROGRAMFILES64\FifthStation UI\FifthStation UI.exe"
      StrCpy $R9 "$PROGRAMFILES64\FifthStation UI"
    ${ElseIf} ${FileExists} "$PROGRAMFILES\WPS5\WPS5.exe"
      StrCpy $R9 "$PROGRAMFILES\WPS5"
    ${ElseIf} ${FileExists} "$PROGRAMFILES64\WPS5\WPS5.exe"
      StrCpy $R9 "$PROGRAMFILES64\WPS5"
    ${EndIf}
  ${EndIf}

  ${If} $R9 != ""
    Push $R9
    Push "WPS5"
    Call WPS5StrContains
    Pop $R8
    ${If} $R8 != ""
      StrCpy $INSTDIR "$R9"
    ${Else}
      Push $R9
      Call WPS5GetParent
      Pop $R7
      ${If} $R7 != ""
        StrCpy $INSTDIR "$R7\WPS5"
      ${Else}
        StrCpy $INSTDIR "$R9"
      ${EndIf}
    ${EndIf}
  ${EndIf}

  ; ── Cerrar procesos previos antes de instalar (customInit) ────────────────
  ; Se ejecuta SIEMPRE (sin depender de que exista el .exe en $INSTDIR) y
  ; antes de que corra el desinstalador de la version vieja, para que ese
  ; desinstalador no encuentre WPS5.exe abierto y muestre
  ; "No se puede cerrar WPS5".
  !insertmacro WPS5EnsureExplorerForCurrentSession
  !insertmacro WPS5KillAppProcesses

  ; Recordar la carpeta de la instalacion previa para la limpieza posterior
  ; (WPS5PreCleanOldInstall); $R9 se pisa mas adelante, la variable no.
  StrCpy $WPS5OldInstDir "$R9"
!macroend

; ── Cierre en el desinstalador ─────────────────────────────────────────────
!macro customUnInit
  !insertmacro WPS5EnsureExplorerForCurrentSession
  !insertmacro WPS5KillAppProcesses
!macroend

!macro customUnInstall
  Call un.WPS5RestoreShell
!macroend

; ── Limpieza de restos heredados de FifthStation UI ────────────────────────
!macro customInstall
  Delete "$DESKTOP\FifthStation UI.lnk"
  Delete "$SMPROGRAMS\FifthStation UI.lnk"
  Delete "$INSTDIR\FifthStation UI.exe"
  Delete "$INSTDIR\Uninstall FifthStation UI.exe"
!macroend

; ── Cierre automático de la app si sigue en ejecucion ──────────────────────
; Al actualizar sobre una version previa, si WPS5.exe (o el legado
; FifthStation UI.exe) sigue abierto, el instalador lo termina automaticamente
; para poder sobrescribir los archivos. Usa taskkill directo (sin verificar
; primero con tasklist) para evitar dependencias de $CmdPath/$FindPath que a
; veces no estan definidas en el contexto del instalador. Si el proceso no
; existe, taskkill falla silenciosamente y se continúa igual.
; El instalador (WPS5-Setup-*.exe) no coincide con IMAGENAME eq WPS5.exe,
; por lo que nunca se auto-detecta ni se mata a si mismo.
!macro customCheckAppRunning
  ; customInit ya intento cerrar todo; aqui se reintenta por si la app
  ; (o un proceso auxiliar) fue relanzada entre medias.
  !insertmacro WPS5KillAppProcesses

  ; Solo en el instalador (no en el desinstalador): eliminar la version
  ; anterior nosotros mismos para no depender de su desinstalador.
  !ifndef BUILD_UNINSTALLER
    Call WPS5PrepareForOldInstallCleanup
    !insertmacro WPS5PreCleanOldInstall
  !endif
!macroend

; ── Funciones auxiliares (solo instalador) ─────────────────────────────────
; WPS5GetParent / WPS5StrContains las usa customInit. En el desinstalador no
; se invocan (customInit no se inserta), por eso se guardan con
; !ifndef BUILD_UNINSTALLER.
!ifndef BUILD_UNINSTALLER
Function WPS5EnsureExplorerForCurrentSession
  ReadRegStr $R0 HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell"
  ReadRegStr $R1 HKCU "Software\WPS5\ShellIntegration" "ManagedShell"
  ${If} $R0 != ""
  ${AndIf} $R0 == $R1
    ClearErrors
    Exec '"$WINDIR\explorer.exe"'
    IfErrors WPS5ExplorerLaunchError
    Sleep 1000
  ${EndIf}
  Return

  WPS5ExplorerLaunchError:
  MessageBox MB_ICONSTOP "Nao foi possivel iniciar o Explorer. O WPS5 continuara aberto e a operacao foi interrompida."
  Abort
FunctionEnd

Function WPS5PrepareForOldInstallCleanup
  ReadRegStr $R0 HKCU "Software\WPS5\ShellIntegration" "ManagedShell"
  ReadRegStr $R1 HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell"
  ${If} $R0 != ""
  ${AndIf} $R0 == $R1
    ReadRegStr $R2 HKCU "Software\WPS5\ShellIntegration" "BackupShell"
    ${If} $R2 == ""
      StrCpy $R2 "explorer.exe"
    ${EndIf}
    ClearErrors
    WriteRegStr HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell" "$R2"
    IfErrors WPS5PrepareShellError
    ReadRegStr $R3 HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell"
    ${If} $R3 != $R2
      Goto WPS5PrepareShellError
    ${EndIf}
  ${EndIf}
  Return

  WPS5PrepareShellError:
  MessageBox MB_ICONSTOP "Nao foi possivel restaurar o shell anterior antes de substituir os arquivos. A instalacao foi interrompida."
  Abort
FunctionEnd

Function WPS5GetParent
  Exch $R0
  Push $R1
  Push $R2
  StrLen $R1 $R0
  IntOp $R1 $R1 - 1
  WPS5GetParentLoop:
    IntCmp $R1 0 WPS5GetParentNotFound
    StrCpy $R2 $R0 1 $R1
    StrCmp $R2 "\" WPS5GetParentFound
    IntOp $R1 $R1 - 1
    Goto WPS5GetParentLoop
  WPS5GetParentFound:
    StrCpy $R0 $R0 $R1
    Goto WPS5GetParentDone
  WPS5GetParentNotFound:
    StrCpy $R0 ""
  WPS5GetParentDone:
    Pop $R2
    Pop $R1
    Exch $R0
FunctionEnd

Function WPS5StrContains
  Exch $R0
  Exch
  Exch $R1
  Push $R2
  Push $R3
  Push $R4
  StrLen $R2 $R0
  StrCpy $R3 0
  loop:
    StrCpy $R4 $R1 $R2 $R3
    StrCmp $R4 "" notfound
    StrCmp $R4 $R0 found
    IntOp $R3 $R3 + 1
    Goto loop
  found:
    StrCpy $R0 $R4
    Goto done
  notfound:
    StrCpy $R0 ""
  done:
    Pop $R4
    Pop $R3
    Pop $R2
    Pop $R1
    Exch $R0
FunctionEnd

Function WPS5ShellProfilePage
  nsDialogs::Create 1018
  Pop $0
  ${If} $0 == error
    MessageBox MB_ICONSTOP "Nao foi possivel abrir a pagina de perfil. A integracao de shell nao foi alterada."
    Abort
  ${EndIf}

  GetDlgItem $1 $HWNDPARENT 3
  EnableWindow $1 0

  ${NSD_CreateLabel} 0 0 100% 28u "Escolha como o Windows deve iniciar nesta conta. Voce pode mudar esta opcao reinstalando o WPS5."
  Pop $0
  ${NSD_CreateRadioButton} 0 42u 100% 16u "Desktop padrao do Windows (Explorer)"
  Pop $WPS5DesktopRadio
  ${NSD_CreateRadioButton} 0 64u 100% 16u "WPS5 como shell da conta atual"
  Pop $WPS5ShellRadio
  ${NSD_CreateLabel} 12u 84u 92% 38u "O perfil WPS5 substitui o Explorer somente nesta conta. Ao sair do WPS5, o Explorer sera iniciado como alternativa para a sessao atual."
  Pop $0

  ReadRegStr $0 HKCU "Software\WPS5\ShellIntegration" "Profile"
  ${If} $0 == "shell"
    ${NSD_Check} $WPS5ShellRadio
    StrCpy $WPS5ShellProfile "shell"
  ${Else}
    ${NSD_Check} $WPS5DesktopRadio
    StrCpy $WPS5ShellProfile "desktop"
  ${EndIf}

  nsDialogs::Show
FunctionEnd

Function WPS5ShellProfileLeave
  ${NSD_GetState} $WPS5ShellRadio $0
  ${If} $0 == ${BST_CHECKED}
    StrCpy $WPS5ShellProfile "shell"
    Call WPS5ApplyShellProfile
  ${Else}
    StrCpy $WPS5ShellProfile "desktop"
    Call WPS5RestoreShell
  ${EndIf}
FunctionEnd

Function WPS5ApplyShellProfile
  ReadRegStr $R0 HKCU "Software\WPS5\ShellIntegration" "BackupShell"
  ${If} $R0 == ""
    ReadRegStr $R0 HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell"
    ${If} $R0 == ""
      StrCpy $R0 "explorer.exe"
    ${EndIf}
    ClearErrors
    WriteRegStr HKCU "Software\WPS5\ShellIntegration" "BackupShell" "$R0"
    IfErrors WPS5ShellRegistryError
  ${EndIf}

  StrCpy $R1 '"$INSTDIR\WPS5.exe" --shell'
  ClearErrors
  WriteRegStr HKCU "Software\WPS5\ShellIntegration" "ManagedShell" "$R1"
  IfErrors WPS5ShellRegistryError
  WriteRegStr HKCU "Software\WPS5\ShellIntegration" "Profile" "shell"
  IfErrors WPS5ShellRegistryError
  WriteRegStr HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell" "$R1"
  IfErrors WPS5ShellRegistryError

  ReadRegStr $R2 HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell"
  ${If} $R2 != $R1
    Goto WPS5ShellRegistryError
  ${EndIf}
  Return

  WPS5ShellRegistryError:
  MessageBox MB_ICONSTOP "Nao foi possivel configurar o shell do Windows para esta conta. O perfil anterior foi mantido; execute o instalador novamente ou escolha o desktop padrao."
  Abort
FunctionEnd

Function WPS5RestoreShell
  ReadRegStr $R0 HKCU "Software\WPS5\ShellIntegration" "ManagedShell"
  ReadRegStr $R1 HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell"
  ${If} $R0 != ""
  ${AndIf} $R0 == $R1
    ReadRegStr $R2 HKCU "Software\WPS5\ShellIntegration" "BackupShell"
    ${If} $R2 == ""
      StrCpy $R2 "explorer.exe"
    ${EndIf}
    ClearErrors
    WriteRegStr HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell" "$R2"
    IfErrors WPS5RestoreShellError
    ReadRegStr $R3 HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell"
    ${If} $R3 != $R2
      Goto WPS5RestoreShellError
    ${EndIf}
  ${EndIf}

  DeleteRegValue HKCU "Software\WPS5\ShellIntegration" "BackupShell"
  DeleteRegValue HKCU "Software\WPS5\ShellIntegration" "ManagedShell"
  DeleteRegValue HKCU "Software\WPS5\ShellIntegration" "Profile"
  DeleteRegKey /ifempty HKCU "Software\WPS5\ShellIntegration"
  Return

  WPS5RestoreShellError:
  MessageBox MB_ICONSTOP "Nao foi possivel restaurar o shell anterior do Windows. A alteracao do perfil foi interrompida."
  Abort
FunctionEnd
!else
Function un.WPS5EnsureExplorerForCurrentSession
  ReadRegStr $R0 HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell"
  ReadRegStr $R1 HKCU "Software\WPS5\ShellIntegration" "ManagedShell"
  ${If} $R0 != ""
  ${AndIf} $R0 == $R1
    ClearErrors
    Exec '"$WINDIR\explorer.exe"'
    IfErrors WPS5UninstallExplorerLaunchError
    Sleep 1000
  ${EndIf}
  Return

  WPS5UninstallExplorerLaunchError:
  MessageBox MB_ICONSTOP "Nao foi possivel iniciar o Explorer. O WPS5 continuara aberto e a desinstalacao foi interrompida."
  Abort
FunctionEnd

Function un.WPS5RestoreShell
  ReadRegStr $R0 HKCU "Software\WPS5\ShellIntegration" "ManagedShell"
  ReadRegStr $R1 HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell"
  ${If} $R0 != ""
  ${AndIf} $R0 == $R1
    ReadRegStr $R2 HKCU "Software\WPS5\ShellIntegration" "BackupShell"
    ${If} $R2 == ""
      StrCpy $R2 "explorer.exe"
    ${EndIf}
    ClearErrors
    WriteRegStr HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell" "$R2"
    IfErrors WPS5UninstallShellError
    ReadRegStr $R3 HKCU "Software\Microsoft\Windows NT\CurrentVersion\Winlogon" "Shell"
    ${If} $R3 != $R2
      Goto WPS5UninstallShellError
    ${EndIf}
  ${EndIf}

  DeleteRegValue HKCU "Software\WPS5\ShellIntegration" "BackupShell"
  DeleteRegValue HKCU "Software\WPS5\ShellIntegration" "ManagedShell"
  DeleteRegValue HKCU "Software\WPS5\ShellIntegration" "Profile"
  DeleteRegKey /ifempty HKCU "Software\WPS5\ShellIntegration"
  Return

  WPS5UninstallShellError:
  MessageBox MB_ICONSTOP "Nao foi possivel restaurar o shell anterior do Windows. A desinstalacao foi interrompida para evitar deixar a conta sem um shell valido."
  Abort
FunctionEnd
!endif
