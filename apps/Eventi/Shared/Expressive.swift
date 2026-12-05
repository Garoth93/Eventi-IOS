import SwiftUI

// MARK: - Shape library (Material 3 Expressive)

/// Parameters of a shape of the Expressive set. Every preset is the same
/// polar formula (superellipse × scallops), so any two presets morph into
/// each other smoothly with an animation.
struct ShapeSpec: Equatable {
    /// Scallops around the border.
    var lobes: Int
    /// Scallop depth (0 = smooth border).
    var depth: Double
    /// Superellipse exponent: 2 = circle, 4 = squircle, 8 = almost square.
    var squareness: Double
    /// Rotation (radians).
    var rotation: Double = 0

    static let circle = ShapeSpec(lobes: 8, depth: 0, squareness: 2)
    static let squircle = ShapeSpec(lobes: 4, depth: 0, squareness: 4.2)
    static let square = ShapeSpec(lobes: 4, depth: 0, squareness: 7)
    static let cookie4 = ShapeSpec(lobes: 4, depth: 0.1, squareness: 2)
    static let cookie6 = ShapeSpec(lobes: 6, depth: 0.08, squareness: 2)
    static let cookie9 = ShapeSpec(lobes: 9, depth: 0.065, squareness: 2)
    static let cookie12 = ShapeSpec(lobes: 12, depth: 0.05, squareness: 2)
    static let clover = ShapeSpec(lobes: 4, depth: 0.2, squareness: 2, rotation: .pi / 4)
    static let flower = ShapeSpec(lobes: 8, depth: 0.12, squareness: 2)
    static let sunny = ShapeSpec(lobes: 16, depth: 0.045, squareness: 2)
    static let burst = ShapeSpec(lobes: 12, depth: 0.11, squareness: 2)
    static let gem = ShapeSpec(lobes: 5, depth: 0.09, squareness: 2.4, rotation: -.pi / 2)

    /// A different, recognizable shape for each index (tiles, rows, avatars).
    static let rotationSet: [ShapeSpec] = [.cookie9, .squircle, .clover, .cookie6, .flower, .gem, .sunny, .cookie4]
    static func varied(_ i: Int) -> ShapeSpec { rotationSet[abs(i) % rotationSet.count] }

    /// Stable shape for a string (e.g. a category id).
    static func forKey(_ key: String) -> ShapeSpec {
        varied(key.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xffff })
    }
}

/// Animatable shape of the Expressive set: morphs between `ShapeSpec`s.
/// `lobes` is not animated (it jumps), depth/squareness/rotation are.
struct MorphShape: Shape {
    var spec: ShapeSpec

    init(_ spec: ShapeSpec) { self.spec = spec }

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, Double> {
        get { AnimatablePair(AnimatablePair(spec.depth, spec.squareness), spec.rotation) }
        set {
            spec.depth = newValue.first.first
            spec.squareness = newValue.first.second
            spec.rotation = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let rx = rect.width / 2, ry = rect.height / 2
        let n = max(1.2, spec.squareness)
        let depth = spec.depth
        var p = Path()
        let steps = 200
        for i in 0...steps {
            let a = Double(i) / Double(steps) * 2 * .pi
            let ca = cos(a), sa = sin(a)
            // Superellipse radius (unit), then scallops.
            let se = 1 / pow(pow(abs(ca), n) + pow(abs(sa), n), 1 / n)
            let r = se * (1 - depth + depth * cos(Double(spec.lobes) * (a - spec.rotation)))
            let pt = CGPoint(x: c.x + rx * r * ca, y: c.y + ry * r * sa)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

// MARK: - Typography

extension Font {
    /// Emphasized display numbers: black, wide (Expressive "hero" numerals).
    static func m3Numeral(_ size: CGFloat) -> Font {
        Font.system(size: size, weight: .black).width(.expanded)
    }
    /// Emphasized headline (Expressive titles of hero cards).
    static let m3HeadlineEmphasized = Font.system(size: 28, weight: .heavy).width(.expanded)
    static let m3TitleEmphasized = Font.system(size: 20, weight: .heavy).width(.expanded)
}

// MARK: - Motion

extension Animation {
    /// Fast, bouncy spring for presses and toggles.
    static let m3Bouncy = Animation.spring(response: 0.32, dampingFraction: 0.58)
    /// Slow spatial spring for big containers.
    static let m3Hero = Animation.spring(response: 0.7, dampingFraction: 0.75)
}

/// Press feedback: shrinks and squashes a bit, springs back.
struct SquishStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(x: configuration.isPressed ? 0.94 : 1, y: configuration.isPressed ? 0.9 : 1)
            .animation(.m3Bouncy, value: configuration.isPressed)
    }
}

// MARK: - Wavy progress (M3 Expressive progress indicator)

/// Linear progress whose active part is a travelling wave; the rest is a
/// flat track with a gap and an end dot.
struct WavyProgress: View {
    let value: Double
    var color: Color
    var track: Color
    var height: CGFloat = 14
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { ctx in
            let phase = reduceMotion ? 0 : ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2) * .pi
            GeometryReader { g in
                let w = g.size.width
                let v = max(0, min(1, value))
                let split = max(height, w * v)
                ZStack(alignment: .leading) {
                    // Track (after a gap) and stop dot.
                    if v < 1 {
                        Capsule().fill(track)
                            .frame(width: max(0, w - split - 6), height: height * 0.32)
                            .offset(x: split + 6)
                        Circle().fill(color).frame(width: height * 0.32, height: height * 0.32)
                            .offset(x: w - height * 0.32)
                    }
                    WaveLine(phase: phase, amplitude: height * 0.28, wavelength: height * 2.6)
                        .stroke(color, style: StrokeStyle(lineWidth: height * 0.32, lineCap: .round))
                        .frame(width: split, height: height)
                }
                .frame(height: height)
            }
            .frame(height: height)
        }
        .accessibilityElement()
        .accessibilityValue("\(Int((value * 100).rounded())) per cento")
    }
}

struct WaveLine: Shape {
    var phase: Double
    var amplitude: CGFloat
    var wavelength: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let inset = amplitude
        let width = max(0, rect.width - inset * 2)
        let steps = max(2, Int(width / 2))
        for i in 0...steps {
            let x = inset + width * CGFloat(i) / CGFloat(steps)
            let y = rect.midY + amplitude * CGFloat(sin(Double(x / wavelength) * 2 * .pi - phase))
            if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
        }
        return p
    }
}

// MARK: - Loading indicator (shape morph)

/// M3 Expressive loading indicator: a shape that turns and morphs through
/// the shape set, inside a tonal circle.
struct ShapeLoader: View {
    var color: Color
    var container: Color = .clear
    var size: CGFloat = 36
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let cycle: [ShapeSpec] = [.cookie9, .clover, .flower, .gem, .sunny, .cookie4, .burst]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let step = 0.75
            let i = Int(t / step)
            let f = (t / step) - Double(i)
            let a = Self.cycle[i % Self.cycle.count]
            let b = Self.cycle[(i + 1) % Self.cycle.count]
            // Ease the morph, keep lobes of the target in the second half.
            let e = f < 0.5 ? 2 * f * f : 1 - pow(-2 * f + 2, 2) / 2
            let spec = ShapeSpec(lobes: e < 0.5 ? a.lobes : b.lobes,
                                 depth: e < 0.5 ? a.depth * (1 - 2 * e) : b.depth * (2 * e - 1),
                                 squareness: a.squareness + (b.squareness - a.squareness) * e,
                                 rotation: t * 2.4)
            ZStack {
                Circle().fill(container)
                MorphShape(spec).fill(color).padding(size * 0.16)
            }
            .frame(width: size, height: size)
        }
        .accessibilityLabel("Caricamento")
    }
}

// MARK: - Grouped rows (Expressive lists)

/// Position of a row in a group: big outer corners, small inner ones,
/// 3 pt gaps between rows (M3 Expressive segmented lists).
enum RowPosition {
    case single, first, middle, last

    static func of(_ index: Int, count: Int) -> RowPosition {
        if count <= 1 { return .single }
        if index == 0 { return .first }
        if index == count - 1 { return .last }
        return .middle
    }

    func shape(big: CGFloat = 28, small: CGFloat = 8) -> UnevenRoundedRectangle {
        switch self {
        case .single:
            return UnevenRoundedRectangle(topLeadingRadius: big, bottomLeadingRadius: big, bottomTrailingRadius: big, topTrailingRadius: big, style: .continuous)
        case .first:
            return UnevenRoundedRectangle(topLeadingRadius: big, bottomLeadingRadius: small, bottomTrailingRadius: small, topTrailingRadius: big, style: .continuous)
        case .middle:
            return UnevenRoundedRectangle(topLeadingRadius: small, bottomLeadingRadius: small, bottomTrailingRadius: small, topTrailingRadius: small, style: .continuous)
        case .last:
            return UnevenRoundedRectangle(topLeadingRadius: small, bottomLeadingRadius: big, bottomTrailingRadius: big, topTrailingRadius: small, style: .continuous)
        }
    }
}

// MARK: - Connected button group

/// Connected button group: the selected button becomes a full pill and
/// grows, the others stay squarer (shape morph on selection).
struct ConnectedButtonGroup<T: Hashable>: View {
    @Environment(\.m3) private var m3
    let options: [(value: T, title: String, icon: String)]
    @Binding var selection: T
    var height: CGFloat = 52

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                let on = o.value == selection
                let pos = RowPosition.of(i, count: options.count)
                Button {
                    withAnimation(.m3Bouncy) { selection = o.value }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: on ? "checkmark" : o.icon)
                            .font(.system(size: 15, weight: .bold))
                            .contentTransition(.symbolEffect(.replace))
                        Text(o.title).font(.m3LabelLarge).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: height)
                    .foregroundStyle(on ? m3.onPrimary : m3.onSecondaryContainer)
                    .background(on ? m3.primary : m3.secondaryContainer,
                                in: on ? RowPosition.single.shape(big: height / 2, small: height / 2)
                                       : horizontal(pos))
                }
                .buttonStyle(SquishStyle())
                .layoutPriority(on ? 1.4 : 1)
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    /// Horizontal version of the grouped shape (outer corners round).
    private func horizontal(_ pos: RowPosition) -> UnevenRoundedRectangle {
        let big = height / 2, small: CGFloat = 10
        switch pos {
        case .single: return RowPosition.single.shape(big: big, small: big)
        case .first:
            return UnevenRoundedRectangle(topLeadingRadius: big, bottomLeadingRadius: big, bottomTrailingRadius: small, topTrailingRadius: small, style: .continuous)
        case .middle: return RowPosition.middle.shape(big: small, small: small)
        case .last:
            return UnevenRoundedRectangle(topLeadingRadius: small, bottomLeadingRadius: small, bottomTrailingRadius: big, topTrailingRadius: big, style: .continuous)
        }
    }
}

// MARK: - FAB menu

/// One entry of the FAB menu.
struct FABMenuItem: Identifiable {
    let id = UUID()
    let title: String
    let icon: String
    let tones: Tones
    let action: () -> Void
}

/// M3 Expressive FAB menu: the big FAB morphs (squircle → circle, + → ×)
/// and the items spring out above it as colored pills, with a scrim.
struct FABMenu: View {
    @Environment(\.m3) private var m3
    let items: [FABMenuItem]
    @State private var open = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if open {
                Color.black.opacity(0.28)
                    .ignoresSafeArea()
                    .onTapGesture { toggle() }
                    .transition(.opacity)
            }
            VStack(alignment: .trailing, spacing: 10) {
                if open {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                        Button {
                            toggle()
                            item.action()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.icon).font(.system(size: 18, weight: .bold))
                                Text(item.title).font(.m3TitleMedium).lineLimit(1)
                            }
                            .foregroundStyle(item.tones.onContainer)
                            .padding(.horizontal, 22)
                            .frame(height: 56)
                            .background(item.tones.container, in: Capsule())
                            .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                        }
                        .buttonStyle(SquishStyle())
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.4, anchor: .trailing).combined(with: .opacity)
                                .animation(.m3Bouncy.delay(Double(items.count - 1 - i) * 0.035)),
                            removal: .scale(scale: 0.6, anchor: .trailing).combined(with: .opacity)))
                    }
                }
                Button(action: toggle) {
                    Image(systemName: "plus")
                        .font(.system(size: 26, weight: .bold))
                        .rotationEffect(.degrees(open ? 135 : 0))
                        .foregroundStyle(open ? m3.onPrimary : m3.onPrimaryContainer)
                        .frame(width: 72, height: 72)
                        .background(MorphShape(open ? .circle : .squircle).fill(open ? m3.primary : m3.primaryContainer))
                        .shadow(color: .black.opacity(0.2), radius: 12, y: 5)
                }
                .buttonStyle(SquishStyle())
                .accessibilityLabel(open ? "Chiudi" : "Nuovo")
            }
            .padding(.trailing, 18)
            .padding(.bottom, 14)
        }
        .animation(.m3Bouncy, value: open)
        .sensoryFeedback(.impact(weight: .medium), trigger: open)
    }

    private func toggle() { open.toggle() }
}

// MARK: - Shaped icon

/// Icon inside an Expressive shape.
struct ShapedIcon: View {
    let icon: String
    let shape: ShapeSpec
    let fill: Color
    let foreground: Color
    var size: CGFloat = 48

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.4, weight: .bold))
            .foregroundStyle(foreground)
            .frame(width: size, height: size)
            .background(MorphShape(shape).fill(fill))
    }
}
