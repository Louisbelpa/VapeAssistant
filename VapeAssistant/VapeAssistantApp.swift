import SwiftUI
import UIKit

// SceneDelegate pour gérer les Quick Actions quand l'app est déjà ouverte
class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        if let appDelegate = AppDelegate.shared {
            appDelegate.handleQuickAction(type: shortcutItem.type)
        }
        completionHandler(true)
    }
}

// AppDelegate pour gérer les Quick Actions
class AppDelegate: NSObject, UIApplicationDelegate {
    static var shared: AppDelegate?
    
    var pendingQuickAction: String?
    
    override init() {
        super.init()
        AppDelegate.shared = self
    }
    
    func application(_ application: UIApplication, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        pendingQuickAction = shortcutItem.type
        
        DispatchQueue.main.async { [weak self] in
            self?.handleQuickAction(type: shortcutItem.type)
        }
        
        completionHandler(true)
    }
    
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let shortcutItem = options.shortcutItem {
            pendingQuickAction = shortcutItem.type
        }
        
        let configuration = UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
    
    func handleQuickAction(type: String) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.handleQuickAction(type: type)
            }
            return
        }
        
        // S'assurer que DataManager est initialisé
        let dataManager = DataManager.shared
        
        switch type {
        case "com.vapeassistant.emptyTank":
            if !dataManager.tankState.isEmpty {
                dataManager.emptyTank()
                dataManager.saveData()
                
                let generator = UINotificationFeedbackGenerator()
                generator.notificationOccurred(.success)
            } else {
                let generator = UINotificationFeedbackGenerator()
                generator.notificationOccurred(.warning)
            }
            
        case "com.vapeassistant.fillTank":
            if dataManager.tankState.isEmpty {
                dataManager.refillTank(recordRemaining: false)
            } else {
                // Il reste du liquide : l'accueil demande s'il a été vapoté
                dataManager.refillRequested = true
            }
            
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            
        default:
            break
        }
        
        updateQuickActions()
        NotificationCenter.default.post(name: NSNotification.Name("QuickActionPerformed"), object: nil, userInfo: ["type": type])
        
        DispatchQueue.main.async {
            dataManager.objectWillChange.send()
        }
    }
    
    func updateQuickActions() {
        let dataManager = DataManager.shared
        var shortcutItems: [UIApplicationShortcutItem] = []
        
        let emptyIcon = UIApplicationShortcutIcon(systemImageName: "drop.triangle")
        let emptyAction = UIApplicationShortcutItem(
            type: "com.vapeassistant.emptyTank",
            localizedTitle: "Vider le tank",
            localizedSubtitle: dataManager.tankState.isEmpty ? "Tank vide" : dataManager.tankState.currentAmount.formattedVolume(),
            icon: emptyIcon,
            userInfo: nil
        )
        shortcutItems.append(emptyAction)
        
        let fillIcon = UIApplicationShortcutIcon(systemImageName: "drop.fill")
        let fillAction = UIApplicationShortcutItem(
            type: "com.vapeassistant.fillTank",
            localizedTitle: "Remplir le tank",
            localizedSubtitle: "Capacité: \(dataManager.settings.tankCapacity.formattedVolume())",
            icon: fillIcon,
            userInfo: nil
        )
        shortcutItems.append(fillAction)
        
        UIApplication.shared.shortcutItems = shortcutItems
    }
}

@main
struct VapeAssistantApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var dataManager = DataManager.shared
    @State private var lastResetDate: Date?
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(dataManager)
                .onAppear {
                    dataManager.scheduleReminders()
                    
                    if let pendingAction = appDelegate.pendingQuickAction {
                        appDelegate.handleQuickAction(type: pendingAction)
                        appDelegate.pendingQuickAction = nil
                    }
                    
                    appDelegate.updateQuickActions()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                    if let pendingAction = appDelegate.pendingQuickAction {
                        appDelegate.handleQuickAction(type: pendingAction)
                        appDelegate.pendingQuickAction = nil
                    }

                    dataManager.scheduleReminders()
                    appDelegate.updateQuickActions()
                    }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                    dataManager.scheduleReminders()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                    appDelegate.updateQuickActions()
                }
        }
    }
}

