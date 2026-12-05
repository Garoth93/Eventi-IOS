import SwiftUI
import UIKit
import EventiCore

// MARK: - Identity: "Pettorale"
//
// Eventi does not use the Material look of the other apps. Its visual
// language comes from races: the next event is a race bib (paper, safety
// pins, checkered band, huge compressed number), numbers sit in a stadium
// scoreboard strip, events are tickets with a tear-off stub, progress is a
// route from start to finish. Warm paper background, black ink, the
// category colors used pure (not tonal).

extension Color {
    private static func dynamic(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        Color(UIColor { t in
            let c = t.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
    }

    /// Screen background: warm paper (light), almost black (dark).
    static let paper = dynamic(light: (0.957, 0.945, 0.918), dark: (0.07, 0.07, 0.075))
    /// Cards on the paper.
    static let card = dynamic(light: (1, 1, 1), dark: (0.13, 0.13, 0.135))
    /// Text and strong strokes.
    static let ink = dynamic(light: (0.07, 0.07, 0.08), dark: (0.96, 0.95, 0.92))
    static let inkSoft = dynamic(light: (0.38, 0.37, 0.35), dark: (0.66, 0.65, 0.62))
    static let rule = dynamic(light: (0.84, 0.82, 0.78), dark: (0.25, 0.25, 0.26))
    /// The bib itself is always white paper with black print.
    static let bibPaper = Color(red: 0.99, green: 0.98, blue: 0.96)
    static let bibInk = Color(red: 0.07, green: 0.07, blue: 0.08)
    /// Scoreboard LED amber.
    static let led = Color(red: 1, green: 0.72, blue: 0.1)

    /// Pure color of a category (no tonal palette).
    static func category(_ hex: String) -> Color {
        Color(rgb: RGBColor(hex: hex) ?? RGBColor(hex: Palette.defaultAccent)!)
    }
}

extension Font {
    /// Race-bib numerals: black, compressed.
    static func bib(_ size: CGFloat) -> Font { .system(size: size, weight: .black).width(.compressed) }
    /// Condensed heavy titles.
    static func poster(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy).width(.condensed) }
    /// Small uppercase labels (use with `.tracking`).
    static func tag(_ size: CGFloat = 11) -> Font { .system(size: size, weight: .bold, design: .monospaced) }
}

// MARK: - Shapes

/// Ticket: rounded rectangle with two half-circle notches where the stub
/// tears off (`stub` = width of the stub on the trailing side).
struct TicketShape: Shape {
    var stub: CGFloat = 68
    var corner: CGFloat = 14
    var notch: CGFloat = 8

    func path(in rect: CGRect) -> Path {
        let x = rect.maxX - stub
        let r = min(corner, rect.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        p.addLine(to: CGPoint(x: x - notch, y: rect.minY))
        for i in 0...12 { // top notch, bulging down
            let a = Double.pi - Double.pi * Double(i) / 12
            p.addLine(to: CGPoint(x: x + notch * CGFloat(cos(a)), y: rect.minY + notch * CGFloat(sin(a))))
        }
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: x + notch, y: rect.maxY))
        for i in 0...12 { // bottom notch, bulging up
            let a = Double.pi * Double(i) / 12
            p.addLine(to: CGPoint(x: x + notch * CGFloat(cos(a)), y: rect.maxY - notch * CGFloat(sin(a))))
        }
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

/// Checkered finish strip.
struct CheckerStrip: View {
    var color: Color = .bibInk
    var square: CGFloat = 7
    var rows = 2

    var body: some View {
        Canvas { ctx, size in
            let cols = Int(size.width / square) + 1
            for r in 0..<rows {
                for c in 0..<cols where (r + c) % 2 == 0 {
                    ctx.fill(Path(CGRect(x: CGFloat(c) * square, y: CGFloat(r) * square, width: square, height: square)),
                             with: .color(color))
                }
            }
        }
        .frame(height: square * CGFloat(rows))
        .accessibilityHidden(true)
    }
}

// MARK: - Countdown wording

/// Big number + unit for bibs and stubs: "57" "GIORNI", "OGGI", "LIVE", "12" "GG FA".
struct CountdownMark {
    let number: String
    let unit: String

    init(_ c: Countdown) {
        switch c {
        case .upcoming(1): number = "1"; unit = "GIORNO"
        case .upcoming(let d): number = "\(d)"; unit = "GIORNI"
        case .today: number = "OGGI"; unit = "SI CORRE"
        case .ongoing(let d, let t): number = "\(d)/\(t)"; unit = "IN CORSO"
        case .past(1): number = "1"; unit = "GG FA"
        case .past(let d): number = "\(d)"; unit = "GG FA"
        }
    }
}

// MARK: - Bib hero

/// The next event as a race bib.
struct BibHero: View {
    @Environment(AppModel.self) private var model
    let event: Event
    /// In the detail screen: full date line, no "PROSSIMO".
    var isDetail = false

    var body: some View {
        let cat = model.data.category(of: event)
        let color = Color.category(cat.colorHex)
        let countdown = Countdown(event: event, now: model.now)
        let mark = CountdownMark(countdown)
        let race = cat.isRace ? RaceMath.info(event, category: cat) : nil
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: cat.icon).font(.system(size: 14, weight: .black))
                Text(cat.name.uppercased()).font(.tag(12)).tracking(1.5).lineLimit(1)
                Spacer()
                Text(isDetail ? Format.shortDayYear(event.start).uppercased() : "PROSSIMO")
                    .font(.tag(12)).tracking(1.5)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 26)
            .frame(height: 40)
            .background(color)
            CheckerStrip()

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .lastTextBaseline, spacing: 10) {
                    Text(mark.number)
                        .font(.bib(mark.number.count > 4 ? 84 : 132))
                        .minimumScaleFactor(0.4)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mark.unit).font(.tag(13)).tracking(2)
                        if !countdown.isPast { Text("AL VIA").font(.tag(13)).tracking(2).foregroundStyle(color) }
                    }
                    .padding(.bottom, 18)
                    Spacer(minLength: 0)
                    if let bib = race?.bib {
                        Text("#\(bib)").font(.bib(34)).foregroundStyle(color)
                    }
                }
                .foregroundStyle(Color.bibInk)

                Text((event.title.isEmpty ? cat.name : event.title).uppercased())
                    .font(.poster(28))
                    .foregroundStyle(Color.bibInk)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(Format.eventDate(event) + (event.location.isEmpty ? "" : "  ·  \(event.location)"))
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.bibInk.opacity(0.6))
                    .lineLimit(2)

                if let race {
                    HStack(spacing: 6) {
                        if let km = race.km { BibTag(text: RaceMath.distanceName(km) ?? "\(Format.number(km)) KM") }
                        if let t = race.target { BibTag(text: "OBIETTIVO \(RaceMath.formatDuration(t))") }
                        if let p = race.targetPace { BibTag(text: RaceMath.formatPace(p)) }
                    }
                }
                RouteProgress(value: DayMath.waitProgress(event, now: model.now), color: color, past: countdown.isPast)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 26)
            .padding(.top, 14)
            .padding(.bottom, 22)
        }
        .background(Color.bibPaper)
        .overlay { SafetyPins() }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
        .accessibilityElement(children: .combine)
    }
}

/// Four safety-pin holes at the corners of the bib.
private struct SafetyPins: View {
    var body: some View {
        GeometryReader { g in
            let inset: CGFloat = 11
            ForEach(0..<4, id: \.self) { i in
                Circle()
                    .strokeBorder(Color.bibInk.opacity(0.35), lineWidth: 1.5)
                    .background(Circle().fill(Color.black.opacity(0.08)))
                    .frame(width: 9, height: 9)
                    .position(x: i % 2 == 0 ? inset : g.size.width - inset,
                              y: i < 2 ? 40 + 14 + inset : g.size.height - inset)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Outlined uppercase tag printed on the bib.
struct BibTag: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.tag(11)).tracking(1)
            .foregroundStyle(Color.bibInk)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .overlay(Rectangle().strokeBorder(Color.bibInk, lineWidth: 1.5))
    }
}

/// Progress of the wait as a route: dashed course, colored part done, the
/// runner where we are, the checkered flag at the finish.
struct RouteProgress: View {
    let value: Double
    let color: Color
    var past = false

    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 22
            let v = past ? 1 : max(0, min(1, value))
            ZStack(alignment: .leading) {
                Path { p in
                    p.move(to: CGPoint(x: 0, y: 11))
                    p.addLine(to: CGPoint(x: w, y: 11))
                }
                .stroke(Color.bibInk.opacity(0.25), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 6]))
                Capsule().fill(color).frame(width: max(6, w * v), height: 5).offset(y: 0)
                Image(systemName: past ? "checkmark.circle.fill" : "figure.run")
                    .font(.system(size: 18, weight: .black))
                    .foregroundStyle(Color.bibInk)
                    .offset(x: min(w - 6, max(0, w * v - 9)), y: -12)
                Image(systemName: "flag.checkered")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.bibInk)
                    .offset(x: w + 4)
            }
            .frame(height: 22)
        }
        .frame(height: 30)
        .accessibilityElement()
        .accessibilityLabel("Avvicinamento all'evento")
        .accessibilityValue("\(Int((value * 100).rounded())) per cento")
    }
}

// MARK: - Scoreboard

/// Stadium scoreboard strip: black panel, LED numbers, tiny labels.
struct ScoreStrip: View {
    let cells: [(value: String, label: String)]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(cells.enumerated()), id: \.offset) { i, c in
                if i > 0 { Rectangle().fill(Color.white.opacity(0.14)).frame(width: 1).padding(.vertical, 12) }
                VStack(spacing: 2) {
                    Text(c.value)
                        .font(.bib(40))
                        .monospacedDigit()
                        .foregroundStyle(Color.led)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .contentTransition(.numericText())
                    Text(c.label.uppercased())
                        .font(.tag(10)).tracking(1.2)
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
        }
        .background(Color(red: 0.06, green: 0.06, blue: 0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.08)))
    }
}

// MARK: - Text tabs and toggles

/// Uppercase text tabs with a colored underline on the selected one.
struct TextTab: View {
    let title: String
    let selected: Bool
    var color: Color = .ink
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Text(title.uppercased())
                    .font(.tag(12)).tracking(1.4)
                    .foregroundStyle(selected ? Color.ink : Color.inkSoft)
                    .lineLimit(1)
                Rectangle()
                    .fill(selected ? color : Color.clear)
                    .frame(height: 3)
            }
            .fixedSize(horizontal: true, vertical: false)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.snappy, value: selected)
    }
}

/// Two-state switch printed like a stamp: ink box, selected side filled.
struct StampSegment<T: Hashable>: View {
    let options: [(value: T, title: String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, o in
                let on = o.value == selection
                Button {
                    withAnimation(.snappy) { selection = o.value }
                } label: {
                    Text(o.title.uppercased())
                        .font(.tag(12)).tracking(1.4)
                        .foregroundStyle(on ? Color.paper : Color.ink)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(on ? Color.ink : Color.clear)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(Rectangle().strokeBorder(Color.ink, lineWidth: 2))
        .sensoryFeedback(.selection, trigger: selection)
    }
}

// MARK: - New event button

/// "+ NUOVO": ink block; the native menu lists the categories.
struct StampFAB: View {
    @Environment(AppModel.self) private var model
    var day: Date?

    var body: some View {
        Menu {
            ForEach(model.data.categories) { cat in
                Button {
                    model.newEvent(day: day, categoryID: cat.id)
                } label: {
                    Label(cat.name, systemImage: cat.icon)
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 18, weight: .black))
                Text("NUOVO").font(.tag(14)).tracking(2)
            }
            .foregroundStyle(Color.paper)
            .padding(.horizontal, 22)
            .frame(height: 56)
            .background(Color.ink, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 10, y: 5)
        }
        .padding(.trailing, 16)
        .padding(.bottom, 12)
        .accessibilityLabel("Nuovo evento")
    }
}
