; Instalador de Calendario para Windows (Inno Setup 6). Lo compila GitHub Actions:
;   iscc /DVersion=1.0.0 /DOrigen=<carpeta Release> /DSalida=<carpeta> instalador.iss
; Se instala solo para tu usuario (sin permisos de administrador). Tus datos no están
; en la carpeta del programa, así que actualizar o desinstalar no los borra.

#ifndef Version
  #define Version "1.0.0"
#endif
#ifndef Origen
  #define Origen "..\build\windows\x64\runner\Release"
#endif
#ifndef Salida
  #define Salida "..\build\instalador"
#endif

[Setup]
AppId={{C9725234-EC76-4C53-A943-BED3123EFB62}
AppName=Calendario
AppVersion={#Version}
AppVerName=Calendario {#Version}
AppPublisher=danieldiaz06
DefaultDirName={localappdata}\Programs\Calendario
DefaultGroupName=Calendario
DisableProgramGroupPage=yes
DisableDirPage=yes
DisableReadyPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#Salida}
OutputBaseFilename=Calendario-Setup
SetupIconFile=runner\resources\app_icon.ico
UninstallDisplayIcon={app}\Calendario.exe
UninstallDisplayName=Calendario
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "escritorio"; Description: "Crear un acceso directo en el escritorio"; GroupDescription: "Accesos directos:"

[Files]
Source: "{#Origen}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[InstallDelete]
; Quita restos de la versión anterior (p. ej. librerías que ya no se usan).
Type: filesandordirs; Name: "{app}\data"

[Icons]
Name: "{autoprograms}\Calendario"; Filename: "{app}\Calendario.exe"
Name: "{autodesktop}\Calendario"; Filename: "{app}\Calendario.exe"; Tasks: escritorio

[Registry]
; Arranca con Windows, oculto junto al reloj, para que los avisos lleguen con la ventana cerrada.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Calendario"; ValueData: """{app}\Calendario.exe"" --segundo-plano"; Flags: uninsdeletevalue

[Run]
; Windows guarda los iconos en caché: así la barra de tareas y el escritorio enseñan el nuevo.
Filename: "{sys}\ie4uinit.exe"; Parameters: "-show"; Flags: runhidden waituntilterminated skipifdoesntexist
Filename: "{app}\Calendario.exe"; Description: "Abrir Calendario"; Flags: nowait postinstall skipifsilent
; Actualización automática (/VERYSILENT /reabrir=...): vuelve a abrir la app.
Filename: "{app}\Calendario.exe"; Parameters: "{param:reabrir}"; Flags: nowait; Check: Reabrir

[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/IM Calendario.exe /F"; Flags: runhidden; RunOnceId: "CerrarCalendario"

[Code]
function Reabrir: Boolean;
begin
  Result := WizardSilent and (ExpandConstant('{param:reabrir}') <> '');
end;

// Sigue abierta en segundo plano: se cierra antes de copiar los archivos nuevos.
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Codigo: Integer;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/IM Calendario.exe /F', '', SW_HIDE, ewWaitUntilTerminated, Codigo);
  Result := '';
end;
