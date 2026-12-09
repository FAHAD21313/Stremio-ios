import SwiftUI

@MainActor
struct RateTitlesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var drag = CGSize.zero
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
        ScrollView {
            VStack(spacing: 16) {
                if count > 0 && index >= count {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(.pink)
                        .padding(44)
                        .accessibilityLabel(panelText("Done"))
                } else {
                    Text("\(min(index + 1, count)) / \(count)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                    titleCard
                    HStack(spacing: 2) {
                        action("Undo", "arrow.uturn.backward", SB_RATE_UNDO, .yellow).disabled(!canUndo)
                        action("Not for me", "xmark", SB_RATE_NO, .red)
                        action("Love", "heart.fill", SB_RATE_LOVE, .pink)
                        action("Like", "hand.thumbsup.fill", SB_RATE_LIKE, .green)
                        action("Skip", "forward.end", SB_RATE_SKIP, .blue)
                    }
                    .frame(maxWidth: 500)
                }
            }
            .frame(maxWidth: .infinity)
            .padding()
        }
        .navigationTitle(panelText("Rate a few"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(panelText("Done")) { dismiss() }
            }
        }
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

    private var titleCard: some View {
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
                LinearGradient(colors: [.clear, .black.opacity(0.92)], startPoint: .top, endPoint: .bottom)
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
                .padding(16)
                .foregroundStyle(.white)
            }
            .frame(maxWidth: 420)
            .frame(height: 310)
            .background(Color(uiColor: NativeStyle.surface))
            .clipShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(appearance?.title ?? "")
        .accessibilityValue(appearance?.summary ?? "")
        .offset(x: reduceMotion ? 0 : drag.width * 0.34, y: reduceMotion ? 0 : min(drag.height * 0.24, 20))
        .simultaneousGesture(DragGesture(minimumDistance: 24)
            .updating($drag) { gesture, value, _ in value = gesture.translation }
            .onEnded { gesture in
                let end = gesture.predictedEndTranslation
                if abs(end.width) > abs(end.height) && abs(end.width) > 84 {
                    pick(end.width > 0 ? SB_RATE_LIKE : SB_RATE_NO)
                } else if end.height < -84 && -end.height > abs(end.width) {
                    pick(SB_RATE_LOVE)
                } else if end.height > 130 && end.height > abs(end.width) {
                    dismiss()
                }
            })
    }

    private func action(_ title: String, _ symbol: String, _ command: Int, _ color: Color) -> some View {
        Button { pick(command) } label: {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .tint(color)
        .accessibilityLabel(panelText(title))
    }

    private func pick(_ command: Int) {
        sb_rate_pick(Int32(command))
        refresh()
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
