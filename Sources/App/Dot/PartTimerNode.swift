import SpriteKit
import GameCore

/// The 전단지 알바: stands at the right end of the street, where customers come in from, waving a
/// flyer for as long as the shift runs. Reuses the four adult customer looks with a gold staff cap
/// and weather outfits, patrols a tile or two along the street, hands flyers to passing customers,
/// and shows the tired frame during the last ~10 s of the shift.
@MainActor
final class PartTimerNode: SKNode {
    private static let homeX: CGFloat = 136
    /// Behind the queue row (25) so a queued customer stands in front of the hire, not under it.
    private static let row: CGFloat = 23
    private static let minX: CGFloat = 114
    private static let maxX: CGFloat = 138
    private static let walkSpeed: CGFloat = 24
    private static let tiredThreshold: TimeInterval = 10
    private static let looks = ["flyer_man", "flyer_woman", "flyer_elder_man", "flyer_elder_woman"]

    private enum State {
        case waving
        case walking(targetX: CGFloat)
        case pausing
        case handingOut(facingLeft: Bool)
    }

    private let sprite = dotSprite("dot_char_flyer_alba_work_0")
    private var isOn = false
    private var baseLook = "flyer_man"
    private var lastBaseLook: String?
    private var currentKey = ""
    private var currentX: CGFloat = PartTimerNode.homeX
    private var state: State = .waving
    private var stateTimer: TimeInterval = 3.5
    private var waveClock: TimeInterval = 0
    private var walkClock: TimeInterval = 0
    private var greetCooldown: TimeInterval = 0

    /// Current x in street-band art coordinates, for matching passing customers.
    var streetX: CGFloat { currentX }

    override init() {
        super.init()
        let shadow = dotSprite("dot_fx_shadow", anchor: .pixel(6, 2))
        shadow.alpha = 0.25
        shadow.position = CGPoint(x: 0, y: 1)
        addChild(shadow)
        addChild(sprite)
        position = feetPoint(Self.homeX, Self.row)
        zPosition = Self.row / 100
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func update(delta: TimeInterval, active: Bool, remaining: TimeInterval, weather: Weather,
                reduceMotion: Bool, passingCustomerX: CGFloat?) {
        if !active {
            guard isOn else { return }
            isOn = false
            isHidden = true
            resetPosition()
            return
        }

        if !isOn {
            isOn = true
            isHidden = false
            pickLook()
            resetPosition()
        }

        let look = Self.outfit(baseLook, weather: weather)

        if remaining <= Self.tiredThreshold {
            setTexture("dot_char_\(look)_tired", flip: false)
            return
        }

        if reduceMotion {
            if currentX != Self.homeX {
                currentX = Self.homeX
                position = feetPoint(currentX, Self.row)
            }
            waveClock += delta
            setTexture("dot_char_\(look)_work_\(Int(waveClock / 0.3) % 2)", flip: false)
            return
        }

        greetCooldown = max(0, greetCooldown - delta)

        switch state {
        case .waving:
            waveClock += delta
            setTexture("dot_char_\(look)_work_\(Int(waveClock / 0.3) % 2)", flip: false)
            if greetCooldown <= 0, let cx = passingCustomerX {
                state = .handingOut(facingLeft: cx < currentX)
                stateTimer = 0.65
                greetCooldown = 2.8
                return
            }
            stateTimer -= delta
            if stateTimer <= 0 {
                state = .walking(targetX: nextTargetX())
                walkClock = 0
            }

        case .handingOut(let facingLeft):
            // work_1 extends the flyer hand to the right; flipping reaches left toward the passer-by.
            setTexture("dot_char_\(look)_work_1", flip: facingLeft)
            stateTimer -= delta
            if stateTimer <= 0 {
                state = .waving
                stateTimer = TimeInterval.random(in: 2.5...5.0)
            }

        case .walking(let targetX):
            let dx = targetX - currentX
            let step = Self.walkSpeed * CGFloat(delta)
            if abs(dx) <= step {
                currentX = targetX
                position = feetPoint(currentX.rounded(), Self.row)
                state = .pausing
                stateTimer = 0.35
                setTexture("dot_char_\(look)_idle_down", flip: false)
            } else {
                currentX += dx > 0 ? step : -step
                position = feetPoint(currentX.rounded(), Self.row)
                walkClock += delta
                let frame = Int(walkClock / 0.18) % 2
                setTexture("dot_char_\(look)_walk_side_\(frame)", flip: dx > 0)
            }

        case .pausing:
            setTexture("dot_char_\(look)_idle_down", flip: false)
            stateTimer -= delta
            if stateTimer <= 0 {
                state = .waving
                stateTimer = TimeInterval.random(in: 3.0...5.5)
            }
        }
    }

    private func pickLook() {
        let pool = Self.looks.filter { $0 != lastBaseLook }
        baseLook = pool.randomElement() ?? Self.looks[0]
        lastBaseLook = baseLook
    }

    private func resetPosition() {
        currentX = Self.homeX
        position = feetPoint(Self.homeX, Self.row)
        state = .waving
        stateTimer = TimeInterval.random(in: 2.5...4.5)
        waveClock = 0
        walkClock = 0
        greetCooldown = 0
    }

    private func nextTargetX() -> CGFloat {
        let mid = (Self.minX + Self.maxX) / 2
        if currentX > mid {
            return CGFloat.random(in: Self.minX...max(Self.minX, currentX - 10)).rounded()
        }
        return CGFloat.random(in: min(Self.maxX, currentX + 10)...Self.maxX).rounded()
    }

    private func setTexture(_ name: String, flip: Bool) {
        let key = name + (flip ? "|f" : "")
        guard key != currentKey else { return }
        currentKey = key
        sprite.texture = DotTexture.named(name)
        sprite.xScale = flip ? -1 : 1
    }

    private static func outfit(_ look: String, weather: Weather) -> String {
        switch weather {
        case .clear:  return look
        case .rain:   return look + "_rain"
        case .snow:   return look + "_snow"
        case .leaves: return look + "_leaves"
        case .petals: return look + "_petals"
        }
    }
}
