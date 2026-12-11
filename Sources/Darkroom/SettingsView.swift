import AppKit
import DarkroomCore
import SwiftUI

/// eBay keys (typed by the user, kept in the Keychain), the JuzaPhoto catalogue, the data folder.
struct SettingsView: View {
    @ObservedObject private var model = AppModel.shared
    @State private var clientID = Keychain.read("clientID") ?? ""
    @State private var secret = Keychain.read("clientSecret") ?? ""
    @State private var ebayNote: String?
    @State private var testing = false
    @State private var catalogAge: TimeInterval?

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            section("eBay · Browse API") {
                Text("Darkroom cerca su eBay solo tra i venditori nell'Unione europea, tramite l'API ufficiale. Incolla le chiavi di produzione della tua app (developer.ebay.com → Application Keys): App ID e Cert ID. Restano nel Portachiavi.")
                    .font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                row("App ID (Client ID)") { MatteField(placeholder: "Nome-App-PRD-…", text: $clientID) }
                row("Cert ID (Client Secret)") {
                    SecureField("", text: $secret, prompt: Text("PRD-…").foregroundStyle(Color.quiet))
                        .textFieldStyle(.plain).font(.system(size: TypeScale.body)).foregroundStyle(Color.strong)
                        .padding(.horizontal, 8).frame(height: 26)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.well))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
                }
                HStack(spacing: 10) {
                    Button("Salva e prova") { saveAndTest() }.buttonStyle(.primary).disabled(testing)
                    if !clientID.isEmpty || !secret.isEmpty {
                        Button("Rimuovi") {
                            clientID = ""; secret = ""
                            Keychain.write("clientID", ""); Keychain.write("clientSecret", ""); Keychain.reload()
                            ebayNote = "Chiavi rimosse."
                        }
                        .buttonStyle(.textual)
                    }
                    if testing { Spinner() }
                    if let ebayNote { Text(ebayNote).font(.system(size: TypeScale.small)).foregroundStyle(Color.soft) }
                }
            }
            section("Catalogo JuzaPhoto") {
                HStack(spacing: 10) {
                    Text(catalogText).font(.system(size: TypeScale.body)).foregroundStyle(Color.soft)
                    Spacer()
                    if let p = model.catalogProgress {
                        Text("\(p.0) di \(p.1) pagine").font(.system(size: TypeScale.small)).monospacedDigit().foregroundStyle(Color.quiet)
                        Spinner()
                    } else {
                        Button("Aggiorna ora") { model.ensureCatalog(refresh: true) }.buttonStyle(.secondary)
                    }
                }
                Text("Si aggiorna da solo una volta al mese. Le schede dei prodotti si rileggono ogni due settimane.")
                    .font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
            }
            section("Dati") {
                HStack(spacing: 10) {
                    Text(model.dataFolder.path).font(.system(size: TypeScale.small)).foregroundStyle(Color.soft).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Mostra nel Finder") { NSWorkspace.shared.activateFileViewerSelecting([model.dataFolder.appendingPathComponent("library.json")]) }
                        .buttonStyle(.secondary)
                }
                Text("Attrezzatura, archivio e desideri stanno in un solo file JSON, con una copia del salvataggio precedente.")
                    .font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
            }
        }
        .padding(28)
        .frame(width: 560)
        .background(Color.window)
        .task { catalogAge = await JuzaClient.shared.catalogAge() }
        .onChange(of: model.catalogProgress == nil) { _, _ in Task { catalogAge = await JuzaClient.shared.catalogAge() } }
    }

    private var catalogText: String {
        let n = model.catalog.count
        guard n > 0 else { return "Non ancora scaricato" }
        let age = catalogAge.map { " · aggiornato \(Fmt.relative(Date().addingTimeInterval(-$0)))" } ?? ""
        return "\(n.formatted()) prodotti\(age)"
    }

    private func saveAndTest() {
        let id = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        let sec = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        Keychain.write("clientID", id)
        Keychain.write("clientSecret", sec)
        Keychain.reload()
        guard !id.isEmpty, !sec.isEmpty else { ebayNote = "Servono entrambe le chiavi."; return }
        testing = true
        ebayNote = nil
        Task {
            do {
                _ = try await EbayAuth(keys: .init(clientID: id, clientSecret: sec)).bearer()
                ebayNote = "Funziona: eBay è attivo nelle ricerche."
            } catch {
                ebayNote = "\(error)"
            }
            testing = false
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: TypeScale.panel, weight: .semibold)).foregroundStyle(Color.strong)
            content()
        }
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 12) {
            Text(label).font(.system(size: TypeScale.body)).foregroundStyle(Color.soft).frame(width: 150, alignment: .leading)
            content()
        }
    }
}
