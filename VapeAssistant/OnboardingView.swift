import SwiftUI
import UserNotifications

// MARK: - Parcours

/// Premier lancement : le geste principal, le matériel, les liquides, les réserves, un objectif, les rappels.
struct OnboardingFlow: View {
    /// Relancé depuis Réglages : on commence au matériel, et rien de déjà réglé ne se perd.
    var isRedo = false
    let onFinish: () -> Void
    
    @EnvironmentObject var dataManager: DataManager
    @State private var step: Step = .welcome
    @State private var isGoingBack = false
    @State private var isReady = false
    
    // Matériel
    @State private var capacity: Double? = 2
    @State private var interval: Double? = 14
    @State private var lastCoilChange = Date()
    // Liquide
    @State private var liquidId: UUID?
    // Objectif
    @State private var goalMode: GoalMode = .follow
    @State private var limit = 3.0
    @State private var reductionStart = 4.0
    @State private var reductionTarget = 3.0
    @State private var reductionWeeks = 8
    
    enum Step: Int, CaseIterable {
        case welcome, practice, device, liquid, stock, goal, reminders
    }
    
    enum GoalMode: CaseIterable {
        case follow, limit, reduce
    }
    
    var body: some View {
        ZStack {
            Theme.ground.ignoresSafeArea()
            if isReady {
                page
                    .id(step)
                    .transition(.asymmetric(
                        insertion: .move(edge: isGoingBack ? .leading : .trailing).combined(with: .opacity),
                        removal: .move(edge: isGoingBack ? .trailing : .leading).combined(with: .opacity)
                    ))
            }
        }
        .tint(Theme.accent)
        .onAppear(perform: load)
    }
    
    @ViewBuilder
    private var page: some View {
        switch step {
        case .welcome:
            OnboardingWelcome { go(to: .practice) }
        case .practice:
            OnboardingPractice(back: { go(to: .welcome) }, next: { go(to: .device) })
        case .device:
            OnboardingDevice(
                capacity: $capacity,
                interval: $interval,
                lastChange: $lastCoilChange,
                asksLastChange: dataManager.lastResistanceChange() == nil,
                back: { isRedo ? onFinish() : go(to: .practice) },
                next: { go(to: .liquid) }
            )
        case .liquid:
            OnboardingLiquids(tankLiquidId: $liquidId, back: { go(to: .device) }, next: { go(to: .stock) })
        case .stock:
            OnboardingStock(back: { go(to: .liquid) }, next: { go(to: .goal) })
        case .goal:
            OnboardingGoal(
                mode: $goalMode,
                limit: $limit,
                start: $reductionStart,
                target: $reductionTarget,
                weeks: $reductionWeeks,
                back: { go(to: .stock) },
                next: { go(to: .reminders) }
            )
        case .reminders:
            OnboardingReminders(back: { go(to: .goal) }, finish: finish)
        }
    }
    
    private func go(to next: Step) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        isGoingBack = next.rawValue < step.rawValue
        withAnimation(.easeInOut(duration: 0.3)) { step = next }
    }
    
    /// Reprend les réglages de quelqu'un qui utilisait déjà l'app.
    private func load() {
        guard !isReady else { return }
        let settings = dataManager.settings
        let hasHistory = !dataManager.liquids.isEmpty || !dataManager.liquidConsumptions.isEmpty
        if hasHistory || isRedo {
            capacity = settings.tankCapacity
            interval = Double(settings.resistanceChangeInterval)
            liquidId = (dataManager.currentLiquid ?? dataManager.liquids.first)?.id
        }
        if let plan = settings.reductionPlan {
            goalMode = .reduce
            reductionStart = plan.startGoal
            reductionTarget = plan.targetGoal
            reductionWeeks = plan.weeks
        } else if let daily = settings.dailyConsumptionGoal {
            goalMode = .limit
            limit = daily
        }
        if isRedo {
            step = .device
        } else if !hasHistory {
            // Prévenir à la dernière pièce : au-delà, tout serait « bas » dès le premier jour
            dataManager.settings.lowStockThreshold = 1
        }
        isReady = true
    }
    
    private func finish(remindersEnabled: Bool) {
        if let capacity { dataManager.settings.tankCapacity = capacity }
        if let interval { dataManager.settings.resistanceChangeInterval = Int(interval) }
        if dataManager.lastResistanceChange() == nil {
            let coil = dataManager.resistances.first
            dataManager.resistanceChanges.append(ResistanceChange(
                date: lastCoilChange,
                resistanceId: coil?.id ?? UUID(),
                resistanceModel: coil?.displayName ?? "Résistance",
                ohms: coil?.ohms ?? 0
            ))
        }
        
        switch goalMode {
        case .follow:
            dataManager.settings.dailyConsumptionGoal = nil
            dataManager.settings.reductionPlan = nil
        case .limit:
            dataManager.settings.dailyConsumptionGoal = limit
            dataManager.settings.reductionPlan = nil
        case .reduce:
            let plan = ReductionPlan(
                startDate: Calendar.current.startOfDay(for: Date()),
                startGoal: reductionStart,
                targetGoal: reductionTarget,
                weeks: reductionWeeks
            )
            // Un plan déjà en cours, laissé tel quel, garde sa date de début
            if let current = dataManager.settings.reductionPlan,
               current.startGoal == plan.startGoal, current.targetGoal == plan.targetGoal, current.weeks == plan.weeks {
                break
            }
            dataManager.settings.reductionPlan = plan
        }
        
        // « Plus tard » ne coupe pas des rappels déjà actifs
        if remindersEnabled || !isRedo { dataManager.settings.lowStockAlertEnabled = remindersEnabled }
        dataManager.settings.hasCompletedOnboarding = true
        // L'essai du geste remplace les conseils de l'accueil
        ScreenCoachMarks.dashboard.forEach { TutorialManager.shared.markTooltipShown($0.id) }
        
        if let liquid = dataManager.liquids.first(where: { $0.id == liquidId }) {
            if dataManager.currentLiquid == nil {
                // Le tank était déjà plein quand les fioles ont été comptées
                dataManager.refillTank(with: liquid, recordRemaining: false, fromStock: false)
            } else if dataManager.currentLiquid?.id != liquid.id {
                dataManager.setTankLiquid(liquid)
            }
        }
        dataManager.saveData()
        dataManager.scheduleReminders()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onFinish()
    }
}

// MARK: - Mise en page commune

/// Retour et avancement en haut, boutons en bas.
private struct OnboardingPage<Content: View, Actions: View>: View {
    let step: OnboardingFlow.Step
    let back: () -> Void
    @ViewBuilder let content: () -> Content
    @ViewBuilder let actions: () -> Actions
    
    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader(step: step, back: back)
                .padding(.horizontal, 12)
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: 4) { actions() }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 12)
        }
        .background(Theme.ground.ignoresSafeArea())
    }
}

private struct OnboardingHeader: View {
    let step: OnboardingFlow.Step
    let back: () -> Void
    
    private var count: Int { OnboardingFlow.Step.allCases.count - 1 }
    
    var body: some View {
        HStack {
            Button(action: back) {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Retour")
            
            HStack(spacing: 6) {
                ForEach(1...count, id: \.self) { index in
                    Capsule()
                        .fill(index <= step.rawValue ? Theme.ink : Theme.muted.opacity(0.35))
                        .frame(height: 4)
                }
            }
            .frame(maxWidth: 180)
            .frame(maxWidth: .infinity)
            .accessibilityElement()
            .accessibilityLabel("Étape \(step.rawValue) sur \(count)")
            
            Color.clear.frame(width: 44, height: 44)
        }
        .foregroundStyle(Theme.ink)
    }
}

private struct OnboardingTitle: View {
    let title: String
    let text: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.title.weight(.bold))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.body)
                .foregroundStyle(Theme.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Titre posé en tête d'un formulaire.
private struct OnboardingTitleSection: View {
    let title: String
    let text: String
    
    var body: some View {
        // En en-tête : une ligne de liste serait rognée par les coins arrondis de sa carte
        Section { } header: {
            OnboardingTitle(title: title, text: text)
                .textCase(nil)
                .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
        }
    }
}

private struct OnboardingLaterButton: View {
    let title: String
    let action: () -> Void
    
    var body: some View {
        Button(title, action: action)
            .font(.body.weight(.medium))
            .foregroundStyle(Theme.accent)
            .frame(maxWidth: .infinity, minHeight: 44)
    }
}

// MARK: - 1. Bienvenue

private struct OnboardingWelcome: View {
    let next: () -> Void
    
    private let promises: [(title: String, text: String)] = [
        ("Notez en un geste", "ce que vous consommez."),
        ("Gardez un œil", "sur vos liquides et résistances."),
        ("Réduisez", "à votre rythme, si vous le souhaitez.")
    ]
    
    var body: some View {
        GeometryReader { proxy in
            let surface = proxy.size.height * 0.42
            
            ZStack(alignment: .top) {
                Theme.iconDark.ignoresSafeArea()
                LiquidFill(color: Theme.iconLiquid)
                    .padding(.top, surface)
                    .ignoresSafeArea()
                
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Reprenez\nle contrôle")
                            .font(.system(size: 46, weight: .bold))
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(.white)
                            .accessibilityAddTraits(.isHeader)
                        Text("Suivez et comprenez votre consommation de vape.")
                            .foregroundStyle(Color(hex: 0xC3D0D7))
                    }
                    .padding(.top, 28)
                    .frame(height: surface, alignment: .topLeading)
                    
                    Spacer(minLength: 24)
                    
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(promises.enumerated()), id: \.offset) { index, promise in
                            (Text(promise.title).fontWeight(.bold) + Text(" ") + Text(promise.text))
                                .padding(.vertical, 13)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .overlay(alignment: .top) {
                                    if index > 0 {
                                        Rectangle().fill(Theme.iconDark.opacity(0.28)).frame(height: 1)
                                    }
                                }
                        }
                    }
                    .foregroundStyle(Theme.iconDark)
                    
                    Spacer(minLength: 24)
                    
                    Button(action: next) {
                        Text("Commencer")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Theme.iconDark, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    
                    Text("Réservé aux adultes. Vos données restent sur cet iPhone.")
                        .font(.footnote)
                        .foregroundStyle(Theme.iconDark)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 12)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

// MARK: - 2. Le geste

private struct OnboardingPractice: View {
    let back: () -> Void
    let next: () -> Void
    @State private var level = 5.0
    
    private var used: Double { 5 - level }
    private var hasTried: Bool { used >= 0.05 }
    
    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                TankHero(
                    level: level,
                    capacity: 5,
                    liquidName: "Votre liquide",
                    color: LiquidColorHelper.tankColor(from: "indigo"),
                    topInset: proxy.safeAreaInsets.top,
                    height: (proxy.size.height + proxy.safeAreaInsets.top) * 0.55,
                    onChange: { level = $0 }
                ) {
                    OnboardingHeader(step: .practice, back: back)
                }
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        OnboardingTitle(
                            title: hasTried ? "\(used.formattedVolume()) vapoté\(used >= 2 ? "s" : "")" : "Baissez le niveau",
                            text: hasTried
                                ? "C’est tout. L’app calcule la différence et l’ajoute à votre journée."
                                : "L’écran est votre tank. Glissez la poignée ronde jusqu’au niveau qu’il vous reste."
                        )
                        .contentTransition(.numericText(value: used))
                    }
                    .padding(20)
                }
                .scrollBounceBehavior(.basedOnSize)
                
                Button(hasTried ? "Continuer" : "Passer l’essai", action: next)
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
            }
            .ignoresSafeArea(edges: .top)
        }
        .background(Theme.surface.ignoresSafeArea())
    }
}

// MARK: - 3. Matériel

private struct OnboardingDevice: View {
    @Binding var capacity: Double?
    @Binding var interval: Double?
    @Binding var lastChange: Date
    let asksLastChange: Bool
    let back: () -> Void
    let next: () -> Void
    
    private var isValid: Bool {
        guard let capacity, let interval else { return false }
        return (0.1...10).contains(capacity) && (1...30).contains(interval)
    }
    
    var body: some View {
        OnboardingPage(step: .device, back: back) {
            ThemedForm {
                OnboardingTitleSection(title: "Votre matériel", text: "Pour afficher le bon niveau et vous prévenir à temps.")
                
                Section {
                    ChoiceRow(options: [2, 3, 5], unit: "ml", value: $capacity)
                } header: {
                    Text("Contenance du tank (ml)")
                } footer: {
                    Text("Elle est indiquée sur le tank ou sa boîte. 10 ml au maximum.")
                }
                
                Section {
                    ChoiceRow(options: [7, 14, 21], unit: "jours", value: $interval)
                    if asksLastChange {
                        DatePicker("Dernier changement", selection: $lastChange, in: ...Date(), displayedComponents: .date)
                    }
                } header: {
                    Text("Changer la résistance tous les (jours)")
                }
            }
            .environment(\.locale, Locale(identifier: "fr_FR"))
            .scrollDismissesKeyboard(.interactively)
        } actions: {
            Button("Continuer", action: next)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!isValid)
                .opacity(isValid ? 1 : 0.4)
        }
    }
}

// MARK: - 4. Liquides

/// Toutes les fioles en cours, et celle qui est dans le tank.
private struct OnboardingLiquids: View {
    @Binding var tankLiquidId: UUID?
    let back: () -> Void
    let next: () -> Void
    @EnvironmentObject var dataManager: DataManager
    @State private var showingForm = false
    @State private var editing: Liquid?
    
    private var isEmpty: Bool { dataManager.liquids.isEmpty }
    
    var body: some View {
        OnboardingPage(step: .liquid, back: back) {
            ThemedForm {
                OnboardingTitleSection(
                    title: "Vos liquides",
                    text: isEmpty
                        ? "Ajoutez toutes vos fioles en cours, avec leur dosage. Vous passerez de l’une à l’autre en un geste."
                        : "Cochez celui qui est dans votre tank."
                )
                
                if isEmpty {
                    Section {
                        Button { showingForm = true } label: { emptyRow }
                            .buttonStyle(.plain)
                    }
                } else {
                    Section {
                        ForEach(dataManager.liquids) { row($0) }
                    } footer: {
                        Text("Touchez le crayon pour corriger, glissez une ligne vers la gauche pour la supprimer.")
                    }
                }
            }
        } actions: {
            if isEmpty {
                Button("Ajouter un liquide") { showingForm = true }
                    .buttonStyle(PrimaryButtonStyle())
                OnboardingLaterButton(title: "Plus tard", action: next)
            } else {
                OnboardingLaterButton(title: "Ajouter un autre liquide") { showingForm = true }
                Button("Continuer", action: next)
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .sheet(isPresented: $showingForm) {
            LiquidFormView().environmentObject(dataManager)
        }
        .sheet(item: $editing) { liquid in
            LiquidFormView(editing: liquid).environmentObject(dataManager)
        }
        .onAppear(perform: checkSelection)
        .onChange(of: dataManager.liquids.map(\.id)) { checkSelection() }
    }
    
    private var emptyRow: some View {
        HStack(spacing: 14) {
            HStack(spacing: 5) {
                ForEach(["red", "green", "orange"], id: \.self) { name in
                    VialShape()
                        .fill(LiquidColorHelper.color(from: name))
                        .frame(width: 16, height: 38)
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Aucune fiole pour l’instant")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text("Saveur, dosage, contenance : dix secondes par liquide.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
    
    private func row(_ liquid: Liquid) -> some View {
        let isInTank = liquid.id == tankLiquidId
        return HStack(spacing: 12) {
            Button { tankLiquidId = liquid.id } label: {
                HStack(spacing: 12) {
                    Image(systemName: isInTank ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isInTank ? Theme.ink : Theme.muted)
                        .accessibilityHidden(true)
                    LiquidRow(liquid: liquid, note: isInTank ? "Dans le tank" : "\(Int(liquid.volume)) fiole\(liquid.volume > 1 ? "s" : "")")
                }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isInTank ? .isSelected : [])
            
            Button { editing = liquid } label: {
                Image(systemName: "pencil")
                    .foregroundStyle(Theme.accent)
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Modifier \(liquid.name)")
        }
        .swipeActions(edge: .trailing) {
            Button("Supprimer", role: .destructive) { dataManager.deleteLiquid(liquid) }
        }
    }
    
    /// Il y a toujours un liquide coché dès qu'il y en a un.
    private func checkSelection() {
        if !dataManager.liquids.contains(where: { $0.id == tankLiquidId }) {
            tankLiquidId = dataManager.liquids.first?.id
        }
    }
}

// MARK: - 5. Réserves

private struct OnboardingStock: View {
    let back: () -> Void
    let next: () -> Void
    @EnvironmentObject var dataManager: DataManager
    @State private var adding: StockType?
    
    private var isEmpty: Bool { dataManager.resistances.isEmpty && dataManager.cottons.isEmpty }
    
    private var threshold: Binding<Int> {
        Binding(
            get: { dataManager.settings.lowStockThreshold },
            set: { dataManager.settings.lowStockThreshold = $0 }
        )
    }
    
    var body: some View {
        OnboardingPage(step: .stock, back: back) {
            ThemedForm {
                OnboardingTitleSection(title: "Vos réserves", text: "Pour ne jamais vous retrouver avec un goût de brûlé et plus rien à changer.")
                
                Section {
                    ForEach(dataManager.resistances) { resistance in
                        LabeledContent(resistance.displayName, value: "\(resistance.quantity)")
                            .swipeActions(edge: .trailing) {
                                Button("Supprimer", role: .destructive) { dataManager.deleteResistance(resistance) }
                            }
                    }
                    addButton("Ajouter des résistances", type: .resistance)
                } header: {
                    Text("Résistances d’avance")
                }
                
                Section {
                    ForEach(dataManager.cottons) { cotton in
                        LabeledContent("Coton", value: "\(cotton.boxCount) boîte\(cotton.boxCount > 1 ? "s" : "")")
                            .swipeActions(edge: .trailing) {
                                Button("Supprimer", role: .destructive) { dataManager.deleteCotton(cotton) }
                            }
                    }
                    addButton("Ajouter du coton", type: .coton)
                } header: {
                    Text("Coton")
                } footer: {
                    Text("Seulement si vous montez vos résistances vous-même.")
                }
                
                Section {
                    Stepper("Quand il en reste \(threshold.wrappedValue)", value: threshold, in: 1...10)
                } header: {
                    Text("Me prévenir")
                } footer: {
                    Text("Vos fioles sont signalées en dessous de ce nombre : avoir une seule fiole d’un liquide est normal.")
                }
            }
        } actions: {
            Button(isEmpty ? "Continuer sans réserves" : "Continuer", action: next)
                .buttonStyle(PrimaryButtonStyle())
        }
        .sheet(item: $adding) { type in
            if type == .coton {
                AddCottonView().environmentObject(dataManager)
            } else {
                AddResistanceView().environmentObject(dataManager)
            }
        }
    }
    
    private func addButton(_ title: String, type: StockType) -> some View {
        Button { adding = type } label: {
            Label(title, systemImage: "plus")
                .font(.body.weight(.medium))
        }
        .foregroundStyle(Theme.accent)
    }
}

// MARK: - 6. Objectif

private struct OnboardingGoal: View {
    @Binding var mode: OnboardingFlow.GoalMode
    @Binding var limit: Double
    @Binding var start: Double
    @Binding var target: Double
    @Binding var weeks: Int
    let back: () -> Void
    let next: () -> Void
    
    private var isValid: Bool { mode != .reduce || target < start - 0.05 }
    
    var body: some View {
        OnboardingPage(step: .goal, back: back) {
            ThemedForm {
                OnboardingTitleSection(title: "Votre objectif", text: "Vous pourrez en changer quand vous voulez dans Réglages.")
                
                Section {
                    choice(.follow, title: "Suivre, sans limite", text: "Voir simplement ce que je consomme.")
                    choice(.limit, title: "Rester sous une limite", text: "Un maximum en ml par jour.")
                    choice(.reduce, title: "Réduire peu à peu", text: "La limite baisse chaque semaine.")
                }
                
                if mode == .limit {
                    Section {
                        StepperTextField(title: "Limite", value: $limit, in: 0.1...100, step: 0.1, unit: "ml/jour")
                    }
                }
                
                if mode == .reduce {
                    Section {
                        StepperTextField(title: "Départ", value: $start, in: 0.2...100, step: 0.1, unit: "ml/jour")
                        StepperTextField(title: "Cible", value: $target, in: 0.1...100, step: 0.1, unit: "ml/jour")
                        Stepper("En \(weeks) semaines", value: $weeks, in: 2...52)
                    } footer: {
                        if isValid {
                            Text("C’est un repère personnel, pas un avis médical. Un professionnel de santé peut vous accompagner.")
                        } else {
                            Text("La cible doit être plus basse que le départ.")
                                .foregroundStyle(Theme.warning)
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .animation(.snappy, value: mode)
        } actions: {
            Button("Continuer", action: next)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!isValid)
                .opacity(isValid ? 1 : 0.4)
        }
    }
    
    private func choice(_ option: OnboardingFlow.GoalMode, title: String, text: String) -> some View {
        Button { mode = option } label: {
            HStack(spacing: 14) {
                Image(systemName: mode == option ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(mode == option ? Theme.ink : Theme.muted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text(text)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(mode == option ? .isSelected : [])
    }
}

// MARK: - 7. Rappels

private struct OnboardingReminders: View {
    let back: () -> Void
    let finish: (Bool) -> Void
    @State private var isAsking = false
    
    var body: some View {
        OnboardingPage(step: .reminders, back: back) {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    OnboardingTitle(title: "Un rappel utile", text: "Deux raisons de vous prévenir, jamais de publicité.")
                    
                    VStack(spacing: 0) {
                        row(title: "Résistance à changer", text: "Le jour prévu, à 10 h.")
                        Rectangle().fill(Theme.line).frame(height: 1)
                        row(title: "Stock bas", text: "Le lendemain, quand un produit vient à manquer.")
                    }
                    .padding(.horizontal, 18)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .padding(20)
            }
            .scrollBounceBehavior(.basedOnSize)
        } actions: {
            Button("Activer les rappels") {
                isAsking = true
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
                    DispatchQueue.main.async { finish(granted) }
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            OnboardingLaterButton(title: "Plus tard") { finish(false) }
        }
        .disabled(isAsking)
    }
    
    private func row(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
