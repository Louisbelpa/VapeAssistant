import SwiftUI
import Charts

// MARK: - Modèle

/// Objectif quotidien qui baisse d'un palier par semaine, du point de départ à la cible.
struct ReductionPlan: Codable, Equatable {
    var startDate: Date
    var startGoal: Double
    var targetGoal: Double
    var weeks: Int
    
    /// Paliers déjà franchis à cette date, nil avant le début.
    func step(on date: Date) -> Int? {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: startDate), to: calendar.startOfDay(for: date)).day ?? 0
        return days < 0 ? nil : min(days / 7, weeks)
    }
    
    func goal(atStep step: Int) -> Double {
        let value = startGoal - (startGoal - targetGoal) * Double(step) / Double(max(weeks, 1))
        return (value * 10).rounded() / 10
    }
    
    func goal(on date: Date) -> Double? {
        step(on: date).map(goal(atStep:))
    }
    
    func date(ofStep step: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: step * 7, to: startDate) ?? startDate
    }
    
    var endDate: Date { date(ofStep: weeks) }
}

extension DataManager {
    /// Objectif du jour demandé : le palier de la réduction, sinon l'objectif fixe.
    func dailyGoal(on date: Date = Date()) -> Double? {
        let goal = settings.reductionPlan?.goal(on: date) ?? settings.dailyConsumptionGoal
        return goal.flatMap { $0 > 0 ? $0 : nil }
    }
    
    /// Pendant une réduction, l'objectif hebdomadaire suit la somme des paliers de la semaine.
    func weeklyGoal() -> Double? {
        guard let fixed = settings.weeklyConsumptionGoal, fixed > 0 else { return nil }
        guard let plan = settings.reductionPlan, let monday = currentWeekStart() else { return fixed }
        return (0..<7).reduce(0) { sum, offset in
            let day = Calendar.current.date(byAdding: .day, value: offset, to: monday) ?? monday
            return sum + (dailyGoal(on: day) ?? plan.startGoal)
        }
    }
    
    /// Moyenne récente, sans compter les jours d'avant la première entrée.
    func recentDailyAverage() -> Double? {
        guard let first = liquidConsumptions.map(\.date).min() else { return nil }
        let calendar = Calendar.current
        let since = calendar.dateComponents([.day], from: calendar.startOfDay(for: first), to: calendar.startOfDay(for: Date())).day ?? 0
        // Aujourd'hui n'est pas terminé : on s'arrête à hier
        let days = min(since, 30)
        guard days > 0 else { return nil }
        let total = (1...days).reduce(0.0) { sum, offset in
            sum + (calendar.date(byAdding: .day, value: -offset, to: Date()).map(consumptionForDate) ?? 0)
        }
        return total > 0 ? total / Double(days) : nil
    }
    
    /// Dosage du liquide vapoté : celui noté avec l'entrée, sinon celui du liquide encore en stock.
    func nicotineStrength(of consumption: LiquidConsumption) -> Double? {
        consumption.nicotineStrength
            ?? liquids.first { $0.id == consumption.liquidId }?.nicotineStrength
            ?? liquid(named: consumption.liquidName)?.nicotineStrength
    }
}

private extension Date {
    var frenchDay: String {
        formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "fr_FR")))
    }
}

// MARK: - Courbe des paliers

struct ReductionChart: View {
    let plan: ReductionPlan
    var currentStep: Int?
    
    private struct Step: Identifiable {
        let id: Int
        let date: Date
        let goal: Double
    }
    
    private var steps: [Step] {
        // Une semaine de plus, pour que le dernier palier se voie
        (0...(plan.weeks + 1)).map { Step(id: $0, date: plan.date(ofStep: $0), goal: plan.goal(atStep: min($0, plan.weeks))) }
    }
    
    var body: some View {
        Chart {
            ForEach(steps) { step in
                AreaMark(x: .value("Date", step.date), y: .value("Objectif", step.goal))
                    .interpolationMethod(.stepEnd)
                    .foregroundStyle(Theme.bar.opacity(0.25))
                LineMark(x: .value("Date", step.date), y: .value("Objectif", step.goal))
                    .interpolationMethod(.stepEnd)
                    .foregroundStyle(Theme.bar)
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
            if let currentStep {
                PointMark(x: .value("Date", Date()), y: .value("Objectif", plan.goal(atStep: currentStep)))
                    .foregroundStyle(Theme.ink)
                    .symbolSize(90)
            }
        }
        .chartYScale(domain: 0...(max(plan.startGoal, plan.targetGoal) * 1.15))
        .chartXAxis {
            AxisMarks(values: [plan.startDate, plan.endDate]) { value in
                AxisValueLabel(
                    format: .dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR")),
                    anchor: value.index == 0 ? .topLeading : .topTrailing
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
        .frame(height: 130)
        .accessibilityElement()
        .accessibilityLabel("Objectif de \(plan.startGoal.formattedVolume()) à \(plan.targetGoal.formattedVolume()) par jour en \(plan.weeks) semaines")
    }
}

// MARK: - Section dans Objectifs

struct ReductionSection: View {
    @EnvironmentObject var dataManager: DataManager
    let today: Date
    @Binding var showingSetup: Bool
    @Binding var showingStop: Bool
    
    var body: some View {
        Section {
            if let plan = dataManager.settings.reductionPlan, let step = plan.step(on: today) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(step == plan.weeks ? "Cible atteinte" : "Semaine \(step + 1) sur \(plan.weeks)")
                        .font(.headline)
                    ReductionChart(plan: plan, currentStep: step < plan.weeks ? step : nil)
                    Text(step == plan.weeks
                         ? "Votre objectif reste à \(plan.targetGoal.formattedVolume()) par jour."
                         : "Prochain palier : \(plan.goal(atStep: step + 1).formattedVolume()) par jour, le \(plan.date(ofStep: step + 1).frenchDay).")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }
                .padding(.vertical, 4)
                
                Button("Arrêter la réduction") { showingStop = true }
            } else {
                Button { showingSetup = true } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Réduire peu à peu")
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        Text("L’objectif quotidien baisse un peu chaque semaine, jusqu’à la cible que vous choisissez.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                    }
                    .padding(.vertical, 4)
                }
            }
        } header: {
            Text("Réduction")
        }
    }
}

/// Feuille et alerte de la réduction, à poser sur l'écran : attachées à une section de liste, elles ne s'ouvrent pas.
struct ReductionPresentations: ViewModifier {
    @EnvironmentObject var dataManager: DataManager
    @Binding var showingSetup: Bool
    @Binding var showingStop: Bool
    
    func body(content: Content) -> some View {
        content.sheet(isPresented: $showingSetup) {
            ReductionSetupView()
                .environmentObject(dataManager)
        }
        .alert("Arrêter la réduction ?", isPresented: $showingStop) {
            Button("Arrêter", role: .destructive, action: stop)
            Button("Continuer", role: .cancel) { }
        } message: {
            Text("L’objectif quotidien restera à \((dataManager.dailyGoal() ?? 0).formattedVolume()), sans baisser davantage.")
        }
    }
    
    private func stop() {
        let daily = dataManager.dailyGoal()
        let weekly = dataManager.weeklyGoal()
        dataManager.settings.dailyConsumptionGoal = daily
        dataManager.settings.weeklyConsumptionGoal = weekly.map { ($0 * 10).rounded() / 10 }
        dataManager.settings.reductionPlan = nil
        dataManager.saveData()
    }
}

// MARK: - Réglage

struct ReductionSetupView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var start = 4.0
    @State private var target = 3.0
    @State private var weeks = 8
    @State private var average: Double?
    @State private var isReady = false
    
    private var plan: ReductionPlan {
        ReductionPlan(startDate: Calendar.current.startOfDay(for: Date()), startGoal: start, targetGoal: target, weeks: weeks)
    }
    
    private var isValid: Bool { target < start - 0.05 }
    
    var body: some View {
        NavigationStack {
            ThemedForm {
                if isReady {
                    Section {
                        StepperTextField(title: "Départ", value: $start, in: 0.2...100, step: 0.1, unit: "ml/jour")
                        StepperTextField(title: "Cible", value: $target, in: 0.1...100, step: 0.1, unit: "ml/jour")
                        Stepper("En \(weeks) semaines", value: $weeks, in: 2...52)
                    } footer: {
                        if let average {
                            Text("Votre moyenne récente est de \(average.formattedVolume()) par jour.")
                        }
                    }
                    
                    Section {
                        if isValid {
                            VStack(alignment: .leading, spacing: 10) {
                                ReductionChart(plan: plan)
                                Text("Vous commencez à \(start.formattedVolume()) et arrivez à \(target.formattedVolume()) par jour le \(plan.endDate.frenchDay).")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.muted)
                            }
                            .padding(.vertical, 4)
                        } else {
                            Text("La cible doit être plus basse que le départ.")
                                .foregroundStyle(Theme.warning)
                        }
                    } footer: {
                        Text("C’est un repère personnel, pas un avis médical. Pour arrêter ou réduire la nicotine, un professionnel de santé peut vous accompagner.")
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Réduction")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Commencer") {
                        dataManager.settings.reductionPlan = plan
                        dataManager.saveData()
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
            .onAppear {
                guard !isReady else { return }
                average = dataManager.recentDailyAverage()
                let base = average ?? dataManager.dailyGoal() ?? 4
                start = max((base * 10).rounded() / 10, 0.2)
                target = max((start * 7).rounded() / 10, 0.1)
                isReady = true
            }
        }
    }
}
