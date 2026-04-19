import SwiftUI

struct PredictionsView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var refreshDate = Date()
    
    // DateFormatter en singleton pour éviter les recréations
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.locale = Locale(identifier: "fr_FR")
        return formatter
    }()
    
    private func formatDate(_ date: Date) -> String {
        Self.dateFormatter.string(from: date)
    }
    
    // Mise en cache des calculs pour éviter les recalculs à chaque render
    private var resistanceDays: Int? {
        _ = refreshDate
        return dataManager.estimatedDaysUntilResistanceChange()
    }
    
    private var liquidDays: Int? {
        _ = refreshDate
        return dataManager.estimatedDaysUntilLiquidRunsOut()
    }
    
    private var cottonDays: Int? {
        _ = refreshDate
        return dataManager.estimatedDaysUntilCottonRunsOut()
    }
    
    private var resistanceStockDays: Int? {
        _ = refreshDate
        return dataManager.estimatedDaysUntilResistanceRunsOut()
    }
    
    private var nextPurchaseDate: Date? {
        _ = refreshDate
        return dataManager.estimatedNextPurchaseDate()
    }
    
    private var dailyAvg: Double {
        _ = refreshDate
        return dataManager.averageDailyConsumption(days: 30)
    }
    
    private var totalStock: Double {
        _ = refreshDate
        return dataManager.liquids.reduce(0) { $0 + $1.totalVolumeMl }
    }
    
    private var resistancesNeeded: Int? {
        // Calculer combien de résistances sont nécessaires basé sur l'autonomie du stock de liquides
        // en fonction de l'intervalle de changement configuré
        let interval = dataManager.settings.resistanceChangeInterval
        guard interval > 0 else { return nil }
        
        // Utiliser l'autonomie estimée du stock de liquides
        let dailyAvg = self.dailyAvg
        guard dailyAvg > 0 else { return nil }
        
        let totalStock = self.totalStock
        let daysToCover = Int(totalStock / dailyAvg)
        
        // Si on a moins de jours que l'intervalle, on a besoin d'au moins 1 résistance
        guard daysToCover > 0 else { return nil }
        
        // Nombre de changements nécessaires pour couvrir la période d'autonomie
        let numberOfChanges = Int(ceil(Double(daysToCover) / Double(interval)))
        
        return numberOfChanges
    }
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let days = resistanceDays {
                        PredictionCard(
                            icon: "bolt.fill",
                            title: "Prochain changement de résistance",
                            value: "\(days) jour\(days > 1 ? "s" : "")",
                            subtitle: nextPurchaseDate.map { formatDate($0) } ?? "",
                            color: .orange
                        )
                    } else {
                        Text("Aucune résistance enregistrée")
                            .foregroundColor(.secondary)
                    }
                    
                    if let days = liquidDays {
                        PredictionCard(
                            icon: "drop.fill",
                            title: "Liquides épuisés dans",
                            value: "\(days) jour\(days > 1 ? "s" : "")",
                            subtitle: "Basé sur votre consommation moyenne",
                            color: .blue
                        )
                    } else {
                        Text("Données insuffisantes pour estimation")
                            .foregroundColor(.secondary)
                    }
                    
                    if let days = cottonDays {
                        PredictionCard(
                            icon: "square.grid.2x2.fill",
                            title: "Cotons épuisés dans",
                            value: "\(days) jour\(days > 1 ? "s" : "")",
                            subtitle: "Basé sur 2 cotons/jour",
                            color: .gray
                        )
                    } else {
                        if dataManager.totalCotons() == 0 {
                            Text("Aucun coton en stock")
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    if let days = resistanceStockDays {
                        PredictionCard(
                            icon: "bolt.fill",
                            title: "Résistances épuisées dans",
                            value: "\(days) jour\(days > 1 ? "s" : "")",
                            subtitle: "Basé sur votre intervalle de changement",
                            color: .orange
                        )
                    } else {
                        if dataManager.totalResistancesInStock() == 0 {
                            Text("Aucune résistance en stock")
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Text("Prédictions")
                }
                
                Section {
                    LabeledContent("Liquides", value: "\(dataManager.totalLiquidsInStock())")
                    LabeledContent("Résistances", value: "\(dataManager.totalResistancesInStock())")
                    
                    if dailyAvg > 0 {
                        LabeledContent("Consommation (30j)", value: dataManager.totalConsumption(days: 30).formattedVolume())
                        LabeledContent("Moyenne/jour", value: "\(dailyAvg.formattedVolume())/jour")
                        LabeledContent("Stock total", value: totalStock.formattedVolume())
                        LabeledContent("Autonomie estimée", value: "\(Int(totalStock / dailyAvg)) jours")
                    }
                    
                    if let needed = resistancesNeeded {
                        LabeledContent("Résistances nécessaires", value: "\(needed)")
                    }
                    
                    if let lastChange = dataManager.lastResistanceChange() {
                        LabeledContent("Dernier changement", value: lastChange.date, format: .dateTime)
                        if let days = dataManager.daysSinceLastResistanceChange() {
                            LabeledContent("Âge résistance", value: "\(days) jour\(days > 1 ? "s" : "")")
                        }
                    }
                } header: {
                    Text("Statistiques")
                }
            }
            .navigationTitle("Prédictions")
            .onAppear {
                refreshDate = Date()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                let calendar = Calendar.current
                let now = Date()
                if !calendar.isDate(refreshDate, inSameDayAs: now) {
                    refreshDate = now
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("QuickActionPerformed"))) { _ in
                refreshDate = Date()
            }
            .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
                let calendar = Calendar.current
                let now = Date()
                if !calendar.isDate(refreshDate, inSameDayAs: now) {
                    refreshDate = now
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                // Mise à jour immédiate quand le jour change (à minuit)
                refreshDate = Date()
            }
        }
    }
}

struct PredictionCard: View {
    let icon: String
    let title: String
    let value: String
    let subtitle: String
    let color: Color
    
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
                .frame(width: 40)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                
                Text(value)
                    .font(.title2)
                    .fontWeight(.bold)
                
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
        }
        .padding(.vertical, 8)
    }
}

#Preview {
    PredictionsView()
        .environmentObject(DataManager.shared)
}

