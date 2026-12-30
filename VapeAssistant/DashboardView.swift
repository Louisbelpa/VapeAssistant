import SwiftUI

// MARK: - Accueil

struct DashboardView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var currentDate = Date()
    @State private var referenceDay = Date()
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var pendingLevel: Double?
    @State private var showingRefillDialog = false
    @State private var showingLiquidPicker = false
    @State private var showingFirstLiquid = false
    @State private var panelHeight: CGFloat = 0
    
    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "EEEE d MMMM"
        return formatter
    }()
    
    private var isViewingToday: Bool {
        Calendar.current.isDateInToday(currentDate)
    }
    
    private var dayTitle: String {
        let text = Self.dayFormatter.string(from: currentDate)
        return text.prefix(1).uppercased() + text.dropFirst()
    }
    
    private var capacity: Double { max(dataManager.settings.tankCapacity, 0.1) }
    private var savedLevel: Double { dataManager.tankState.isEmpty ? 0 : dataManager.tankState.currentAmount }
    private var level: Double { pendingLevel ?? savedLevel }
    
    /// Positif si du liquide a été vapoté, négatif si on en ajoute.
    private var pendingUse: Double { savedLevel - level }
    private var hasPendingChange: Bool { abs(pendingUse) >= 0.05 }
    
    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let topInset = proxy.safeAreaInsets.top
                let screen = proxy.size.height + topInset
                // Le tank laisse sa place au panneau : rien ne doit finir sous la barre d'onglets
                let heroHeight = max(320, min(screen * 0.52, screen - panelHeight))
                
                ScrollView {
                    VStack(spacing: 0) {
                        TankHero(
                            level: level,
                            capacity: capacity,
                            liquidName: liquidName,
                            color: liquidColor,
                            topInset: topInset,
                            height: heroHeight,
                            onChange: { pendingLevel = $0 }
                        ) {
                            dayHeader
                        }
                        .spotlightTag("dashboard_drag_level")
                        
                        panel
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { panelHeight = $0 }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .ignoresSafeArea(edges: .top)
                .background(Theme.surface.ignoresSafeArea())
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationTitle("Accueil")
        }
        .confirmationDialog(
            "Il reste \(savedLevel.formattedVolume()) dans le tank",
            isPresented: $showingRefillDialog,
            titleVisibility: .visible
        ) {
            Button("Fini : enregistrer \(savedLevel.formattedVolume()) et remplir") { refill(recordRemaining: true) }
            Button("Compléter sans rien enregistrer") { refill(recordRemaining: false) }
            Button("Annuler", role: .cancel) { }
        } message: {
            Text("Avez-vous vapoté ce reste ?")
        }
        .sheet(isPresented: $showingFirstLiquid, onDismiss: fillWithFirstLiquid) {
            LiquidFormView().environmentObject(dataManager)
        }
        .sheet(isPresented: $showingLiquidPicker) {
            LiquidPickerSheet()
                .environmentObject(dataManager)
        }
        .onAppear(perform: handleRefillRequest)
        .onChange(of: dataManager.refillRequested) { handleRefillRequest() }
        .onChange(of: dataManager.tankState.currentAmount) { pendingLevel = nil }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            followNewDayIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
            followNewDayIfNeeded()
        }
        .coachMarks(ScreenCoachMarks.dashboard)
    }
    
    // MARK: Date
    
    private var dayHeader: some View {
        HStack {
            dayButton("chevron.left", label: "Jour précédent") { shiftDay(by: -1) }
            Spacer()
            Text(dayTitle)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            dayButton("chevron.right", label: "Jour suivant") { shiftDay(by: 1) }
                .disabled(isViewingToday)
                .opacity(isViewingToday ? 0.3 : 1)
        }
        .foregroundStyle(Theme.ink)
    }
    
    private func dayButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
    
    /// Après l'ajout du tout premier liquide, il remplit le tank vide (ou nomme ce qui s'y trouve).
    private func fillWithFirstLiquid() {
        guard let liquid = dataManager.liquids.first, dataManager.currentLiquid == nil else { return }
        if savedLevel > 0 {
            dataManager.setTankLiquid(liquid)
        } else {
            dataManager.refillTank(with: liquid, recordRemaining: false)
        }
    }
    
    private func shiftDay(by value: Int) {
        guard let date = Calendar.current.date(byAdding: .day, value: value, to: currentDate) else { return }
        currentDate = min(date, Date())
    }
    
    /// À minuit, ou au retour dans l'app, suit le jour courant si on le regardait.
    private func followNewDayIfNeeded() {
        let calendar = Calendar.current
        guard !calendar.isDateInToday(referenceDay) else { return }
        if calendar.isDate(currentDate, inSameDayAs: referenceDay) {
            currentDate = Date()
        }
        referenceDay = Date()
    }
    
    // MARK: Liquide
    
    private var liquidName: String {
        if let liquid = dataManager.currentLiquid {
            return [liquid.name, liquid.strengthText ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
        }
        return dataManager.tankState.currentLiquidName ?? "Liquide non précisé"
    }
    
    private var liquidColor: Color {
        guard let liquid = dataManager.currentLiquid else { return Theme.unknownLiquid }
        return LiquidColorHelper.tankColor(from: liquid.colorName)
    }
    
    // MARK: Panneau
    
    private var panel: some View {
        VStack(spacing: 0) {
            actions
                .padding(.top, 16)
                .spotlightTag("dashboard_refill")
            
            todaySection
                .padding(.top, 16)
                .padding(.bottom, 12)
                .spotlightTag("dashboard_tap_stats")
            
            weekRow
            
            NavigationLink {
                CoilChangeDateEditView()
                    .environmentObject(dataManager)
            } label: {
                FactRow(title: "Résistance", value: resistanceText, valueColor: resistanceIsDue ? Theme.warning : Theme.ink, showsChevron: true)
            }
            .buttonStyle(.plain)
            
            if let lowStockText {
                NavigationLink {
                    LowStockView()
                        .environmentObject(dataManager)
                } label: {
                    FactRow(title: "Stock bas", value: lowStockText, valueColor: Theme.warning, showsChevron: true)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity)
        .background(Theme.surface)
    }
    
    /// Côte à côte, ou empilés en très grands caractères.
    private var actionLayout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
    }
    
    @ViewBuilder
    private var actions: some View {
        if hasPendingChange {
            actionLayout {
                Button(pendingUse > 0
                       ? "Enregistrer \(pendingUse.formattedVolume())"
                       : "Ajouter \((-pendingUse).formattedVolume())", action: savePendingLevel)
                    .buttonStyle(PrimaryButtonStyle())
                Button("Annuler") {
                    withAnimation(.snappy) { pendingLevel = nil }
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        } else {
            actionLayout {
                if dataManager.liquids.isEmpty {
                    Button("Ajouter mon liquide") { showingFirstLiquid = true }
                        .buttonStyle(PrimaryButtonStyle())
                }
                Button("Remplir") {
                    if savedLevel > 0 {
                        showingRefillDialog = true
                    } else {
                        refill(recordRemaining: false)
                    }
                }
                .buttonStyle(FillButtonStyle(isPrimary: !dataManager.liquids.isEmpty))
                .fixedSize(horizontal: dataManager.liquids.isEmpty && !typeSize.isAccessibilitySize, vertical: false)
                if !dataManager.liquids.isEmpty {
                    Button { showingLiquidPicker = true } label: {
                        Text("Changer de liquide")
                            .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : nil)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
                }
            }
        }
    }
    
    private var todaySection: some View {
        let amount = dataManager.consumptionForDate(currentDate)
        let goal = dataManager.dailyGoal(on: currentDate) ?? 0
        let isOver = goal > 0 && amount > goal
        
        return NavigationLink {
            GoalsView()
                .environmentObject(dataManager)
        } label: {
            VStack(spacing: 8) {
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                layout {
                    Text(isViewingToday ? "Aujourd’hui" : "Ce jour-là")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(amount.formattedVolume())
                        .fontWeight(.bold)
                        .foregroundStyle(isOver ? Theme.warning : Theme.ink)
                    + Text(goal > 0 ? " sur \(goal.formattedVolume())" : "")
                        .foregroundStyle(Theme.muted)
                }
                .font(.callout)
                
                if goal > 0 {
                    GeometryReader { geometry in
                        Capsule()
                            .fill(Theme.line)
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .fill(isOver ? Theme.barOver : Theme.ink)
                                    .frame(width: geometry.size.width * min(1, amount / goal))
                            }
                    }
                    .frame(height: 8)
                    .accessibilityHidden(true)
                }
                
                if isOver {
                    Text("\((amount - goal).formattedVolume()) au-dessus de l’objectif")
                        .font(.footnote)
                        .foregroundStyle(Theme.warning)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .foregroundStyle(Theme.ink)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Ouvre les objectifs")
    }
    
    private var weekRow: some View {
        let amount = dataManager.currentWeekConsumption()
        let goal = dataManager.weeklyGoal() ?? 0
        return NavigationLink {
            GoalHistoryView(initialDays: 7)
                .environmentObject(dataManager)
        } label: {
            FactRow(
                title: "Cette semaine",
                value: goal > 0 ? "\(amount.formattedVolume()) sur \(goal.formattedNumber())" : amount.formattedVolume(),
                valueColor: goal > 0 && amount > goal ? Theme.warning : Theme.ink,
                showsChevron: true
            )
        }
        .buttonStyle(.plain)
    }
    
    private var resistanceIsDue: Bool {
        dataManager.estimatedDaysUntilResistanceChange() == 0
    }
    
    private var resistanceText: String {
        guard let age = dataManager.daysSinceLastResistanceChange(),
              let left = dataManager.estimatedDaysUntilResistanceChange() else { return "À renseigner" }
        let ageText = "\(age) jour\(age > 1 ? "s" : "")"
        return left == 0 ? "\(ageText), à changer" : "\(ageText), encore \(left)"
    }
    
    private var lowStockText: String? {
        let low = dataManager.checkLowStock()
        var parts: [String] = []
        if !low.liquids.isEmpty { parts.append("\(low.liquids.count) liquide\(low.liquids.count > 1 ? "s" : "")") }
        if !low.resistances.isEmpty { parts.append("résistances") }
        if !low.cottons.isEmpty { parts.append("cotons") }
        guard !parts.isEmpty else { return nil }
        let text = parts.joined(separator: ", ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
    
    // MARK: Actions
    
    private func savePendingLevel() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.snappy) {
            if pendingUse > 0 {
                // Un tank à zéro est vidé complètement, sans reste d'arrondi
                dataManager.emptyTank(amount: level < 0.05 ? nil : pendingUse)
            } else {
                dataManager.addToTank(amount: -pendingUse)
            }
            pendingLevel = nil
        }
    }
    
    private func refill(recordRemaining: Bool) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.snappy(duration: 0.6)) {
            pendingLevel = nil
            dataManager.refillTank(recordRemaining: recordRemaining)
        }
    }
    
    private func handleRefillRequest() {
        guard dataManager.refillRequested else { return }
        dataManager.refillRequested = false
        showingRefillDialog = true
    }
}

// MARK: - Le tank

struct TankHero<Header: View>: View {
    let level: Double
    let capacity: Double
    let liquidName: String
    let color: Color
    let topInset: CGFloat
    let height: CGFloat
    let onChange: (Double) -> Void
    @ViewBuilder let header: () -> Header
    
    @State private var dragStart: Double?
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 72
    
    private var fullY: CGFloat { topInset + 72 }
    
    private func yPosition(of amount: Double) -> CGFloat {
        height - CGFloat(min(max(amount / capacity, 0), 1)) * (height - fullY)
    }
    
    private var surfaceY: CGFloat { yPosition(of: level) }
    private var numberFitsInLiquid: Bool { height - surfaceY > min(numberSize, 92) + 78 }
    
    /// Au plus une dizaine de graduations, quelle que soit la capacité.
    private var graduations: [Double] {
        let step: Double = capacity <= 2 ? 0.5 : (capacity <= 6 ? 1 : 2)
        return Array(stride(from: step, to: capacity - 0.01, by: step))
    }
    
    var body: some View {
        ZStack(alignment: .topLeading) {
            Theme.ground
            
            if level > 0 {
                LiquidFill(color: color)
                    .frame(height: max(height - surfaceY, 1))
                    .offset(y: surfaceY)
            }
            
            ForEach(graduations, id: \.self) { mark in
                let y = yPosition(of: mark)
                HStack(spacing: 8) {
                    Rectangle().frame(width: 14, height: 2)
                    Text(mark.formattedNumber()).font(.footnote.weight(.semibold))
                }
                .foregroundStyle(y > surfaceY + 10 ? Color.white : Theme.muted)
                .frame(height: 16)
                .offset(y: y - 8)
            }
            .accessibilityHidden(true)
            
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(level.formattedNumber())
                        .font(.system(size: min(numberSize, 92), weight: .bold))
                        .contentTransition(.numericText(value: level))
                    Text("ml sur \(capacity.formattedNumber())")
                        .font(.title3.weight(.semibold))
                }
                Text(level > 0 ? liquidName : "Tank vide")
                    .font(.callout.weight(.medium))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(numberFitsInLiquid ? Color.white : Theme.ink)
            .padding(.leading, 56)
            .padding(.trailing, numberFitsInLiquid ? 20 : 92) // au-dessus du liquide, la poignée est à la même hauteur
            .frame(height: numberFitsInLiquid ? height - surfaceY : surfaceY - 18, alignment: numberFitsInLiquid ? .topLeading : .bottomLeading)
            .offset(y: numberFitsInLiquid ? surfaceY + 14 : 0)
            .accessibilityHidden(true)
            
            header()
                .padding(.horizontal, 12)
                .padding(.top, topInset + 4)
            
            handle
        }
        .frame(height: height)
        .clipped()
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
    
    private var handle: some View {
        Image(systemName: "chevron.up.chevron.down")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Color(hex: 0x1B2226))
            .frame(width: 44, height: 44)
            .background(.white, in: Circle())
            .shadow(color: .black.opacity(0.22), radius: 5, y: 2)
            .padding(14)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let start = dragStart ?? level
                        dragStart = start
                        let delta = Double(-value.translation.height / (height - fullY)) * capacity
                        update(to: start + delta)
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .sensoryFeedback(.selection, trigger: dragStart == nil ? -1 : level)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 6)
            .offset(y: min(surfaceY, height - 26) - 36)
            .accessibilityElement()
            .accessibilityLabel("Niveau du tank, \(liquidName)")
            .accessibilityValue("\(level.formattedVolume()) sur \(capacity.formattedVolume())")
            .accessibilityHint("Ajustez au niveau restant, puis enregistrez")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: update(to: level + 0.1)
                case .decrement: update(to: level - 0.1)
                @unknown default: break
                }
            }
    }
    
    private func update(to value: Double) {
        let rounded = (value * 10).rounded() / 10
        let clamped = min(max(rounded, 0), capacity)
        if clamped != level { onChange(clamped) }
    }
}

/// « Remplir » passe au second plan tant qu'aucun liquide n'est ajouté.
private struct FillButtonStyle: ButtonStyle {
    let isPrimary: Bool
    
    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if isPrimary {
            PrimaryButtonStyle().makeBody(configuration: configuration)
        } else {
            SecondaryButtonStyle().makeBody(configuration: configuration)
        }
    }
}

// MARK: - Choix du liquide

struct LiquidPickerSheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Liquid?
    @State private var showingForm = false
    
    private var remaining: String { dataManager.tankState.currentAmount.formattedVolume() }
    
    /// Celui du tank, puis les favoris, puis les derniers vapotés. Les épuisés ferment la liste.
    private var sortedLiquids: [Liquid] {
        let lastUse = Dictionary(dataManager.liquidConsumptions.map { ($0.liquidId, $0.date) }, uniquingKeysWith: max)
        let currentId = dataManager.tankState.currentLiquidId
        return dataManager.liquids.sorted { a, b in
            if (a.id == currentId) != (b.id == currentId) { return a.id == currentId }
            if (a.volume < 1) != (b.volume < 1) { return b.volume < 1 }
            if a.isFavorite != b.isFavorite { return a.isFavorite }
            let useA = lastUse[a.id] ?? .distantPast, useB = lastUse[b.id] ?? .distantPast
            if useA != useB { return useA > useB }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }
    
    var body: some View {
        NavigationStack {
            ThemedList {
                Section {
                    ForEach(sortedLiquids) { liquid in
                        Button { choose(liquid) } label: {
                            LiquidRow(liquid: liquid, note: note(for: liquid))
                        }
                        .buttonStyle(.plain)
                    }
                    Button { showingForm = true } label: {
                        Label("Ajouter un liquide", systemImage: "plus")
                            .font(.body.weight(.medium))
                            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                    }
                    .foregroundStyle(Theme.accent)
                }
            }
            .sheet(isPresented: $showingForm) {
                LiquidFormView().environmentObject(dataManager)
            }
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle("Quel liquide ?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
            }
            .alert(
                "Il reste \(remaining) dans le tank",
                isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } }),
                presenting: chosen
            ) { liquid in
                Button("Fini : enregistrer \(remaining) et remplir") {
                    dataManager.refillTank(with: liquid, recordRemaining: true)
                    dismiss()
                }
                Button("Remplir sans rien enregistrer") {
                    dataManager.refillTank(with: liquid, recordRemaining: false)
                    dismiss()
                }
                Button("Corriger seulement le liquide") {
                    dataManager.setTankLiquid(liquid)
                    dismiss()
                }
                Button("Annuler", role: .cancel) { }
            }
        }
    }
    
    private func note(for liquid: Liquid) -> String {
        liquid.id == dataManager.tankState.currentLiquidId && !dataManager.tankState.isEmpty ? "Dans le tank" : liquid.stockText
    }
    
    private func choose(_ liquid: Liquid) {
        if dataManager.tankState.isEmpty {
            dataManager.refillTank(with: liquid, recordRemaining: false)
            dismiss()
        } else if liquid.id == dataManager.tankState.currentLiquidId {
            dismiss()
        } else {
            chosen = liquid
        }
    }
}

/// Une ligne de liquide : le dosage en évidence, car deux fioles du même goût ne se distinguent que par lui.
struct LiquidRow: View {
    let liquid: Liquid
    let note: String
    
    private var subtitle: String {
        [liquid.brand, note].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    
    var body: some View {
        HStack(spacing: 14) {
            VialShape()
                .fill(liquid.iconColor)
                .frame(width: 12, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(liquid.name).font(.headline)
                    if liquid.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption)
                            .accessibilityLabel("Favori")
                    }
                }
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 1) {
                Text(liquid.nicotineStrength.map { "\($0.formattedNumber()) mg" } ?? "Dosage ?")
                    .font(liquid.nicotineStrength == nil ? .subheadline : .title3.weight(.bold))
                    .foregroundStyle(liquid.nicotineStrength == nil ? Theme.muted : Theme.ink)
                if liquid.isNicotineSalt {
                    Text("sel")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                }
            }
            .fixedSize()
        }
        .foregroundStyle(Theme.ink)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    DashboardView()
        .environmentObject(DataManager.shared)
        .environmentObject(TutorialManager.shared)
}
