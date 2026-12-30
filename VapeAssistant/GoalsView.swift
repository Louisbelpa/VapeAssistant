import SwiftUI

struct GoalsView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var dailyGoalText = ""
    @State private var weeklyGoalText = ""
    @State private var showingEditGoals = false
    @State private var showingReductionSetup = false
    @State private var showingReductionStop = false
    @State private var refreshDate = Date()
    
    private var todayConsumption: Double {
        _ = refreshDate
        return dataManager.todayConsumption()
    }
    
    private var weeklyConsumption: Double {
        _ = refreshDate
        return dataManager.currentWeekConsumption()
    }
    
    private var dailyProgress: Double {
        _ = refreshDate
        return dataManager.dailyGoalProgress() ?? 0
    }
    
    private var weeklyProgress: Double {
        _ = refreshDate
        return dataManager.weeklyGoalProgress() ?? 0
    }
    
    private var isOverDaily: Bool {
        _ = refreshDate
        return dataManager.isOverDailyGoal()
    }
    
    private var isOverWeekly: Bool {
        _ = refreshDate
        return dataManager.isOverWeeklyGoal()
    }
    
    var body: some View {
        Group {
            ThemedList {
                Section {
                    if let dailyGoal = dataManager.dailyGoal() {
                        GoalCard(
                            title: "Objectif quotidien",
                            goal: dailyGoal,
                            current: todayConsumption,
                            progress: dailyProgress,
                            isOver: isOverDaily,
                            unit: "ml/jour"
                        )
                    } else {
                        HStack {
                            Text("Aucun objectif quotidien défini")
                                .foregroundColor(Theme.muted)
                            Spacer()
                            Button("Définir") {
                                showingEditGoals = true
                            }
                        }
                    }
                    
                    if let weeklyGoal = dataManager.weeklyGoal() {
                        GoalCard(
                            title: "Objectif hebdomadaire",
                            goal: weeklyGoal,
                            current: weeklyConsumption,
                            progress: weeklyProgress,
                            isOver: isOverWeekly,
                            unit: "ml/semaine",
                            resetDate: dataManager.nextWeeklyGoalResetDate()
                        )
                    } else {
                        HStack {
                            Text("Aucun objectif hebdomadaire défini")
                                .foregroundColor(Theme.muted)
                            Spacer()
                            Button("Définir") {
                                showingEditGoals = true
                            }
                        }
                    }
                }
                
                ReductionSection(today: refreshDate, showingSetup: $showingReductionSetup, showingStop: $showingReductionStop)
            }
            .modifier(ReductionPresentations(showingSetup: $showingReductionSetup, showingStop: $showingReductionStop))
            .navigationTitle("Objectifs")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack {
                        NavigationLink {
                            GoalHistoryView()
                                .environmentObject(dataManager)
                        } label: {
                            Image(systemName: "clock.arrow.circlepath")
                                .accessibilityLabel("Historique des objectifs")
                        }
                        
                    Button("Modifier") {
                        showingEditGoals = true
                        }
                    }
                }
            }
            .sheet(isPresented: $showingEditGoals) {
                EditGoalsView()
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

struct GoalCard: View {
    let title: String
    let goal: Double
    let current: Double
    let progress: Double
    let isOver: Bool
    let unit: String
    var resetDate: Date? = nil
    
    // DateFormatter en singleton pour éviter les recréations
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE d MMM"
        formatter.locale = Locale(identifier: "fr_FR")
        return formatter
    }()
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(.headline)
                Spacer()
                if isOver {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(Theme.warning)
                }
            }
            
            ProgressView(value: min(progress, 1.0))
                .tint(isOver ? Theme.warning : Theme.accent)
            
            HStack {
                Text(String(format: "%.1f / %.1f \(unit)", locale: Locale(identifier: "fr_FR"), current, goal))
                    .font(.subheadline)
                    .foregroundColor(Theme.muted)
                Spacer()
                Text(String(format: "%.0f %%", locale: Locale(identifier: "fr_FR"), goal > 0 ? current / goal * 100 : 0))
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundColor(isOver ? Theme.warning : Theme.accent)
            }
            
            // Afficher la date du prochain reset pour l'objectif hebdomadaire
            if let resetDate = resetDate {
                HStack {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                    Text("Remise à zéro : \(Self.dateFormatter.string(from: resetDate))")
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct EditGoalsView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    
    @State private var dailyGoal: Double = 0
    @State private var weeklyGoal: Double = 0
    @State private var dailyGoalEnabled: Bool = false
    @State private var weeklyGoalEnabled: Bool = false
    
    private var isReducing: Bool { dataManager.settings.reductionPlan != nil }
    
    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    if isReducing {
                        LabeledContent("Objectif quotidien", value: "Suit la réduction")
                    } else {
                        Toggle("Activer l'objectif quotidien", isOn: $dailyGoalEnabled)
                    }
                    
                    if dailyGoalEnabled && !isReducing {
                        StepperTextField(
                            title: "Objectif quotidien",
                            value: $dailyGoal,
                            in: 0.1...1000.0,
                            step: 0.1,
                            unit: "ml"
                        )
                    }
                    
                    Toggle("Activer l'objectif hebdomadaire", isOn: $weeklyGoalEnabled)
                    
                    if weeklyGoalEnabled && !isReducing {
                        StepperTextField(
                            title: "Objectif hebdomadaire",
                            value: $weeklyGoal,
                            in: 0.1...10000.0,
                            step: 0.1,
                            unit: "ml"
                        )
                    }
                } header: {
                    Text("Définir les objectifs")
                } footer: {
                    if isReducing {
                        Text("Pendant une réduction, l'objectif hebdomadaire est la somme des objectifs de chaque jour.")
                    }
                }
            }
            .navigationTitle("Objectifs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        if !isReducing {
                            dataManager.settings.dailyConsumptionGoal = dailyGoalEnabled ? dailyGoal : nil
                        }
                        dataManager.settings.weeklyConsumptionGoal = weeklyGoalEnabled ? max(weeklyGoal, 0.1) : nil
                        dataManager.saveDataIfNeeded()
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let daily = dataManager.settings.dailyConsumptionGoal {
                    dailyGoal = daily
                    dailyGoalEnabled = true
                }
                if let weekly = dataManager.settings.weeklyConsumptionGoal {
                    weeklyGoal = weekly
                    weeklyGoalEnabled = true
                }
            }
        }
    }
}

#Preview {
    GoalsView()
        .environmentObject(DataManager.shared)
}

