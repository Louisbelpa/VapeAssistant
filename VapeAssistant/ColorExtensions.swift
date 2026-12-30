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
                        .accessibilityLabel("Diminuer \(title.lowercased())")
                        .foregroundColor(Theme.accent)
                        .font(.title3)
                }
                .buttonStyle(.plain)
                
                HStack(spacing: 4) {
                    TextField("", text: $textValue)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .frame(minWidth: 50)
                        .fixedSize(horizontal: true, vertical: false)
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
                            .foregroundColor(Theme.muted)
                            .font(.caption)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                
                Button(action: {
                    let newValue = min(range.upperBound, value + step)
                    value = newValue
                    updateText()
                }) {
                    Image(systemName: "plus.circle.fill")
                        .accessibilityLabel("Augmenter \(title.lowercased())")
                        .foregroundColor(Theme.accent)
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
        textValue = String(format: "%.1f", locale: Locale(identifier: "fr_FR"), value)
    }
}

extension Color {
    static var customBackground: Color { Theme.surface }
    static var customGroupedBackground: Color { Theme.ground }
    static var customSecondaryGroupedBackground: Color { Theme.surface }
}

// MARK: - Formatage des volumes
extension Double {
    private static let frenchLocale = Locale(identifier: "fr_FR")
    
    /// Nombre avec virgule, sans décimale inutile (ex : 3,2 ou 5)
    func formattedNumber() -> String {
        let rounded = (self * 10).rounded() / 10
        let format = rounded.truncatingRemainder(dividingBy: 1) == 0 ? "%.0f" : "%.1f"
        return String(format: format, locale: Self.frenchLocale, rounded)
    }
    
    /// Formate un volume en ml, en affichant en litres si >= 1000ml
    func formattedVolume() -> String {
        self >= 1000 ? "\((self / 1000).formattedNumber()) L" : "\(formattedNumber()) ml"
    }
}
