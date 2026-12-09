import Foundation

/// 状態として保存できる乱数生成器。同じ seed なら同じずれ方を再現できる
/// (テストや、ウィジェット向けの将来予測で使う)。
public struct SplitMix64: RandomNumberGenerator, Codable, Equatable, Sendable {
    public var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// [0, 1) の一様乱数。
    public mutating func unit() -> Double {
        Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }

    /// 標準正規分布(Box–Muller)。
    public mutating func gaussian() -> Double {
        var u = unit()
        while u <= .ulpOfOne { u = unit() }
        let v = unit()
        return (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
    }
}
