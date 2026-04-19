import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var searchText = ""
    @State private var selectedFilter: FilterType = .all
    @State private var startDate = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
    @State private var endDate = Date()
    @State private var refreshDate = Date()
    @State private var showingAddManualConsumption = false
    @Environment(\.editMode) private var editMode
    
    enum FilterType: String, CaseIterable {
        case all = "Tout"
        case last7Days = "7j"
        case last30Days = "30j"
        case custom = "Perso"
    }
    
    var dateRange: (start: Date, end: Date) {
        switch selectedFilter {
        case .all:
            return (Date.distantPast, Date())
        case .last7Days:
            let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
            return (cutoff, Date())
        case .last30Days:
            let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
            return (cutoff, Date())
        case .custom:
            return (startDate, endDate)
        }
    }
    
    var filteredConsumptions: [LiquidConsumption] {
        _ = refreshDate // Forcer le rafraîchissement
        var filtered = dataManager.liquidConsumptions
        let range = dateRange
        
        // Filtre par texte
        if !searchText.isEmpty {
            filtered = filtered.filter { $0.liquidName.localizedCaseInsensitiveContains(searchText) }
        }
        
        // Filtre par période
        filtered = filtered.filter { $0.date >= range.start && $0.date <= range.end }
        
        return filtered.sorted { $0.date > $1.date }
    }
    
    var filteredResistanceChanges: [ResistanceChange] {
        _ = refreshDate // Forcer le rafraîchissement
        let range = dateRange
        return dataManager.resistanceChanges
            .filter { $0.date >= range.start && $0.date <= range.end }
            .sorted { $0.date > $1.date }
    }
    
    var allHistoryItems: [HistoryItem] {
        // Les deux listes sont déjà triées par date décroissante, on peut les fusionner efficacement
        var items: [HistoryItem] = []
        items.reserveCapacity(filteredConsumptions.count + filteredResistanceChanges.count)
        
        // Ajouter les consommations (déjà triées)
        items.append(contentsOf: filteredConsumptions.map { .consumption($0) })
        
        // Ajouter les changements de résistances (déjà triés)
        items.append(contentsOf: filteredResistanceChanges.map { .resistanceChange($0) })
        
        // Trier par date décroissante (merge plus efficace que sort complet si les deux listes sont déjà triées)
        return items.sorted { $0.date > $1.date }
    }
    
    var totalVials10ml: Int {
        // Utiliser filteredConsumptions au lieu de refaire un filtre
        let totalMl = filteredConsumptions.reduce(0) { $0 + $1.amount }
        // Compter uniquement les fioles complètes de 10ml (arrondir vers le bas)
        return Int(totalMl / 10.0)
    }
    
    var totalResistancesChanged: Int {
        filteredResistanceChanges.count
    }
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Période", selection: $selectedFilter) {
                        ForEach(FilterType.allCases, id: \.self) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .pickerStyle(.segmented)
                    
                    if selectedFilter == .custom {
                        DatePicker("Début", selection: $startDate, displayedComponents: .date)
                            .environment(\.locale, Locale(identifier: "fr_FR"))
                        DatePicker("Fin", selection: $endDate, displayedComponents: .date)
                            .environment(\.locale, Locale(identifier: "fr_FR"))
                    }
                }
                
                // Statistiques
                Section {
                    HStack {
                        HStack(spacing: 12) {
                            // Icône pour les fioles
                            ZStack {
                                Circle()
                                    .fill(Color.blue.opacity(0.15))
                                    .frame(width: 45, height: 45)
                                
                                Image(systemName: "drop.fill")
                                    .foregroundColor(.blue)
                                    .font(.system(size: 20))
                                    .frame(width: 45, height: 45)
                                    .contentShape(Rectangle())
                                    .clipped()
                            }
                            .frame(width: 45, height: 45)
                            .clipShape(Circle())
                            
                            VStack(alignment: .center, spacing: 4) {
                                Text("Fioles 10ml consommées")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                Text("\(totalVials10ml)")
                                    .font(.title2)
                                    .fontWeight(.semibold)
                            }
                        }
                        
                        Spacer()
                        
                        HStack(spacing: 12) {
                            VStack(alignment: .center, spacing: 4) {
                                Text("Résistances changées")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                Text("\(totalResistancesChanged)")
                                    .font(.title2)
                                    .fontWeight(.semibold)
                            }
                            
                            // Icône pour les résistances
                            ZStack {
                                Circle()
                                    .fill(Color.orange.opacity(0.15))
                                    .frame(width: 45, height: 45)
                                
                                Image(systemName: "bolt.fill")
                                    .foregroundColor(.orange)
                                    .font(.system(size: 20))
                                    .frame(width: 45, height: 45)
                                    .contentShape(Rectangle())
                                    .clipped()
                            }
                            .frame(width: 45, height: 45)
                            .clipShape(Circle())
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Résumé")
                }
                
                Section {
                    if allHistoryItems.isEmpty {
                        ContentUnavailableView {
                            Label("Aucun historique", systemImage: "chart.bar")
                        } description: {
                            Text("Aucun élément trouvé pour cette période")
                        }
                    } else {
                        ForEach(allHistoryItems) { item in
                            HistoryRow(item: item)
                        }
                        .onDelete { indexSet in
                            let itemsToDelete = indexSet.map { allHistoryItems[$0] }
                            for item in itemsToDelete {
                                switch item {
                                case .consumption(let consumption):
                                    dataManager.deleteLiquidConsumption(consumption)
                                case .resistanceChange(let change):
                                    dataManager.resistanceChanges.removeAll { $0.id == change.id }
                                    dataManager.saveDataIfNeeded()
                                }
                            }
                        }
                    }
                } header: {
                    Text("Historique (\(allHistoryItems.count))")
                }
            }
            .searchable(text: $searchText, prompt: "Rechercher")
            .environment(\.locale, Locale(identifier: "fr_FR"))
            .navigationTitle("Historique")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showingAddManualConsumption = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        withAnimation {
                            if editMode?.wrappedValue == .active {
                                editMode?.wrappedValue = .inactive
                            } else {
                                editMode?.wrappedValue = .active
                            }
                        }
                    } label: {
                        Text(editMode?.wrappedValue == .active ? "Terminer" : "Modifier")
                    }
                }
            }
            .sheet(isPresented: $showingAddManualConsumption) {
                AddManualConsumptionView()
                    .environmentObject(dataManager)
            }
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

enum HistoryItem: Identifiable {
    case consumption(LiquidConsumption)
    case resistanceChange(ResistanceChange)
    
    var id: UUID {
        switch self {
        case .consumption(let consumption):
            return consumption.id
        case .resistanceChange(let change):
            return change.id
        }
    }
    
    var date: Date {
        switch self {
        case .consumption(let consumption):
            return consumption.date
        case .resistanceChange(let change):
            return change.date
        }
    }
}

struct HistoryRow: View {
    let item: HistoryItem
    
    // DateFormatter statique pour les dates en français
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
    
    var body: some View {
        switch item {
        case .consumption(let consumption):
            HStack(spacing: 15) {
                // Même style que StockItemRow pour les liquides
                ZStack {
                    Circle()
                        .fill(Color.blue.opacity(0.15))
                        .frame(width: 45, height: 45)
                    
            Image(systemName: "drop.fill")
                .foregroundColor(.blue)
                        .font(.system(size: 20))
                        .frame(width: 45, height: 45)
                        .contentShape(Rectangle())
                        .clipped()
                }
                .frame(width: 45, height: 45)
                .clipShape(Circle())
            
            VStack(alignment: .leading, spacing: 4) {
                Text(consumption.liquidName)
                    .font(.body)
                    .fontWeight(.medium)
                
                    Text(Self.dateFormatter.string(from: consumption.date))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
                Text(consumption.amount.formattedVolume())
                .font(.body)
                .fontWeight(.semibold)
                .foregroundColor(.blue)
        }
        .padding(.vertical, 4)
            
        case .resistanceChange(let change):
            HStack(spacing: 15) {
                // Même style que StockItemRow pour les résistances
                ZStack {
                    Circle()
                        .fill(Color.orange.opacity(0.15))
                        .frame(width: 45, height: 45)
                    
                    Image(systemName: "bolt.fill")
                        .foregroundColor(.orange)
                        .font(.system(size: 20))
                        .frame(width: 45, height: 45)
                        .contentShape(Rectangle())
                        .clipped()
                }
                .frame(width: 45, height: 45)
                .clipShape(Circle())
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(change.resistanceModel)
                        .font(.body)
                        .fontWeight(.medium)
                    
                    Text(Self.dateFormatter.string(from: change.date))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 2) {
                    Text(String(format: "%.1fΩ", change.ohms))
                        .font(.body)
                        .fontWeight(.semibold)
                        .foregroundColor(.orange)
                    
                    if let mlConsumed = change.mlConsumed {
                        Text(mlConsumed.formattedVolume())
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }
}

struct AddManualConsumptionView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    
    @State private var selectedDate = Date()
    @State private var numberOfTanksText = "1"
    @FocusState private var isFocused: Bool
    
    private var tankCapacity: Double {
        dataManager.settings.tankCapacity
    }
    
    private var totalAmount: Double {
        guard let numberOfTanks = Int(numberOfTanksText), numberOfTanks > 0 else {
            return 0
        }
        return Double(numberOfTanks) * tankCapacity
    }
    
    private var isValid: Bool {
        guard let numberOfTanks = Int(numberOfTanksText) else {
            return false
        }
        return numberOfTanks > 0
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Date", selection: $selectedDate, displayedComponents: [.date, .hourAndMinute])
                        .environment(\.locale, Locale(identifier: "fr_FR"))
                } header: {
                    Text("Date de consommation")
                } footer: {
                    Text("Sélectionnez la date et l'heure de la consommation")
                }
                
                Section {
                    HStack {
                        Text("Nombre de tanks")
                            .font(.system(size: 16))
                        Spacer()
                        TextField("1", text: $numberOfTanksText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .focused($isFocused)
                            .frame(width: 80)
                    }
                    
                    if isValid {
                        HStack {
                            Text("Quantité totale")
                                .font(.system(size: 16))
                            Spacer()
                            Text(totalAmount.formattedVolume())
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Text("Consommation")
                } footer: {
                    Text("Capacité du tank: \(tankCapacity.formattedVolume())")
                }
            }
            .navigationTitle("Ajouter une consommation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        guard let numberOfTanks = Int(numberOfTanksText), numberOfTanks > 0 else {
                            return
                        }
                        
                        // Vibration haptique
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        
                        // Ajouter la consommation manuelle
                        dataManager.addManualConsumption(
                            date: selectedDate,
                            numberOfTanks: numberOfTanks
                        )
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
            .onAppear {
                isFocused = true
            }
        }
    }
}

#Preview {
    HistoryView()
        .environmentObject(DataManager.shared)
}

