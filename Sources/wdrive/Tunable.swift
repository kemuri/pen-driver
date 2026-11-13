import Foundation

/// One tuning control: a slider over `range`, or a menu of `choices`.
struct TuningParameter<Tuning>: Identifiable {
    let key: String
    let title: String
    let keyPath: WritableKeyPath<Tuning, Double>
    let range: ClosedRange<Double>
    var step: Double?
    /// Shown as a menu of these instead of a slider; the value is the index.
    var choices: [String]?
    let format: (Double) -> String
    var id: String { key }

    static func choice(_ key: String, _ title: String, _ keyPath: WritableKeyPath<Tuning, Double>,
                       _ choices: [String]) -> TuningParameter {
        TuningParameter(key: key, title: title, keyPath: keyPath, range: 0...Double(choices.count - 1), step: 1,
                        choices: choices, format: { choices[min(max(Int($0), 0), choices.count - 1)] })
    }
}

/// Settings tuned live from a tuning window, and kept in the user defaults.
protocol Tunable: Equatable {
    init()
    static var sections: [(title: String, parameters: [TuningParameter<Self>])] { get }
}

extension Tunable {
    static var parameters: [TuningParameter<Self>] { sections.flatMap(\.parameters) }

    /// With every parameter inside its range.
    var clamped: Self {
        var t = self
        for p in Self.parameters { t[keyPath: p.keyPath] = min(max(t[keyPath: p.keyPath], p.range.lowerBound), p.range.upperBound) }
        return t
    }

    /// Stored by key, so renamed or added parameters fall back to their defaults.
    init(defaultsKey: String) {
        self.init()
        guard let saved = UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: Double] else { return }
        for p in Self.parameters {
            if let v = saved[p.key] { self[keyPath: p.keyPath] = min(max(v, p.range.lowerBound), p.range.upperBound) }
        }
    }

    func save(defaultsKey: String) {
        let values = Dictionary(uniqueKeysWithValues: Self.parameters.map { ($0.key, self[keyPath: $0.keyPath]) })
        UserDefaults.standard.set(values, forKey: defaultsKey)
    }
}
