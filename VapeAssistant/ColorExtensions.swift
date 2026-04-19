import SwiftUI
import Foundation

extension String {
    /// Parse un nombre décimal en gérant à la fois la virgule et le point comme séparateur décimal
    func toDouble() -> Double? {
        // Remplacer la virgule par un point pour le parsing
        let normalized = self.replacingOccurrences(of: ",", with: ".")
        // Supprimer les espaces
        let trimmed = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        // Parser avec le point
        return Double(trimmed)
    }
}

struct StepperTextField: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let unit: String
    
    @State private var textValue: String = ""
    @FocusState private var isFocused: Bool
    
    init(title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double = 0.1, unit: String = "") {
        self.title = title
        self._value = value
        self.range = range
        self.step = step
        self.unit = unit
    }
    
    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            HStack(spacing: 8) {
                Button(action: {
                    let newValue = max(range.lowerBound, value - step)
                    value = newValue
                    updateText()
                }) {
                    Image(systemName: "minus.circle.fill")
                        .foregroundColor(.blue)
                        .font(.title3)
                }
                .buttonStyle(.plain)
                
                HStack(spacing: 4) {
                    TextField("", text: $textValue)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .frame(width: 70)
                        .focused($isFocused)
                        .onChange(of: textValue) { _, newValue in
                            if let doubleValue = newValue.toDouble(), range.contains(doubleValue) {
                                value = doubleValue
                            }
                        }
                        .onChange(of: value) { _, _ in
                            if !isFocused {
                                updateText()
                            }
                        }
                        .onSubmit {
                            if let doubleValue = textValue.toDouble(), range.contains(doubleValue) {
                                value = doubleValue
                            } else {
                                updateText()
                            }
                            isFocused = false
                        }
                    
                    if !unit.isEmpty {
                        Text(unit)
                            .foregroundColor(.secondary)
                            .font(.subheadline)
                            .frame(minWidth: 20)
                    }
                }
                
                Button(action: {
                    let newValue = min(range.upperBound, value + step)
                    value = newValue
                    updateText()
                }) {
                    Image(systemName: "plus.circle.fill")
                        .foregroundColor(.blue)
                        .font(.title3)
                }
                .buttonStyle(.plain)
            }
        }
        .onAppear {
            updateText()
        }
    }
    
    private func updateText() {
        textValue = String(format: "%.1f", value)
    }
}

extension Color {
    // Fond personnalisé : mix noir et gris foncé en dark mode
    static var customBackground: Color {
        Color(UIColor { traitCollection in
            if traitCollection.userInterfaceStyle == .dark {
                // Mix noir et gris foncé (plus proche du noir mais avec une teinte grise)
                return UIColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1.0)
            } else {
                return UIColor.systemBackground
            }
        })
    }
    
    // Fond de groupe personnalisé : mix noir et gris foncé en dark mode
    static var customGroupedBackground: Color {
        Color(UIColor { traitCollection in
            if traitCollection.userInterfaceStyle == .dark {
                // Mix noir et gris foncé légèrement plus clair pour les groupes
                return UIColor(red: 0.06, green: 0.06, blue: 0.07, alpha: 1.0)
            } else {
                return UIColor.systemGroupedBackground
            }
        })
    }
    
    // Fond secondaire personnalisé
    static var customSecondaryGroupedBackground: Color {
        Color(UIColor { traitCollection in
            if traitCollection.userInterfaceStyle == .dark {
                // Mix noir et gris foncé pour les éléments secondaires (un peu plus clair)
                return UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0)
            } else {
                return UIColor.secondarySystemGroupedBackground
            }
        })
    }
}

// MARK: - Formatage des volumes
extension Double {
    /// Formate un volume en ml, en affichant en litres si >= 1000ml
    func formattedVolume() -> String {
        if self >= 1000 {
            let liters = self / 1000.0
            if liters.truncatingRemainder(dividingBy: 1) == 0 {
                return String(format: "%.0f L", liters)
            } else {
                return String(format: "%.1f L", liters)
            }
        } else {
            if self.truncatingRemainder(dividingBy: 1) == 0 {
                return String(format: "%.0f ml", self)
            } else {
                return String(format: "%.1f ml", self)
            }
        }
    }
}

