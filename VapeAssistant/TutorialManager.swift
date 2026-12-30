import Foundation
import SwiftUI

// MARK: - Coach Mark Data

struct CoachMark: Identifiable, Equatable {
    let id: String
    let icon: String
    let title: String
    let description: String
    let gesture: String // e.g. "Long press", "Swipe", "Tap"
}

struct ScreenCoachMarks {
    static let dashboard: [CoachMark] = [
        CoachMark(
            id: "dashboard_drag_level",
            icon: "arrow.up.and.down",
            title: "Votre tank à l'écran",
            description: "Faites glisser la poignée jusqu'au niveau restant, puis enregistrez : la différence compte comme consommation.",
            gesture: "Glisser"
        ),
        CoachMark(
            id: "dashboard_refill",
            icon: "drop.fill",
            title: "Remplir ou changer",
            description: "Remplissez en un geste, ou choisissez un autre liquide. S'il en reste, l'app demande s'il a été vapoté.",
            gesture: "Toucher"
        ),
        CoachMark(
            id: "dashboard_tap_stats",
            icon: "target",
            title: "Votre journée",
            description: "Touchez cette ligne pour voir et modifier vos objectifs.",
            gesture: "Toucher"
        ),
    ]
    
    static let history: [CoachMark] = [
        CoachMark(
            id: "history_tap_edit",
            icon: "pencil.circle.fill",
            title: "Modifier une entrée",
            description: "Touchez une ligne de consommation pour modifier sa date, quantité ou liquide.",
            gesture: "Toucher"
        ),
        CoachMark(
            id: "history_swipe_delete",
            icon: "hand.draw.fill",
            title: "Supprimer une entrée",
            description: "Glissez vers la gauche sur une entrée pour la supprimer.",
            gesture: "Glisser à gauche"
        ),
        CoachMark(
            id: "history_search",
            icon: "magnifyingglass",
            title: "Rechercher",
            description: "Tirez la liste vers le bas pour faire apparaître la barre de recherche.",
            gesture: "Tirer vers le bas"
        ),
    ]
    
    static let stock: [CoachMark] = [
        CoachMark(
            id: "stock_swipe_fav",
            icon: "star.fill",
            title: "Ajouter aux favoris",
            description: "Glissez vers la droite sur un liquide pour le mettre en favori.",
            gesture: "Glisser à droite"
        ),
        CoachMark(
            id: "stock_swipe_delete",
            icon: "hand.draw.fill",
            title: "Supprimer un article",
            description: "Glissez vers la gauche sur un article pour le supprimer.",
            gesture: "Glisser à gauche"
        ),
    ]
}

// MARK: - Tutorial Manager

class TutorialManager: ObservableObject {
    static let shared = TutorialManager()
    
    @Published var completedTooltips: Set<String> = []
    @Published var shouldShowTooltips: Bool = true
    @Published var isShowingTutorialMenu: Bool = false
    @Published var spotlightFrames: [String: CGRect] = [:]
    
    private let userDefaults = UserDefaults.standard
    private let completedKey = "TooltipCompletedIDs"
    private let enabledKey = "TooltipEnabled"
    
    private init() {
        loadState()
    }
    
    func hasCompleted(_ id: String) -> Bool {
        completedTooltips.contains(id)
    }
    
    func hasCompletedScreen(_ marks: [CoachMark]) -> Bool {
        marks.allSatisfy { completedTooltips.contains($0.id) }
    }
    
    func markTooltipShown(_ id: String) {
        completedTooltips.insert(id)
        saveState()
    }
    
    func enableTooltips() {
        shouldShowTooltips = true
        resetTooltips()
        saveState()
    }
    
    func disableTooltips() {
        shouldShowTooltips = false
        saveState()
    }
    
    func resetTooltips() {
        completedTooltips.removeAll()
        saveState()
    }
    
    func allTooltipsCompleted() -> Bool {
        let allIds = (ScreenCoachMarks.dashboard + ScreenCoachMarks.history + ScreenCoachMarks.stock).map(\.id)
        return allIds.allSatisfy { completedTooltips.contains($0) }
    }
    
    private func loadState() {
        if let data = userDefaults.data(forKey: completedKey),
           let ids = try? JSONDecoder().decode(Set<String>.self, from: data) {
            completedTooltips = ids
        }
        shouldShowTooltips = userDefaults.object(forKey: enabledKey) as? Bool ?? true
    }
    
    func saveState() {
        if let data = try? JSONEncoder().encode(completedTooltips) {
            userDefaults.set(data, forKey: completedKey)
        }
        userDefaults.set(shouldShowTooltips, forKey: enabledKey)
    }
}

// MARK: - Spotlight Tag Modifier

struct SpotlightTagModifier: ViewModifier {
    let id: String
    @EnvironmentObject var tutorialManager: TutorialManager
    
    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear {
                            if !id.isEmpty {
                                tutorialManager.spotlightFrames[id] = geo.frame(in: .global)
                            }
                        }
                        .onChange(of: geo.frame(in: .global)) { _, newFrame in
                            if !id.isEmpty {
                                tutorialManager.spotlightFrames[id] = newFrame
                            }
                        }
                }
            )
    }
}

extension View {
    func spotlightTag(_ id: String) -> some View {
        modifier(SpotlightTagModifier(id: id))
    }
}

// MARK: - Spotlight Cutout Shape

struct SpotlightCutout: Shape {
    let highlight: CGRect
    let cornerRadius: CGFloat
    
    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        let insetRect = highlight.insetBy(dx: -6, dy: -6)
        let rounded = Path(roundedRect: insetRect, cornerRadius: cornerRadius)
        path.addPath(rounded)
        return path
    }
}

// MARK: - Coach Mark Overlay View

struct CoachMarkOverlay: View {
    let coachMarks: [CoachMark]
    @EnvironmentObject var tutorialManager: TutorialManager
    @EnvironmentObject var dataManager: DataManager
    @State private var isVisible = false
    @State private var isOnScreen = false
    
    private var pendingMarks: [CoachMark] {
        coachMarks.filter { !tutorialManager.hasCompleted($0.id) }
    }
    
    private var shouldShow: Bool {
        tutorialManager.shouldShowTooltips && !pendingMarks.isEmpty && isVisible
    }
    
    /// Les conseils montrent les produits de la personne : ils attendent qu'il y en ait.
    private var hasContent: Bool {
        coachMarks == ScreenCoachMarks.history ? !dataManager.liquidConsumptions.isEmpty : !dataManager.liquids.isEmpty
    }
    
    private var currentHighlight: CGRect? {
        guard shouldShow else { return nil }
        let mark = pendingMarks[0]
        return tutorialManager.spotlightFrames[mark.id]
    }
    
    private var cardAtTop: Bool {
        guard let rect = currentHighlight else { return false }
        return rect.midY > UIScreen.main.bounds.height * 0.5
    }
    
    var body: some View {
        ZStack {
            if shouldShow {
                // Dim overlay with cutout
                if let highlight = currentHighlight {
                    SpotlightCutout(highlight: highlight, cornerRadius: 14)
                        .fill(style: FillStyle(eoFill: true))
                        .foregroundColor(.black.opacity(0.55))
                        .ignoresSafeArea()
                        .onTapGesture { advance() }
                    
                    // Glow ring around highlighted element
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Theme.accent.opacity(0.6), lineWidth: 2)
                        .frame(width: highlight.width + 12, height: highlight.height + 12)
                        .position(x: highlight.midX, y: highlight.midY)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                } else {
                    Color.black.opacity(0.55)
                        .ignoresSafeArea()
                        .onTapGesture { advance() }
                }
                
                // Coach card
                let mark = pendingMarks[0]
                
                VStack {
                    if cardAtTop {
                        coachCard(mark: mark)
                            .padding(.top, 60)
                        Spacer()
                    } else {
                        Spacer()
                        coachCard(mark: mark)
                            .padding(.bottom, 40)
                    }
                }
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: shouldShow)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: pendingMarks.count)
        .onAppear {
            isOnScreen = true
            // Jamais derrière l'onboarding
            guard dataManager.settings.hasCompletedOnboarding, hasContent,
                  tutorialManager.shouldShowTooltips && !pendingMarks.isEmpty else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                guard isOnScreen, tutorialManager.shouldShowTooltips, !pendingMarks.isEmpty else { return }
                isVisible = true
            }
        }
        .onDisappear {
            isOnScreen = false
            isVisible = false
        }
    }
    
    @ViewBuilder
    private func coachCard(mark: CoachMark) -> some View {
        VStack(spacing: 16) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: mark.icon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Theme.onInk)
                        .frame(width: 28, height: 28)
                        .background(Theme.ink)
                        .clipShape(Circle())
                    
                    Text(mark.gesture)
                        .font(.caption.weight(.bold))
                        .foregroundColor(Theme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Theme.accent.opacity(0.1))
                        .cornerRadius(6)
                }
                
                Spacer()
                
                Text("\(coachMarks.count - pendingMarks.count + 1)/\(coachMarks.count)")
                    .font(.caption2.weight(.medium))
                    .foregroundColor(Theme.muted)
            }
            
            VStack(alignment: .leading, spacing: 6) {
                Text(mark.title)
                    .font(.headline)
                Text(mark.description)
                    .font(.subheadline)
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            
            HStack(spacing: 12) {
                Button(action: dismissAll) {
                    Text("Passer tout")
                        .font(.subheadline)
                        .foregroundColor(Theme.muted)
                }
                
                Spacer()
                
                Button(action: advance) {
                    HStack(spacing: 4) {
                        Text(pendingMarks.count > 1 ? "Suivant" : "Compris !")
                            .lineLimit(1)
                            .fixedSize()
                            .font(.subheadline.weight(.semibold))
                        if pendingMarks.count > 1 {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                        }
                    }
                    .foregroundColor(Theme.onInk)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Theme.ink)
                    .cornerRadius(10)
                }
            }
        }
        .padding(20)
        .background(Theme.surface)
        .cornerRadius(20)
        .padding(.horizontal, 20)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
    
    private func advance() {
        guard let mark = pendingMarks.first else { return }
        // Un conseil vu quitte la liste : le suivant devient le premier
        let isLast = pendingMarks.count == 1
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            tutorialManager.markTooltipShown(mark.id)
        }
        
        if isLast {
            withAnimation(.easeIn(duration: 0.2)) {
                isVisible = false
            }
        }
        
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }
    
    private func dismissAll() {
        for mark in pendingMarks {
            tutorialManager.markTooltipShown(mark.id)
        }
        withAnimation(.easeIn(duration: 0.2)) {
            isVisible = false
        }
    }
}

// MARK: - View Extension

extension View {
    func coachMarks(_ marks: [CoachMark]) -> some View {
        self.overlay {
            CoachMarkOverlay(coachMarks: marks)
        }
    }
}

// MARK: - Aide

struct FAQView: View {
    private let items: [(question: String, answer: String)] = [
        ("Comment noter ce que j’ai vapoté ?", "Sur l’Accueil, glissez la poignée ronde jusqu’au niveau restant, puis touchez Enregistrer. La différence s’ajoute à votre journée."),
        ("À quoi sert « Remplir » ?", "Il remet le tank au maximum. S’il restait du liquide, l’app demande si vous l’avez vapoté."),
        ("Comment ajouter un oubli ?", "Dans Suivi, ouvrez Historique, puis touchez +. Touchez une entrée pour corriger sa date, sa quantité ou son liquide."),
        ("Mon stock baisse-t-il tout seul ?", "Oui. Chaque remplissage du tank est retiré de la fiole en cours, puis de la suivante quand elle est vide. Pour corriger, ouvrez le liquide dans Stocks."),
        ("Comment noter un grand format avec boosters ?", "Dans Stocks, ajoutez un liquide de 50 ou 100 ml, puis indiquez le nombre de boosters. L’app calcule le dosage et la contenance après mélange."),
        ("Comment réduire ma consommation ?", "Dans Réglages, Objectifs, choisissez « Réduire peu à peu ». La limite quotidienne baisse un peu chaque semaine jusqu’à votre cible."),
        ("D’où viennent les prévisions ?", "De votre moyenne récente. Elles estiment combien de temps durera votre stock."),
        ("Comment arrêter les rappels ?", "Dans Réglages, désactivez « Rappels »."),
        ("Où sont mes données ?", "Uniquement sur cet iPhone. Pour les conserver ailleurs ou changer de téléphone, exportez-les depuis Réglages, Sauvegarde.")
    ]
    
    var body: some View {
        ThemedList {
            ForEach(items, id: \.question) { item in
                DisclosureGroup {
                    Text(item.answer)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                } label: {
                    Text(item.question)
                        .foregroundStyle(Theme.ink)
                }
            }
        }
        .navigationTitle("Questions")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PrivacyView: View {
    private let points: [(title: String, text: String)] = [
        ("Aucune collecte", "L’app n’a ni compte, ni publicité, ni outil de mesure. Elle n’envoie rien sur Internet."),
        ("Sur votre iPhone", "Votre consommation, vos stocks et vos objectifs sont enregistrés sur l’appareil. Ils peuvent figurer dans la sauvegarde iCloud de votre iPhone, si vous l’avez activée."),
        ("Vous gardez la main", "Un export ne part que là où vous l’envoyez. Supprimer l’app efface ses données de l’appareil.")
    ]
    
    var body: some View {
        ThemedList {
            ForEach(points, id: \.title) { point in
                VStack(alignment: .leading, spacing: 4) {
                    Text(point.title)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text(point.text)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Confidentialité")
        .navigationBarTitleDisplayMode(.inline)
    }
}
