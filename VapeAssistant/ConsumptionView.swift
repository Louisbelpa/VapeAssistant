import SwiftUI

struct ConsumptionView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var selectedPeriod = 30
    @State private var refreshDate = Date()
    
    // Calculer la date de coupure une seule fois
    private var cutoffDate: Date {
        Calendar.current.date(byAdding: .day, value: -selectedPeriod, to: Date()) ?? Date()
    }
    
    // Consommations filtrées par période
    var filteredConsumptions: [LiquidConsumption] {
        _ = refreshDate // Forcer le rafraîchissement
        return dataManager.liquidConsumptions
            .filter { $0.date >= cutoffDate }
            .sorted { $0.date > $1.date }
    }
    
    // Changements de résistances filtrés par période
    var filteredResistanceChanges: [ResistanceChange] {
        _ = refreshDate // Forcer le rafraîchissement
        return dataManager.resistanceChanges
            .filter { $0.date >= cutoffDate }
            .sorted { $0.date > $1.date }
    }
    
    // Nombre de fioles 10ml consommées
    var totalVials10ml: Int {
        let totalMl = filteredConsumptions.reduce(0) { $0 + $1.amount }
        return Int(totalMl / 10.0)
    }
    
    // Nombre de résistances changées
    var totalResistancesChanged: Int {
        filteredResistanceChanges.count
    }
    
    // 5 dernières consommations (liquides et résistances)
    var last5Consumptions: [HistoryItem] {
        var items: [HistoryItem] = []
        items.append(contentsOf: filteredConsumptions.prefix(5).map { .consumption($0) })
        items.append(contentsOf: filteredResistanceChanges.prefix(5).map { .resistanceChange($0) })
        return items.sorted { $0.date > $1.date }.prefix(5).map { $0 }
    }
    
    // Compter les jours uniques avec des consommations
    var daysWithData: Int {
        let calendar = Calendar.current
        let uniqueDays = Set(filteredConsumptions.map { calendar.startOfDay(for: $0.date) })
        return uniqueDays.count
    }
    
    // Vérifier si on a assez de données pour la période sélectionnée
    var hasEnoughData: Bool {
        if selectedPeriod == 7 {
            return true // Toujours afficher pour 7 jours
        }
        // Pour 30j et 90j, vérifier qu'on a au moins 50% des jours avec des données
        return daysWithData >= (selectedPeriod / 2)
    }
    
    var body: some View {
        NavigationStack {
            List {
                // Sélecteur de période
                Section {
                    Picker("Période", selection: $selectedPeriod) {
                        Text("7 jours").tag(7)
                        Text("30 jours").tag(30)
                        Text("90 jours").tag(90)
                    }
                    .pickerStyle(.segmented)
                    .padding(.vertical, 4)
                } header: {
                    Text("Période")
                }
                
                if !hasEnoughData && (selectedPeriod == 30 || selectedPeriod == 90) {
                    Section {
                        ContentUnavailableView {
                            Label("Données insuffisantes", systemImage: "chart.bar.doc.horizontal")
                        } description: {
                            Text("Il manque des données pour analyser cette période. Revenez lorsque vous aurez plus de consommations enregistrées.")
                        }
                    }
                } else {
                    // Statistiques
                    Section {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Consommation totale")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                                Text(dataManager.totalConsumption(days: selectedPeriod).formattedVolume())
                                    .font(.system(size: 22, weight: .semibold))
                            }
                            Spacer()
                            Image(systemName: "chart.bar.fill")
                                .font(.system(size: 28))
                                .foregroundColor(.blue)
                        }
                        .padding(.vertical, 6)
                        
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Moyenne quotidienne")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                                Text("\(dataManager.averageDailyConsumption(days: selectedPeriod).formattedVolume())/jour")
                                    .font(.system(size: 22, weight: .semibold))
                            }
                            Spacer()
                            Image(systemName: "calendar")
                                .font(.system(size: 28))
                                .foregroundColor(.green)
                        }
                        .padding(.vertical, 6)
                        
                        // Fioles consommées
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Fioles 10ml consommées")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                                Text("\(totalVials10ml)")
                                    .font(.system(size: 22, weight: .semibold))
                            }
                            Spacer()
                            Image(systemName: "drop.fill")
                                .font(.system(size: 28))
                                .foregroundColor(.blue)
                        }
                        .padding(.vertical, 6)
                        
                        // Résistances changées
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Résistances changées")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                                Text("\(totalResistancesChanged)")
                                    .font(.system(size: 22, weight: .semibold))
                            }
                            Spacer()
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 28))
                                .foregroundColor(.orange)
                        }
                        .padding(.vertical, 6)
                    } header: {
                        Text("Statistiques")
                    }
                    
                    // 5 dernières consommations
                    if !last5Consumptions.isEmpty {
                        Section {
                            ForEach(last5Consumptions) { item in
                                HistoryRow(item: item)
                            }
                        } header: {
                            Text("Dernières consommations")
                        }
                    }
                }
                
                // Historique complet
                Section {
                    NavigationLink {
                        HistoryView()
                            .environmentObject(dataManager)
                    } label: {
                        Label("Voir tout l'historique", systemImage: "clock.fill")
                    }
                } header: {
                    Text("Historique")
                }
            }
            .navigationTitle("Consommation")
            .onAppear {
                refreshDate = Date()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("SetConsumptionPeriod"))) { notification in
                if let period = notification.object as? Int {
                    selectedPeriod = period
                }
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

struct FillTankSheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    
    @State private var amountText = ""
    @FocusState private var isFocused: Bool
    
    var tankCapacity: Double {
        dataManager.settings.tankCapacity
    }
    
    var currentAmount: Double {
        dataManager.tankState.currentAmount
    }
    
    var maxAmount: Double {
        tankCapacity - currentAmount
    }
    
    var isValid: Bool {
        // Vérifier que le texte n'est pas vide après suppression des espaces
        let trimmed = amountText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return false
        }
        
        // Parser la valeur
        guard let amount = trimmed.toDouble(), amount > 0 else {
        return false
        }
        
        // Accepter si la valeur est dans la plage valide (avec une petite tolérance pour les erreurs de précision)
        if !dataManager.tankState.isEmpty {
            // Tank non vide : on peut ajouter jusqu'à maxAmount
            return amount <= maxAmount + 0.01 // Tolérance de 0.01 ml pour les erreurs de précision
        } else {
            // Tank vide : on peut remplir jusqu'à la capacité maximale
            return amount <= tankCapacity + 0.01 // Tolérance de 0.01 ml pour les erreurs de précision
        }
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if !dataManager.tankState.isEmpty {
                        LabeledContent("Quantité actuelle", value: currentAmount.formattedVolume())
                        LabeledContent("Capacité max", value: tankCapacity.formattedVolume())
                        LabeledContent("Espace disponible", value: maxAmount.formattedVolume())
                    } else {
                        LabeledContent("Capacité du tank", value: tankCapacity.formattedVolume())
                    }
                } header: {
                    Text("Informations")
                }
                
                Section {
                    TextField("Quantité (ml)", text: $amountText)
                        .keyboardType(.decimalPad)
                        .focused($isFocused)
                    
                    // Boutons rapides
                    if !dataManager.tankState.isEmpty {
                        HStack(spacing: 8) {
                            Button("+0.5 ml") {
                                if let current = amountText.toDouble() {
                                    amountText = String(format: "%.1f", min(current + 0.5, maxAmount))
                                } else {
                                    amountText = "0.5"
                                }
                            }
                            .buttonStyle(.bordered)
                            
                            Button("+1 ml") {
                                if let current = amountText.toDouble() {
                                    amountText = String(format: "%.1f", min(current + 1, maxAmount))
                                } else {
                                    amountText = "1"
                                }
                            }
                            .buttonStyle(.bordered)
                            
                            Button("Remplir") {
                                amountText = String(format: "%.1f", maxAmount)
                            }
                            .buttonStyle(.bordered)
                        }
                    } else {
                        HStack(spacing: 8) {
                            Button("0.5 ml") {
                                amountText = "0.5"
                            }
                            .buttonStyle(.bordered)
                            
                            Button("1 ml") {
                                amountText = "1"
                            }
                            .buttonStyle(.bordered)
                            
                            Button("Plein") {
                                amountText = String(format: "%.1f", tankCapacity)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                } header: {
                    Text("Quantité à ajouter")
                } footer: {
                    if !dataManager.tankState.isEmpty {
                        Text("Vous pouvez ajouter jusqu'à \(maxAmount.formattedVolume())")
                    } else {
                        Text("Capacité maximale: \(tankCapacity.formattedVolume())")
                    }
                }
            }
            .navigationTitle("Remplir le tank")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        let trimmed = amountText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty, let amount = trimmed.toDouble(), amount > 0 else {
                            return
                        }
                        
                        // Vibration haptique
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        
                        // Ajouter la quantité au tank
                        dataManager.addToTank(amount: amount)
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

struct EmptyTankSheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    
    @State private var amountText = ""
    @FocusState private var isFocused: Bool
    
    var currentAmount: Double {
        dataManager.tankState.currentAmount
    }
    
    var isValid: Bool {
        // Vérifier que le texte n'est pas vide après suppression des espaces
        let trimmed = amountText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return false
        }
        
        // Parser la valeur
        guard let amount = trimmed.toDouble(), amount > 0 else {
        return false
        }
        
        // Accepter si la valeur est dans la plage valide (avec une petite tolérance pour les erreurs de précision)
        return amount <= currentAmount + 0.01 // Tolérance de 0.01 ml pour les erreurs de précision
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Quantité actuelle", value: String(format: "%.1f ml", currentAmount))
                } header: {
                    Text("Informations")
                }
                
                Section {
                    TextField("Quantité (ml)", text: $amountText)
                        .keyboardType(.decimalPad)
                        .focused($isFocused)
                    
                    // Boutons rapides
                    HStack(spacing: 8) {
                        Button("0.5 ml") {
                            amountText = "0.5"
                        }
                        .buttonStyle(.bordered)
                        
                        Button("1 ml") {
                            amountText = "1"
                        }
                        .buttonStyle(.bordered)
                        
                        Button("Vider tout") {
                            amountText = String(format: "%.1f", currentAmount)
                        }
                        .buttonStyle(.bordered)
                    }
                } header: {
                    Text("Quantité à vider")
                } footer: {
                    Text("Vous pouvez vider jusqu'à \(currentAmount.formattedVolume())")
                }
            }
            .navigationTitle("Vider le tank")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Vider") {
                        let trimmed = amountText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty, let amount = trimmed.toDouble(), amount > 0 else {
                            return
                        }
                        
                        // Vibration haptique
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        
                        // Limiter à la quantité actuelle (correction automatique si dépassement)
                        let amountToEmpty = min(amount, currentAmount)
                        dataManager.emptyTank(amount: amountToEmpty)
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

struct CoilChangeDateEditView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    @State private var changeDate: Date = Date()
    
    // Calculer les ml consommés depuis le changement de résistance actuel
    var mlConsumed: Double {
        guard let lastChange = dataManager.lastResistanceChange() else { return 0 }
        
        // Toujours calculer depuis la date du dernier changement jusqu'à maintenant
        // car mlConsumed stocké représente la consommation de la résistance précédente
        // Utiliser la même logique que useResistance pour la cohérence
        let startDate = lastChange.date
        let endDate = Date()
        
        return dataManager.liquidConsumptions
            .filter { $0.date >= startDate && $0.date <= endDate }
            .reduce(0) { $0 + $1.amount }
    }
    
    var body: some View {
        Form {
            if dataManager.lastResistanceChange() != nil {
                Section {
                    DatePicker("Date de changement", selection: $changeDate, displayedComponents: [.date, .hourAndMinute])
                        .datePickerStyle(.compact)
                    
                    if let days = Calendar.current.dateComponents([.day], from: changeDate, to: Date()).day {
                        LabeledContent("Âge", value: "\(days) jour\(days > 1 ? "s" : "")")
                    }
                    
                    LabeledContent("Liquides consommés", value: mlConsumed.formattedVolume())
                } header: {
                    Text("Résistance actuelle")
                } footer: {
                    Text("Modifiez la date du dernier changement de résistance")
                }
            } else {
                ContentUnavailableView {
                    Label("Aucun changement enregistré", systemImage: "bolt.fill")
                } description: {
                    Text("Enregistrez un changement de résistance pour voir ces informations")
                }
            }
        }
        .environment(\.locale, Locale(identifier: "fr_FR"))
        .navigationTitle("Modifier le changement")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Annuler") {
                    dismiss()
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Enregistrer") {
                    if let lastChange = dataManager.lastResistanceChange() {
                        dataManager.updateResistanceChangeDate(resistanceChangeId: lastChange.id, newDate: changeDate)
                    }
                    dismiss()
                }
                .disabled(dataManager.lastResistanceChange() == nil)
            }
        }
        .onAppear {
            if let lastChange = dataManager.lastResistanceChange() {
                changeDate = lastChange.date
            }
        }
    }
}

#Preview {
    ConsumptionView()
        .environmentObject(DataManager.shared)
}

