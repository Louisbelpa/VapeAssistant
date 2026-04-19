import SwiftUI

// Forme personnalisée pour l'effet de vague (Liquide)
struct Wave: Shape {
    var offset: Angle
    var percent: Double
    
    var animatableData: Double {
        get { offset.degrees }
        set { offset = Angle(degrees: newValue) }
    }
    
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let lowestWave = 0.02
        let highestWave = 1.00 - lowestWave
        
        let newPercent = lowestWave + (highestWave - lowestWave) * (percent / 100)
        let waveHeight = 0.015 * rect.height
        let yqs = (1 - newPercent) * rect.height
        let start = -rect.width * 0.5 // Start far left
        
        p.move(to: CGPoint(x: start, y: yqs))
        
        for x in stride(from: start, to: rect.width * 1.5, by: 5) {
            let relativeX = x / 180
            let sine = sin(relativeX + offset.radians)
            p.addLine(to: CGPoint(x: x, y: yqs + waveHeight * sine))
        }
        
        p.addLine(to: CGPoint(x: rect.width * 1.5, y: rect.height))
        p.addLine(to: CGPoint(x: start, y: rect.height))
        p.closeSubpath()
        
        return p
    }
}

struct DashboardView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var showingFillSheet = false
    @State private var showingEmptySheet = false
    @State private var showingResistanceEdit = false
    @State private var currentDate = Date()
    @State private var refreshDate = Date()
    @State private var todayConsumptionValue: Double = 0 // État explicite pour forcer le rafraîchissement
    
    // DateFormatter en singleton pour la date
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .full
        formatter.locale = Locale(identifier: "fr_FR")
        return formatter
    }()
    
    private var formattedDate: String {
        Self.dateFormatter.string(from: currentDate)
    }
    
    var tankLevel: Double {
        guard !dataManager.tankState.isEmpty, dataManager.settings.tankCapacity > 0 else { return 0 }
        return min((dataManager.tankState.currentAmount / dataManager.settings.tankCapacity) * 100, 100)
    }
    
    // Fonction pour mettre à jour la consommation quotidienne
    private func updateTodayConsumptionValue() {
        todayConsumptionValue = dataManager.todayConsumption() // Utiliser todayConsumption() pour le jour calendaire (00:00:00 à 23:59:59)
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                // Fond qui remplit toute la zone, y compris sous la barre de statut
                Color.customGroupedBackground
                    .ignoresSafeArea(.all)
                
                ScrollView {
                    VStack(spacing: 24) {
                    // En-tête avec salutation et date (animé)
                    GeometryReader { geometry in
                        let offset = geometry.frame(in: .global).minY
                        let opacity = min(1.0, max(0.0, (offset + 100) / 100))
                        let yOffset = max(0, -offset * 0.3)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Louis,")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)
                            
                            Text(formattedDate)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .opacity(opacity)
                        .offset(y: yOffset)
                        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: offset)
                    }
                    .frame(height: 80)
                    
                    // --- SECTION TANK (La pièce maîtresse) ---
                    ZStack {
                        // Fond de la carte
                        RoundedRectangle(cornerRadius: 24)
                            .fill(Color.customSecondaryGroupedBackground)
                            .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 5)
                        
                        VStack(spacing: 0) {
                            // Visualisation Liquide - Design moderne et élégant
                            let gaugeColor: Color = tankLevel == 0 ? .red : .blue
                            let gaugeGradient: [Color] = tankLevel == 0 ? 
                                [.red, Color(red: 1.0, green: 0.4, blue: 0.4)] :
                                [.blue, Color(red: 0.2, green: 0.6, blue: 1.0)]
                            
                            VStack(spacing: 16) {
                                // En-tête avec pourcentage
                                HStack {
                                    Text("Niveau du tank")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.primary)
                                    Spacer()
                                    Text("\(Int(tankLevel))%")
                                        .font(.system(size: 28, weight: .bold, design: .rounded))
                                        .foregroundColor(gaugeColor)
                                }
                                .padding(.horizontal, 20)
                                .padding(.top, 20)
                                
                                // Barre de progression moderne avec design élégant
                                VStack(spacing: 10) {
                                    GeometryReader { geometry in
                                        ZStack(alignment: .leading) {
                                            // Fond de la barre avec effet glassmorphism
                                            RoundedRectangle(cornerRadius: 20)
                                                .fill(
                                                    LinearGradient(
                                                        colors: [
                                                            Color.gray.opacity(0.12),
                                                            Color.gray.opacity(0.08)
                                                        ],
                                                        startPoint: .top,
                                                        endPoint: .bottom
                                                    )
                                                )
                                                .frame(height: 24)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 20)
                                                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                                                )
                                            
                                            // Barre de progression avec dégradé moderne
                                            RoundedRectangle(cornerRadius: 20)
                                                .fill(
                                                    LinearGradient(
                                                        colors: gaugeGradient,
                                                        startPoint: .leading,
                                                        endPoint: .trailing
                                                    )
                                                )
                                                .frame(width: max(24, geometry.size.width * max(0.02, tankLevel / 100)), height: 24)
                                                .shadow(color: gaugeColor.opacity(0.4), radius: 8, x: 0, y: 4)
                                                .overlay(
                                                    // Effet de brillance
                                                    RoundedRectangle(cornerRadius: 20)
                                                        .fill(
                                                            LinearGradient(
                                                                colors: [
                                                                    Color.white.opacity(0.3),
                                                                    Color.clear
                                                                ],
                                                                startPoint: .topLeading,
                                                                endPoint: .bottomTrailing
                                                            )
                                                        )
                                                        .frame(width: max(24, geometry.size.width * max(0.02, tankLevel / 100)), height: 24)
                                                )
                                                .animation(.spring(response: 0.5, dampingFraction: 0.7), value: tankLevel)
                                        }
                                    }
                                    .frame(height: 24)
                                    
                                    // Capacité en dessous
                                    HStack {
                                        Text(dataManager.tankState.currentAmount.formattedVolume())
                                            .font(.system(size: 17, weight: .semibold))
                                            .foregroundColor(.primary)
                                        Text("/")
                                            .font(.system(size: 15))
                                            .foregroundColor(.secondary)
                                        Text(dataManager.settings.tankCapacity.formattedVolume())
                                            .font(.system(size: 15))
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                            .padding(.top, 16)
                            .padding(.bottom, 12)
                            
                            // Boutons d'action
                            HStack(spacing: 15) {
                                if !dataManager.tankState.isEmpty {
                                    Button(action: {}) {
                                        Label("Vider", systemImage: "trash")
                                            .font(.system(size: 14, weight: .medium))
                                            .foregroundColor(.red)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 12)
                                            .background(Color.red.opacity(0.1))
                                            .cornerRadius(12)
                                    }
                                    .simultaneousGesture(
                                        TapGesture()
                                            .onEnded { _ in
                                                // Appui court : vider complètement
                                                let generator = UIImpactFeedbackGenerator(style: .medium)
                                                generator.impactOccurred()
                                                dataManager.emptyTank()
                                            }
                                    )
                                    .simultaneousGesture(
                                        LongPressGesture(minimumDuration: 0.5)
                                            .onEnded { _ in
                                                // Appui long : ouvrir le panneau
                                                let generator = UIImpactFeedbackGenerator(style: .heavy)
                                                generator.impactOccurred()
                                                showingEmptySheet = true
                                            }
                                    )
                                }
                                
                                Button(action: {}) {
                                    Label(dataManager.tankState.isEmpty ? "Remplir" : "Ajouter", systemImage: "drop.fill")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(.white)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                        .background(Color.blue)
                                        .cornerRadius(12)
                                        .shadow(color: .blue.opacity(0.3), radius: 5, x: 0, y: 3)
                                }
                                .simultaneousGesture(
                                    TapGesture()
                                        .onEnded { _ in
                                            // Appui court : remplir complètement
                                            let generator = UIImpactFeedbackGenerator(style: .medium)
                                            generator.impactOccurred()
                                            dataManager.fillTankDirectly()
                                        }
                                )
                                .simultaneousGesture(
                                    LongPressGesture(minimumDuration: 0.5)
                                        .onEnded { _ in
                                            // Appui long : ouvrir le panneau
                                            let generator = UIImpactFeedbackGenerator(style: .heavy)
                                            generator.impactOccurred()
                                            showingFillSheet = true
                                        }
                                )
                            }
                            .padding(20)
                        }
                    }
                    .padding(.horizontal)
                    
                    // --- INDICATEUR OBJECTIF QUOTIDIEN ---
                    if let goal = dataManager.settings.dailyConsumptionGoal, goal > 0 {
                        DailyGoalIndicatorCard()
                            .environmentObject(dataManager)
                            .padding(.horizontal)
                    }
                    
                    // --- SECTION STATS (Grille unifiée) ---
                    VStack(alignment: .leading, spacing: 15) {
                        Text("Aujourd'hui")
                            .font(.system(size: 20, weight: .bold))
                            .padding(.horizontal)
                        
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 15) {
                            Button {
                                NotificationCenter.default.post(name: NSNotification.Name("NavigateToConsumptionTab"), object: nil)
                            } label: {
                                StatCard(
                                    icon: "chart.bar.fill",
                                    color: .purple,
                                    title: "Consommation",
                                    value: todayConsumptionValue.formattedVolume()
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            NavigationLink {
                                CoilChangeDateEditView()
                                    .environmentObject(dataManager)
                            } label: {
                                StatCard(
                                    icon: "bolt.fill",
                                    color: .orange,
                                    title: "Résistance",
                                    value: dataManager.daysSinceLastResistanceChange().map { "\($0)j" } ?? "N/A"
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            Button {
                                NotificationCenter.default.post(name: NSNotification.Name("NavigateToConsumptionTab"), object: nil)
                                NotificationCenter.default.post(name: NSNotification.Name("SetConsumptionPeriod"), object: 7)
                            } label: {
                                StatCard(
                                    icon: "calendar",
                                    color: .pink,
                                    title: "Moyenne (7j)",
                                    value: dataManager.averageDailyConsumption(days: 7).formattedVolume()
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            // Carte objectif hebdomadaire à côté de "Moyenne (7j)"
                            if let weeklyGoal = dataManager.settings.weeklyConsumptionGoal, weeklyGoal > 0 {
                                WeeklyGoalStatCard()
                                    .environmentObject(dataManager)
                            }
                        }
                        .padding(.horizontal)
                    }
                    
                    // Quick Actions
                    VStack(alignment: .leading, spacing: 15) {
                        Text("Actions rapides")
                            .font(.system(size: 20, weight: .bold))
                            .padding(.horizontal)
                        
                        QuickActionsSection()
                            .environmentObject(dataManager)
                            .padding(.horizontal)
                    }
                    
                    // Alertes et notifications
                    AlertsSection()
                        .environmentObject(dataManager)
                        .padding(.horizontal)
                        .padding(.bottom, 30)
                    }
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarBackground(Color.customGroupedBackground, for: .navigationBar)
            .background(Color.customGroupedBackground.ignoresSafeArea(.all))
            .preferredColorScheme(nil) // Utiliser le schéma de couleur du système
            .sheet(isPresented: $showingFillSheet) {
                FillTankSheet()
                    .environmentObject(dataManager)
            }
            .sheet(isPresented: $showingEmptySheet) {
                EmptyTankSheet()
                    .environmentObject(dataManager)
            }
            .onAppear {
                refreshDate = Date()
                currentDate = Date()
                updateTodayConsumptionValue()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                // Rafraîchir quand l'app devient active (au cas où le jour aurait changé)
                let calendar = Calendar.current
                let now = Date()
                if !calendar.isDate(refreshDate, inSameDayAs: now) {
                    refreshDate = now
                    updateTodayConsumptionValue() // Mettre à jour si le jour a changé
                }
                currentDate = now
                updateTodayConsumptionValue()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("QuickActionPerformed"))) { _ in
                refreshDate = Date()
                currentDate = Date()
                updateTodayConsumptionValue()
            }
            .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
                // Vérifier chaque minute si le jour a changé
                let calendar = Calendar.current
                let now = Date()
                let dayChanged = !calendar.isDate(refreshDate, inSameDayAs: now)
                
                if dayChanged {
                    refreshDate = now
                    updateTodayConsumptionValue() // Mettre à jour si le jour a changé
                }
                
                // Toujours mettre à jour la date pour l'affichage (au cas où le jour aurait changé)
                if dayChanged || !calendar.isDate(currentDate, inSameDayAs: now) {
                    currentDate = now
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                // Mettre à jour la date quand le jour change (à minuit)
                let now = Date()
                refreshDate = now
                currentDate = now // Mettre à jour la date immédiatement à minuit
                updateTodayConsumptionValue() // Mettre à jour immédiatement à minuit
            }
            .onChange(of: dataManager.liquidConsumptions.count) {
                // Mettre à jour la consommation quand une nouvelle consommation est ajoutée
                updateTodayConsumptionValue()
            }
            .onChange(of: dataManager.tankState.currentAmount) {
                // Mettre à jour la consommation quand le tank change (vidage/remplissage)
                updateTodayConsumptionValue()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TankStateChanged"))) { _ in
                // Mettre à jour immédiatement quand le tank change (vidage/remplissage)
                updateTodayConsumptionValue()
            }
        }
    }
}

// MARK: - Tank Status Card
struct TankStatusCard: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var showingFillSheet = false
    @State private var showingEmptySheet = false
    
    var fillPercentage: Double {
        guard !dataManager.tankState.isEmpty, dataManager.settings.tankCapacity > 0 else { return 0 }
        return min(dataManager.tankState.currentAmount / dataManager.settings.tankCapacity, 1.0)
    }
    
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tank")
                        .font(.headline)
                        .foregroundColor(.secondary)
                    Text(dataManager.tankState.isEmpty ? "Vide" : "En cours")
                        .font(.title2)
                        .fontWeight(.bold)
                }
                Spacer()
                Image(systemName: dataManager.tankState.isEmpty ? "drop" : "drop.fill")
                    .font(.system(size: 40))
                    .foregroundColor(dataManager.tankState.isEmpty ? .gray : .blue)
            }
            
            // Barre de progression visuelle
            if !dataManager.tankState.isEmpty {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.gray.opacity(0.2))
                            .frame(height: 12)
                        
                        RoundedRectangle(cornerRadius: 8)
                            .fill(
                                LinearGradient(
                                    colors: [.blue, .cyan],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: geometry.size.width * fillPercentage, height: 12)
                            .animation(.spring(response: 0.5), value: fillPercentage)
                    }
                }
                .frame(height: 12)
                
                HStack(spacing: 4) {
                    Text(String(format: "%.1f ml", dataManager.tankState.currentAmount))
                        .font(.system(size: 15, weight: .semibold))
                    Text("/")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                    Text(String(format: "%.1f ml", dataManager.settings.tankCapacity))
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
            }
            
            if let liquidName = dataManager.tankState.currentLiquidName {
                Text(liquidName)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            // Boutons d'action
            HStack(spacing: 12) {
                if !dataManager.tankState.isEmpty {
                    Button(action: {}) {
                        Label("Vider", systemImage: "trash.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.red)
                            .cornerRadius(12)
                    }
                    .simultaneousGesture(
                        TapGesture()
                            .onEnded { _ in
                                // Appui court : vider complètement
                                let generator = UIImpactFeedbackGenerator(style: .medium)
                                generator.impactOccurred()
                                dataManager.emptyTank()
                            }
                    )
                    .simultaneousGesture(
                        LongPressGesture(minimumDuration: 0.5)
                            .onEnded { _ in
                                // Appui long : ouvrir le panneau
                                let generator = UIImpactFeedbackGenerator(style: .heavy)
                                generator.impactOccurred()
                                showingEmptySheet = true
                            }
                    )
                }
                
                Button(action: {}) {
                    Label(dataManager.tankState.isEmpty ? "Remplir" : "Ajouter", systemImage: "plus.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.blue)
                        .cornerRadius(12)
                }
                .simultaneousGesture(
                    TapGesture()
                        .onEnded { _ in
                            // Appui court : remplir complètement
                            let generator = UIImpactFeedbackGenerator(style: .medium)
                            generator.impactOccurred()
                            dataManager.fillTankDirectly()
                        }
                )
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.5)
                        .onEnded { _ in
                            // Appui long : ouvrir le panneau
                            let generator = UIImpactFeedbackGenerator(style: .heavy)
                            generator.impactOccurred()
                            showingFillSheet = true
                        }
                )
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.customSecondaryGroupedBackground)
                .shadow(color: .black.opacity(0.08), radius: 8, x: 0, y: 4)
        )
        .sheet(isPresented: $showingFillSheet) {
            FillTankSheet()
                .environmentObject(dataManager)
        }
        .sheet(isPresented: $showingEmptySheet) {
            EmptyTankSheet()
                .environmentObject(dataManager)
        }
    }
}

// MARK: - Quick Stats Grid
struct QuickStatsGrid: View {
    @EnvironmentObject var dataManager: DataManager
    let period: Int
    
    var body: some View {
        LazyVGrid(columns: [
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12)
        ], spacing: 12) {
            StatCard(
                icon: "chart.bar.fill",
                color: .blue,
                title: "Consommation",
                value: dataManager.totalConsumption(days: period).formattedVolume()
            )
            
            StatCard(
                icon: "calendar",
                color: .green,
                title: "Moyenne/jour",
                value: dataManager.averageDailyConsumption(days: period).formattedVolume()
            )
            
            StatCard(
                icon: "bolt.fill",
                color: .orange,
                title: "Résistance",
                value: dataManager.daysSinceLastResistanceChange().map { "\($0)j" } ?? "N/A"
            )
        }
    }
}

// Composant réutilisable pour les petites cartes
struct StatCard: View {
    let icon: String
    let color: Color
    let title: String
    let value: String
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .foregroundColor(color)
                    .font(.system(size: 20))
                    .padding(8)
                    .background(color.opacity(0.1))
                    .clipShape(Circle())
                
                VStack(alignment: .leading) {
                    Text(title)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    Text(value)
                        .font(.system(size: 18, weight: .bold))
                }
            }
            Spacer()
        }
        .padding()
        .background(Color.customSecondaryGroupedBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.03), radius: 2, x: 0, y: 2)
    }
}

// MARK: - Weekly Goal Stat Card
struct WeeklyGoalStatCard: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var refreshDate = Date()
    @State private var currentWeeklyConsumption: Double = 0
    
    var weeklyConsumption: Double {
        return currentWeeklyConsumption
    }
    
    private func updateWeeklyConsumption() {
        currentWeeklyConsumption = dataManager.currentWeekConsumption()
    }
    
    var weeklyGoal: Double {
        dataManager.settings.weeklyConsumptionGoal ?? 0
    }
    
    var progress: Double {
        guard weeklyGoal > 0 else { return 0 }
        return weeklyConsumption / weeklyGoal
    }
    
    var displayProgress: Double {
        return min(1.0, progress)
    }
    
    var progressColor: Color {
        if progress > 1.0 {
            return .red
        } else if progress >= 1.0 {
            return .green
        } else if progress >= 0.75 {
            return .orange
        } else {
            return .blue
        }
    }
    
    var body: some View {
        NavigationLink {
            GoalHistoryView(initialDays: 7)
                .environmentObject(dataManager)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: "calendar.badge.clock")
                        .foregroundColor(progressColor)
                        .font(.system(size: 20))
                        .padding(8)
                        .background(progressColor.opacity(0.1))
                        .clipShape(Circle())
                    
                    VStack(alignment: .leading) {
                        Text("Objectif (7j)")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        Text("\(weeklyConsumption.formattedVolume()) / \(weeklyGoal.formattedVolume())")
                            .font(.system(size: 18, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                Spacer()
            }
            .padding()
            .background(Color.customSecondaryGroupedBackground)
            .cornerRadius(16)
            .shadow(color: Color.black.opacity(0.03), radius: 2, x: 0, y: 2)
        }
        .buttonStyle(PlainButtonStyle())
        .onAppear {
            refreshDate = Date()
            updateWeeklyConsumption()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            updateWeeklyConsumption()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TankStateChanged"))) { _ in
            updateWeeklyConsumption()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("QuickActionPerformed"))) { _ in
            refreshDate = Date()
            updateWeeklyConsumption()
        }
        .onReceive(Timer.publish(every: 300, on: .main, in: .common).autoconnect()) { _ in
            updateWeeklyConsumption()
        }
    }
}

// MARK: - Mini Consumption Chart
struct MiniConsumptionChart: View {
    @EnvironmentObject var dataManager: DataManager
    let period: Int
    
    var dataPoints: [(date: Date, amount: Double)] {
        dataManager.consumptionDataPoints(days: period)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Évolution")
                    .font(.system(size: 17, weight: .semibold))
            }
            
            if dataPoints.isEmpty {
                Text("Aucune donnée disponible")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 40)
            } else {
                MiniChartView(dataPoints: dataPoints)
                    .frame(height: 120)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.customSecondaryGroupedBackground)
                .shadow(color: .black.opacity(0.05), radius: 5, x: 0, y: 2)
        )
    }
}

struct MiniChartView: View {
    let dataPoints: [(date: Date, amount: Double)]
    
    var maxAmount: Double {
        dataPoints.map { $0.amount }.max() ?? 1
    }
    
    var body: some View {
        GeometryReader { geometry in
            let barWidth = geometry.size.width / CGFloat(max(dataPoints.count, 1))
            
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(Array(dataPoints.enumerated()), id: \.offset) { index, point in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(
                            LinearGradient(
                                colors: [.blue, .cyan],
                                startPoint: .bottom,
                                endPoint: .top
                            )
                        )
                        .frame(
                            width: max(2, barWidth - 2),
                            height: max(4, CGFloat(point.amount / maxAmount) * geometry.size.height)
                        )
                }
            }
        }
    }
}

// MARK: - Quick Actions
struct QuickActionsSection: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var showingResistanceChangeAlert = false
    
    var body: some View {
        HStack(spacing: 12) {
            NavigationLink {
                PredictionsView()
                    .environmentObject(dataManager)
            } label: {
                QuickActionButtonContent(
                    icon: "chart.line.uptrend.xyaxis",
                    title: "Prédictions",
                    color: .purple
                )
            }
            .buttonStyle(.plain)
            
            NavigationLink {
                HistoryView()
                    .environmentObject(dataManager)
            } label: {
                QuickActionButtonContent(
                    icon: "clock.fill",
                    title: "Historique",
                    color: .blue
                )
            }
            .buttonStyle(.plain)
            
            QuickActionButton(
                icon: "bolt.fill",
                title: "Résistance",
                color: .green,
                action: {
                    dataManager.recordResistanceChange()
                    showingResistanceChangeAlert = true
                }
            )
        }
        .alert("Résistance changée", isPresented: $showingResistanceChangeAlert) {
            Button("D'accord", role: .cancel) { }
        } message: {
            Text("Le changement de résistance a été enregistré")
        }
    }
}

struct QuickActionButton: View {
    let icon: String
    let title: String
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            QuickActionButtonContent(icon: icon, title: title, color: color)
        }
    }
}

struct QuickActionButtonContent: View {
    let icon: String
    let title: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 24))
                .foregroundColor(color)
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(.primary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.customSecondaryGroupedBackground)
                .shadow(color: .black.opacity(0.06), radius: 6, x: 0, y: 3)
        )
    }
}

// MARK: - Alerts Section
struct AlertsSection: View {
    @EnvironmentObject var dataManager: DataManager
    
    var hasAlerts: Bool {
        dataManager.hasLowStock()
    }
    
    var lowStockItems: (liquids: [Liquid], resistances: [Resistance], cottons: [Cotton]) {
        dataManager.checkLowStock()
    }
    
    var lowStockMessage: String {
        let (liquids, resistances, cottons) = lowStockItems
        var items: [String] = []
        
        if !liquids.isEmpty {
            let count = liquids.count
            items.append("Liquide\(count > 1 ? "s" : "") (\(count))")
        }
        
        if !resistances.isEmpty {
            let resistanceNames = resistances.map { "\($0.brand) \($0.model)" }
            items.append(contentsOf: resistanceNames)
        }
        
        if !cottons.isEmpty {
            items.append("Cotons")
        }
        
        return items.isEmpty ? "Stock bas détecté" : "Stock bas: \(items.joined(separator: ", "))"
    }
    
    var body: some View {
        Group {
            if hasAlerts && dataManager.hasLowStock() {
                NavigationLink {
                    LowStockView()
                        .environmentObject(dataManager)
                } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text("Alertes")
                                .font(.system(size: 17, weight: .semibold))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                        
                        AlertRow(
                            icon: "exclamationmark.triangle.fill",
                            message: lowStockMessage,
                            color: .orange,
                            showChevron: false
                        )
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.orange.opacity(0.1))
                    )
                }
                .buttonStyle(.plain)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                        Text("Alertes")
                            .font(.system(size: 17, weight: .semibold))
                    }
                    
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text("Aucune alerte")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                        Spacer()
                    }
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.green.opacity(0.1))
                )
            }
        }
    }
}

struct AlertRow: View {
    let icon: String
    let message: String
    let color: Color
    var showChevron: Bool = false
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(color)
            Text(message)
                .font(.system(size: 14))
            Spacer()
            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
        }
    }
}

// MARK: - Quick Predictions
struct QuickPredictionsSection: View {
    @EnvironmentObject var dataManager: DataManager
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Prédictions")
                .font(.system(size: 17, weight: .semibold))
                .padding(.horizontal, 4)
            
            if let days = dataManager.estimatedDaysUntilResistanceChange() {
                PredictionRow(
                    icon: "bolt.fill",
                    title: "Prochain changement",
                    value: "\(days) jour\(days > 1 ? "s" : "")",
                    color: .orange
                )
            }
            
            if let days = dataManager.estimatedDaysUntilLiquidRunsOut() {
                PredictionRow(
                    icon: "drop.fill",
                    title: "Liquides épuisés",
                    value: "\(days) jour\(days > 1 ? "s" : "")",
                    color: .blue
                )
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.customBackground)
                .shadow(color: .black.opacity(0.05), radius: 5, x: 0, y: 2)
        )
    }
}

struct PredictionRow: View {
    let icon: String
    let title: String
    let value: String
    let color: Color
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(color)
                .frame(width: 24)
            
            Text(title)
                .font(.system(size: 14))
                .foregroundColor(.secondary)
            
            Spacer()
            
            Text(value)
                .font(.system(size: 14, weight: .semibold))
        }
    }
}

// MARK: - Daily Goal Indicator Card
struct DailyGoalIndicatorCard: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var showingGoalsSheet = false
    @State private var refreshDate = Date()
    @State private var currentConsumption: Double = 0
    
    var todayConsumption: Double {
        return currentConsumption
    }
    
    private func updateConsumption() {
        currentConsumption = dataManager.todayConsumption()
    }
    
    var dailyGoal: Double {
        dataManager.settings.dailyConsumptionGoal ?? 0
    }
    
    var progress: Double {
        guard dailyGoal > 0 else { return 0 }
        return todayConsumption / dailyGoal // Permet les valeurs > 1.0 pour détecter le dépassement
    }
    
    var displayProgress: Double {
        return min(1.0, progress) // Pour l'affichage de la barre (max 100%)
    }
    
    var progressColor: Color {
        if progress > 1.0 {
            return .red // Dépassé
        } else if progress >= 1.0 {
            return .green // Atteint exactement
        } else if progress >= 0.75 {
            return .orange
        } else {
            return .blue
        }
    }
    
    var body: some View {
        Button(action: { showingGoalsSheet = true }) {
            HStack(spacing: 12) {
                // Icône discrète
                Image(systemName: "target")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(progressColor)
                    .frame(width: 20)
                
                // Informations compactes
                HStack(spacing: 6) {
                    Text(String(format: "%.1f", todayConsumption))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary)
                    Text("/")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    Text(dailyGoal.formattedVolume())
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                // Barre de progression discrète
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.gray.opacity(0.12))
                            .frame(height: 4)
                        
                        RoundedRectangle(cornerRadius: 3)
                            .fill(progressColor)
                            .frame(width: max(4, geometry.size.width * max(0.02, displayProgress)), height: 4)
                            .animation(.spring(response: 0.5, dampingFraction: 0.7), value: displayProgress)
                    }
                }
                .frame(width: 60, height: 4)
                
                // Pourcentage discret
                Text(progress > 1.0 ? "\(Int(progress * 100))%" : "\(Int(displayProgress * 100))%")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(progressColor)
                    .frame(width: 45, alignment: .trailing)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.customSecondaryGroupedBackground.opacity(0.5))
            )
        }
        .sheet(isPresented: $showingGoalsSheet) {
            NavigationStack {
                GoalsView()
                    .environmentObject(dataManager)
            }
        }
        .onAppear {
            refreshDate = Date()
            updateConsumption()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            // Rafraîchir quand l'app devient active (au cas où le jour aurait changé)
            let calendar = Calendar.current
            let now = Date()
            if !calendar.isDate(refreshDate, inSameDayAs: now) {
                refreshDate = now
                updateConsumption()
            } else {
                updateConsumption()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("QuickActionPerformed"))) { _ in
            refreshDate = Date()
            updateConsumption()
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
            // Vérifier chaque minute si le jour a changé
            let calendar = Calendar.current
            let now = Date()
            if !calendar.isDate(refreshDate, inSameDayAs: now) {
                refreshDate = now
                updateConsumption()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            // Mise à jour immédiate quand le jour change (à minuit)
            refreshDate = Date()
            updateConsumption()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TankStateChanged"))) { _ in
            // Mise à jour immédiate quand le tank est vidé ou rempli
            updateConsumption()
        }
    }
}

#Preview {
    DashboardView()
        .environmentObject(DataManager.shared)
}

