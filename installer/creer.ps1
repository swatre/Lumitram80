# Fabrique dans dist/ ce qui peut être partagé : aucune ROM, et pour seuls
# jeux LA NUÉE, FOND DE CALE, DERNIER RANG, QUI S'Y FROTTE, GARE AU GRISOU,
# MONTE-EN-L'AIR et MÈCHE COURTE, écrits pour ce projet.
#   Lumitram80-Setup.exe      l'installateur
#   Lumitram80-portable.zip   le programme seul, à décompresser
$ErrorActionPreference = 'Stop'
$racine = Split-Path $PSScriptRoot
$ancien = $env:RUSTFLAGS
Push-Location $racine
try {
    $projet = cargo metadata --no-deps --format-version 1 | ConvertFrom-Json
    $version = ($projet.packages | Where-Object name -eq 'trs80-app').version
    # Dossier de compilation à part : ces options ne servent qu'ici. La seconde
    # retire de l'exécutable les chemins, qui contiennent le nom d'utilisateur.
    $cible = Join-Path $projet.target_directory 'partage'
    $env:RUSTFLAGS = "-C target-feature=+crt-static --remap-path-prefix=$env:USERPROFILE=."
    cargo build --release -p trs80-app --target-dir $cible
    if ($LASTEXITCODE) { throw 'La compilation a échoué.' }
    $programme = Join-Path $cible 'release\trs80.exe'

    # Contrôle : rien de protégé ni de personnel dans ce qui sera partagé.
    $latin = [Text.Encoding]::GetEncoding(28591)
    $contenu = $latin.GetString([IO.File]::ReadAllBytes($programme))
    # Le dossier roms n'existe pas dans le dépôt public.
    $roms = if (Test-Path 'roms') { Get-ChildItem 'roms' -Filter *.bin }
    if (-not $roms) { Write-Warning 'Pas de dossier roms : absence de ROM non contrôlée.' }
    foreach ($rom in $roms) {
        $octets = [IO.File]::ReadAllBytes($rom.FullName)
        for ($debut = 0; $debut -lt $octets.Length; $debut += 256) {
            $extrait = $latin.GetString($octets, $debut, 64)
            # Une zone de remplissage uniforme ne prouve rien.
            $varie = @($extrait.ToCharArray() | Select-Object -Unique).Count -gt 8
            if ($varie -and $contenu.Contains($extrait)) { throw "L'exécutable contient $($rom.Name)." }
        }
    }
    if ($contenu.Contains($env:USERNAME)) { throw "L'exécutable contient le nom d'utilisateur." }

    $licences = Join-Path $cible 'licences'
    & "$PSScriptRoot\licences.ps1" $licences
    if (Select-String -Path "$licences\*" -SimpleMatch $env:USERNAME -Quiet) { throw "Une licence contient le nom d'utilisateur." }

    New-Item -ItemType Directory -Force dist | Out-Null
    $modele = Join-Path $cible 'portable\Lumitram80'
    foreach ($dossier in 'Cassettes', 'ROM') {
        New-Item -ItemType Directory -Force "$modele\$dossier" | Out-Null
        Copy-Item "$PSScriptRoot\LISEZMOI.txt" "$modele\$dossier"   # un dossier vide ne serait pas dans le zip
    }
    Copy-Item 'jeux\nuee\nuee.cas', 'jeux\cale\cale.cas', 'jeux\echecs\rang.cas', 'jeux\frotte\frotte.cas', 'jeux\grisou\grisou.cas', 'jeux\monte\monte.cas', 'jeux\meche\meche.cas', 'jeux\oubli\oubli.cas', 'jeux\verre\verre.cas', 'jeux\tac\tac.cas', 'jeux\loup\loup.cas', 'jeux\phare\phare.cas', 'jeux\vaches\vaches.cas', 'jeux\chef\chef.cas', 'jeux\lacets\lacets.cas' "$modele\Cassettes"
    Copy-Item "$PSScriptRoot\LISEZMOI.txt" $modele
    Copy-Item "$licences\*" $modele
    Copy-Item $programme "$modele\Lumitram80.exe"
    Compress-Archive $modele 'dist\Lumitram80-portable.zip' -Force

    $inno = "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" |
        Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $inno) { throw 'Inno Setup 6 est introuvable.' }
    & $inno /Qp "/DVersion=$version" "/DProgramme=$programme" "/DLicences=$licences" "$PSScriptRoot\trs80.iss"
    if ($LASTEXITCODE) { throw 'Inno Setup a échoué.' }
    Get-ChildItem dist -File | Select-Object Length, Name
} finally {
    $env:RUSTFLAGS = $ancien
    Pop-Location
}
