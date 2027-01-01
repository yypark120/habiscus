import Foundation

/// Water is stored in US fluid ounces. This is how it's shown.
enum WaterUnit: String, Codable, CaseIterable, Identifiable {
    case oz, metric, bottles
    var id: String { rawValue }
    var label: String { switch self { case .oz: "Ounces"; case .metric: "Millilitres"; case .bottles: "Bottles" } }

    static let mlPerOz = 29.5735
    static func ml(_ oz: Int) -> Int { Int((Double(oz) * mlPerOz / 10).rounded()) * 10 }
    static func bottles(_ oz: Int, _ bottle: Int) -> String {
        (Double(oz) / Double(max(bottle, 1))).formatted(.number.precision(.fractionLength(0...1)))
    }

    /// "60 oz", "1,770 mL" or "2 bottles".
    func text(_ oz: Int, bottle: Int) -> String {
        switch self {
        case .oz: return "\(oz) oz"
        case .metric: return "\(Self.ml(oz).formatted()) mL"
        case .bottles: let b = Self.bottles(oz, bottle); return b == "1" ? "1 bottle" : "\(b) bottles"
        }
    }
    static func part(_ oz: Int, of bottle: Int) -> (Double, String)? {
        [(0.25, "¼"), (1 / 3, "⅓"), (0.5, "½"), (2 / 3, "⅔"), (0.75, "¾")].first { oz == Int((Double(bottle) * $0.0).rounded()) }
    }
    /// For buttons: "½ bottle" reads better than "0.5 bottles", and "12 oz" better than "0.4 bottles".
    func sip(_ oz: Int, bottle: Int, metric: Bool = false) -> String {
        guard self == .bottles else { return text(oz, bottle: bottle) }
        if let p = Self.part(oz, of: bottle) { return "\(p.1) bottle" }
        return bottle > 0 && oz % bottle == 0 ? text(oz, bottle: bottle) : (metric ? WaterUnit.metric : .oz).text(oz, bottle: bottle)
    }
    func number(_ oz: Int, bottle: Int) -> String {
        switch self { case .oz: "\(oz)"; case .metric: Self.ml(oz).formatted(); case .bottles: Self.bottles(oz, bottle) }
    }
    /// The same amount in the other two units, for the small line under the total.
    func others(_ oz: Int, bottle: Int) -> String {
        Self.allCases.filter { $0 != self }.map { $0.text(oz, bottle: bottle) }.joined(separator: " · ")
    }
}
