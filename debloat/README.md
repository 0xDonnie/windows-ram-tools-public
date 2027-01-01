# debloat

`bloatware.ps1` spegne quello che un PC Windows tiene acceso senza che serva:
servizi del produttore, Collegamento al telefono, Widget, telemetria, avvii
automatici di periferiche. Non disinstalla niente e si annulla da solo.

Funziona su qualunque macchina Windows: cerca cio' che trova e **salta cio' che
non c'e'**, quindi sulla stessa riga di comando un portatile Huawei e un PC
Gigabyte spengono cose diverse senza modifiche.

## Come si usa

Clic destro sul file, **Esegui con PowerShell**. Si chiede l'amministratore da
solo e apre un menu:

    [1] Spegne il bloatware
    [2] Annulla: rimette tutto come prima
    [3] Mostra com'e' messo adesso, senza toccare niente

**La prima volta si parte sempre dalla [3]**, che non cambia nulla e dice quanti
servizi di ogni gruppo sono attivi e quanta memoria stanno tenendo.

## Il file del ripristino

Dopo uno spegnimento viene scritto `claude-bloatware-backup.json` **accanto allo
script**: contiene il tipo di avvio che ogni servizio aveva prima. Senza quel
file la voce [2] non sa cosa ripristinare, quindi i due file viaggiano insieme.

## Cosa NON tocca, di proposito

- **MouseWithoutBorders**, che su queste postazioni e' la tastiera e il mouse
  condivisi fra i PC. Vedi la regola in cima al `CLAUDE.md` del progetto.
- Dropbox, Bitwarden, SyncTrayzor, il monitor della RAM.
- `HuaweiThpService`, che e' il touchpad sui portatili Huawei.

## Da sapere prima di lanciarlo su una macchina da gioco

Lo script di suo **non disinstalla applicazioni**, spegne solo servizi e avvii
automatici, quindi e' sicuro ovunque. Ma se poi si volesse fare a mano quello
che e' stato fatto sul portatile il 10/11/2026 - cioe' disinstallare Xbox, Game
Bar e Gaming Services - **su una macchina da gioco non va fatto**: li' servono
davvero.

## Cosa e' risultato impossibile, per non riprovarci

- `GamingServices` e `GamingServicesNet` sono protetti da Windows e rifiutano
  `Set-Service` anche da amministratore. Spariscono solo disinstallando l'app
  Gaming Services dal Microsoft Store.
- `TextInputManagementService`, la tastiera a schermo, e' protetto allo stesso
  modo.
- Il WebView2 che tiene acceso `SearchHost` (circa 190 MB davvero suoi) non si
  toglie: chiuso a mano torna in 45 secondi, e ogni rimedio che gira in rete
  rompe la ricerca del menu Start. Se ne occupa lo sgombero del monitor.
- **Mai il blocco IFEO** su `msedgewebview2.exe`: impedisce del tutto a WebView2
  di partire e rompe il componente aggiuntivo Claude di Office. Dettagli nel
  `CLAUDE.md` del progetto.
