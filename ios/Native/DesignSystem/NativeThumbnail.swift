import SwiftUI
import UIKit

@MainActor
struct NativeThumbnail: View {
    let url: String
    let artwork: PosterArtwork
    let width: CGFloat
    let height: CGFloat
    let fill: Bool
    @State private var image: UIImage?
    @State private var request: Operation?

    var body: some View {
        GeometryReader { proxy in
            if let image {
                Image(uiImage: image).resizable()
                    .aspectRatio(contentMode: fill ? .fill : .fit)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            } else if fill {
                Color(uiColor: NativeStyle.surface)
            }
        }
        .frame(maxWidth: width)
        .frame(height: height)
        .onAppear { load() }
        .onChange(of: url) { _ in load() }
        .onDisappear { request?.cancel(); request = nil }
        .accessibilityHidden(true)
    }

    private func load() {
        request?.cancel()
        image = nil
        request = artwork.request(poster: url, backdrop: "", pixels: Int(width * 2)) { result in image = result?.image }
    }
}
