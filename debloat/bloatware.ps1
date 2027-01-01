<#
  claude-bloatware.ps1
  Un file solo: spegne il bloatware, lo riaccende, o dice solo com'e' messo.
  Funziona su qualunque PC Windows: non ha percorsi fissi, cerca da solo
  quello che trova e salta quello che non c'e'.

  Si chiede i permessi di amministratore da solo.
  Il backup finisce accanto a questo file, in claude-bloatware-backup.json,
  e senza quel file il ripristino non puo' funzionare: tienili insieme.
#>
param([ValidateSet('menu','spegni','annulla','stato')][string]$Azione = 'menu')

# ------------------------------------------------------------ elevazione
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList @(
        '-NoProfile','-ExecutionPolicy','Bypass','-File', "`"$PSCommandPath`"", '-Azione', $Azione
    )
    exit
}

$ErrorActionPreference = 'Continue'
$qui     = Split-Path -Parent $PSCommandPath
$backup  = Join-Path $qui 'claude-bloatware-backup.json'

# ------------------------------------------------------------- i gruppi
# Ogni gruppo elenca: servizi (nome esatto), voci di avvio automatico,
# compiti di avvio delle app dello Store, e i processi da chiudere subito.
$gruppi = [ordered]@{
  'Huawei / MateBook' = @{
    Servizi  = 'HiConnectivityService','HW_OSDServer','HWDisplayService','HwDistributedMainService',
               'HwPCCoreService','HWVEAudioService','LCD_Service','MBAMainService','SenaryAudioApp.Svc','WUCSProxy'
    Run      = @()
    AppAvvio = @()
    Processi = 'HwMdcCenter','HwMdcUI','MBAMessageCenter','MessageCenterUI','MateBookService','HiviewService','SenaryAudioApp'
    Nota     = 'Lascia acceso HuaweiThpService: e'' il touchpad.'
  }
  'Telefono, Widget, Feed' = @{
    Servizi  = @()
    Run      = @()
    AppAvvio = @(@{ Pacchetto='Microsoft.YourPhone_8wekyb3d8bbwe'; Compito='YourPhone.Start' })
    Processi = 'PhoneExperienceHost','YourPhoneAppProxyHost','CrossDeviceService','CrossDeviceResume',
               'MicrosoftStartFeedProvider','WidgetService','WidgetBoard','AppActions'
    Nota     = ''
  }
  'Gaming e Intel Graphics' = @{
    Servizi  = 'Razer Game Manager Service 3','GameInputRedistService','igccservice'
    Run      = @()
    AppAvvio = @(@{ Pacchetto='AppUp.IntelGraphicsExperience_8j3eq9eme6ctt'; Compito='GCPStartupId' })
    Processi = 'IGCCTray','IGCC','OneApp.IGCC.WinService','GameManagerService3'
    Nota     = 'GamingServices e'' protetto da Windows e non si lascia disabilitare.'
  }
  'Telemetria' = @{
    Servizi  = 'DiagTrack','dmwappushservice'
    Run      = @()
    AppAvvio = @()
    Processi = @()
    Nota     = ''
  }
  'Collegamenti in Esecuzione automatica' = @{
    Servizi  = @()
    Run      = @()
    AppAvvio = @()
    Processi = 'ONENOTEM'
    Lnk      = 'Invia a OneNote','Send to OneNote'
    Nota     = 'Sposta i collegamenti in claude-avvio-disattivato, non li cancella.'
  }
  'Avvii automatici di periferiche' = @{
    Servizi  = @()
    Run      = 'LGHUB','CoolerMaster MECH','RazerAppEngine','Logitech Download Assistant','Logi Download Assistant'
    AppAvvio = @()
    Processi = @()
    Nota     = 'Non tocca Dropbox, Bitwarden, SyncTrayzor.'
  }
}

$chiaviRun = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
             'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run',
             'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'
$baseApp   = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'

function Libera { [int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1KB) }

# --------------------------------------------------------------- stato
function Mostra-Stato {
    Write-Host ""
    Write-Host "Memoria libera adesso: $(Libera) MB" -ForegroundColor Cyan
    foreach ($nome in $gruppi.Keys) {
        $g = $gruppi[$nome]; $acceso = 0; $spento = 0; $mb = 0
        foreach ($s in $g.Servizi) {
            $sv = Get-CimInstance Win32_Service -Filter "Name='$($s.Replace("'","''"))'" -ErrorAction SilentlyContinue
            if (-not $sv) { continue }
            if ($sv.StartMode -eq 'Disabled') { $spento++ } else { $acceso++ }
        }
        foreach ($p in $g.Processi) {
            $ps = Get-Process -Name $p -ErrorAction SilentlyContinue
            if ($ps) { $mb += [int](($ps | Measure-Object WorkingSet64 -Sum).Sum/1MB) }
        }
        foreach ($k in $chiaviRun) {
            foreach ($r in $g.Run) {
                if ($null -ne (Get-ItemProperty -Path $k -Name $r -ErrorAction SilentlyContinue).$r) { $acceso++ }
            }
        }
        $col = if ($acceso -gt 0) { 'Yellow' } else { 'Green' }
        Write-Host ("  {0,-34} attivi {1,2}   disattivati {2,2}   in memoria {3,5} MB" -f $nome, $acceso, $spento, $mb) -ForegroundColor $col
    }
    Write-Host ""
}

# -------------------------------------------------------------- spegni
function Spegni {
    $prima = Libera
    $stato = [ordered]@{ Quando=(Get-Date).ToString('s'); Pc=$env:COMPUTERNAME; Servizi=@(); Run=@(); App=@(); Lnk=@() }

    foreach ($nome in $gruppi.Keys) {
        Write-Host ""
        Write-Host "== $nome" -ForegroundColor Cyan
        $g = $gruppi[$nome]
        if ($g.Nota) { Write-Host "   $($g.Nota)" -ForegroundColor DarkGray }

        foreach ($s in $g.Servizi) {
            $sv = Get-CimInstance Win32_Service -Filter "Name='$($s.Replace("'","''"))'" -ErrorAction SilentlyContinue
            if (-not $sv) { Write-Host "   (non c'e') $s" -ForegroundColor DarkGray; continue }
            if ($sv.StartMode -eq 'Disabled') { Write-Host "   gia' spento  $s" -ForegroundColor DarkGray; continue }
            $stato.Servizi += @{ Nome=$s; Avvio=$sv.StartMode }
            Stop-Service -Name $s -Force -ErrorAction SilentlyContinue
            try { Set-Service -Name $s -StartupType Disabled -ErrorAction Stop
                  Write-Host "   spento       $s (era $($sv.StartMode))" -ForegroundColor Green }
            catch { Write-Host "   RIFIUTATO    $s - protetto da Windows" -ForegroundColor Yellow }
        }

        foreach ($r in $g.Run) {
            foreach ($k in $chiaviRun) {
                $v = (Get-ItemProperty -Path $k -Name $r -ErrorAction SilentlyContinue).$r
                if ($null -eq $v) { continue }
                $stato.Run += @{ Chiave=$k; Nome=$r; Valore=$v }
                Remove-ItemProperty -Path $k -Name $r -ErrorAction SilentlyContinue
                Write-Host "   tolto avvio  $r" -ForegroundColor Green
            }
        }

        foreach ($a in $g.AppAvvio) {
            $p = Join-Path (Join-Path $baseApp $a.Pacchetto) $a.Compito
            if (-not (Test-Path $p)) { Write-Host "   (non c'e') $($a.Pacchetto)" -ForegroundColor DarkGray; continue }
            $old = (Get-ItemProperty -Path $p -Name State -ErrorAction SilentlyContinue).State
            if ($old -eq 1) { Write-Host "   gia' spento  $($a.Pacchetto)" -ForegroundColor DarkGray; continue }
            $stato.App += @{ Percorso=$p; Stato=$old }
            Set-ItemProperty -Path $p -Name State -Value 1 -Type DWord
            Write-Host "   tolto avvio  $($a.Pacchetto)" -ForegroundColor Green
        }

        if ($g.ContainsKey('Lnk')) {
            $parcheggio = Join-Path $qui 'claude-avvio-disattivato'
            foreach ($cart in @("$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup",
                                "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup")) {
                foreach ($nome in $g.Lnk) {
                    $f = Join-Path $cart ($nome + '.lnk')
                    if (-not (Test-Path $f)) { continue }
                    New-Item -ItemType Directory -Force -Path $parcheggio | Out-Null
                    $stato.Lnk += @{ Da=$cart; Nome=($nome + '.lnk') }
                    Move-Item $f $parcheggio -Force -ErrorAction SilentlyContinue
                    Write-Host "   tolto avvio  $nome" -ForegroundColor Green
                }
            }
        }

        foreach ($p in $g.Processi) {
            $ps = Get-Process -Name $p -ErrorAction SilentlyContinue
            if ($ps) { $ps | Stop-Process -Force -ErrorAction SilentlyContinue
                       Write-Host "   chiuso       $p" -ForegroundColor Green }
        }
    }

    $stato | ConvertTo-Json -Depth 5 | Set-Content $backup -Encoding UTF8
    Start-Sleep -Seconds 3
    Write-Host ""
    Write-Host "Memoria libera: prima $prima MB, adesso $(Libera) MB" -ForegroundColor Cyan
    Write-Host "Backup per il ripristino: $backup" -ForegroundColor Cyan
}

# ------------------------------------------------------------- annulla
function Annulla {
    if (-not (Test-Path $backup)) { Write-Host "Manca ${backup}: non so cosa ripristinare." -ForegroundColor Yellow; return }
    $b = Get-Content $backup -Raw | ConvertFrom-Json

    foreach ($s in $b.Servizi) {
        $t = switch ($s.Avvio) { 'Auto' { 'Automatic' } 'Manual' { 'Manual' } default { $s.Avvio } }
        try { Set-Service -Name $s.Nome -StartupType $t -ErrorAction Stop
              Start-Service -Name $s.Nome -ErrorAction SilentlyContinue
              Write-Host "   riacceso     $($s.Nome)" -ForegroundColor Green }
        catch { Write-Host "   non riuscito $($s.Nome)" -ForegroundColor Yellow }
    }
    foreach ($r in $b.Run) {
        New-ItemProperty -Path $r.Chiave -Name $r.Nome -Value $r.Valore -PropertyType String -Force | Out-Null
        Write-Host "   rimesso      $($r.Nome)" -ForegroundColor Green
    }
    foreach ($a in $b.App) {
        Set-ItemProperty -Path $a.Percorso -Name State -Value $a.Stato -Type DWord
        Write-Host "   rimesso      $($a.Percorso | Split-Path -Leaf)" -ForegroundColor Green
    }

    foreach ($l in $b.Lnk) {
        $f = Join-Path (Join-Path $qui 'claude-avvio-disattivato') $l.Nome
        if (Test-Path $f) { Move-Item $f $l.Da -Force -ErrorAction SilentlyContinue
                            Write-Host "   rimesso      $($l.Nome)" -ForegroundColor Green }
    }

    # impostazioni di Win11Debloat, se la cartella e' accanto a questo file
    $undo = Join-Path $qui 'win11debloat\Regfiles\Undo'
    if (Test-Path $undo) {
        foreach ($f in 'Enable_Copilot.reg','Enable_AI_Recall.reg','Enable_Click_to_Do.reg',
                       'Enable_AI_Service_Auto_Start.reg','Enable_Bing_Cortana_In_Search.reg',
                       'Enable_Chat_Taskbar.reg','Enable_Windows_Suggestions.reg',
                       'Enable_Edge_Ads_And_Suggestions.reg','Enable_Lockscreen_Tips.reg',
                       'Enable_Telemetry.reg','Enable_Modern_Standby_Networking.reg') {
            $p = Join-Path $undo $f
            if (Test-Path $p) { reg import $p 2>$null; Write-Host "   rimesso      $f" -ForegroundColor Green }
        }
    }
    Write-Host ""
    Write-Host "Fatto. Riavvia per rivedere tutto come prima." -ForegroundColor Green
}

# ---------------------------------------------------------------- menu
switch ($Azione) {
  'spegni'  { Spegni;        Read-Host 'INVIO per chiudere'; exit }
  'annulla' { Annulla;       Read-Host 'INVIO per chiudere'; exit }
  'stato'   { Mostra-Stato;  Read-Host 'INVIO per chiudere'; exit }
}

while ($true) {
    Clear-Host
    Write-Host "==========================================" -ForegroundColor Cyan
    Write-Host "   Bloatware - $env:COMPUTERNAME"            -ForegroundColor Cyan
    Write-Host "==========================================" -ForegroundColor Cyan
    Mostra-Stato
    Write-Host "  [1] Spegni il bloatware"
    Write-Host "  [2] Annulla: rimetti tutto come prima"
    Write-Host "  [3] Aggiorna questa schermata"
    Write-Host "  [4] Esci"
    Write-Host ""
    switch (Read-Host "Scelta") {
        '1' { Spegni;  Read-Host 'INVIO per tornare al menu' }
        '2' { Annulla; Read-Host 'INVIO per tornare al menu' }
        '3' { }
        '4' { exit }
    }
}
