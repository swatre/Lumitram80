; Installateur de Lumitram 80, émulateur de TRS-80 Model I. Lancer creer.ps1, qui passe Version, Programme et Licences.
; Ne contient aucune ROM : elles sont protégées, chacun fournit les siennes. Les
; seuls jeux sont LA NUÉE, FOND DE CALE, DERNIER RANG, QUI S'Y FROTTE, GARE AU
; GRISOU, MONTE-EN-L'AIR et MÈCHE COURTE, écrits pour ce projet.

#define Nom "Lumitram 80"
; Noms avant la version 1.5.0, puis avant la 1.6.0.
#define AncienNom "TRS-80 Model I"
#define AncienNom2 "Mirage 80"

[Setup]
; Ne jamais changer AppId : c'est ce qui permet les mises à jour.
AppId={{7B1E4C52-3D0A-4F57-9C66-80A1B2D41977}
AppName={#Nom}
AppVersion={#Version}
AppVerName={#Nom} {#Version}
VersionInfoVersion={#Version}
DefaultDirName={autopf}\Lumitram 80
DisableDirPage=auto
DisableProgramGroupPage=yes
; Pour l'utilisateur courant seulement : pas de droits administrateur.
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir=..\dist
OutputBaseFilename=Lumitram80-Setup
SetupIconFile=..\assets\trs80.ico
UninstallDisplayIcon={app}\Lumitram80.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "bureau"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Dirs]
Name: "{userdocs}\TRS-80\Cassettes"; Flags: uninsneveruninstall
Name: "{userdocs}\TRS-80\ROM"; Flags: uninsneveruninstall

; Une mise à jour garde le dossier d'installation et retire les anciens noms.
[InstallDelete]
Type: files; Name: "{app}\TRS80.exe"
Type: files; Name: "{app}\Mirage80.exe"
Type: files; Name: "{autoprograms}\{#AncienNom}.lnk"
Type: files; Name: "{autodesktop}\{#AncienNom}.lnk"
Type: files; Name: "{autoprograms}\{#AncienNom2}.lnk"
Type: files; Name: "{autodesktop}\{#AncienNom2}.lnk"

[Files]
Source: "{#Programme}"; DestDir: "{app}"; DestName: "Lumitram80.exe"; Flags: ignoreversion
Source: "LISEZMOI.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Licences}\*"; DestDir: "{app}"; Flags: ignoreversion
; Une cassette déjà présente n'est ni remplacée ni effacée, sauf une ancienne
; version de LA NUÉE ou de DERNIER RANG : voir AncienneVersion.
Source: "..\jeux\nuee\nuee.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: uninsneveruninstall; Check: AInstaller('nuee.cas')
Source: "..\jeux\cale\cale.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\jeux\echecs\rang.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: uninsneveruninstall; Check: AInstaller('rang.cas')
Source: "..\jeux\frotte\frotte.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\jeux\grisou\grisou.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\jeux\monte\monte.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\jeux\meche\meche.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\jeux\oubli\oubli.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\jeux\verre\verre.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\jeux\tac\tac.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\jeux\loup\loup.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\jeux\phare\phare.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\jeux\vaches\vaches.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\jeux\chef\chef.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\jeux\lacets\lacets.cas"; DestDir: "{userdocs}\TRS-80\Cassettes"; Flags: onlyifdoesntexist uninsneveruninstall

[Icons]
Name: "{autoprograms}\{#Nom}"; Filename: "{app}\Lumitram80.exe"
Name: "{autodesktop}\{#Nom}"; Filename: "{app}\Lumitram80.exe"; Tasks: bureau

[Run]
Filename: "{app}\Lumitram80.exe"; Description: "{cm:LaunchProgram,{#Nom}}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: files; Name: "{userappdata}\TRS80\reglages.ini"
Type: dirifempty; Name: "{userappdata}\TRS80"

[Code]
{ Empreintes de nos jeux dans les versions passées : en ajouter une à chaque
  changement d'un jeu. Un fichier inconnu appartient à l'utilisateur. }
function AncienneVersion(Fichier: String): Boolean;
var
  Empreinte: String;
begin
  Empreinte := GetSHA256OfFile(Fichier);
  Result := (Empreinte = 'b6d38c893320a17334c79302d1cdfd67ab85ee8dea64c2c55f4aaab2c4c2bfe9') { LA NUÉE, 1.4.0 à 1.6.0 }
    or (Empreinte = '4c2c605b7573a924d3b8c480035c6912549d1257d60b04ea48548709dcf9f2aa') { LA NUÉE, 1.6.1 }
    or (Empreinte = '5f303c67cfbbcdc97b3dc2a718fb665266b044fbc02abe5839c686d77162bfd8'); { DERNIER RANG, 1.8.0 à 1.11.0 }
end;

function AInstaller(Nom: String): Boolean;
var
  Fichier: String;
begin
  Fichier := ExpandConstant('{userdocs}\TRS-80\Cassettes\') + Nom;
  Result := not FileExists(Fichier) or AncienneVersion(Fichier);
end;
