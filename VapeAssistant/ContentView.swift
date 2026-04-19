import SwiftUI

struct ContentView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var selectedTab = 0
    @State private var showingFillSheet = false
    @State private var showingEmptySheet = false
    
    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView()
                .tabItem {
                    Label("Accueil", systemImage: "house.fill")
                }
                .tag(0)
            
            ConsumptionView()
                .tabItem {
                    Label("Consommation", systemImage: "drop.fill")
                }
                .tag(1)
                .sheet(isPresented: $showingFillSheet) {
                    FillTankSheet()
                }
                .sheet(isPresented: $showingEmptySheet) {
                    EmptyTankSheet()
                }
            
            StockView()
                .tabItem {
                    Label("Stocks", systemImage: "archivebox.fill")
                }
                .tag(2)
            
            if dataManager.settings.enableChallenges {
                ChallengesView()
                    .tabItem {
                        Label("Défis", systemImage: "trophy.fill")
                    }
                    .tag(3)
            }
            
            MoreView()
                .tabItem {
                    Label("Paramètres", systemImage: "gearshape.fill")
                }
                .tag(dataManager.settings.enableChallenges ? 4 : 3)
        }
        .onChange(of: dataManager.settings.enableChallenges) { _, isEnabled in
            // Si les défis sont désactivés et qu'on était sur l'onglet Défis (tag 3), aller aux Paramètres
            if !isEnabled && selectedTab == 3 {
                selectedTab = 3 // Paramètres devient tag 3 quand les défis sont désactivés
            }
        }
        .tint(.blue) // Couleur d'accent cohérente
        .background(Color.customGroupedBackground)
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenFillTank"))) { _ in
            selectedTab = 1 // Aller à l'onglet Consommation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                showingFillSheet = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenEmptyTank"))) { _ in
            selectedTab = 1 // Aller à l'onglet Consommation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                showingEmptySheet = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("NavigateToConsumptionTab"))) { _ in
            selectedTab = 1 // Aller à l'onglet Consommation
        }
    }
}

struct MoreView: View {
    @EnvironmentObject var dataManager: DataManager
    
    var body: some View {
        NavigationStack {
            List {
                // Section Statistiques rapides
                Section {
                    NavigationLink {
                        PredictionsView()
                            .environmentObject(dataManager)
                    } label: {
                        HStack {
                            Label("Prédictions", systemImage: "chart.line.uptrend.xyaxis")
                            Spacer()
                            if dataManager.estimatedDaysUntilResistanceChange() != nil || 
                               dataManager.estimatedDaysUntilLiquidRunsOut() != nil {
                                Image(systemName: "circle.fill")
                                    .font(.system(size: 8))
                                    .foregroundColor(.blue)
                            }
                        }
                    }
                    
                    NavigationLink {
                        GoalsView()
                            .environmentObject(dataManager)
                    } label: {
                        HStack {
                        Label("Objectifs", systemImage: "target")
                            Spacer()
                            if dataManager.isOverDailyGoal() || dataManager.isOverWeeklyGoal() {
                                Image(systemName: "exclamationmark.circle.fill")
                                    .foregroundColor(.orange)
                            }
                        }
                    }
                } header: {
                    Text("Statistiques")
                }
                
                // Section Alertes
                Section {
                    NavigationLink {
                        LowStockView()
                            .environmentObject(dataManager)
                    } label: {
                        HStack {
                        Label("Stock bas", systemImage: "exclamationmark.triangle.fill")
                            Spacer()
                            let lowStock = dataManager.checkLowStock()
                            if !lowStock.liquids.isEmpty || !lowStock.resistances.isEmpty || !lowStock.cottons.isEmpty {
                                Text("\(lowStock.liquids.count + lowStock.resistances.count + lowStock.cottons.count)")
                                    .font(.caption)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.orange)
                                    .foregroundColor(.white)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                } header: {
                    Text("Alertes")
                }
                
                // Section Données
                Section {
                    NavigationLink {
                        ExportImportView()
                            .environmentObject(dataManager)
                    } label: {
                        Label("Sauvegarde", systemImage: "square.and.arrow.down")
                    }
                } header: {
                    Text("Données")
                }
                
                // Section Paramètres
                Section {
                    NavigationLink {
                        SettingsView()
                            .environmentObject(dataManager)
                    } label: {
                        Label("Paramètres", systemImage: "gearshape.fill")
                    }
                }
            }
            .navigationTitle("Paramètres")
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(DataManager.shared)
}

