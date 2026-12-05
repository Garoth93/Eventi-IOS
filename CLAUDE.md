# CLAUDE.md — regole di lavoro per questa repo

App iOS **nativa (Swift + SwiftUI)** sviluppata senza Mac: il codice viene
scritto su Linux (Claude Code) e compilato **solo** su GitHub Actions con
runner macOS. Non va su App Store: l'app arriva sull'iPhone con **TestFlight**
(account Apple a pagamento, firma automatica in CI, `testflight.yml`); il
`.ipa` non firmato per Sideloadly (`build-ipa.yml`) resta come ripiego.

Stessa impostazione delle repo `Garoth93/tessere-IOS` (TestFlight, backup
iCloud: procedure riusabili descritte nel suo CLAUDE.md), `Garoth93/montagna-360`
(Cresta), `Garoth93/valigia-IOS`.

## Vincoli fissi

- Nativo vero: Swift/SwiftUI. Niente WebView, niente cross-platform.
- Nessun `.xcodeproj` committato: generato in CI da `apps/<app>/project.yml`
  con XcodeGen.
- Mai committare segreti, certificati, profili, Team ID.
- **Privacy**: mai committare dati personali (backup, export `.ics`, gare o
  appuntamenti reali). I test usano solo dati sintetici (titoli `... TEST`).
- Testi dell'app neutri, come un'app pubblica.
- Dati solo locali: `Application Support/Eventi/eventi-data.json`. iCloud solo
  come **backup in iCloud Drive** (niente CloudKit). Rete solo verso Apple
  per MapKit (immagini del globo e ricerca dei luoghi, gratuite e senza
  chiave); nessun altro servizio.
- Firma solo in `testflight.yml` (automatica, chiave API App Store Connect).
  `build-ipa.yml` compila senza firma (`CODE_SIGNING_ALLOWED=NO`).
- Non modificare impostazioni della repo o secrets: spiegare all'utente cosa
  configurare.

## Struttura

| App    | Package logica | Bundle ID             | Deployment target |
|--------|----------------|-----------------------|-------------------|
| Eventi | EventiCore     | `com.garoth93.eventi` | iOS 26.0 |

Nessun widget e nessun App Group. Container iCloud `iCloud.com.garoth93.backup`
spuntato a mano sull'App ID `com.garoth93.eventi` (l'API App Store Connect non
può assegnarlo). EventKit non richiede capability: basta la descrizione
d'uso in `Info.plist`.

Package `EventiCore` (Foundation only, testato su Linux):

- `Models.swift`: `EventCategory` (nome, colore, icona SF Symbol, campi),
  `FieldDefinition` (`FieldKind` text/number/duration/date/link/attachments, unità,
  `afterEvent`, `FieldRole` per i campi gara), `FieldValue`, `Event`
  (valori per id campo, `deepLink` `eventi://event/<uuid>`), `Settings`,
  `AppData`. Decodifica tollerante (campi nuovi facoltativi).
- `Presets.swift`: categorie iniziali con id fissi ("Gare di corsa" con
  distanza, tempo obiettivo, pettorale, link iscrizione, tempo reale; "Altri
  eventi"), icone e colori offerti, distanze rapide.
- `Countdown.swift` (giorni mancanti / trascorsi, eventi su più giorni, ora
  legale), `EventQuery.swift` (prossimi, passati, filtro categorie, ricerca
  senza accenti, gruppi per mese, `SummaryStats`), `MonthGrid.swift`
  (settimane da lunedì), `RaceMath.swift` (tempi `h:mm:ss`, passo, scarto
  dall'obiettivo, link), `Format.swift` (italiano).
- `CalendarMirror.swift`: cosa scrivere nel Calendario (`CalendarEntry`:
  titolo, date, note con i campi, link, avviso), intervallo e blocchi di
  scansione (EventKit limita i predicati a ~4 anni).
- `DataOps.swift`: upsert evento/categoria, duplica per l'anno dopo (senza
  tempo reale e pettorale), elimina categoria spostando o eliminando gli
  eventi, riordino, ripristino backup.
- `CloudBackup.swift`: `BackupFile` (versione, `app == "Eventi"`),
  `CloudBackupPlan` (nomi, pulizia, impronta).
- `Geo.swift`: `GeoPlace` (coordinate del luogo + testo da cui sono state
  trovate, `manual`), `MapFilter` (futuri/passati/tutti), `MapLogic`
  (serve cercare il luogo?, segnaposti, percorso della stagione, urgenza
  della pulsazione, distanze, centro sulla sfera e distanza camera).
- `Attachments.swift`: `Attachment` (nome mostrato, `storedName`
  `<uuid>.<ext>`, dimensione), `AttachmentKind` (icona per tipo),
  `AttachmentPlan` (nomi puliti, limite 50 MB, file orfani, file da caricare).

### Grafica: identità «Pettorale» (non Material)

Eventi ha un aspetto suo, diverso dalle altre app (che usano tutte lo stesso
tema Material 3): linguaggio delle gare di corsa. `Shared/BibStyle.swift`:

- colori: carta calda / quasi nero (`Color.paper`), `card`, inchiostro
  (`ink`, `inkSoft`, `rule`), colori delle categorie puri
  (`Color.category(hex)`), ambra LED del tabellone;
- caratteri: numeri da pettorale `Font.bib` (black, `.compressed`), titoli
  `Font.poster` (heavy, `.condensed`), etichette `Font.tag` (monospaziato,
  maiuscolo con spaziatura);
- `BibHero`: il prossimo evento come pettorale (carta bianca in ogni tema,
  fascia colore categoria, strisce a scacchi, spille agli angoli, numero
  gigante, `RouteProgress` partenza → arrivo con l'omino che corre); anche
  in cima al dettaglio evento;
- `ScoreStrip` (tabellone nero con numeri LED), `EventRow` come biglietto
  (`TicketShape` con tacche e matrice staccabile con i giorni,
  `CountdownMark`), `SectionTitle` da manifesto con filetto, `TextTab`
  (filtri categoria sottolineati), `StampSegment`, `StampFAB` (+ NUOVO con
  menu nativo delle categorie), `PillButton`/`M3Card` in inchiostro.
- `Shared/Expressive.swift` (forme Material che si trasformano, barra
  ondulata, caricamento a forme) resta per Mappa e dettagli minori.

### Mappa (tab «Mappa»)

- `MapScreen.swift`: stessa impostazione del globo di `Garoth93/Ricette-IOS`
  (`GlobeView`), **senza rotazione automatica** (tolta: il pulsante play non
  funzionava bene). Globo satellitare MapKit (`.imagery(elevation: .realistic)`,
  o standard dal menu), zoom e trascinamento liberi.
  Bolle in vetro per evento (`EventBubble`: icona categoria + giorni, colore
  della categoria se futuro, scuro se passato, punto luminoso), tocco = volo +
  foglio `EventMapSheet` (detent 40%, mappa ancora usabile) con «Apri evento»
  (`AppModel.mapPath`). In alto solo le statistiche in vetro; menu filtri (futuri/passati/tutti, categorie, percorso, satellite) nella
  barra di navigazione; in basso chip degli eventi. Percorso tratteggiato
  geodetico tra i prossimi eventi. Le annotazioni MapKit non ricevono gli
  oggetti d'ambiente: alle bolle e a `EventPin` si passa tutto.
- Coordinate: `GeocodingService` (MKLocalSearch, una richiesta alla volta con
  pausa) le cerca una volta e le salva in `Event.place` (vanno nel backup).
  Se il testo del luogo cambia, si ricerca; i testi senza risultato non si
  riprovano fino al riavvio. Scelta manuale: `LocationPickerView` (risultati
  o tocco sulla mappa). Nel dettaglio `PlaceMapCard` (mappa 3D, «Mostra sul
  globo», indicazioni). Nel Calendario iPhone l'evento riceve la posizione
  (`EKStructuredLocation`).

### Allegati

- Campo di tipo `attachments`: uno o più file per campo (`FieldValue.files`).
  File in `Application Support/Eventi/attachments/<uuid>.<ext>`, immutabili.
- Import da Foto (`PhotosPicker`, foto e video) e da File (`fileImporter`,
  PDF e qualsiasi tipo, copia con `NSFileCoordinator`). Anteprima con
  `quickLookPreview`, condivisione con `ShareLink` (`AttachmentStore.swift`).
- I file non più citati dai dati vengono eliminati all'avvio, dopo
  salvataggio/annulla dell'editor e dopo l'eliminazione di un evento.
- Backup iCloud: `attachments/` accanto ai JSON, caricati una volta sola;
  il ripristino li riscarica. Il backup su file JSON non li contiene.

App (`apps/Eventi/Sources`): `AppModel` (`@Observable @MainActor`, unico
punto di modifica `mutate`, salvataggio differito), `CalendarSyncService`
(EventKit), `CloudBackupService`, viste. Tab: Riepilogo, Calendario,
Impostazioni, Cerca (tab di ricerca iOS 26). Tema Material 3 Expressive da
seme (`Shared/Theme.swift`, uguale a Cresta).

### Calendario iPhone (EventKit)

- Solo app → calendario. Calendario dedicato «Eventi», creato sull'account
  iCloud se c'è (altrimenti quello predefinito o locale); id in
  `UserDefaults` (dato del dispositivo, mai nel backup).
- Ogni evento del calendario ha `url = eventi://event/<uuid>`: serve a
  ritrovarlo, aggiornarlo, eliminarlo quando sparisce dall'app e togliere i
  doppioni. Gli eventi inseriti a mano nel calendario «Eventi» non vengono
  toccati.
- Accesso completo (`requestFullAccessToEvents`, `NSCalendarsFullAccessUsageDescription`):
  la sola scrittura non permette di creare il calendario né di rileggere.
- Quando: dopo ogni modifica (1,5 s), all'apertura, su `EKEventStoreChanged`
  (ignorando le proprie scritture), nel refresh in background.
- Gli eventi «tutto il giorno» si confrontano per giorno (EventKit li salva
  00:00–23:59:59), per non riscriverli a ogni passaggio.

### Backup iCloud Drive

Stessa procedura di `Garoth93/tessere-IOS`: container **condiviso**
`iCloud.com.garoth93.backup`, sottocartella `Eventi` (in File: *iCloud Drive ›
Backup › Eventi*).

- `Eventi.entitlements` (container + `CloudDocuments`) usato da
  `testflight.yml`; `Eventi.sideload.entitlements` vuoto, preferito da
  `build-ipa.yml` (l'account gratuito non ha iCloud). `project.yml`:
  `SystemCapabilities` `com.apple.iCloud`, `NSUbiquitousContainers` con
  `NSUbiquitousContainerName: Backup`.
- File: `Eventi-backup-yyyy-MM-dd.json` (uno al giorno, ultimi 30) +
  `Eventi-backup-latest.json` + cartella `attachments/`. Logica pura in `CloudBackup.swift`, I/O in
  `CloudBackupService.swift` (`NSFileCoordinator`, container risolto fuori dal
  main thread, segnaposto `.<nome>.icloud`).
- Quando: dopo le modifiche (8 s), all'uscita in background, nel
  `BGAppRefreshTask` (`com.garoth93.eventi.refresh`). Un'app senza eventi non
  sovrascrive mai i backup.
- Ripristino: Impostazioni › Ripristina da iCloud (con conferma) e guidato al
  primo avvio se l'app è vuota (chiesto una volta). L'interruttore del
  Calendario resta quello del dispositivo.

## Convenzioni di codice

- Swift 5 language mode (`SWIFT_VERSION: 5.0`), tools-version 5.9 nel package.
- Logica testabile nel package con test; nell'app solo UI e glue.
- Stringhe UI in italiano. Target iOS 26.0: API SwiftUI di iOS 26 senza `#available`.
- Nessuna dipendenza esterna.
- Commit piccoli e descrittivi; niente identificatori di modello AI nei commit.

## Xcode e runner

- Runner `macos-26`, Xcode `26.6` (`XCODE_VERSION` in ogni workflow).
- Test Linux: Docker `swift:6.0-noble`.

## CI

| Workflow | Trigger | Cosa fa |
|----------|---------|---------|
| `build-simulator.yml` | push, PR, manuale | build per Simulator, mostra gli errori di compilazione |
| `build-ipa.yml` | push su `main`/`claude/**`, manuale | build Release senza firma, `.ipa` come artifact (30 giorni) |
| `test-linux.yml` | push, PR, manuale | `swift test` dei package |
| `testflight.yml` | manuale, push su `main`/`claude/**` (solo `apps/`, `packages/`), ogni ~60 giorni | archive firmato + export App Store + upload su TestFlight |

### TestFlight

Procedura identica a `Garoth93/tessere-IOS`:

- secrets della repo: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (chiave API
  App Store Connect, ruolo Admin), `APPLE_TEAM_ID`;
- App ID `com.garoth93.eventi` e scheda App Store Connect creati a mano; i
  profili li crea `xcodebuild -allowProvisioningUpdates`. Il container iCloud
  va spuntato a mano sull'App ID;
- `project.yml` con firma vuota (la imposta il workflow), `SystemCapabilities`
  sul target, `UIRequiresFullScreen: true` (errore 90474), icona 1024 senza
  trasparenza (`scripts/make-icon.py`);
- build number = `github.run_number`; `MARKETING_VERSION` si alza a mano;
- step "App ID capabilities" (`scripts/asc_bundle_ids.py --delete-stale
  --container iCloud.com.garoth93.backup`) stampa le capability ed elimina i
  profili senza il container (Xcode li ricrea); il certificato di sviluppo
  creato sul runner viene revocato (`scripts/asc_revoke_certs.py`).

## Regole di lavoro (per Claude)

1. Dopo ogni push controllare la CI e correggere fino a build verde; riportare
   l'esito reale con il link al run.
2. Non si vede l'interfaccia: nelle scelte grafiche ambigue usare il
   comportamento standard e dire cosa verificare sul telefono.
3. Test in locale: `docker run --rm -v "$PWD":/src -w /src swift:6.0-noble swift test --package-path packages/EventiCore`
