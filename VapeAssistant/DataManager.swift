import Foundation
import SwiftUI
import UIKit
import Combine
import UserNotifications

class DataManager: ObservableObject {
    static let shared = DataManager()
    
    @Published var liquids: [Liquid] = []
    @Published var resistances: [Resistance] = []
    @Published var cottons: [Cotton] = []
    @Published var liquidConsumptions: [LiquidConsumption] = []
    @Published var resistanceChanges: [ResistanceChange] = []
    @Published var settings: AppSettings = AppSettings()
    @Published var tankState: TankState = TankState()
    /// Remplissage demandé depuis l'icône de l'app, à confirmer sur l'accueil.
    @Published var refillRequested = false
    
    // Anciennes clés UserDefaults (pour migration)
    private let liquidsKey = "liquids"
    private let resistancesKey = "resistances"
    private let liquidConsumptionsKey = "liquidConsumptions"
    private let resistanceChangesKey = "resistanceChanges"
    private let settingsKey = "settings"
    private let tankStateKey = "tankState"
    
    // Cache des URLs pour éviter les recalculs
    private lazy var documentsPath: URL = {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }()
    
    // Fichier de sauvegarde dans Documents (mis en cache)
    private var dataFileURL: URL {
        documentsPath.appendingPathComponent("VapeAssistantData.json")
    }
    
    // Dossier pour les sauvegardes horodatées (mis en cache)
    private var backupsDirectoryURL: URL {
        documentsPath.appendingPathComponent("Backups", isDirectory: true)
    }
    
    // DateFormatter en singleton pour éviter les recréations
    private static let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    
    // Date de la dernière sauvegarde quotidienne
    private var lastDailyBackupDate: Date? {
        get {
            if let dateString = UserDefaults.standard.string(forKey: "lastDailyBackupDate"),
               let date = Self.iso8601Formatter.date(from: dateString) {
                return date
            }
            return nil
        }
        set {
            if let date = newValue {
                UserDefaults.standard.set(Self.iso8601Formatter.string(from: date), forKey: "lastDailyBackupDate")
            } else {
                UserDefaults.standard.removeObject(forKey: "lastDailyBackupDate")
            }
        }
    }
    
    // Timer pour sauvegarde automatique régulière (optimisé pour la batterie)
    private var autoSaveTimer: Timer?
    private let autoSaveInterval: TimeInterval = 300.0 // Sauvegarde toutes les 5 minutes (au lieu de 30s)
    
    // Dernière sauvegarde pour éviter les sauvegardes trop fréquentes
    private var lastSaveTime: Date = Date()
    private let minSaveInterval: TimeInterval = 10.0 // Minimum 10 secondes entre sauvegardes
    
    private init() {
        loadData()
        startAutoSave()
        setupAppLifecycleNotifications()
        
        // Vérifier si on doit faire une sauvegarde quotidienne au démarrage
        checkAndPerformDailyBackupIfNeeded()
    }
    
    // Vérifier et effectuer une sauvegarde quotidienne si nécessaire (en arrière-plan)
    private func checkAndPerformDailyBackupIfNeeded() {
        // Exécuter en arrière-plan pour ne pas bloquer le démarrage
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())
            
            // Si on n'a pas encore sauvegardé aujourd'hui, le faire maintenant
            if let lastBackup = self.lastDailyBackupDate {
                if !calendar.isDate(lastBackup, inSameDayAs: today) {
                    // Nouveau jour, sauvegarder
                    self.saveDailyBackup()
                }
            } else {
                // Première sauvegarde, créer une sauvegarde pour aujourd'hui
                self.saveDailyBackup()
            }
        }
    }
    
    deinit {
        stopAutoSave()
        NotificationCenter.default.removeObserver(self)
    }
    
    // Sauvegarde avec throttling pour éviter trop de sauvegardes
    func saveDataIfNeeded() {
        let now = Date()
        if now.timeIntervalSince(lastSaveTime) >= minSaveInterval {
            saveData()
            lastSaveTime = now
        }
    }
    
    // MARK: - Chargement et sauvegarde
    
    func loadData() {
        // Charger depuis Documents
        guard FileManager.default.fileExists(atPath: dataFileURL.path),
              let data = try? Data(contentsOf: dataFileURL) else {
            // Si pas de fichier, essayer UserDefaults
            loadFromUserDefaults()
            return
        }
        
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let appData = try? decoder.decode(AppData.self, from: data) else {
            // Si décodage échoue, essayer UserDefaults
            loadFromUserDefaults()
            return
        }
        
        // Mettre à jour sur le main thread (car @Published)
        liquids = appData.liquids
        resistances = appData.resistances
        cottons = appData.cottons
        liquidConsumptions = appData.liquidConsumptions
        resistanceChanges = appData.resistanceChanges
        settings = appData.settings
        tankState = appData.tankState
    }
    
    private func loadFromUserDefaults() {
        // Si pas de fichier, essayer de migrer depuis UserDefaults (ancien système)
        var hasData = false
        
        if let data = UserDefaults.standard.data(forKey: liquidsKey),
           let decoded = try? JSONDecoder().decode([Liquid].self, from: data) {
            liquids = decoded
            hasData = true
        }
        
        if let data = UserDefaults.standard.data(forKey: resistancesKey),
           let decoded = try? JSONDecoder().decode([Resistance].self, from: data) {
            resistances = decoded
            hasData = true
        }
        
        if let data = UserDefaults.standard.data(forKey: liquidConsumptionsKey),
           let decoded = try? JSONDecoder().decode([LiquidConsumption].self, from: data) {
            liquidConsumptions = decoded
            hasData = true
        }
        
        if let data = UserDefaults.standard.data(forKey: resistanceChangesKey),
           let decoded = try? JSONDecoder().decode([ResistanceChange].self, from: data) {
            resistanceChanges = decoded
            hasData = true
        }
        
        if let data = UserDefaults.standard.data(forKey: settingsKey),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = decoded
            hasData = true
        }
        
        if let data = UserDefaults.standard.data(forKey: tankStateKey),
           let decoded = try? JSONDecoder().decode(TankState.self, from: data) {
            tankState = decoded
            hasData = true
        }
        
        // Si des données ont été trouvées dans UserDefaults, migrer vers le fichier
        if hasData {
            saveData() // Sauvegarder dans le nouveau système
        }
    }
    
    func saveData() {
        // Préparer les données sur le thread principal
        let appData = AppData(
            liquids: liquids,
            resistances: resistances,
            cottons: cottons,
            liquidConsumptions: liquidConsumptions,
            resistanceChanges: resistanceChanges,
            settings: settings,
            tankState: tankState,
            exportDate: Date()
        )
        
        // Encoder sur le thread principal (rapide)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(appData) else {
            saveToUserDefaultsFallback()
            return
        }
        
        // Écrire le fichier en background pour ne pas bloquer l'UI
        let saveURL = dataFileURL
        
        DispatchQueue.global(qos: .utility).async { [weak self] in
            do {
                // S'assurer que le dossier parent existe
                let fileManager = FileManager.default
                let parentDirectory = saveURL.deletingLastPathComponent()
                if !fileManager.fileExists(atPath: parentDirectory.path) {
                    try fileManager.createDirectory(at: parentDirectory, withIntermediateDirectories: true, attributes: nil)
                }
                
                try data.write(to: saveURL, options: .atomic)
                
                // Forcer la synchronisation du système de fichiers
                if let fileHandle = try? FileHandle(forWritingTo: saveURL) {
                    try? fileHandle.synchronize()
                    try? fileHandle.close()
                }
                
                // Mettre à jour la date de modification
                try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: saveURL.path)
            } catch {
                // En cas d'erreur, essayer de sauvegarder dans UserDefaults en fallback (sur main thread)
                DispatchQueue.main.async {
                    self?.saveToUserDefaultsFallback()
                }
            }
        }
    }
    
    // MARK: - Sauvegarde automatique
    
    private func startAutoSave() {
        // Arrêter le timer existant s'il y en a un
        stopAutoSave()
        
        // Démarrer un nouveau timer optimisé (seulement quand l'app est active)
        autoSaveTimer = Timer.scheduledTimer(withTimeInterval: autoSaveInterval, repeats: true) { [weak self] _ in
            // Sauvegarder seulement si l'app est active (économise la batterie)
            if UIApplication.shared.applicationState == .active {
                self?.saveDataIfNeeded()
            }
        }
        
        // Ajouter au run loop en mode default (pas .common pour économiser la batterie)
        if let timer = autoSaveTimer {
            RunLoop.current.add(timer, forMode: .default)
        }
    }
    
    private func stopAutoSave() {
        autoSaveTimer?.invalidate()
        autoSaveTimer = nil
    }
    
    private func setupAppLifecycleNotifications() {
        // Sauvegarder quand l'app passe en arrière-plan
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationWillResignActive),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )
        
        // Sauvegarder quand l'app va être terminée
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationWillTerminate),
            name: UIApplication.willTerminateNotification,
            object: nil
        )
        
        // Sauvegarder quand l'app revient au premier plan
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
        
        // Sauvegarder quotidiennement à minuit
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(calendarDayChanged),
            name: .NSCalendarDayChanged,
            object: nil
        )
    }
    
    @objc private func applicationWillResignActive() {
        // Sauvegarder de manière synchrone quand l'app passe en arrière-plan
        // pour garantir que les données sont écrites avant la suspension
        saveDataSync()
    }
    
    @objc private func applicationWillTerminate() {
        // Sauvegarder immédiatement avant la fermeture
        stopAutoSave()
        saveDataSync()
    }
    
    @objc private func calendarDayChanged() {
        // Sauvegarder dans un fichier horodaté à minuit
        saveDailyBackup()
    }
    
    // Sauvegarde quotidienne dans un fichier horodaté
    private func saveDailyBackup() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        
        // Vérifier si on a déjà sauvegardé aujourd'hui
        if let lastBackup = lastDailyBackupDate,
           calendar.isDate(lastBackup, inSameDayAs: today) {
            return // Déjà sauvegardé aujourd'hui
        }
        
        // Préparer les données
        let appData = AppData(
            liquids: liquids,
            resistances: resistances,
            cottons: cottons,
            liquidConsumptions: liquidConsumptions,
            resistanceChanges: resistanceChanges,
            settings: settings,
            tankState: tankState,
            exportDate: Date()
        )
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(appData) else {
            return
        }
        
        // Créer le dossier Backups s'il n'existe pas
        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: backupsDirectoryURL, withIntermediateDirectories: true, attributes: nil)
        } catch {
            print("Erreur lors de la création du dossier Backups: \(error)")
            return
        }
        
        // Créer le nom de fichier avec la date (format: VapeAssistantData_2024-01-15.json)
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let dateString = dateFormatter.string(from: today)
        let backupFileName = "VapeAssistantData_\(dateString).json"
        let backupURL = backupsDirectoryURL.appendingPathComponent(backupFileName)
        
        // Sauvegarder en arrière-plan
        DispatchQueue.global(qos: .utility).async { [weak self] in
            do {
                // S'assurer que le dossier parent existe
                let fileManager = FileManager.default
                let parentDirectory = backupURL.deletingLastPathComponent()
                if !fileManager.fileExists(atPath: parentDirectory.path) {
                    try fileManager.createDirectory(at: parentDirectory, withIntermediateDirectories: true, attributes: nil)
                }
                
                try data.write(to: backupURL, options: .atomic)
                
                // Mettre à jour la date de dernière sauvegarde
                DispatchQueue.main.async {
                    self?.lastDailyBackupDate = today
                }
                
                // Nettoyer les anciennes sauvegardes (garder les 30 derniers jours)
                self?.cleanOldBackups(keepDays: 30)
            } catch {
                print("Erreur lors de la sauvegarde quotidienne: \(error)")
            }
        }
    }
    
    // Nettoyer les anciennes sauvegardes, garder seulement les N derniers jours
    private func cleanOldBackups(keepDays: Int) {
        let fileManager = FileManager.default
        guard let files = try? fileManager.contentsOfDirectory(at: backupsDirectoryURL, includingPropertiesForKeys: [.creationDateKey], options: []) else {
            return
        }
        
        // Filtrer seulement les fichiers de sauvegarde
        let backupFiles = files.filter { $0.lastPathComponent.hasPrefix("VapeAssistantData_") && $0.lastPathComponent.hasSuffix(".json") }
        
        // Trier par date de création (plus récent en premier)
        let sortedFiles = backupFiles.sorted { file1, file2 in
            guard let date1 = try? file1.resourceValues(forKeys: [.creationDateKey]).creationDate,
                  let date2 = try? file2.resourceValues(forKeys: [.creationDateKey]).creationDate else {
                return false
            }
            return date1 > date2
        }
        
        // Supprimer les fichiers au-delà de keepDays
        if sortedFiles.count > keepDays {
            let filesToDelete = sortedFiles.suffix(from: keepDays)
            for file in filesToDelete {
                try? fileManager.removeItem(at: file)
            }
        }
    }
    
    // Sauvegarde synchrone pour les cas critiques (background/terminate)
    private func saveDataSync() {
        let appData = AppData(
            liquids: liquids,
            resistances: resistances,
            cottons: cottons,
            liquidConsumptions: liquidConsumptions,
            resistanceChanges: resistanceChanges,
            settings: settings,
            tankState: tankState,
            exportDate: Date()
        )
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(appData) else {
            saveToUserDefaultsFallback()
            return
        }
        
        let saveURL = dataFileURL
        
        // Écrire de manière synchrone pour garantir l'écriture avant suspension
        do {
            // S'assurer que le dossier parent existe
            let fileManager = FileManager.default
            let parentDirectory = saveURL.deletingLastPathComponent()
            if !fileManager.fileExists(atPath: parentDirectory.path) {
                try fileManager.createDirectory(at: parentDirectory, withIntermediateDirectories: true, attributes: nil)
            }
            
            try data.write(to: saveURL, options: .atomic)
            synchronizeDocumentsFile()
        } catch {
            saveToUserDefaultsFallback()
        }
    }
    
    // Forcer la synchronisation du fichier
    private func synchronizeDocumentsFile() {
        let saveURL = dataFileURL
        if FileManager.default.fileExists(atPath: saveURL.path) {
            // Ouvrir le fichier en mode append pour synchroniser
            if let fileHandle = try? FileHandle(forWritingTo: saveURL) {
                try? fileHandle.synchronize()
                try? fileHandle.close()
            }
        }
    }
    
    @objc private func applicationDidBecomeActive() {
        // Ne pas recharger les données à chaque activation (elles sont déjà en mémoire)
        // Seulement redémarrer la sauvegarde automatique
        startAutoSave()
        
        // Sauvegarder seulement si nécessaire (pas à chaque activation)
        saveDataIfNeeded()
    }
    
    // Fallback vers UserDefaults en cas d'erreur avec le fichier
    private func saveToUserDefaultsFallback() {
        if let encoded = try? JSONEncoder().encode(liquids) {
            UserDefaults.standard.set(encoded, forKey: liquidsKey)
        }
        
        if let encoded = try? JSONEncoder().encode(resistances) {
            UserDefaults.standard.set(encoded, forKey: resistancesKey)
        }
        
        if let encoded = try? JSONEncoder().encode(liquidConsumptions) {
            UserDefaults.standard.set(encoded, forKey: liquidConsumptionsKey)
        }
        
        if let encoded = try? JSONEncoder().encode(resistanceChanges) {
            UserDefaults.standard.set(encoded, forKey: resistanceChangesKey)
        }
        
        if let encoded = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(encoded, forKey: settingsKey)
        }
        
        if let encoded = try? JSONEncoder().encode(tankState) {
            UserDefaults.standard.set(encoded, forKey: tankStateKey)
        }
    }
    
    // MARK: - Gestion des liquides
    
    func addLiquid(_ liquid: Liquid) {
        liquids.append(liquid)
        saveDataIfNeeded()
        scheduleReminders()
    }
    
    func updateLiquid(_ liquid: Liquid) {
        if let index = liquids.firstIndex(where: { $0.id == liquid.id }) {
            liquids[index] = liquid
            liquids[index].tidyStock()
            saveDataIfNeeded()
        }
    }
    
    func deleteLiquid(_ liquid: Liquid) {
        liquids.removeAll { $0.id == liquid.id }
        saveDataIfNeeded()
    }
    
    // MARK: - Gestion des résistances
    
    func addResistance(_ resistance: Resistance) {
        resistances.append(resistance)
        saveDataIfNeeded()
        scheduleReminders()
    }
    
    func updateResistance(_ resistance: Resistance) {
        if let index = resistances.firstIndex(where: { $0.id == resistance.id }) {
            resistances[index] = resistance
            saveDataIfNeeded()
        }
    }
    
    func deleteResistance(_ resistance: Resistance) {
        resistances.removeAll { $0.id == resistance.id }
        saveDataIfNeeded()
    }
    
    // MARK: - Gestion des cotons
    
    func addCotton(_ cotton: Cotton) {
        cottons.append(cotton)
        saveDataIfNeeded()
    }
    
    func updateCotton(_ cotton: Cotton) {
        if let index = cottons.firstIndex(where: { $0.id == cotton.id }) {
            cottons[index] = cotton
            saveDataIfNeeded()
        }
    }
    
    func deleteCotton(_ cotton: Cotton) {
        cottons.removeAll { $0.id == cotton.id }
        saveDataIfNeeded()
    }
    
    func totalCotons() -> Int {
        cottons.reduce(0) { $0 + $1.totalCotons }
    }
    
    func totalCottonBoxes() -> Int {
        cottons.reduce(0) { $0 + $1.boxCount }
    }
    
    /// Note un changement de résistance.
    /// - Parameter resistance: celle qui vient du stock (une pièce en est retirée), ou nil si elle n'y était pas.
    func recordResistanceChange(using resistance: Resistance?) {
        if let index = resistances.firstIndex(where: { $0.id == resistance?.id }), resistances[index].quantity > 0 {
            resistances[index].quantity -= 1
        }
        // Ce que la résistance retirée a vapoté, depuis sa pose ou depuis la première entrée
        let start = lastResistanceChange()?.date ?? liquidConsumptions.map(\.date).min()
        resistanceChanges.append(ResistanceChange(
            resistanceId: resistance?.id ?? UUID(),
            resistanceModel: resistance?.displayName ?? "Résistance",
            ohms: resistance?.ohms ?? 0,
            mlConsumed: start.map { totalConsumptionBetween(start: $0, end: Date()) } ?? 0
        ))
        saveDataIfNeeded()
        scheduleReminders()
    }
    
    /// Volume qu'une résistance tient d'habitude, à partir de deux changements notés.
    var usualResistanceVolume: Double? {
        let volumes = resistanceChanges.compactMap(\.mlConsumed).filter { $0 > 0 }
        return volumes.count < 2 ? nil : volumes.reduce(0, +) / Double(volumes.count)
    }
    
    /// Programme les rappels à venir. iOS les affiche même si l'app est fermée.
    func scheduleReminders() {
        let resistanceId = "resistance-change-alert", stockId = "low-stock-alert"
        let center = UNUserNotificationCenter.current()
        guard settings.lowStockAlertEnabled, settings.hasCompletedOnboarding else {
            center.removePendingNotificationRequests(withIdentifiers: [resistanceId, stockId])
            UserDefaults.standard.removeObject(forKey: "lastLowStockSignature")
            return
        }
        
        let calendar = Calendar.current
        center.removePendingNotificationRequests(withIdentifiers: [resistanceId])
        if let change = lastResistanceChange(),
           let day = calendar.date(byAdding: .day, value: settings.resistanceChangeInterval, to: change.date) {
            let days = settings.resistanceChangeInterval
            scheduleNotification(
                identifier: resistanceId,
                title: "Résistance à changer",
                body: "Elle a \(days) jour\(days > 1 ? "s" : ""). Notez le changement dans l’app.",
                on: day
            )
        }
        
        // Un seul rappel par liste de produits manquants, le lendemain
        let low = checkLowStock()
        let names = low.liquids.map(\.name)
            + (low.resistances.isEmpty ? [] : ["résistances"])
            + (low.cottons.isEmpty ? [] : ["cotons"])
        let signature = names.joined(separator: ", ")
        let signatureKey = "lastLowStockSignature"
        guard signature != UserDefaults.standard.string(forKey: signatureKey) ?? "" else { return }
        UserDefaults.standard.set(signature, forKey: signatureKey)
        center.removePendingNotificationRequests(withIdentifiers: [stockId])
        if !names.isEmpty, let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date()) {
            scheduleNotification(identifier: stockId, title: "Stock bas", body: "Bientôt à court : \(signature).", on: tomorrow)
        }
    }

    func requestNotificationPermissionIfNeeded() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { _, _ in }
        }
    }

    /// À 10 h le jour donné, sauf si ce moment est déjà passé.
    private func scheduleNotification(identifier: String, title: String, body: String, on day: Date) {
        let calendar = Calendar.current
        guard let date = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: day), date > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date),
            repeats: false
        )
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }
    
    // MARK: - Gestion de la consommation
    
    func addLiquidConsumption(_ consumption: LiquidConsumption) {
        liquidConsumptions.append(consumption)
        saveDataIfNeeded()
        
    }
    
    func deleteLiquidConsumption(_ consumption: LiquidConsumption) {
        liquidConsumptions.removeAll { $0.id == consumption.id }
        saveDataIfNeeded()
    }

    /// - Parameter liquid: le liquide vapoté, ou nil pour garder celui déjà noté.
    func updateLiquidConsumption(id: UUID, newDate: Date, newAmount: Double, liquid: Liquid?) {
        guard let index = liquidConsumptions.firstIndex(where: { $0.id == id }) else { return }
        liquidConsumptions[index].date = newDate
        liquidConsumptions[index].amount = max(0.1, newAmount)
        if let liquid, liquid.id != liquidConsumptions[index].liquidId {
            liquidConsumptions[index].liquidId = liquid.id
            liquidConsumptions[index].liquidName = liquid.fullName
            liquidConsumptions[index].nicotineStrength = liquid.nicotineStrength
        }
        saveDataIfNeeded()
        NotificationCenter.default.post(name: NSNotification.Name("QuickActionPerformed"), object: nil)
    }
    
    /// Ajoute une consommation oubliée.
    func addManualConsumption(date: Date, amount: Double, liquid: Liquid?) {
        liquidConsumptions.append(LiquidConsumption(
            date: date,
            liquidId: liquid?.id ?? UUID(),
            amount: amount,
            liquidName: liquid?.fullName ?? "Liquide",
            nicotineStrength: liquid?.nicotineStrength
        ))
        saveDataIfNeeded()
        
        // Notifier les vues pour qu'elles se rafraîchissent
        NotificationCenter.default.post(name: NSNotification.Name("QuickActionPerformed"), object: nil)
    }
    
    // Calcul de la consommation totale sur une période
    func totalConsumption(days: Int = 30) -> Double {
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        return liquidConsumptions
            .filter { $0.date >= cutoffDate }
            .reduce(0) { $0 + $1.amount }
    }
    
    /// Moyenne par jour pour les prévisions, 0 tant qu'il n'y a pas 3 jours complets de suivi.
    func averageDailyConsumption() -> Double {
        guard let first = liquidConsumptions.map(\.date).min() else { return 0 }
        let calendar = Calendar.current
        let elapsed = calendar.dateComponents([.day], from: calendar.startOfDay(for: first), to: calendar.startOfDay(for: Date())).day ?? 0
        return elapsed >= 3 ? recentDailyAverage() ?? 0 : 0
    }
    
    // Dernière résistance utilisée (optimisé : max au lieu de trier)
    func lastResistanceChange() -> ResistanceChange? {
        resistanceChanges.max(by: { $0.date < $1.date })
    }
    
    // Nombre de jours depuis le dernier changement de résistance
    func daysSinceLastResistanceChange() -> Int? {
        guard let lastChange = lastResistanceChange() else { return nil }
        return Calendar.current.dateComponents([.day], from: lastChange.date, to: Date()).day
    }
    
    // Mettre à jour la date d'un changement de résistance
    func updateResistanceChangeDate(resistanceChangeId: UUID, newDate: Date) {
        if let index = resistanceChanges.firstIndex(where: { $0.id == resistanceChangeId }) {
            resistanceChanges[index].date = newDate
            saveDataIfNeeded()
        }
    }
    
    // MARK: - Gestion du tank
    
    func emptyTank(amount: Double? = nil) {
        let amountToRecord = amount ?? tankState.currentAmount
        if amountToRecord > 0 {
            // Enregistrer la consommation avec la date de vidage (date actuelle)
            let consumption = LiquidConsumption(
                date: Date(),
                liquidId: tankState.currentLiquidId ?? UUID(),
                amount: amountToRecord,
                liquidName: tankState.currentLiquidName ?? "Liquide",
                nicotineStrength: currentLiquid?.nicotineStrength
            )
            liquidConsumptions.append(consumption)
            
        }
        
        if let amount = amount {
            // Vidage partiel
            tankState.currentAmount = max(0, tankState.currentAmount - amount)
            if tankState.currentAmount <= 0 {
                tankState.isEmpty = true
                tankState.fillDate = nil
                tankState.currentAmount = 0
            }
        } else {
            // Vidage complet
            tankState.isEmpty = true
            tankState.fillDate = nil
            tankState.currentAmount = 0
        }
        saveData()
        // Notifier les vues pour qu'elles se rafraîchissent immédiatement
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.objectWillChange.send()
            NotificationCenter.default.post(name: NSNotification.Name("TankStateChanged"), object: nil)
        }
    }
    
    /// Remplit le tank jusqu'à sa capacité.
    /// - Parameters:
    ///   - liquid: nouveau liquide, ou `nil` pour garder le liquide actuel.
    ///   - recordRemaining: `true` si le liquide restant a été vapoté et doit compter comme consommation.
    ///   - fromStock: `false` si le tank était déjà plein quand on a compté les fioles.
    func refillTank(with liquid: Liquid? = nil, recordRemaining: Bool, fromStock: Bool = true) {
        // On complète un même liquide ; pour en changer, le tank est d'abord vidé
        let changesLiquid = liquid != nil && liquid?.id != tankState.currentLiquidId
        let kept = recordRemaining || changesLiquid || tankState.isEmpty ? 0 : tankState.currentAmount
        
        if recordRemaining && !tankState.isEmpty && tankState.currentAmount > 0 {
            liquidConsumptions.append(
                LiquidConsumption(
                    date: Date(),
                    liquidId: tankState.currentLiquidId ?? UUID(),
                    amount: tankState.currentAmount,
                    liquidName: tankState.currentLiquidName ?? "Liquide",
                    nicotineStrength: currentLiquid?.nicotineStrength
                )
            )
        }
        
        if let liquid = liquid {
            tankState.currentLiquidId = liquid.id
            tankState.currentLiquidName = liquid.fullName
        }
        tankState.isEmpty = false
        tankState.fillDate = Date()
        tankState.currentAmount = settings.tankCapacity
        tankState.drawnFromStock = min(tankState.drawnFromStock ?? 0, kept)
        if fromStock { drawFromStock(settings.tankCapacity - kept) }
        saveData()
        notifyTankChanged()
    }
    
    /// Retire du stock ce qui vient d'être versé dans le tank.
    private func drawFromStock(_ amount: Double) {
        guard let index = liquids.firstIndex(where: { $0.id == tankState.currentLiquidId }) else { return }
        let taken = liquids[index].pour(amount)
        tankState.drawnFromStock = (tankState.drawnFromStock ?? 0) + taken
    }
    
    /// Corrige le liquide présent dans le tank, sans toucher au niveau ni à l'historique.
    /// Ce qui avait été pris dans la mauvaise fiole y retourne, et sort de la bonne.
    func setTankLiquid(_ liquid: Liquid) {
        let drawn = min(tankState.drawnFromStock ?? 0, tankState.currentAmount)
        if drawn > 0, let index = liquids.firstIndex(where: { $0.id == tankState.currentLiquidId }) {
            liquids[index].setTotalVolume(liquids[index].totalVolumeMl + drawn)
        }
        tankState.currentLiquidId = liquid.id
        tankState.currentLiquidName = liquid.fullName
        tankState.drawnFromStock = 0
        if drawn > 0 { drawFromStock(drawn) }
        saveData()
        notifyTankChanged()
    }
    
    /// Liquide en stock portant ce nom, avec ou sans la marque.
    func liquid(named name: String) -> Liquid? {
        liquids.first { $0.fullName == name || $0.name == name }
    }
    
    /// Liquide actuellement dans le tank, s'il existe toujours dans le stock.
    var currentLiquid: Liquid? {
        guard let id = tankState.currentLiquidId else { return nil }
        return liquids.first { $0.id == id }
    }
    
    // Notifier les vues pour qu'elles se rafraîchissent immédiatement
    private func notifyTankChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.objectWillChange.send()
            NotificationCenter.default.post(name: NSNotification.Name("TankStateChanged"), object: nil)
        }
    }
    
    // Ajouter une quantité au tank (pour le remplissage partiel)
    func addToTank(amount: Double) {
        // Ne jamais enregistrer de consommation lors du remplissage
        // La consommation n'est enregistrée que lors du vidage du tank (via emptyTank)
        let kept = tankState.isEmpty ? 0 : tankState.currentAmount
        let newAmount = min(tankState.currentAmount + amount, settings.tankCapacity)
        tankState.currentAmount = newAmount
        tankState.drawnFromStock = min(tankState.drawnFromStock ?? 0, kept)
        drawFromStock(newAmount - kept)
        tankState.isEmpty = false
        if tankState.fillDate == nil {
            tankState.fillDate = Date()
        }
        saveData()
    }
    
    // MARK: - Utilitaires
    
    // Obtenir toutes les marques de liquides uniques
    func uniqueBrands() -> [String] {
        Set(liquids.map(\.brand)).filter { !$0.isEmpty }.sorted()
    }
    
    /// Saveurs déjà écrites par l'utilisateur, y compris celles de liquides supprimés depuis.
    func knownFlavors() -> [String] {
        let brands = uniqueBrands()
        let past = liquidConsumptions.sorted { $0.date > $1.date }.compactMap { entry -> String? in
            if let brand = brands.first(where: { entry.liquidName.hasPrefix("\($0) - ") }) {
                return String(entry.liquidName.dropFirst(brand.count + 3))
            }
            // Marque inconnue : impossible de la séparer sûrement de la saveur
            return entry.liquidName.contains(" - ") || entry.liquidName == "Liquide" ? nil : entry.liquidName
        }
        var seen = Set<String>()
        return (liquids.reversed().map(\.name) + past).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }
    
    // Obtenir tous les taux de nicotine uniques (depuis les liquides + valeurs par défaut)
    func uniqueNicotineStrengths() -> [Double] {
        // Récupérer uniquement les taux uniques depuis les liquides existants
        let liquidStrengths = Set(liquids.compactMap { $0.nicotineStrength })
        
        // Trier et retourner uniquement les dosages présents dans le stock
        return Array(liquidStrengths).sorted()
    }
    
    // Retourne les types de nicotine présents dans le stock
    func availableNicotineTypes() -> (hasClassic: Bool, hasSalt: Bool) {
        let hasClassic = liquids.contains { !$0.isNicotineSalt }
        let hasSalt = liquids.contains { $0.isNicotineSalt }
        return (hasClassic, hasSalt)
    }
    
    // Statistiques supplémentaires
    func totalLiquidsInStock() -> Int {
        liquids.count
    }
    
    func totalResistancesInStock() -> Int {
        resistances.reduce(0) { $0 + $1.quantity }
    }
    
    // Total de fioles (volume contient le nombre de fioles)
    func totalVialsInStock() -> Int {
        liquids.reduce(0) { $0 + Int($1.volume) }
    }
    
    // Total de ml (utilise le volume réel si disponible, sinon 10ml par fiole par défaut)
    func totalMlInStock() -> Double {
        liquids.reduce(0) { $0 + $1.totalVolumeMl }
    }
    
    private func totalConsumptionBetween(start: Date, end: Date) -> Double {
        return liquidConsumptions
            .filter { $0.date >= start && $0.date <= end }
            .reduce(0) { $0 + $1.amount }
    }
    
    func mostUsedLiquid() -> (name: String, count: Int)? {
        let grouped = Dictionary(grouping: liquidConsumptions) { $0.liquidName }
        if let mostUsed = grouped.max(by: { $0.value.count < $1.value.count }) {
            return (mostUsed.key, mostUsed.value.count)
        }
        return nil
    }
}

