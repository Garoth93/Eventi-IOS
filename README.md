# Eventi — gare e appuntamenti (iOS)

App iOS nativa (Swift + SwiftUI, grafica Material 3 Expressive) per tenere
traccia degli eventi, soprattutto delle **gare di corsa**: quanti giorni
mancano, obiettivi, pettorale, iscrizione e, a gara fatta, il tempo reale.
I dati restano sul telefono, con backup automatico in iCloud Drive.

Sviluppata senza Mac: compilata da GitHub Actions e distribuita con
**TestFlight**; il `.ipa` per Sideloadly resta come ripiego.

[![build-simulator](https://github.com/Garoth93/Eventi-IOS/actions/workflows/build-simulator.yml/badge.svg)](https://github.com/Garoth93/Eventi-IOS/actions/workflows/build-simulator.yml)
[![test-linux](https://github.com/Garoth93/Eventi-IOS/actions/workflows/test-linux.yml/badge.svg)](https://github.com/Garoth93/Eventi-IOS/actions/workflows/test-linux.yml)

## Funzioni

- **Riepilogo** — il prossimo evento in grande con i giorni mancanti, numeri
  rapidi (in programma, prossimi 30 giorni, gare dell'anno e km corsi),
  filtro per categoria, elenco per mese. Interruttore **Mostra storico**: gli
  eventi passati con "X giorni fa" e, per le gare, il tempo reale.
- **Calendario** — mese a griglia con le barre colorate per categoria
  (scorri per cambiare mese, tocca un giorno per vederne gli eventi) oppure
  il mese come lista.
- **Mappa** — globo 3D satellitare che ruota e poi vola sul prossimo evento:
  ogni evento con un luogo ha il suo segnaposto colorato, che pulsa più
  forte quando la data si avvicina; passati attenuati, filtro Futuri / Passati /
  Tutti e per categoria, percorso della stagione con i km di viaggio,
  carosello delle schede. Il luogo scritto nell'evento viene cercato da solo
  (una volta, poi resta salvato) o scelto a mano sulla mappa.
- **Categorie parametrizzabili** — nome, colore, icona e campi extra a scelta:
  testo, numero (con unità), tempo `h:mm:ss`, data, link, **allegati** (PDF,
  foto, video, qualsiasi file: uno o più per campo, anteprima con Quick Look e
  condivisione); i campi "a evento
  concluso" compaiono in una sezione a parte. Preconfigurata **Gare di
  corsa**: distanza (scorciatoie 5K, 10K, mezza, maratona), tempo obiettivo
  con passo al km, pettorale, link iscrizione, tempo reale con scarto
  dall'obiettivo.
- **Duplica per l'anno prossimo** — la stessa gara un anno dopo, senza
  pettorale e tempo reale.
- **Cerca** — titolo, luogo, note, categoria e campi di testo (senza badare ad
  accenti e maiuscole); senza testo, sfoglia per categoria.
- **Calendario iPhone** — facoltativo: gli eventi vengono copiati in un
  calendario dedicato «Eventi» (su iCloud se disponibile) con un avviso a
  scelta; si aggiornano e si cancellano da soli. Il link nell'evento riapre
  l'app.
- **Backup** — automatico in *iCloud Drive › Backup › Eventi* (un file al
  giorno, ultimi 30), ripristino guidato al primo avvio; esportazione e
  ripristino da file JSON.

## Cosa creare sui siti Apple (una volta)

1. **developer.apple.com › Certificates, Identifiers & Profiles › Identifiers › +**
   - *App IDs* › *App* › Description `Eventi`, Bundle ID **Explicit**
     `com.garoth93.eventi`.
   - Capabilities: spuntare **iCloud** (senza "Include CloudKit support").
     Salvare, riaprire l'App ID › iCloud › **Configure** › spuntare
     `iCloud.com.garoth93.backup` (già esistente) › Continue › Save.
   - **Calendari**: nessuna capability da spuntare (EventKit su iOS usa solo
     il permesso in `Info.plist`, già incluso). Niente App Group.
2. **App Store Connect › App › + › Nuova app**: piattaforma iOS, nome
   `Eventi` (se occupato, ad es. `Eventi – Gare e scadenze`), lingua
   principale Italiano, Bundle ID `com.garoth93.eventi`, SKU `eventi-ios`,
   accesso completo. Poi *TestFlight* › gruppo di test interno con il proprio
   account.
3. **GitHub › Settings › Secrets and variables › Actions** di questa repo:
   `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `APPLE_TEAM_ID` (gli stessi
   delle altre app).
4. Lanciare **Actions › testflight › Run workflow**.

## Struttura

```
apps/Eventi/            app SwiftUI (project.yml per XcodeGen, Sources, Shared, Resources)
packages/EventiCore/    logica pura (Foundation), testata anche su Linux
scripts/                icona, diagnostica App Store Connect
.github/workflows/      build simulatore, .ipa, test Linux, TestFlight
```

Dettagli tecnici e regole in [CLAUDE.md](CLAUDE.md).
