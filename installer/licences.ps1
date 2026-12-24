# Écrit dans le dossier $Sortie les licences à joindre au programme :
#   LICENSE.txt          la nôtre
#   DROITS.txt           ce qu'elle couvre ou non
#   LICENCES-TIERS.txt   celles des bibliothèques présentes dans l'exécutable
#   LICENCES-RUST.html   celle de la bibliothèque standard de Rust
# S'arrête si le texte d'une licence manque. Dans ce cas, le prendre dans le
# dépôt de la bibliothèque et l'ajouter dans licences\<nom>.txt.
param([Parameter(Mandatory)][string]$Sortie)
$ErrorActionPreference = 'Stop'
$cibleRust = 'x86_64-pc-windows-msvc'
$utf8 = New-Object Text.UTF8Encoding $true

$lignes = cargo tree -p trs80-app -e 'normal,no-proc-macro' --target $cibleRust --prefix none --format '{p}'
if ($LASTEXITCODE) { throw 'cargo tree a échoué.' }
$utiles = $lignes | ForEach-Object { ($_ -split ' ')[0, 1] -join ' ' } | Sort-Object -Unique
$projet = cargo metadata --format-version 1 --filter-platform $cibleRust | ConvertFrom-Json
if ($LASTEXITCODE) { throw 'cargo metadata a échoué.' }

$groupes = [ordered]@{}   # texte de licence -> bibliothèques
foreach ($p in $projet.packages | Sort-Object name, version) {
    if (-not $p.source -or $utiles -notcontains "$($p.name) v$($p.version)") { continue }
    $textes = @(Get-ChildItem (Split-Path $p.manifest_path) -File |
        Where-Object Name -match 'licen[cs]e|copying|copyright|notice')
    # Quand la bibliothèque laisse le choix, la licence MIT suffit.
    $mit = @($textes | Where-Object Name -match 'mit|copyright|notice')
    if ($p.license -match ' OR ' -and $p.license -notmatch ' AND ' -and ($mit.Name -match 'mit')) { $textes = $mit }
    if (-not $textes) { $textes = @(Get-Item "$PSScriptRoot\licences\$($p.name).txt" -ErrorAction SilentlyContinue) }
    if (-not $textes) { throw "Aucun texte de licence pour $($p.name)." }
    $texte = ($textes | ForEach-Object { [IO.File]::ReadAllText($_.FullName).Trim() }) -join "`n`n"
    $texte = $texte -replace "`r`n", "`n"
    if (-not $groupes.Contains($texte)) { $groupes[$texte] = @() }
    $groupes[$texte] += "$($p.name) $($p.version) ($($p.license)) $($p.repository)"
}

$trait = '=' * 78
$blocs = foreach ($g in $groupes.GetEnumerator()) { "$trait`n$($g.Value -join "`n")`n$trait`n`n$($g.Key)`n" }
$titre = "Bibliothèques utilisées par ce programme, avec leurs licences.`n" +
    "Leur code source est disponible à l'adresse indiquée pour chacune.`n`n"
$tout = ($titre + ($blocs -join "`n")) -replace "`n", "`r`n"

New-Item -ItemType Directory -Force $Sortie | Out-Null
[IO.File]::WriteAllText((Join-Path (Resolve-Path $Sortie) 'LICENCES-TIERS.txt'), $tout, $utf8)
foreach ($nom in 'LICENSE.txt', 'DROITS.txt') {
    $notre = [IO.File]::ReadAllText("$PSScriptRoot\..\$nom") -replace "`r?`n", "`r`n"
    [IO.File]::WriteAllText((Join-Path (Resolve-Path $Sortie) $nom), $notre, $utf8)
}
Copy-Item "$(rustc --print sysroot)\share\doc\rust\COPYRIGHT-library.html" "$Sortie\LICENCES-RUST.html"
