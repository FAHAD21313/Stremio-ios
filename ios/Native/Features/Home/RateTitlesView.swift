import SwiftUI

@MainActor
struct RateTitlesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var drag = CGSize.zero
    @State private var exit = CGSize.zero
    @State private var artwork = PosterArtwork()
    @State private var artRequest: Operation?
    @State private var logoRequest: Operation?
    @State private var appearance: HomeSpotlightItem?
    @State private var image: UIImage?
    @State private var logo: UIImage?
    @State private var index = 0
    @State private var count = 0
    @State private var canUndo = false

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let unit = ReferenceAppearance.pointsPerUnit(width: size.width)
            let landscape = size.width > size.height * 1.1
            let button = (landscape ? 84 : 96) * unit
            let header = (landscape ? 84 : 112) * unit
            let cardHeight = max(72, min(size.height - header - (landscape ? 12 : button + 48 * unit),
                                         (landscape ? size.width * 0.5 : size.width - 96 * unit) * 1.5))
            let cardWidth = cardHeight / 1.5
            ZStack {
                Color.black.opacity(236.0 / 255).ignoresSafeArea()
                    .gesture(DragGesture(minimumDistance: 24).onEnded { value in
                        let end = value.predictedEndTranslation
                        if end.height > max(50, size.height * 0.12) && end.height > abs(end.width) { dismiss() }
                    })
                if count > 0 && index >= count {
                    Circle()
                        .fill(Color(uiColor: NativeStyle.color(0xf23b55)))
                        .frame(width: 140 * unit, height: 140 * unit)
                        .overlay { icon("tm_love", fallback: "heart.fill", size: 80 * unit).foregroundStyle(.white) }
                        .accessibilityLabel(panelText("Done"))
                        .transition(.scale.combined(with: .opacity))
                } else {
                    if landscape {
                        HStack(spacing: 60 * unit) {
                            titleCard(width: cardWidth, height: cardHeight, unit: unit)
                            VStack(spacing: 18 * unit) { controls(button) }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.top, header)
                    } else {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            titleCard(width: cardWidth, height: cardHeight, unit: unit)
                            Spacer(minLength: 0)
                            HStack(spacing: min(22 * unit, max(4, (size.width - button * 4.14 - 20) / 4))) {
                                controls(button)
                            }
                            .padding(.bottom, 34 * unit)
                        }
                        .padding(.top, header)
                    }
                }
                VStack(spacing: 4) {
                    Button { dismiss() } label: {
                        Capsule().fill(.white.opacity(0.43))
                            .frame(width: 60 * unit, height: max(3, 6 * unit))
                            .frame(minWidth: 44, minHeight: 25)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(panelText("Close"))
                    .accessibilityAddTraits(.isButton)
                    Text(panelText("Rate a few"))
                        .font(Font(ReferenceAppearance.font((landscape ? 26 : 30) * unit, weight: 800, textStyle: .title2)))
                        .accessibilityAddTraits(.isHeader)
                    if index < count {
                        Text("\(index + 1) / \(count)")
                            .font(Font(ReferenceAppearance.font(20 * unit, weight: 700, textStyle: .footnote)).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.white)
            }
        }
        .accessibilityAction(.escape) { dismiss() }
        .task {
            while !Task.isCancelled {
                refresh()
                if count == 0 {
                    dismiss()
                    return
                }
                if index >= count {
                    try? await Task.sleep(nanoseconds: 1_100_000_000)
                    if !Task.isCancelled && index >= count { dismiss() }
                    return
                }
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
        }
        .onDisappear {
            artRequest?.cancel()
            logoRequest?.cancel()
            sb_rate_close()
        }
        .environment(\.layoutDirection, i18n_rtl() != 0 ? .rightToLeft : .leftToRight)
    }

    private func titleCard(width: CGFloat, height: CGFloat, unit: CGFloat) -> some View {
        Button {
            sb_rate_open_title()
            dismiss()
        } label: {
            ZStack(alignment: .bottomLeading) {
                GeometryReader { geometry in
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .clipped()
                    }
                }
                LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .clear, location: 0.35),
                                       .init(color: .black.opacity(0.92), location: 1)], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 8) {
                    if let logo {
                        Image(uiImage: logo).resizable().scaledToFit()
                            .frame(maxWidth: 160, maxHeight: 50, alignment: .leading)
                            .accessibilityHidden(true)
                    } else {
                        Text(appearance?.title ?? "").font(.title2.weight(.bold)).lineLimit(2)
                    }
                    Text(appearance?.category ?? "").font(.footnote).lineLimit(2)
                    Text(appearance?.summary ?? "").font(.subheadline).lineLimit(4)
                }
                .padding(25 * unit)
                .foregroundStyle(.white)
                gestureStamp(width: width, height: height, unit: unit)
            }
            .frame(width: width, height: height)
            .background(Color(uiColor: NativeStyle.surface))
            .clipShape(RoundedRectangle(cornerRadius: 26 * unit))
            .shadow(color: .black.opacity(0.6), radius: 20, y: 9)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(appearance?.title ?? "")
        .accessibilityValue(appearance?.summary ?? "")
        .id(index)
        .transition(reduceMotion ? .identity : .asymmetric(insertion: .scale(scale: 0.92).combined(with: .opacity),
                                                            removal: .offset(x: exit.width, y: exit.height).combined(with: .opacity)))
        .rotationEffect(.degrees(reduceMotion ? 0 : max(-15, min(15, Double(drag.width / max(width, 1)) * 16))))
        .offset(x: reduceMotion ? 0 : drag.width * 0.8, y: reduceMotion ? 0 : drag.height * 0.72)
        .simultaneousGesture(DragGesture(minimumDistance: 24)
            .updating($drag) { gesture, value, _ in value = gesture.translation }
            .onEnded { gesture in
                let end = gesture.predictedEndTranslation
                if abs(end.width) > abs(end.height) && abs(end.width) > width * 0.32 {
                    pick(end.width > 0 ? SB_RATE_LIKE : SB_RATE_NO)
                } else if end.height < -height * 0.18 && -end.height > abs(end.width) {
                    pick(SB_RATE_LOVE)
                } else if end.height > height * 0.24 && end.height > abs(end.width) {
                    dismiss()
                }
            })
    }

    @ViewBuilder
    private func gestureStamp(width: CGFloat, height: CGFloat, unit: CGFloat) -> some View {
        let upward = -drag.height > abs(drag.width)
        let progress = min(1, upward ? -drag.height / max(1, height * 0.18) : abs(drag.width) / max(1, width * 0.32))
        if progress > 0.04 && (upward || abs(drag.width) > abs(drag.height)) {
            let negative = drag.width < 0
            let stamp = upward ? ("Love", "tm_love", "heart.fill", UInt32(0xf23b55))
                : negative ? ("Not for me", "tm_no", "xmark", UInt32(0xf58c24))
                : ("Like", "tm_like", "hand.thumbsup.fill", UInt32(0x2fc26b))
            HStack(spacing: 7 * unit) {
                icon(stamp.1, fallback: stamp.2, size: 34 * unit)
                Text(panelText(stamp.0)).font(Font(ReferenceAppearance.font(27 * unit, weight: 900, textStyle: .headline)))
            }
            .padding(.horizontal, 16 * unit)
            .frame(minHeight: 54 * unit)
            .background(Color(uiColor: NativeStyle.color(stamp.3)), in: Capsule())
            .foregroundStyle(.white)
            .scaleEffect(0.85 + 0.15 * progress)
            .opacity(progress)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: upward ? .top : negative ? .topTrailing : .topLeading)
            .padding(24 * unit)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func controls(_ diameter: CGFloat) -> some View {
        action("Undo", "tm_undo", "arrow.uturn.backward", SB_RATE_UNDO, 0xf5c542, size: diameter * 0.66).disabled(!canUndo)
            .opacity(canUndo ? 1 : 0.35)
        action("Not for me", "tm_no", "xmark", SB_RATE_NO, 0xf58c24, size: diameter)
        action("Love", "tm_love", "heart.fill", SB_RATE_LOVE, 0xf23b55, size: diameter * 0.82)
        action("Like", "tm_like", "hand.thumbsup.fill", SB_RATE_LIKE, 0x2fc26b, size: diameter)
        action("Skip", "tm_skip", "forward.end", SB_RATE_SKIP, 0x5ab4f0, size: diameter * 0.66)
    }

    private func action(_ title: String, _ glyph: String, _ fallback: String, _ command: Int, _ rgb: UInt32, size: CGFloat) -> some View {
        let tint = Color(uiColor: NativeStyle.color(rgb))
        return Button { pick(command) } label: {
            icon(glyph, fallback: fallback, size: size * 0.44)
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(Color(uiColor: NativeStyle.color(0x1e1c26)), in: Circle())
                .overlay(Circle().strokeBorder(tint.opacity(0.5), lineWidth: 0.85))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(panelText(title))
    }

    private func icon(_ name: String, fallback: String, size: CGFloat) -> some View {
        Group {
            if let image = ReferenceAppearance.icon(name, size: size) { Image(uiImage: image) }
            else { Image(systemName: fallback).font(.system(size: size * 0.8, weight: .semibold)) }
        }
    }

    private func pick(_ command: Int) {
        exit = command == SB_RATE_NO ? CGSize(width: -600, height: 0)
            : command == SB_RATE_LIKE ? CGSize(width: 600, height: 0)
            : command == SB_RATE_LOVE ? CGSize(width: 0, height: -700) : .zero
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.28)) {
            sb_rate_pick(Int32(command))
            refresh()
        }
    }

    private func refresh() {
        let state = sb_rate_state()
        index = Int(state.index)
        count = Int(state.count)
        canUndo = state.can_undo != 0
        var card = SBHomeSpotlight()
        let capacity = 1200
        var backdrop = [CChar](repeating: 0, count: capacity)
        var poster = backdrop
        var mark = backdrop
        guard sb_rate_card(&card, &backdrop, &poster, &mark, capacity) != 0 else { return }
        let summary = withUnsafeBytes(of: &card.description) { panelString($0.bindMemory(to: CChar.self).baseAddress) }
        let category = withUnsafeBytes(of: &card.category) { panelString($0.bindMemory(to: CChar.self).baseAddress) }
        let newItem = HomeSpotlightItem(title: panelString(card.title), category: category, summary: summary,
                                        backdrop: panelString(backdrop), logo: panelString(mark))
        guard appearance != newItem else { return }
        let previous = appearance
        appearance = newItem
        if previous?.backdrop != newItem.backdrop {
            artRequest?.cancel()
            image = nil
            let art = newItem.backdrop.isEmpty ? panelString(poster) : newItem.backdrop
            artRequest = artwork.request(poster: art, backdrop: panelString(poster), pixels: 650) { result in
                if appearance?.backdrop == newItem.backdrop { image = result?.image }
            }
        }
        if previous?.logo != newItem.logo {
            logoRequest?.cancel()
            logo = nil
            logoRequest = artwork.request(poster: newItem.logo, backdrop: "", pixels: 320) { result in
                if appearance?.logo == newItem.logo { logo = result?.image }
            }
        }
    }
}
