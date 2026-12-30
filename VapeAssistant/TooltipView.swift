import SwiftUI

// Tooltip view for displaying contextual help
struct TooltipView: View {
    let text: String
    @State private var isShowing = false
    
    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "lightbulb.fill")
                        .font(.caption)
                        .foregroundColor(Theme.accent)
                    Text(text)
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                }
            }
            .padding(8)
            .background(Theme.accent.opacity(0.1))
            .cornerRadius(6)
            
            // Pointer
            Triangle()
                .fill(Theme.accent.opacity(0.1))
                .frame(width: 12, height: 6)
                .offset(y: -3)
        }
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

// Info button with tooltip
struct InfoButton: View {
    let tooltip: String
    @State private var showTooltip = false
    
    var body: some View {
        Button(action: { 
            withAnimation(.easeInOut(duration: 0.2)) {
                showTooltip.toggle()
            }
        }) {
            Image(systemName: "info.circle")
                .font(.caption)
                .foregroundColor(Theme.accent)
        }
        .popover(isPresented: $showTooltip) {
            TooltipView(text: tooltip)
                .padding()
                .presentationCompactAdaptation(.popover)
        }
    }
}

// Tooltip provider for tutorials
struct TutorialTooltip: Identifiable {
    let id: String
    let text: String
    let delay: Double
    
    static let onboardingTank = TutorialTooltip(
        id: "onboarding_tank",
        text: "La capacité de votre réservoir (atomiseur). Consultez ses spécifications.",
        delay: 0.5
    )
    
    static let onboardingResistance = TutorialTooltip(
        id: "onboarding_resistance",
        text: "Changez votre résistance régulièrement pour une meilleure expérience.",
        delay: 0.5
    )
    
    static let dashboardSelector = TutorialTooltip(
        id: "dashboard_selector",
        text: "Cliquez pour naviguer entre les jours et consulter vos données",
        delay: 1.0
    )
    
    static let dashboardWave = TutorialTooltip(
        id: "dashboard_wave",
        text: "Votre consommation du jour. La vague monte avec chaque action.",
        delay: 1.0
    )
    
    static let consumptionTabButton = TutorialTooltip(
        id: "consumption_tab",
        text: "Enregistrez rapidement vos consommations ici",
        delay: 1.0
    )
    
    static let stockTabButton = TutorialTooltip(
        id: "stock_tab",
        text: "Suivez vos stocks de liquide, résistances et cotons",
        delay: 1.0
    )
    
    static let goalsButton = TutorialTooltip(
        id: "goals_button",
        text: "Consultez votre progression par rapport à vos objectifs",
        delay: 1.0
    )
    
    static let predictionsButton = TutorialTooltip(
        id: "predictions_button",
        text: "Voyez quand votre stock s'épuisera",
        delay: 1.0
    )
}

// View modifier for showing tooltips on first launch
struct TooltipModifier: ViewModifier {
    let tooltip: TutorialTooltip
    @EnvironmentObject var tutorialManager: TutorialManager
    @State private var isShowing = false
    
    func body(content: Content) -> some View {
        content
            .onAppear {
                // Only show if tutorial hasn't been completed and tooltip hasn't been shown
                if !tutorialManager.completedTooltips.contains(tooltip.id) && tutorialManager.shouldShowTooltips {
                    DispatchQueue.main.asyncAfter(deadline: .now() + tooltip.delay) {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            isShowing = true
                        }
                    }
                }
            }
            .popover(isPresented: $isShowing) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        TooltipView(text: tooltip.text)
                        Spacer()
                        Button("Compris") {
                            withAnimation {
                                isShowing = false
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                tutorialManager.markTooltipShown(tooltip.id)
                            }
                        }
                        .font(.caption)
                        .foregroundColor(Theme.accent)
                    }
                }
                .padding()
                .presentationCompactAdaptation(.popover)
            }
    }
}

extension View {
    func tooltip(_ tooltip: TutorialTooltip) -> some View {
        modifier(TooltipModifier(tooltip: tooltip))
    }
}
