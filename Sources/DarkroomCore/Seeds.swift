import Foundation

/// First-launch content: an example kit and a starting archive written for it, so the app is not
/// empty on first open. Everything is editable; values marked "punto di partenza" are taste, not fact.
public enum Seeds {
    public static let body = UUID(uuidString: "6B7A1C2E-0000-4000-8000-0000000000B6")!
    public static let zoom = UUID(uuidString: "6B7A1C2E-0000-4000-8000-000000024120")!
    public static let prime = UUID(uuidString: "6B7A1C2E-0000-4000-8000-000000000050")!

    public static func library() -> Library {
        var lib = Library()
        lib.gear = [
            GearItem(id: body, kind: .body, name: "Nikon Z6 III", brand: "Nikon", juzaSlug: "nikon_z6iii", isPrimary: true),
            GearItem(id: zoom, kind: .lens, name: "Nikon Z 24-120mm f/4 S", brand: "Nikon", juzaSlug: "nikon_z24-120_f4"),
            GearItem(id: prime, kind: .lens, name: "Nikon Z 50mm f/1.8 S", brand: "Nikon", juzaSlug: "nikon_z50_f1-8s"),
        ]
        lib.gear[1].notes = "Il tuttofare: ghiera di controllo personalizzabile e pulsante L-Fn sul barilotto."
        lib.entries = profiles() + settings() + exports() + procedures() + notes()
        lib.wishlist = [WishItem(query: "Nikon Z 85mm f/1.8 S", juzaSlug: "nikon_z85_f1-8")]
        lib.wishlist[0].target = 600
        return lib
    }

    static func entry(_ kind: EntryKind, _ title: String, _ summary: String, gear: [UUID] = [], tags: [String] = [],
                      fields: [(String, String)] = [], steps: [String] = [], body: String = "", pinned: Bool = false) -> Entry {
        var e = Entry(kind: kind, title: title)
        e.summary = summary
        e.gear = gear
        e.tags = tags
        e.fields = fields.map { EntryField($0.0, $0.1) }
        e.steps = steps.map(EntryStep.init)
        e.body = body
        e.pinned = pinned
        return e
    }

    // MARK: Picture Controls and video profiles

    static func profiles() -> [Entry] {
        [
            entry(.profile, "Picture Control Standard, video pronto", "Video senza color grading, colori naturali", gear: [body],
                  tags: ["video", "nikon"],
                  fields: [("Picture Control", "Standard"), ("Nitidezza", "-1 (punto di partenza)"), ("Contrasto", "0"),
                           ("D-Lighting attivo", "Off in video"), ("ISO minimo", "100"),
                           ("Bilanciamento", "Fisso, mai Auto in ripresa"), ("Esposizione", "Normale, zebra sulle alte luci")],
                  body: "Si consegna così o con una correzione leggera. Un po' meno nitidezza toglie l'aspetto digitale sulla pelle.",
                  pinned: true),
            entry(.profile, "N-Log per il color grading", "Massima gamma dinamica, 10 bit", gear: [body],
                  tags: ["video", "nikon", "log"],
                  fields: [("Modo tono", "N-Log"), ("Formato", "H.265 10 bit"), ("ISO minimo", "800"),
                           ("Esposizione", "Un po' sopra l'esposimetro (punto di partenza)"), ("Assistenza visualizzazione", "On"),
                           ("In DaVinci", "LUT ufficiale Nikon N-Log > Rec.709, oppure Color Space Transform")],
                  body: "Sovraesporre un poco pulisce le ombre: poi in post si riporta giù.",
                  pinned: true),
            entry(.profile, "HLG per consegne HDR veloci", "HDR senza grading", gear: [body],
                  tags: ["video", "nikon", "hdr"],
                  fields: [("Modo tono", "HLG"), ("Formato", "H.265 10 bit"), ("Esposizione", "Normale")]),
            entry(.profile, "Flat, pellicola morbida", "Foto JPEG · colori spenti, ombre aperte", gear: [body],
                  tags: ["foto", "jpeg", "ricetta"],
                  fields: [("Picture Control", "Flat"), ("Contrasto", "+1"), ("Luci", "-1"), ("Ombre", "+1"),
                           ("Saturazione", "-1"), ("Nitidezza", "0"), ("Chiarezza", "-1"),
                           ("Bilanciamento", "Luce diurna, leggermente verso l'ambra (punto di partenza)")],
                  body: "Ricetta di gusto: punto di partenza, da regolare sulle tue foto. Salvala in un Picture Control personalizzato.",
                  pinned: true),
            entry(.profile, "Monocromatico, documentario", "Foto JPEG · bianco e nero contrastato", gear: [body],
                  tags: ["foto", "jpeg", "ricetta", "bn"],
                  fields: [("Picture Control", "Monocromatico"), ("Contrasto", "+2"), ("Nitidezza", "+1"), ("Chiarezza", "+2"),
                           ("Effetto filtro", "Giallo (punto di partenza)")],
                  body: "Con RAW + JPEG il bianco e nero resta solo nel JPEG: il RAW tiene il colore."),
        ]
    }

    // MARK: Camera and lens settings

    static func settings() -> [Entry] {
        [
            entry(.settings, "Z6 III, base per la foto", "Il punto da cui riparto prima di ogni uscita", gear: [body],
                  tags: ["foto", "nikon"],
                  fields: [("Formato file", "RAW compresso senza perdita"), ("Slot", "Backup su entrambe le card"),
                           ("Modo AF", "AF-C"), ("Area AF", "Area AF auto con rilevamento soggetto"),
                           ("Rilevamento soggetto", "Persone"), ("ISO Auto", "100-12800, tempo minimo Auto"),
                           ("Copyright", "Nome nelle informazioni di copyright")],
                  pinned: true),
            entry(.settings, "Z6 III, video 4K", "25p, regola dei 180°", gear: [body],
                  tags: ["video", "nikon"],
                  fields: [("Formato", "H.265 10 bit, 4K"), ("Frequenza", "25p (sistema PAL)"), ("Tempo", "1/50"),
                           ("Profilo", "Standard o N-Log (vedi ricette)"), ("VR elettronico", "On a mano, Off su treppiede"),
                           ("Audio", "Livello manuale, picchi a -12 dB")]),
            entry(.settings, "Z 24-120 f/4 S, ghiera e L-Fn", "Personalizzare i comandi sul barilotto", gear: [zoom],
                  tags: ["obiettivo", "nikon"],
                  fields: [("Ghiera di controllo", "Compensazione dell'esposizione (punto di partenza)"),
                           ("Pulsante L-Fn", "Blocco AF o richiamo di un'impostazione"), ("Filtri", "77 mm")]),
            entry(.settings, "Z 50 f/1.8 S, ritratto ambientato", "Diaframma e messa a fuoco", gear: [prime],
                  tags: ["obiettivo", "nikon"],
                  fields: [("Diaframma", "f/2-f/2.8 per ritratti, f/5.6-f/8 per strada"), ("Messa a fuoco", "Occhio con rilevamento persone"),
                           ("Filtri", "62 mm")]),
        ]
    }

    // MARK: Export presets

    static func exports() -> [Entry] {
        [
            entry(.export, "Instagram verticale 3:4", "Lightroom · 1080 × 1440 px", tags: ["social", "lightroom"],
                  fields: [("Formato", "JPEG"), ("Qualità", "85"), ("Spazio colore", "sRGB"),
                           ("Ritaglio", "3:4 verticale"), ("Ridimensiona", "Lato corto 1080 px"),
                           ("Nitidezza output", "Schermo, standard"), ("Metadati", "Solo copyright"),
                           ("Watermark", "Nessuno (o con l'app Watermark)")],
                  pinned: true),
            entry(.export, "Web e portfolio", "Lightroom · lato lungo 2560 px", tags: ["web", "lightroom"],
                  fields: [("Formato", "JPEG"), ("Qualità", "90"), ("Spazio colore", "sRGB"),
                           ("Ridimensiona", "Lato lungo 2560 px"), ("Nitidezza output", "Schermo, standard"),
                           ("Metadati", "Copyright e contatti, senza posizione")]),
            entry(.export, "Consegna al cliente", "Lightroom · piena risoluzione", tags: ["clienti", "lightroom"],
                  fields: [("Formato", "JPEG"), ("Qualità", "92"), ("Spazio colore", "sRGB"),
                           ("Ridimensiona", "No"), ("Nome file", "Cliente_AAAAMMGG_0001"),
                           ("Metadati", "Tutti tranne la posizione"), ("Dopo", "Comprimi in ZIP e invia con link")]),
            entry(.export, "Stampa in laboratorio", "Lightroom · TIFF 16 bit", tags: ["stampa", "lightroom"],
                  fields: [("Formato", "TIFF 16 bit, senza compressione"), ("Spazio colore", "Adobe RGB (sRGB se il lab lo chiede)"),
                           ("Risoluzione", "300 ppi"), ("Ridimensiona", "Alla misura di stampa"),
                           ("Nitidezza output", "Carta opaca o lucida, standard"), ("Prova", "Soft proofing col profilo del lab")]),
            entry(.export, "YouTube 4K", "DaVinci Resolve · H.265", tags: ["video", "resolve"],
                  fields: [("Formato", "MP4, H.265"), ("Risoluzione", "3840 × 2160"), ("Frequenza", "Come la timeline"),
                           ("Qualità", "Limita a 60000 Kb/s"), ("Colore", "Rec.709 Gamma 2.4, tag 1-1-1"),
                           ("Audio", "AAC 320 Kb/s, -14 LUFS")]),
            entry(.export, "Reel e Storie", "DaVinci Resolve · 1080 × 1920", tags: ["video", "social", "resolve"],
                  fields: [("Formato", "MP4, H.264"), ("Risoluzione", "1080 × 1920"), ("Frequenza", "25 o 30 fps"),
                           ("Qualità", "Limita a 16000 Kb/s"), ("Audio", "AAC 320 Kb/s, -14 LUFS"),
                           ("Margini", "Testi fuori dai 250 px in alto e in basso")]),
        ]
    }

    // MARK: Procedures

    static func procedures() -> [Entry] {
        [
            entry(.procedure, "Prima di uscire", "Batterie, card, vetri, impostazioni a zero", gear: [body, zoom, prime],
                  tags: ["checklist"],
                  steps: ["Batterie cariche, anche la scorta", "Due card formattate in macchina", "Pulire lenti frontali e mirino",
                          "Riportare ISO, compensazione e bilanciamento alla base", "Controllare data, ora e fuso",
                          "Panno, pompetta e paraluce in borsa", "Filtri: ND variabile 77 mm e anello 62-77"],
                  pinned: true),
            entry(.procedure, "Backup dopo lo shooting", "Regola 3-2-1, card formattata solo alla fine", tags: ["workflow", "backup"],
                  steps: ["Copiare le card sul disco di lavoro (Pick per lo scarto)", "Verificare che il numero di file coincida con la macchina",
                          "Seconda copia su disco di backup o NAS", "Terza copia fuori casa o nel cloud",
                          "Importare in Lightroom e salvare il catalogo", "Formattare le card in macchina, solo dopo i tre passaggi"],
                  pinned: true),
            entry(.procedure, "Pulizia del sensore", "Prima la pompetta, il tampone solo se serve", gear: [body],
                  tags: ["manutenzione"],
                  steps: ["Batteria sopra il 50 %", "Scatto di prova a f/16 su cielo o parete bianca", "Pulizia automatica del sensore dal menu Configurazione",
                          "Macchina a faccia in giù, pompetta (mai aria compressa)", "Nuovo scatto di prova",
                          "Se restano macchie: tampone e liquido della misura full frame"]),
            entry(.procedure, "Aggiornamento firmware", "Macchina e obiettivi", gear: [body, zoom, prime],
                  tags: ["manutenzione", "firmware"],
                  steps: ["Leggere la versione attuale nel menu Configurazione", "Scaricare il firmware dal sito Nikon per la propria macchina",
                          "Batteria carica, file copiato nella radice della card", "Seguire la procedura Nikon della versione scaricata",
                          "Gli obiettivi Nikon Z si aggiornano dalla macchina, con lo stesso metodo",
                          "Annotare le nuove versioni nella scheda dell'attrezzatura"]),
        ]
    }

    // MARK: Notes

    static func notes() -> [Entry] {
        [
            entry(.note, "Filtri: 62 e 77 mm", "Un set solo per due obiettivi", gear: [zoom, prime], tags: ["accessori"],
                  body: "Lo zoom monta filtri da 77 mm, il 50 mm da 62 mm. Conviene comprare i filtri da 77 mm e un anello step-up 62-77: un ND variabile e un polarizzatore bastano per entrambi.",
                  pinned: true),
            entry(.note, "Idee per il corredo", "Cosa manca, in ordine", tags: ["acquisti"],
                  body: "1. Un medio tele luminoso per i ritratti (85 mm f/1.8): è nella lista desideri.\n2. Una seconda batteria.\n3. Una card più veloce per il video 4K ad alto bitrate."),
        ]
    }
}
