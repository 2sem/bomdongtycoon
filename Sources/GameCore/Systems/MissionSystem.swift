import Foundation

public enum MissionBlock: Equatable {
    case needsRating(Double)
}

public enum MissionSystem {
    public static let missionsPerDay = 3
    public static let minimumReward: Double = 100
    public static let rewardSeconds: Double = 300
    /// Floor window for the earn target; the target also scales to `earnTargetRateSeconds` of live income.
    public static let earnTargetSeconds: Double = 120
    public static let earnTargetRateSeconds: Double = 240
    /// Paid for finishing all of a day's missions, in single rewards.
    public static let dailyBonusMultiplier: Double = 2
    /// Cooldown before the optional extra mission becomes free after claiming the daily bonus.
    public static let extraMissionCooldown: TimeInterval = 900
    /// Length of the consecutive-day daily-bonus streak ladder.
    public static let maxStreakDays = 7
    /// Multipliers applied on top of `dailyBonusMultiplier` for streak days 1...7.
    public static let streakMultipliers: [Double] = [1.0, 1.2, 1.4, 1.6, 1.8, 2.0, 2.5]
    /// Floor for the earn target on a fresh save with no measured rate: about one base sale per 10 s.
    public static let baseEarnRate: Double = 3
    /// A mission pays at least this many sales of the best unlocked dish, so a save whose
    /// `earningRate` has not caught up (just moved, just prestiged) never rolls a 100-coin mission.
    public static let rewardSales: Double = 10
    public static let earnTargetSales: Double = 12
    public static let gourmetRatingFloor: Double = 3.0

    private static let serveTargets   = [100, 150, 250]
    private static let harvestTargets = [90, 140, 220]
    private static let cookTargets    = [90, 140, 220]
    private static let feverTargets   = [1, 2, 3]
    private static let gourmetTargets = [3, 5, 8]

    /// yyyymmdd in the calendar's local day.
    public static func dayKey(for date: Date, calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    public static func streakMultiplier(forDay day: Int) -> Double {
        let index = min(max(day, 1), streakMultipliers.count) - 1
        return streakMultipliers[index]
    }

    /// True when `current` (yyyymmdd) is the exact calendar day after `previous` (yyyymmdd).
    public static func isConsecutiveDay(previous: Int, current: Int, calendar: Calendar) -> Bool {
        guard previous > 0, current > previous else { return false }
        let comps = DateComponents(year: previous / 10_000, month: (previous / 100) % 100, day: previous % 100)
        guard let prevDate = calendar.date(from: comps),
              let nextDate = calendar.date(byAdding: .day, value: 1, to: prevDate) else { return false }
        return dayKey(for: nextDate, calendar: calendar) == current
    }

    /// `bestSalePrice` is what one sale of the best unlocked menu pays right now; 0 ignores the floor.
    public static func reward(earningRate: Double, bestSalePrice: Double = 0) -> Double {
        max(minimumReward, rewardSeconds * earningRate, rewardSales * bestSalePrice)
    }

    public static func target(for kind: MissionKind, stallTier: Int, earningRate: Double,
                              bestSalePrice: Double = 0) -> Int {
        let tier = min(max(stallTier, 0), 2)
        switch kind {
        case .serveCustomers: return serveTargets[tier]
        case .harvest:        return harvestTargets[tier]
        case .cookDishes:     return cookTargets[tier]
        case .triggerFever:   return feverTargets[tier]
        case .serveGourmets:  return gourmetTargets[tier]
        case .earnCoins:      return cleanNumber(max(earnTargetSeconds * baseEarnRate, earnTargetSales * bestSalePrice,
                                                    earnTargetRateSeconds * earningRate))
        }
    }

    /// Why a mission cannot move right now, or nil when it can. Only the gourmet mission can stall:
    /// gourmets visit from `gourmetRatingFloor`, and the rating can fall under it after the roll.
    public static func blockedReason(kind: MissionKind, rating: Double) -> MissionBlock? {
        kind == .serveGourmets && displayedRating(rating) < gourmetRatingFloor ? .needsRating(gourmetRatingFloor) : nil
    }

    /// The rating as the HUD prints it (one decimal): 2.96 reads 3.0, so it must unlock what 3.0 unlocks.
    public static func displayedRating(_ rating: Double) -> Double { (rating * 10).rounded() / 10 }

    /// Two significant figures: 363.2 -> 360, 4812 -> 4800.
    static func cleanNumber(_ value: Double) -> Int {
        guard value >= 100 else { return max(1, Int(value.rounded())) }
        let step = pow(10, floor(log10(value)) - 1)
        return Int((value / step).rounded() * step)
    }

    private static func eligibleKinds(rating: Double, allowFever: Bool) -> [MissionKind] {
        var pool = MissionKind.allCases
        if displayedRating(rating) < gourmetRatingFloor { pool.removeAll { $0 == .serveGourmets } }
        if !allowFever { pool.removeAll { $0 == .triggerFever } }
        return pool
    }

    /// Same day key and inputs always give the same missions.
    public static func roll(dayKey: Int, stallTier: Int, earningRate: Double, rating: Double,
                            bestSalePrice: Double = 0, allowFever: Bool = true) -> [Mission] {
        var pool = eligibleKinds(rating: rating, allowFever: allowFever)

        var rng = SplitMix64(seed: UInt64(truncatingIfNeeded: dayKey))
        // Own Fisher-Yates: `shuffled(using:)` makes no cross-release promise about its order.
        for i in stride(from: pool.count - 1, to: 0, by: -1) {
            pool.swapAt(i, Int(rng.next() % UInt64(i + 1)))
        }
        let reward = reward(earningRate: earningRate, bestSalePrice: bestSalePrice)
        return pool.prefix(missionsPerDay).map { kind in
            Mission(id: "\(dayKey)-\(kind.rawValue)", kind: kind,
                    target: target(for: kind, stallTier: stallTier, earningRate: earningRate,
                                   bestSalePrice: bestSalePrice),
                    reward: reward)
        }
    }

    /// Rolls one optional extra mission distinct from today's regular missions, deterministic per day.
    public static func rollExtra(dayKey: Int, excluding: Set<MissionKind>, stallTier: Int,
                                 earningRate: Double, rating: Double, bestSalePrice: Double = 0,
                                 allowFever: Bool = true) -> Mission {
        var pool = eligibleKinds(rating: rating, allowFever: allowFever).filter { !excluding.contains($0) }
        if pool.isEmpty {
            pool = eligibleKinds(rating: rating, allowFever: allowFever)
        }
        var rng = SplitMix64(seed: UInt64(truncatingIfNeeded: dayKey) ^ 0x4558_5452_4131)
        let kind = pool[Int(rng.next() % UInt64(pool.count))]
        let reward = reward(earningRate: earningRate, bestSalePrice: bestSalePrice)
        return Mission(id: "\(dayKey)-extra-\(kind.rawValue)", kind: kind,
                       target: target(for: kind, stallTier: stallTier, earningRate: earningRate,
                                      bestSalePrice: bestSalePrice),
                       reward: reward)
    }
}

struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
