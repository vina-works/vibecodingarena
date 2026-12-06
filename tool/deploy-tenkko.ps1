<#
.SYNOPSIS
  Met à jour le serveur tenkko : une ou plusieurs parties au choix.

.DESCRIPTION
  Déploie depuis une révision de git (par défaut origin/main), jamais depuis le
  dossier de travail : les fichiers non commités ne partent pas.

  Cibles :
    famille, aine, partenaire  une app Flutter web : image construite sur le
                               serveur, puis conteneur relancé. L'ancienne image
                               reste en :previous, et on y revient si la nouvelle
                               n'est pas saine.
    landing                    le dossier landing/ (HTML statique)
    fonctions                  les Edge Functions (Stripe exclues sans -AvecStripe)
    migrations                 les migrations pas encore appliquées, après une
                               sauvegarde de la base et une confirmation
    tout                       toutes les cibles ci-dessus

  Sans -Cible, un menu demande quoi mettre à jour.

.EXAMPLE
  .\tool\deploy-tenkko.ps1 -Cible famille
.EXAMPLE
  .\tool\deploy-tenkko.ps1 -Cible aine,partenaire,landing
.EXAMPLE
  .\tool\deploy-tenkko.ps1 -Cible migrations -DryRun
#>
[CmdletBinding()]
param(
  # famille, aine, partenaire, landing, fonctions, migrations ou tout (plusieurs : séparés par des virgules).
  [string[]]$Cible,
  # Révision à déployer.
  [string]$Ref = 'origin/main',
  # Alias SSH du serveur.
  [string]$Serveur = 'tenkko',
  # Déploie aussi les Edge Functions Stripe (les clés STRIPE_* doivent être posées sur le serveur).
  [switch]$AvecStripe,
  # Applique les migrations sans demander de confirmation.
  [switch]$Oui,
  # N'exécute aucune écriture : affiche ce qui serait fait.
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')

# Les trois apps : dossier dans le dépôt, port local du conteneur.
$Apps = @{
  famille    = @{ Dir = 'apps/mobile'; Port = 8084 }
  aine       = @{ Dir = 'apps/aine'; Port = 8085 }
  partenaire = @{ Dir = 'apps/web'; Port = 8086 }
}
# Valeurs figées dans le JavaScript au build (voir docs/deploiement.md, section 3).
$SiteUrl = 'https://famille.tenkko.fr'
$PasserelleMedias = 'https://api.sunshyne.cc'
$FonctionsStripe = @('create-billing-portal', 'create-checkout-session', 'stripe-webhook')

function Write-Etape([string]$Texte) { Write-Host "`n==> $Texte" -ForegroundColor Cyan }
function Write-Ok([string]$Texte) { Write-Host "    $Texte" -ForegroundColor Green }
function Write-Simule([string]$Texte) { Write-Host "    [simulation] $Texte" -ForegroundColor Yellow }

function Assert-Natif([string]$Quoi) {
  if ($LASTEXITCODE -ne 0) { throw "$Quoi a échoué (code $LASTEXITCODE)." }
}

# Une commande shell sur le serveur. -Lecture : sans effet, exécutée même en simulation.
function Invoke-Distant([string]$Commande, [switch]$Lecture) {
  if ($DryRun -and -not $Lecture) { Write-Simule "ssh ${Serveur}: $Commande"; return }
  ssh -o ServerAliveInterval=30 $Serveur $Commande
  Assert-Natif "ssh $Commande"
}

function Copy-Vers([string]$Local, [string]$Distant, [switch]$Recursif) {
  if ($DryRun) { Write-Simule "scp $Local ${Serveur}:$Distant"; return }
  if ($Recursif) { scp -q -r $Local "${Serveur}:$Distant" } else { scp -q $Local "${Serveur}:$Distant" }
  Assert-Natif "scp $Local"
}

# Écrit un script sh (fins de ligne LF, sans BOM), le copie sur le serveur et le lance.
# Évite tout souci de guillemets entre PowerShell, ssh et sh.
function Invoke-Script([string]$Nom, [string]$Contenu, [string]$Arguments = '', [switch]$Lecture) {
  if ($DryRun -and -not $Lecture) { Write-Simule "script distant $Nom $Arguments"; return }
  $fichier = Join-Path $env:TEMP "deploy-$Nom.sh"
  [System.IO.File]::WriteAllText($fichier, $Contenu.Replace("`r`n", "`n"), (New-Object System.Text.UTF8Encoding($false)))
  scp -q $fichier "${Serveur}:/tmp/deploy-$Nom.sh"
  Assert-Natif "scp du script $Nom"
  # ServerAliveInterval : un build de plusieurs minutes sans sortie ne doit pas couper la liaison.
  ssh -o ServerAliveInterval=30 $Serveur "sh /tmp/deploy-$Nom.sh $Arguments"
  Assert-Natif "script distant $Nom"
}

# Quelques essais : juste après une relance, la passerelle peut répondre 502 ou 503 un instant.
function Get-CodeHttp([string]$Url, [string]$Methode = 'GET', [string]$Attendu = '') {
  for ($essai = 1; $essai -le 5; $essai++) {
    $code = & curl.exe -s -o NUL -w '%{http_code}' -X $Methode $Url
    if ($code -eq $Attendu) { break }
    Start-Sleep -Seconds 2
  }
  return $code
}

# ---------------------------------------------------------------- choix des cibles

if (-not $Cible) {
  $menu = @('famille', 'aine', 'partenaire', 'landing', 'fonctions', 'migrations', 'tout')
  Write-Host 'Que mettre à jour sur tenkko ?'
  for ($i = 0; $i -lt $menu.Count; $i++) { Write-Host ("  {0}. {1}" -f ($i + 1), $menu[$i]) }
  $reponse = Read-Host 'Numéros séparés par des virgules (vide pour annuler)'
  if (-not $reponse) { Write-Host 'Rien à faire.'; exit 0 }
  $Cible = @()
  foreach ($n in ($reponse -split '[,\s]+' | Where-Object { $_ })) {
    $index = 0
    if (-not [int]::TryParse($n, [ref]$index) -or $index -lt 1 -or $index -gt $menu.Count) { throw "Choix inconnu : $n" }
    $Cible += $menu[$index - 1]
  }
}
# `powershell -File` livre « a,b » en une seule chaîne : on sépare nous-mêmes.
$Cible = @($Cible | ForEach-Object { $_ -split '[,;\s]+' } | Where-Object { $_ })
$valides = @('famille', 'aine', 'partenaire', 'landing', 'fonctions', 'migrations', 'tout')
$inconnues = @($Cible | Where-Object { $valides -notcontains $_ })
if ($inconnues.Count -gt 0) { throw "Cible inconnue : $($inconnues -join ', '). Valeurs : $($valides -join ', ')." }
if ($Cible -contains 'tout') { $Cible = @('migrations', 'fonctions', 'famille', 'aine', 'partenaire', 'landing') }
# Ordre sûr : la base d'abord, puis les fonctions, puis les apps qui s'appuient dessus.
$ordre = @('migrations', 'fonctions', 'famille', 'aine', 'partenaire', 'landing')
$Cible = $ordre | Where-Object { $Cible -contains $_ }

# ---------------------------------------------------------------- source propre

if ($Ref -like 'origin/*') {
  git fetch --quiet origin ($Ref -replace '^origin/', '')
  Assert-Natif 'git fetch'
}
$commit = (git rev-parse --short $Ref).Trim()
Assert-Natif "git rev-parse $Ref"
$titre = (git log -1 --format='%s' $Ref).Trim()
Write-Host "Révision déployée : $commit  $titre" -ForegroundColor White
Write-Host "Parties : $($Cible -join ', ')$(if ($DryRun) { '   (simulation)' })"

$source = Join-Path $env:TEMP "vca-deploy-$commit"
if (Test-Path $source) { Remove-Item -Recurse -Force $source }
New-Item -ItemType Directory -Path $source | Out-Null
$archive = Join-Path $env:TEMP "vca-deploy-$commit.tar"
git archive -o $archive $Ref
Assert-Natif 'git archive'
& "$env:SystemRoot\System32\tar.exe" -xf $archive -C $source
Assert-Natif 'tar -xf'

$resume = @()
$erreurs = 0

# Les noms de fichiers finissent dans des commandes sh et du SQL : on les valide avant tout effet.
if ($Cible -contains 'migrations') {
  $mal = @(Get-ChildItem (Join-Path $source 'supabase/migrations') -Filter '*.sql' | Where-Object { $_.Name -cnotmatch '^\d{14}_[a-z0-9_]+\.sql$' })
  if ($mal.Count -gt 0) { throw "Nom de migration inattendu : $($mal[0].Name)" }
  # Une migration est irréversible : seule une révision déjà fusionnée dans main peut la porter.
  git fetch --quiet origin main
  Assert-Natif 'git fetch origin main'
  git merge-base --is-ancestor $Ref origin/main
  if ($LASTEXITCODE -ne 0) { throw "$Ref n'est pas dans origin/main : les migrations ne se déploient que depuis du code fusionné." }
}
if ($Cible -contains 'fonctions') {
  $mal = @(Get-ChildItem (Join-Path $source 'supabase/functions') -Directory | Where-Object { $_.Name -cnotmatch '^[a-z0-9_-]+$' })
  if ($mal.Count -gt 0) { throw "Nom de fonction inattendu : $($mal[0].Name)" }
}

# ---------------------------------------------------------------- migrations

if ($Cible -contains 'migrations') {
  Write-Etape 'Migrations'
  $lecture = @'
docker exec supabase-db psql -U postgres -d postgres -At -c "select version from supabase_migrations.schema_migrations order by version"
'@
  $dejaAppliquees = @(Invoke-Script 'versions' $lecture -Lecture | Where-Object { $_ -match '^\d+$' })
  $locales = Get-ChildItem (Join-Path $source 'supabase/migrations') -Filter '*.sql' | Sort-Object Name
  $enAttente = @($locales | Where-Object { $dejaAppliquees -notcontains ($_.Name -split '_')[0] })

  if ($enAttente.Count -eq 0) {
    Write-Ok 'Aucune migration en attente.'
    $resume += 'migrations : rien à appliquer'
  } else {
    $derniere = ($dejaAppliquees | Measure-Object -Maximum).Maximum
    Write-Host "    $($enAttente.Count) migration(s) en attente :"
    foreach ($f in $enAttente) { Write-Host "      $($f.Name)" }
    $horsOrdre = @($enAttente | Where-Object { ($_.Name -split '_')[0] -lt $derniere })
    if ($horsOrdre.Count -gt 0) {
      Write-Host "    Attention : $($horsOrdre.Count) migration(s) plus ancienne(s) que la dernière appliquée ($derniere)." -ForegroundColor Yellow
      # Signe typique d'une migration passée à la main et jamais inscrite : la rejouer
      # referait ses UPDATE et ses INSERT.
      if ($Oui) { throw 'Migration plus ancienne que la dernière appliquée : -Oui est refusé, relance sans -Oui pour confirmer à la main.' }
    }
    $continuer = $true
    if (-not $Oui -and -not $DryRun) {
      $continuer = (Read-Host '    Sauvegarder la base puis appliquer ces migrations ? (o/N)') -match '^[oOyY]'
    }
    if (-not $continuer) {
      Write-Host '    Migrations ignorées.'
      $resume += 'migrations : ignorées'
    } else {
      # Le dump passe par un fichier : sans pipefail en sh, un pg_dump en échec derrière un
      # pipe laisserait un .gz valide mais vide, pris pour une sauvegarde. Le dump contient
      # toutes les données (e-mails, empreintes de mots de passe) : lisible par nous seuls.
      $sauvegarde = @'
set -e
umask 077
mkdir -p ~/backups
F=~/backups/pre-deploy-$(date +%Y%m%d-%H%M%S).sql
docker exec supabase-db pg_dump -U postgres -d postgres --no-owner > "$F"
[ "$(stat -c%s "$F")" -gt 1000 ] || { echo "Sauvegarde vide ou trop petite : $F"; exit 1; }
gzip "$F"
gzip -t "$F.gz"
echo "Sauvegarde : $F.gz ($(du -h "$F.gz" | cut -f1))"
'@
      Invoke-Script 'sauvegarde' $sauvegarde
      # La migration et son inscription dans l'historique partent dans la même transaction :
      # sinon une coupure entre les deux la ferait rejouer au prochain lancement. Le saut de
      # ligne protège d'un fichier qui finirait par un commentaire.
      $appliquer = @'
set -e
v=$1; n=$2
{ cat /tmp/deploy-migration.sql; printf '\n'; echo "insert into supabase_migrations.schema_migrations (version, name) values ('$v', '$n');"; } \
  | docker exec -i supabase-db psql -U postgres -d postgres -v ON_ERROR_STOP=1 -1 -q
'@
      foreach ($f in $enAttente) {
        $version, $nom = $f.BaseName -split '_', 2
        Write-Host "    $($f.Name) ... " -NoNewline
        Copy-Vers $f.FullName '/tmp/deploy-migration.sql'
        try {
          Invoke-Script 'migration' $appliquer "$version $nom"
        } catch {
          throw "La migration $($f.Name) a échoué. Si le SQL est en cause, la base est restée dans l'état d'avant cette migration (transaction annulée) ; si la liaison a été coupée, vérifie avec la requête « select version from supabase_migrations.schema_migrations » avant de relancer. Les migrations précédentes sont appliquées. Sauvegarde dans ~/backups. $_"
        }
        Write-Host 'ok' -ForegroundColor Green
      }
      $resume += "migrations : $($enAttente.Count) appliquée(s)"
    }
  }
}

# ---------------------------------------------------------------- Edge Functions

if ($Cible -contains 'fonctions') {
  Write-Etape 'Edge Functions'
  $racine = Join-Path $source 'supabase/functions'
  # Les tests et le faux backend n'ont rien à faire sur le serveur.
  Get-ChildItem $racine -Recurse -Include '*_test.ts', 'fake_backend.ts' | Remove-Item -Force
  $fonctions = @(Get-ChildItem $racine -Directory | Select-Object -ExpandProperty Name)
  if (-not $AvecStripe) { $fonctions = @($fonctions | Where-Object { $FonctionsStripe -notcontains $_ }) }
  $cibleDistante = '~/vibecodingarena/supabase/volumes/functions'
  # _shared part toujours : les fonctions Stripe sont les seules à l'importer aujourd'hui,
  # et elles ne sont pas sur le serveur sans -AvecStripe.
  foreach ($f in $fonctions) {
    Write-Host "    $f"
    # Copie à côté puis remplacement : une coupure pendant le scp ne laisse plus une fonction à moitié copiée.
    Invoke-Distant "rm -rf $cibleDistante/.$f.new"
    Copy-Vers (Join-Path $racine $f) "$cibleDistante/.$f.new" -Recursif
    # scp crée des dossiers en 700 : le runtime des fonctions doit pouvoir les lire.
    Invoke-Distant "chmod -R a+rX $cibleDistante/.$f.new && rm -rf $cibleDistante/$f && mv $cibleDistante/.$f.new $cibleDistante/$f"
  }
  # Le runtime garde l'ancien code tant qu'il n'est pas relancé, et `restart` ignore les nouvelles
  # variables : on recrée le conteneur dans les deux cas.
  Invoke-Distant 'cd ~/vibecodingarena/supabase && docker compose up -d --force-recreate --no-deps functions'
  if (-not $AvecStripe) { Write-Host "    Stripe non déployé : $($FonctionsStripe -join ', ') (option -AvecStripe)." }
  $resume += "fonctions : $($fonctions.Count) déployée(s)"
}

# ---------------------------------------------------------------- apps

$appsACibler = @($Cible | Where-Object { $Apps.ContainsKey($_) })
if ($appsACibler.Count -gt 0) {
  Write-Etape "Apps : $($appsACibler -join ', ')"
  Copy-Vers $archive '~/vca.tar'
  Invoke-Distant 'rm -rf ~/build-vca && mkdir ~/build-vca && tar -xf ~/vca.tar -C ~/build-vca'

  $construire = @'
set -e
n=$1; d=$2; p=$3; site=$4; medias=$5
cd ~/build-vca
KEY=$(grep '^SUPABASE_PUBLISHABLE_KEY=' ~/vibecodingarena/supabase/.env | head -1 | cut -d= -f2-)
[ -n "$KEY" ] || { echo "Clé publishable introuvable dans supabase/.env"; exit 1; }
echo "Construction de vca-$n (quelques minutes, l'ancienne version reste en ligne)"
docker build -q -t vca-$n:new \
  --build-arg APP_DIR=$d \
  --build-arg SUPABASE_URL=https://$n.tenkko.fr \
  --build-arg SUPABASE_PUBLISHABLE_KEY=$KEY \
  --build-arg SITE_URL=$site \
  --build-arg OCR_API_URL=$medias \
  --build-arg STT_API_URL=$medias .
lancer() {
  docker rm -f vca-$n >/dev/null 2>&1 || true
  docker run -d --name vca-$n --restart unless-stopped -p 127.0.0.1:$p:8080 vca-$n:$1 >/dev/null
}
# :latest et :previous ne bougent qu'une fois la nouvelle image saine : un échec ne doit
# jamais faire d'une image cassée la « version précédente » du déploiement suivant.
revenir() {
  echo "vca-$n : retour à la version précédente"
  if docker image inspect vca-$n:latest >/dev/null 2>&1; then lancer latest; fi
  exit 1
}
lancer new || revenir
i=0; s=none
while [ $i -lt 30 ]; do
  s=$(docker inspect -f '{{.State.Health.Status}}' vca-$n 2>/dev/null || echo none)
  [ "$s" = healthy ] && break
  i=$((i + 1)); sleep 2
done
if [ "$s" != healthy ]; then
  echo "vca-$n n'est pas sain ($s)"
  revenir
fi
docker tag vca-$n:latest vca-$n:previous 2>/dev/null || true
docker tag vca-$n:new vca-$n:latest
echo "vca-$n est sain"
'@
  foreach ($app in $appsACibler) {
    $a = $Apps[$app]
    Invoke-Script "app-$app" $construire "$app $($a.Dir) $($a.Port) $SiteUrl $PasserelleMedias"
    $resume += "$app : mise à jour"
  }
}

# ---------------------------------------------------------------- landing

if ($Cible -contains 'landing') {
  Write-Etape 'Landing'
  Invoke-Distant 'mkdir -p ~/landing'
  Copy-Vers ((Join-Path $source 'landing') + '/.') '~/landing/' -Recursif
  # Sans cela, nginx répond 403 : scp crée les dossiers en 700.
  Invoke-Distant 'chmod -R a+rX ~/landing'
  $resume += 'landing : copiée'
}

# ---------------------------------------------------------------- vérifications

if (-not $DryRun) {
  Write-Etape 'Vérifications'
  foreach ($app in $appsACibler) {
    $code = Get-CodeHttp "https://$app.tenkko.fr/healthz" 'GET' '200'
    if ($code -eq '200') { Write-Ok "$app.tenkko.fr/healthz : 200" } else { Write-Host "    $app.tenkko.fr/healthz : $code (attendu 200)" -ForegroundColor Red; $erreurs++ }
  }
  if ($Cible -contains 'landing') {
    $code = Get-CodeHttp 'https://simone.tenkko.fr/' 'GET' '200'
    if ($code -eq '200') { Write-Ok 'simone.tenkko.fr : 200' } else { Write-Host "    simone.tenkko.fr : $code (attendu 200)" -ForegroundColor Red; $erreurs++ }
  }
  if ($Cible -contains 'fonctions') {
    foreach ($f in @('media-token', 'extract-items')) {
      $code = Get-CodeHttp "https://famille.tenkko.fr/functions/v1/$f" 'POST' '401'
      if ($code -eq '401') { Write-Ok "$f sans jeton : 401" } else { Write-Host "    $f sans jeton : $code (attendu 401)" -ForegroundColor Red; $erreurs++ }
    }
  }
}

Write-Host "`nRésumé ($commit)" -ForegroundColor White
foreach ($ligne in $resume) { Write-Host "  - $ligne" }
if ($erreurs -gt 0) {
  Write-Host "`n$erreurs vérification(s) en échec." -ForegroundColor Red
  exit 1
}
