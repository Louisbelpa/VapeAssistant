import SwiftUI
import UniformTypeIdentifiers

struct ExportImportView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var showingExportSheet = false
    @State private var showingImportPicker = false
    @State private var exportMessage = ""
    @State private var importMessage = ""
    @State private var pendingImport: URL?
    
    var body: some View {
        Group {
            ThemedList {
                Section {
                    Button {
                        exportData()
                    } label: {
                        Label("Enregistrer une copie", systemImage: "square.and.arrow.up")
                    }
                    
                    Button {
                        exportCSV()
                    } label: {
                        Label("Exporter pour un tableur", systemImage: "doc.text")
                    }
                    
                    if !exportMessage.isEmpty {
                        Text(exportMessage)
                            .font(.caption)
                            .foregroundColor(Theme.accent)
                    }
                } header: {
                    Text("Sauvegarder")
                } footer: {
                    Text("Vos données ne sont que sur cet iPhone. Gardez une copie dans Fichiers ou iCloud Drive pour changer de téléphone.")
                }
                
                Section {
                    Button {
                        showingImportPicker = true
                    } label: {
                        Label("Restaurer une copie", systemImage: "square.and.arrow.down")
                    }
                    
                    if !importMessage.isEmpty {
                        Text(importMessage)
                            .font(.caption)
                            .foregroundColor(importMessage.contains("Erreur") ? Theme.warning : Theme.accent)
                    }
                } header: {
                    Text("Restaurer")
                } footer: {
                    Text("La copie remplace tout ce qui est dans l’app.")
                }
                
                Section {
                    LabeledContent("Dernière copie", value: lastBackupDate())
                }
            }
            .navigationTitle("Sauvegarde")
            .alert("Remplacer toutes vos données ?", isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }), presenting: pendingImport) { url in
                Button("Remplacer", role: .destructive) { importFromFile(url: url) }
                Button("Annuler", role: .cancel) { }
            } message: { url in
                Text("Le contenu actuel de l’app sera remplacé par « \(url.lastPathComponent) ». C’est définitif.")
            }
            .fileImporter(
                isPresented: $showingImportPicker,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    // Laisser le sélecteur se fermer, sinon l'alerte n'apparaît pas
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { pendingImport = urls.first }
                case .failure:
                    importMessage = "Erreur : le fichier n’a pas pu être ouvert"
                }
            }
        }
    }
    
    private func exportData() {
        guard let data = dataManager.exportToJSON() else {
            exportMessage = "Erreur : la copie n’a pas pu être créée"
            return
        }
        share(data, named: "VapeAssistant_Copie_\(dateString()).json") {
            UserDefaults.standard.set(Date(), forKey: "lastBackupDate")
            exportMessage = "Copie enregistrée"
        }
    }
    
    private func exportCSV() {
        share(Data(dataManager.exportToCSV().utf8), named: "VapeAssistant_Tableau_\(dateString()).csv") {
            exportMessage = "Tableau exporté"
        }
    }
    
    /// `onSuccess` n'est appelé que si la personne va au bout du partage.
    private func share(_ data: Data, named name: String, onSuccess: @escaping () -> Void) {
        exportMessage = ""
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: fileURL)
        } catch {
            exportMessage = "Erreur : \(error.localizedDescription)"
            return
        }
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let root = scene.windows.first?.rootViewController else { return }
        let sheet = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, completed, _, _ in
            if completed { onSuccess() }
        }
        root.present(sheet, animated: true)
    }
    
    private func importFromFile(url: URL) {
        // Faux pour un fichier déjà accessible (dossier de l'app) : la lecture ci-dessous tranche
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        
        do {
            let data = try Data(contentsOf: url)
            
            // Vérifier que le fichier n'est pas vide
            guard !data.isEmpty else {
                importMessage = "Erreur : le fichier est vide"
                return
            }
            
            // Vérifier que c'est du JSON valide
            guard let _ = try? JSONSerialization.jsonObject(with: data) else {
                importMessage = "Erreur : ce fichier n’est pas une copie Vape Assistant"
                return
            }
            
            if dataManager.importFromJSON(data) {
                importMessage = "Données restaurées"
            } else {
                importMessage = "Erreur : ce fichier n’est pas une copie Vape Assistant"
            }
        } catch {
            importMessage = "Erreur : \(error.localizedDescription)"
        }
    }
    
    // DateFormatter en singleton pour éviter les recréations
    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return formatter
    }()
    
    private static let backupDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.locale = Locale(identifier: "fr_FR")
        return formatter
    }()
    
    private func dateString() -> String {
        Self.timestampFormatter.string(from: Date())
    }
    
    private func lastBackupDate() -> String {
        guard let date = UserDefaults.standard.object(forKey: "lastBackupDate") as? Date else { return "Jamais" }
        return Self.backupDateFormatter.string(from: date)
    }
}

#Preview {
    ExportImportView()
        .environmentObject(DataManager.shared)
}

