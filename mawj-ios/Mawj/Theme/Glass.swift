import SwiftUI

/// Liquid Glass on iOS 26 (the real material), and a frosted material with a thin light edge before it.
struct MawjGlass: ViewModifier {
    var radius: CGFloat = 22
    var tint: Color? = nil
    var interactive: Bool = false
    @Environment(Store.self) private var store: Store?
    @Environment(\.mawj) private var p

    func body(content: Content) -> some View {
        if store?.feature(.mawjStage) == true {
            // «واجهة موج الجديدة»: glass rests; cards are the raised sea with a fine gold edge.
            content.background {
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(p.elevated)
                    .overlay { if let tint { RoundedRectangle(cornerRadius: radius, style: .continuous).fill(tint.opacity(0.12)) } }
                    .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(p.accent.opacity(0.16), lineWidth: 1) }
            }
        } else {
            glassBody(content)
        }
    }

    @ViewBuilder private func glassBody(_ content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(glass, in: .rect(cornerRadius: radius))
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private var glass: Glass {
        var g = Glass.regular
        if let tint { g = g.tint(tint.opacity(0.35)) }
        if interactive { g = g.interactive() }
        return g
    }
    #endif

    private func fallback(_ content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        if let tint {
                            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(tint.opacity(0.12))
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.04)],
                                                         startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
                    }
            }
    }
}

/// Capsule-shaped glass for pills and round buttons.
struct MawjGlassCapsule: ViewModifier {
    var tint: Color? = nil
    var interactive: Bool = true
    @Environment(Store.self) private var store: Store?
    @Environment(\.mawj) private var p

    func body(content: Content) -> some View {
        if store?.feature(.mawjStage) == true {
            content.background {
                Capsule().fill(p.elevated.opacity(0.92))
                    .overlay { if let tint { Capsule().fill(tint.opacity(0.14)) } }
                    .overlay { Capsule().strokeBorder(p.accent.opacity(0.18), lineWidth: 1) }
            }
        } else {
            glassBody(content)
        }
    }

    @ViewBuilder private func glassBody(_ content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(tint.map { Glass.regular.tint($0.opacity(0.35)).interactive(interactive) } ?? Glass.regular.interactive(interactive),
                                in: .capsule)
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    private func fallback(_ content: Content) -> some View {
        content.background {
            Capsule().fill(.ultraThinMaterial)
                .overlay { if let tint { Capsule().fill(tint.opacity(0.14)) } }
                .overlay { Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.8) }
        }
    }
}

extension View {
    func mawjGlass(radius: CGFloat = 22, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(MawjGlass(radius: radius, tint: tint, interactive: interactive))
    }

    func mawjGlassCapsule(tint: Color? = nil, interactive: Bool = true) -> some View {
        modifier(MawjGlassCapsule(tint: tint, interactive: interactive))
    }
}
