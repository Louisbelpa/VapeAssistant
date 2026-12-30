import SwiftUI

struct ContentView: View {
    @EnvironmentObject var dataManager: DataManager
    @StateObject var tutorialManager = TutorialManager.shared
    @State private var selectedTab = 0
    @State private var showingFillSheet = false
    @State private var showingEmptySheet = false
    @State private var showingOnboarding = false
    
    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView()
                .tabItem {
                    Label("Accueil", systemImage: "drop.halffull")
                }
                .tag(0)
            
            ConsumptionView()
                .tabItem {
                    Label("Suivi", systemImage: "chart.bar.fill")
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
            
            MoreView()
                .tabItem {
                    Label("Réglages", systemImage: "slider.horizontal.3")
                }
                .tag(3)
        }
        .tint(Theme.accent)
        .onChange(of: dataManager.refillRequested, initial: true) { _, requested in
            if requested { selectedTab = 0 }
        }
        .background(Color.customGroupedBackground)
        .environmentObject(tutorialManager)
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenFillTank"))) { _ in
            selectedTab = 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                showingFillSheet = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenEmptyTank"))) { _ in
            selectedTab = 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                showingEmptySheet = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("NavigateToConsumptionTab"))) { _ in
            selectedTab = 1
        }
        .fullScreenCover(isPresented: $showingOnboarding) {
            OnboardingFlow { showingOnboarding = false }
                .environmentObject(dataManager)
        }
        .onAppear {
            showingOnboarding = !dataManager.settings.hasCompletedOnboarding
        }
    }
}


struct MoreView: View {
    @EnvironmentObject var dataManager: DataManager
    @EnvironmentObject var tutorialManager: TutorialManager
    @State private var tipsReset = false
    @State private var showingSetup = false
    
    var body: some View {
        NavigationStack {
            ThemedList {
                // Section Consommation
                Section {
                    NavigationLink {
                        GoalsView()
                            .environmentObject(dataManager)
                    } label: {
                        HStack {
                        Label("Objectifs", systemImage: "target")
                            Spacer()
                            if dataManager.isOverDailyGoal() || dataManager.isOverWeeklyGoal() {
                                Image(systemName: "exclamationmark.circle.fill")
                                    .foregroundColor(Theme.warning)
                            }
                        }
                    }
                } header: {
                    Text("Consommation")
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
                                    .background(Theme.barOver)
                                    .foregroundColor(.white)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    
                    Toggle(isOn: Binding(
                        get: { dataManager.settings.lowStockAlertEnabled },
                        set: { isOn in
                            dataManager.settings.lowStockAlertEnabled = isOn
                            dataManager.saveDataIfNeeded()
                            if isOn {
                                // Programmés en quittant l'app, une fois l'autorisation accordée
                                dataManager.requestNotificationPermissionIfNeeded()
                            } else {
                                dataManager.scheduleReminders()
                            }
                        }
                    )) {
                        Label("Rappels", systemImage: "bell")
                    }
                } header: {
                    Text("Alertes")
                } footer: {
                    Text("Résistance à changer et stock bas, à 10 h.")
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
                        Label("Tank et résistance", systemImage: "gearshape.fill")
                    }
                    Button { showingSetup = true } label: {
                        Label("Configuration guidée", systemImage: "list.bullet.clipboard")
                    }
                } header: {
                    Text("Matériel")
                } footer: {
                    Text("Reprend pas à pas : tank, liquides, réserves, objectif et rappels.")
                }
                
                Section {
                    NavigationLink {
                        FAQView()
                    } label: {
                        Label("Questions", systemImage: "questionmark.circle")
                    }
                    NavigationLink {
                        PrivacyView()
                    } label: {
                        Label("Confidentialité", systemImage: "hand.raised")
                    }
                    Button {
                        tutorialManager.shouldShowTooltips = true
                        tutorialManager.resetTooltips()
                        tipsReset = true
                    } label: {
                        Label(tipsReset ? "Conseils réactivés" : "Revoir les conseils", systemImage: tipsReset ? "checkmark.circle" : "arrow.clockwise")
                    }
                    .disabled(tipsReset)
                } header: {
                    Text("Aide")
                }
            }
            .navigationTitle("Réglages")
            .fullScreenCover(isPresented: $showingSetup) {
                OnboardingFlow(isRedo: true) { showingSetup = false }
                    .environmentObject(dataManager)
            }
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(DataManager.shared)
}

