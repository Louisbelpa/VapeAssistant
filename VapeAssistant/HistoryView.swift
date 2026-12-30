import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var searchText = ""
    @State private var selectedFilter: FilterType = .all
    @State private var startDate = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
    @State private var endDate = Date()
    @State private var refreshDate = Date()
    @State private var showingAddManualConsumption = false
    @State private var editingConsumption: LiquidConsumption?
    @Environment(\.editMode) private var editMode
    
    enum FilterType: String, CaseIterable {
        case all = "Tout"
        case last7Days = "7 jours"
        case last30Days = "30 jours"
        case custom = "Dates"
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
        Group {
            ThemedList {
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
                                    .fill(Theme.accent.opacity(0.15))
                                    .frame(width: 45, height: 45)
                                
                                Image(systemName: "drop.fill")
                                    .foregroundColor(Theme.accent)
                                    .font(.title3)
                                    .frame(width: 45, height: 45)
                                    .contentShape(Rectangle())
                                    .clipped()
                            }
                            .frame(width: 45, height: 45)
                            .clipShape(Circle())
                            
                            VStack(alignment: .center, spacing: 4) {
                                Text("Fioles de 10 ml vidées")
                                    .font(.subheadline)
                                    .foregroundColor(Theme.muted)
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
                                    .foregroundColor(Theme.muted)
                                Text("\(totalResistancesChanged)")
                                    .font(.title2)
                                    .fontWeight(.semibold)
                            }
                            
                            // Icône pour les résistances
                            ZStack {
                                Circle()
                                    .fill(Theme.accent.opacity(0.15))
                                    .frame(width: 45, height: 45)
                                
                                Image(systemName: "bolt.fill")
                                    .foregroundColor(Theme.accent)
                                    .font(.title3)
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
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    guard editMode?.wrappedValue != .active else { return }
                                    if case .consumption(let consumption) = item {
                                        editingConsumption = consumption
                                    }
                                }
                                .spotlightTag(item.id == allHistoryItems.first?.id ? "history_tap_edit" : "")
                                .spotlightTag(item.id == allHistoryItems.first?.id ? "history_swipe_delete" : "")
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
                        .spotlightTag("history_search")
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
                        Image(systemName: "plus")
                            .accessibilityLabel("Ajouter une entrée")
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
            .sheet(item: $editingConsumption) { consumption in
                EditConsumptionEntryView(consumption: consumption)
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
        .coachMarks(ScreenCoachMarks.history)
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
    @EnvironmentObject var dataManager: DataManager
    
    private func detail(of consumption: LiquidConsumption) -> String {
        let date = Self.dateFormatter.string(from: consumption.date)
        guard let strength = dataManager.nicotineStrength(of: consumption) else { return date }
        return "\(strength.formattedNumber()) mg, \(date)"
    }
    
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
                        .fill(Theme.accent.opacity(0.15))
                        .frame(width: 45, height: 45)
                    
            Image(systemName: "drop.fill")
                .foregroundColor(Theme.accent)
                        .font(.title3)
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
                
                    Text(detail(of: consumption))
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }
            
            Spacer()
            
                Text(consumption.amount.formattedVolume())
                .font(.body)
                .fontWeight(.semibold)
                .foregroundColor(Theme.accent)
        }
        .padding(.vertical, 4)
            
        case .resistanceChange(let change):
            HStack(spacing: 15) {
                // Même style que StockItemRow pour les résistances
                ZStack {
                    Circle()
                        .fill(Theme.accent.opacity(0.15))
                        .frame(width: 45, height: 45)
                    
                    Image(systemName: "bolt.fill")
                        .foregroundColor(Theme.accent)
                        .font(.title3)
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
                        .foregroundColor(Theme.muted)
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 2) {
                    Text(change.ohms > 0 ? "\(change.ohms.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "fr_FR")))) Ω" : "Changée")
                        .font(.body)
                        .fontWeight(.semibold)
                        .foregroundColor(Theme.accent)
                    
                    if let mlConsumed = change.mlConsumed {
                        Text(mlConsumed.formattedVolume())
                            .font(.caption)
                            .foregroundColor(Theme.muted)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }
}

/// Choix d'un liquide du stock, avec son dosage.
struct LiquidMenuPicker: View {
    /// Texte du choix vide, ou nil s'il n'y en a pas.
    let emptyTitle: String?
    @Binding var selection: UUID?
    @EnvironmentObject var dataManager: DataManager
    
    var body: some View {
        Picker("Liquide", selection: $selection) {
            if let emptyTitle {
                Text(emptyTitle).tag(UUID?.none)
            }
            ForEach(dataManager.liquids) { liquid in
                Text([liquid.name, liquid.strengthText ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
                    .tag(UUID?.some(liquid.id))
            }
        }
    }
}

/// Ajout d'une consommation oubliée.
struct AddManualConsumptionView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    
    @State private var selectedDate = Date()
    @State private var amount: Double?
    @State private var liquidId: UUID?
    @State private var isReady = false
    
    private var capacity: Double { dataManager.settings.tankCapacity }
    private var isValid: Bool { (amount ?? 0) >= 0.05 }
    
    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    LiquidMenuPicker(emptyTitle: "Non précisé", selection: $liquidId)
                    DatePicker("Date", selection: $selectedDate, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                        .environment(\.locale, Locale(identifier: "fr_FR"))
                }
                
                Section {
                    if isReady {
                        ChoiceRow(options: [capacity / 2, capacity, capacity * 2], unit: "ml", value: $amount)
                    }
                } header: {
                    Text("Quantité (ml)")
                } footer: {
                    Text("Un demi-tank, un tank ou deux tanks de \(capacity.formattedVolume()).")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Consommation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        guard let amount, isValid else { return }
                        dataManager.addManualConsumption(
                            date: selectedDate,
                            amount: amount,
                            liquid: dataManager.liquids.first { $0.id == liquidId }
                        )
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
            .onAppear {
                guard !isReady else { return }
                liquidId = dataManager.currentLiquid?.id
                amount = capacity
                isReady = true
            }
        }
    }
}

struct EditConsumptionEntryView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss

    let consumption: LiquidConsumption

    @State private var selectedDate: Date
    @State private var amountText: String
    @State private var liquidId: UUID?

    init(consumption: LiquidConsumption) {
        self.consumption = consumption
        _selectedDate = State(initialValue: consumption.date)
        _amountText = State(initialValue: String(format: "%.1f", locale: Locale(identifier: "fr_FR"), consumption.amount))
    }
    
    /// Le liquide noté n'est plus en stock, ou ne l'a jamais été.
    private var isUnknownLiquid: Bool {
        !dataManager.liquids.contains { $0.id == consumption.liquidId }
    }

    private var isValid: Bool {
        guard let amount = amountText.toDouble() else { return false }
        return amount > 0
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    LiquidMenuPicker(emptyTitle: isUnknownLiquid ? consumption.liquidName : nil, selection: $liquidId)
                    DatePicker("Date", selection: $selectedDate, displayedComponents: [.date, .hourAndMinute])
                        .environment(\.locale, Locale(identifier: "fr_FR"))
                    LabeledContent("Quantité") {
                        HStack(spacing: 6) {
                            TextField("0", text: $amountText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                            Text("ml")
                        }
                    }
                }
            }
            .navigationTitle("Modifier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        guard let amount = amountText.toDouble() else { return }
                        dataManager.updateLiquidConsumption(
                            id: consumption.id,
                            newDate: selectedDate,
                            newAmount: amount,
                            liquid: dataManager.liquids.first { $0.id == liquidId }
                        )
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
            .onAppear {
                if liquidId == nil && !isUnknownLiquid { liquidId = consumption.liquidId }
            }
        }
    }
}

#Preview {
    HistoryView()
        .environmentObject(DataManager.shared)
}

