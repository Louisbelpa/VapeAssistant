import SwiftUI
import UniformTypeIdentifiers

struct ExportImportView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var showingExportSheet = false
    @State private var showingImportPicker = false
    @State private var exportMessage = ""
    @State private var importMessage = ""
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        exportData()
                    } label: {
                        Label("Exporter en JSON", systemImage: "square.and.arrow.up")
                    }
                    
                    Button {
                        exportCSV()
                    } label: {
                        Label("Exporter en CSV", systemImage: "doc.text")
                    }
                    
                    if !exportMessage.isEmpty {
                        Text(exportMessage)
                            .font(.caption)
                            .foregroundColor(.green)
                    }
                } header: {
                    Text("Exportation")
                } footer: {
                    Text("Les données seront sauvegardées dans les fichiers de l'application")
                }
                
                Section {
                    Button {
                        showingImportPicker = true
                    } label: {
                        Label("Importer depuis JSON", systemImage: "square.and.arrow.down")
                    }
                    
                    if !importMessage.isEmpty {
                        Text(importMessage)
                            .font(.caption)
                            .foregroundColor(importMessage.contains("Erreur") ? .red : .green)
                    }
                } header: {
                    Text("Importation")
                } footer: {
                    Text("Remplace toutes les données actuelles par les données importées")
                }
                
                Section {
                    LabeledContent("Dernière sauvegarde", value: lastBackupDate())
                    LabeledContent("Taille des données", value: dataSize())
                } header: {
                    Text("Informations")
                }
            }
            .navigationTitle("Sauvegarde")
            .fileImporter(
                isPresented: $showingImportPicker,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first {
                        importFromFile(url: url)
                    }
                case .failure:
                    importMessage = "Erreur lors de l'import"
                }
            }
        }
    }
    
    private func exportData() {
        guard let jsonData = dataManager.exportToJSON() else {
            exportMessage = "Erreur lors de l'export"
            return
        }
        
        let tempDir = FileManager.default.temporaryDirectory
        let fileURL = tempDir.appendingPathComponent("VapeAssistant_Backup_\(dateString()).json")
        
        do {
            try jsonData.write(to: fileURL)
            UserDefaults.standard.set(Date(), forKey: "lastBackupDate")
            exportMessage = "Export réussi - Partagez le fichier"
            
            // Partage du fichier
            DispatchQueue.main.async {
                let activityVC = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
                
                if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                   let rootViewController = windowScene.windows.first?.rootViewController {
                    // Pour iPad
                    if let popover = activityVC.popoverPresentationController {
                        popover.sourceView = rootViewController.view
                        popover.sourceRect = CGRect(x: rootViewController.view.bounds.midX, y: rootViewController.view.bounds.midY, width: 0, height: 0)
                        popover.permittedArrowDirections = []
                    }
                    rootViewController.present(activityVC, animated: true)
                }
            }
        } catch {
            exportMessage = "Erreur: \(error.localizedDescription)"
        }
    }
    
    private func exportCSV() {
        let csv = dataManager.exportToCSV()
        let tempDir = FileManager.default.temporaryDirectory
        let fileURL = tempDir.appendingPathComponent("VapeAssistant_Export_\(dateString()).csv")
        
        do {
            try csv.write(to: fileURL, atomically: true, encoding: .utf8)
            exportMessage = "CSV exporté"
            
            // Partage du fichier
            DispatchQueue.main.async {
                let activityVC = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
                
                if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                   let rootViewController = windowScene.windows.first?.rootViewController {
                    // Pour iPad
                    if let popover = activityVC.popoverPresentationController {
                        popover.sourceView = rootViewController.view
                        popover.sourceRect = CGRect(x: rootViewController.view.bounds.midX, y: rootViewController.view.bounds.midY, width: 0, height: 0)
                        popover.permittedArrowDirections = []
                    }
                    rootViewController.present(activityVC, animated: true)
                }
            }
        } catch {
            exportMessage = "Erreur: \(error.localizedDescription)"
        }
    }
    
    private func importFromFile(url: URL) {
        guard url.startAccessingSecurityScopedResource() else {
            importMessage = "Erreur: accès au fichier refusé"
            return
        }
        
        defer { url.stopAccessingSecurityScopedResource() }
        
        do {
            let data = try Data(contentsOf: url)
            
            // Vérifier que le fichier n'est pas vide
            guard !data.isEmpty else {
                importMessage = "Erreur: le fichier est vide"
                return
            }
            
            // Vérifier que c'est du JSON valide
            guard let _ = try? JSONSerialization.jsonObject(with: data) else {
                importMessage = "Erreur: le fichier n'est pas un JSON valide"
                return
            }
            
            if dataManager.importFromJSON(data) {
                importMessage = "Import réussi"
            } else {
                importMessage = "Erreur: format de fichier invalide (structure de données incompatible)"
            }
        } catch {
            importMessage = "Erreur: \(error.localizedDescription)"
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
        // Vérifier la date de modification du fichier de données
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dataFileURL = documentsPath.appendingPathComponent("VapeAssistantData.json")
        
        if let attributes = try? FileManager.default.attributesOfItem(atPath: dataFileURL.path),
           let modificationDate = attributes[.modificationDate] as? Date {
            return Self.backupDateFormatter.string(from: modificationDate)
        }
        return "Jamais"
    }
    
    private func dataSize() -> String {
        let total = dataManager.liquids.count + dataManager.resistances.count + dataManager.liquidConsumptions.count
        return "\(total) éléments"
    }
}

#Preview {
    ExportImportView()
        .environmentObject(DataManager.shared)
}

