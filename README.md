# Darkroom

**Stato:** Beta · fa parte di [Selfmade Utilities](https://github.com/bennhouse)

L'app di riferimento per la fotografia, in stile Studio Matte. macOS 15+, SwiftPM, nessuna dipendenza esterna.

![Home](docs/1-home.png)

| Attrezzatura | Archivio |
|---|---|
| ![Attrezzatura](docs/2-gear.png) | ![Archivio](docs/3-archive.png) |

Al primo avvio l'app parte con un corredo d'esempio (Nikon Z6 III, Z 24-120mm f/4 S, Z 50mm f/1.8 S), che si modifica o si cancella, e un archivio vuoto.

- **Home**: il corpo principale con la foto scontornata da JuzaPhoto, i dati chiave, gli obiettivi "sul tavolo" con i totali del corredo (peso, valore a nuovo, speso), la copertura focale con i buchi, poi le voci in evidenza, i desideri e le ultime voci modificate.
- **Attrezzatura**: la scheda tecnica JuzaPhoto completa, il tuo esemplare (numero di serie, firmware, scatti, prezzo, data), le voci d'archivio collegate, le opinioni pro/contro, il mercatino Juza. Aggiunta dal catalogo JuzaPhoto (circa 3500 corpi e obiettivi) o a mano.
- **Archivio**: procedure con checklist, preset di esportazione, ricette di picture profile, impostazioni della macchina e note, con valori copiabili, etichette e collegamenti all'attrezzatura.
- **Mercato**: una ricerca su JuzaPhoto (scheda e mercatino), MPB, RCE Foto, Subito, Vinted ed eBay (solo UE, API ufficiale), con la fascia di prezzo, i filtri contro gli accessori e i guasti, la lista desideri con prezzo obiettivo.

## Build

    scripts/build-app.sh               # build, firma ad hoc, installa in /Applications e apre
    NO_INSTALL=1 scripts/build-app.sh  # solo build/Darkroom.app
    swift run darkroom-cli selftest Tests/Fixtures

## eBay

Impostazioni → incolla App ID e Cert ID di produzione (developer.ebay.com → Application Keys). Restano nel Portachiavi. Senza chiavi eBay resta solo un link alla ricerca su ebay.it.

## Dati

`~/Library/Application Support/Darkroom/library.json` (più `library.previous.json`). Cache JuzaPhoto e immagini in `~/Library/Caches/local.darkroom.Darkroom`. Il motore di ricerca dei marketplace è una copia di ScovaCore (Findit), con MPB letto in una WebKit nascosta: se un sito chiede una verifica, la risolvi tu nella sua pagina.

## Sviluppo

`DARKROOM_SNAPSHOT=<cartella>` scrive un PNG della finestra ogni secondo; con `DARKROOM_DATA`, `DARKROOM_SECTION`, `DARKROOM_SEARCH`, `DARKROOM_ENTRY`, `DARKROOM_GEAR`, `DARKROOM_ADD` per aprire uno stato preciso. `DARKROOM_SCROLL=<punti>` fa scorrere la pagina.

## Licenza

Codice con licenza MIT (`LICENSE`). Schede, foto e prezzi vengono scaricati dai siti al momento dell'uso e restano dei rispettivi proprietari.
