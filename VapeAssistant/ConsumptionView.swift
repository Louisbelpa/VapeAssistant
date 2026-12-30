import SwiftUI
import Charts

// MARK: - Suivi

struct ConsumptionView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var selectedPeriod = 7
    @State private var hasChosenPeriod = false
    @State private var selectedDate: Date?
    @State private var today = Date()
    
    private struct Day: Identifiable {
        let date: Date
        let amount: Double
        let goal: Double?
        var id: Date { date }
    }
    
    private static let shortDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "EEEE d MMMM"
        return formatter
    }()
    
    /// Un total par jour calendaire, du plus ancien à aujourd'hui.
    private var days: [Day] {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: today)
        let totals = Dictionary(grouping: dataManager.liquidConsumptions) { calendar.startOfDay(for: $0.date) }
            .mapValues { $0.reduce(0) { $0 + $1.amount } }
        return (0..<selectedPeriod).reversed().compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: start).map { Day(date: $0, amount: totals[$0] ?? 0, goal: dataManager.dailyGoal(on: $0)) }
        }
    }
    
    private var goal: Double? { dataManager.dailyGoal(on: today) }
    
    /// Nicotine contenue dans le liquide vapoté, et nombre d'entrées dont le dosage est inconnu.
    private var nicotine: (milligrams: Double, unknownEntries: Int) {
        let entries = dataManager.liquidConsumptions.filter { $0.date >= periodStart && $0.date <= Date() }
        return entries.reduce((0, 0)) { result, entry in
            guard let strength = dataManager.nicotineStrength(of: entry) else { return (result.0, result.1 + 1) }
            return (result.0 + strength * entry.amount, result.1)
        }
    }
    
    private var periodStart: Date {
        Calendar.current.date(byAdding: .day, value: -(selectedPeriod - 1), to: Calendar.current.startOfDay(for: today)) ?? today
    }
    
    /// Jours écoulés depuis la première entrée, dans la limite de la période : un début de suivi ne dilue pas la moyenne.
    private var trackedDays: Int {
        let calendar = Calendar.current
        guard let first = dataManager.liquidConsumptions.map(\.date).min() else { return selectedPeriod }
        let elapsed = calendar.dateComponents([.day], from: calendar.startOfDay(for: first), to: calendar.startOfDay(for: today)).day ?? 0
        return min(max(elapsed + 1, 1), selectedPeriod)
    }
    
    private var resistanceChangeCount: Int {
        dataManager.resistanceChanges.filter { $0.date >= periodStart }.count
    }
    
    private var recentItems: [HistoryItem] {
        let consumptions = dataManager.liquidConsumptions.sorted { $0.date > $1.date }.prefix(5).map { HistoryItem.consumption($0) }
        let changes = dataManager.resistanceChanges.sorted { $0.date > $1.date }.prefix(5).map { HistoryItem.resistanceChange($0) }
        return Array((consumptions + changes).sorted { $0.date > $1.date }.prefix(5))
    }
    
    var body: some View {
        let days = days
        let recorded = days.filter { $0.amount > 0 }.count
        let required = selectedPeriod / 2
        
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Picker("Période", selection: $selectedPeriod) {
                        Text("7 jours").tag(7)
                        Text("30 jours").tag(30)
                        Text("90 jours").tag(90)
                    }
                    .pickerStyle(.segmented)
                    .padding(.top, 8)
                    
                    if dataManager.liquidConsumptions.isEmpty {
                        nothingYet
                    } else if selectedPeriod == 7 || recorded >= required {
                        headline(days)
                            .padding(.top, 20)
                        chart(days)
                            .padding(.top, 14)
                        if goal != nil {
                            legend(days)
                                .padding(.top, 10)
                        }
                        facts(days)
                            .padding(.top, 18)
                    } else {
                        missingData(recorded: recorded, required: required)
                    }
                    
                    links
                    recent
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .background(Theme.surface.ignoresSafeArea())
            .navigationTitle("Suivi")
        }
        .onChange(of: selectedPeriod) { selectedDate = nil }
        .onAppear {
            today = Date()
            if !hasChosenPeriod {
                // 30 jours dès que la vue a assez de matière, sinon 7
                hasChosenPeriod = true
                selectedPeriod = 30
                if self.days.filter({ $0.amount > 0 }).count < 15 { selectedPeriod = 7 }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            today = Date()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
            today = Date()
        }
    }
    
    private func total(_ days: [Day]) -> Double {
        days.reduce(0) { $0 + $1.amount }
    }
    
    private func selectedDay(in days: [Day]) -> Day? {
        guard let selectedDate else { return nil }
        return days.first { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }
    }
    
    private func isOver(_ day: Day) -> Bool {
        day.goal.map { day.amount > $0 + 0.001 } ?? false
    }
    
    private func headline(_ days: [Day]) -> some View {
        let selected = selectedDay(in: days)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text((selected?.amount ?? total(days) / Double(trackedDays)).formattedNumber())
                    .font(.largeTitle.weight(.bold))
                    .scaleEffect(1.25, anchor: .bottomLeading)
                    .padding(.trailing, 12)
                Text(selected == nil ? "ml par jour" : "ml")
                    .font(.headline)
            }
            .foregroundStyle(Theme.ink)
            Text(selected.map { Self.shortDate.string(from: $0.date).capitalizedFirst } ?? "Moyenne sur \(trackedDays) jour\(trackedDays > 1 ? "s" : "")")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        }
        .accessibilityElement(children: .combine)
    }
    
    private func chart(_ days: [Day]) -> some View {
        let selected = selectedDay(in: days)
        return Chart {
            ForEach(days) { day in
                BarMark(
                    x: .value("Jour", day.date, unit: .day),
                    y: .value("Consommation", day.amount),
                    width: selectedPeriod == 7 ? .fixed(24) : .automatic
                )
                .foregroundStyle(isOver(day) ? Theme.barOver : Theme.bar)
                .opacity(selected == nil || selected?.id == day.id ? 1 : 0.45)
                .cornerRadius(selectedPeriod == 90 ? 1 : 4)
                .accessibilityLabel(Self.shortDate.string(from: day.date))
                .accessibilityValue(day.amount.formattedVolume())
            }
            if dataManager.settings.reductionPlan != nil {
                ForEach(days.filter { $0.goal != nil }) { day in
                    LineMark(x: .value("Jour", day.date, unit: .day), y: .value("Objectif", day.goal ?? 0))
                        .interpolationMethod(.stepCenter)
                        .foregroundStyle(Theme.ink)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                }
                if let last = days.last, let goal = last.goal {
                    PointMark(x: .value("Jour", last.date, unit: .day), y: .value("Objectif", goal))
                        .symbolSize(20)
                        .foregroundStyle(Theme.ink)
                        .annotation(position: .top, alignment: .trailing, spacing: 6) { goalLabel(goal) }
                }
            } else if let goal {
                RuleMark(y: .value("Objectif", goal))
                    .foregroundStyle(Theme.muted)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .annotation(position: .top, alignment: .trailing, spacing: 3) { goalLabel(goal) }
            }
        }
        .chartXSelection(value: $selectedDate)
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: selectedPeriod == 7 ? 1 : (selectedPeriod == 30 ? 7 : 21))) { _ in
                AxisValueLabel(
                    format: selectedPeriod == 7
                        ? .dateTime.weekday(.abbreviated).locale(Locale(identifier: "fr_FR"))
                        : .dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR")),
                    centered: selectedPeriod == 7
                )
                .foregroundStyle(Theme.muted)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel().foregroundStyle(Theme.muted)
            }
        }
        .frame(height: 210)
    }
    
    private func goalLabel(_ goal: Double) -> some View {
        Text("Objectif \(goal.formattedVolume())")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 4)
            .background(Theme.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 4))
    }
    
    private func legend(_ days: [Day]) -> some View {
        let over = days.filter(isOver).count
        let within = trackedDays - over // les jours d'avant le suivi ne comptent pas
        return HStack(spacing: 18) {
            legendItem(Theme.bar, "\(within) jour\(within > 1 ? "s" : "") dans l’objectif")
            legendItem(Theme.barOver, "\(over) au-dessus")
        }
        .font(.footnote)
        .foregroundStyle(Theme.ink)
    }
    
    private func legendItem(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 12, height: 12)
            Text(text)
        }
    }
    
    private func facts(_ days: [Day]) -> some View {
        let nicotine = nicotine
        return VStack(spacing: 0) {
            FactRow(title: "Total sur la période", value: total(days).formattedVolume())
            if nicotine.milligrams > 0 || nicotine.unknownEntries == 0 {
                FactRow(title: "Nicotine par jour", value: "\((nicotine.milligrams / Double(trackedDays)).formattedNumber()) mg")
                if nicotine.unknownEntries > 0 {
                    Text("Sans compter \(nicotine.unknownEntries) entrée\(nicotine.unknownEntries > 1 ? "s" : "") au dosage inconnu.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 10)
                }
            }
            FactRow(title: "Fioles de 10 ml", value: "\(Int(total(days) / 10))")
            FactRow(title: "Résistances changées", value: "\(resistanceChangeCount)")
        }
    }
    
    private var nothingYet: some View {
        VStack(spacing: 8) {
            Text("Votre graphique commencera ici")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.ink)
            Text("Dans Accueil, baissez le niveau du tank jusqu’à ce qu’il reste, puis enregistrez.")
                .font(.callout)
                .foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
        .padding(.horizontal, 24)
    }
    
    private func missingData(recorded: Int, required: Int) -> some View {
        let left = max(required - recorded, 1)
        return VStack(spacing: 8) {
            Text("\(recorded) jour\(recorded > 1 ? "s" : "") enregistré\(recorded > 1 ? "s" : "") sur \(selectedPeriod)")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.ink)
            Text("Cette vue s’ouvrira à partir de \(required) jours de suivi. Encore \(left) jour\(left > 1 ? "s" : "").")
                .font(.callout)
                .foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
        .padding(.horizontal, 24)
    }
    
    private var links: some View {
        VStack(spacing: 0) {
            NavigationLink {
                PredictionsView().environmentObject(dataManager)
            } label: {
                FactRow(
                    title: "Prévisions",
                    value: dataManager.estimatedDaysUntilLiquidRunsOut().map { "Liquide pour \($0) jour\($0 > 1 ? "s" : "")" } ?? "À venir",
                    showsChevron: true
                )
            }
            NavigationLink {
                GoalsView().environmentObject(dataManager)
            } label: {
                FactRow(title: "Objectifs", value: goal.map { "\($0.formattedVolume()) par jour" } ?? "À définir", showsChevron: true)
            }
        }
        .buttonStyle(.plain)
    }
    
    private var recent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Dernières entrées")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                NavigationLink("Historique") {
                    HistoryView().environmentObject(dataManager)
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
            }
            .padding(.top, 20)
            
            if recentItems.isEmpty {
                Text("Vos entrées apparaîtront ici dès le premier niveau enregistré.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            ForEach(recentItems) { item in
                HistoryRow(item: item)
                    .padding(.vertical, 6)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
            }
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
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
            ThemedForm {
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
                                    amountText = String(format: "%.1f", locale: Locale(identifier: "fr_FR"), min(current + 0.5, maxAmount))
                                } else {
                                    amountText = "0.5"
                                }
                            }
                            .buttonStyle(.bordered)
                            
                            Button("+1 ml") {
                                if let current = amountText.toDouble() {
                                    amountText = String(format: "%.1f", locale: Locale(identifier: "fr_FR"), min(current + 1, maxAmount))
                                } else {
                                    amountText = "1"
                                }
                            }
                            .buttonStyle(.bordered)
                            
                            Button("Remplir") {
                                amountText = String(format: "%.1f", locale: Locale(identifier: "fr_FR"), maxAmount)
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
                                amountText = String(format: "%.1f", locale: Locale(identifier: "fr_FR"), tankCapacity)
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
            ThemedForm {
                Section {
                    LabeledContent("Quantité actuelle", value: String(format: "%.1f ml", locale: Locale(identifier: "fr_FR"), currentAmount))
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
                            amountText = String(format: "%.1f", locale: Locale(identifier: "fr_FR"), currentAmount)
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
    @State private var showingChangeConfirmation = false
    
    // Calculer les ml consommés depuis le changement de résistance actuel
    var mlConsumed: Double {
        guard let lastChange = dataManager.lastResistanceChange() else { return 0 }
        
        // Toujours calculer depuis la date du dernier changement jusqu'à maintenant
        // car mlConsumed stocké représente la consommation de la résistance précédente
        // Même logique que recordResistanceChange
        let startDate = lastChange.date
        let endDate = Date()
        
        return dataManager.liquidConsumptions
            .filter { $0.date >= startDate && $0.date <= endDate }
            .reduce(0) { $0 + $1.amount }
    }
    
    private func describe(_ resistance: Resistance) -> String {
        guard resistance.ohms > 0 else { return resistance.displayName }
        return "\(resistance.displayName), \(ohms(resistance.ohms)) Ω"
    }
    
    private func ohms(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "fr_FR")))
    }
    
    private func record(_ resistance: Resistance?) {
        dataManager.recordResistanceChange(using: resistance)
        changeDate = dataManager.lastResistanceChange()?.date ?? Date()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    
    var body: some View {
        ThemedForm {
            Section {
                Button("J’ai changé la résistance") { showingChangeConfirmation = true }
                    .buttonStyle(PrimaryButtonStyle())
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            } footer: {
                Text("Imbibez le coton et laissez reposer quelques minutes avant de vapoter : une résistance sèche brûle dès la première bouffée.")
            }
            
            if let change = dataManager.lastResistanceChange() {
                Section {
                    if change.ohms > 0 || change.resistanceModel != "Résistance" {
                        LabeledContent("Modèle", value: change.ohms > 0 ? "\(change.resistanceModel), \(ohms(change.ohms)) Ω" : change.resistanceModel)
                    }
                    DatePicker("Posée le", selection: $changeDate, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                        .datePickerStyle(.compact)
                    
                    if let days = Calendar.current.dateComponents([.day], from: changeDate, to: Date()).day {
                        LabeledContent("Âge", value: "\(days) jour\(days > 1 ? "s" : "")")
                    }
                    
                    LabeledContent("Liquide passé dedans", value: mlConsumed.formattedVolume())
                    if let usual = dataManager.usualResistanceVolume {
                        LabeledContent("D’habitude, elle tient", value: usual.formattedVolume())
                    }
                } header: {
                    Text("Résistance actuelle")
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
        .confirmationDialog("Laquelle avez-vous posée ?", isPresented: $showingChangeConfirmation, titleVisibility: .visible) {
            ForEach(dataManager.resistances.filter { $0.quantity > 0 }) { resistance in
                Button("\(describe(resistance)) (\(resistance.quantity) en stock)") { record(resistance) }
            }
            Button("Une résistance hors stock") { record(nil) }
            Button("Annuler", role: .cancel) { }
        }
        .navigationTitle("Résistance")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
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

