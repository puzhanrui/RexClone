import SwiftUI
import UIKit

struct DiscoverView: View {
    @ObservedObject private var discoverStore = RexDiscoverStore.shared

    var body: some View {
        Group {
            switch discoverStore.selected {
            case .home:
                RexHomeView()
            case .avdb:
                AVDBFeedView()
            case .rex:
                RexHomeFeedView()
            case .tmdb:
                RexTMDBFeedView()
            }
        }
    }
}

/// 顶部轮播的背景图：本地兜底横版图 + 远程高清 backdrop 叠放
struct RexHeroSlideBackdrop: View {
    let slide: RexHeroSlide

    var body: some View {
        ZStack {
            RexArt(name: slide.localArt, contentMode: .fill)
            if let raw = slide.backdropURL, !raw.isEmpty {
                // 全屏竖屏裁切需要较高像素，避免 3x 屏幕发虚
                RexRemoteImage(urlString: raw, maxPixel: 4096)
            }
        }
    }
}

/// 继续观看卡片封面：真实远程封面按竖版海报完整展示，两侧用同一张图模糊填充；
/// 没有远程封面时回退到目录本地图。
struct WatchCardArtwork: View {
    let artName: String?
    let coverURL: String?
    @State private var image: UIImage?

    private var localImage: UIImage? {
        guard let name = artName, !name.isEmpty else { return nil }
        return RexArtLoader.image(named: name)
    }

    init(artName: String?, coverURL: String?) {
        self.artName = artName
        self.coverURL = coverURL
        if let raw = coverURL?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
           let cached = RexRemoteImageCache.shared.image(for: raw) {
            _image = State(initialValue: cached)
        } else {
            _image = State(initialValue: nil)
        }
    }

    var body: some View {
        ZStack {
            if let ui = localImage {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 14)
                    .overlay(Color.black.opacity(0.3))
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFit()
            } else if let image = image {
                Color(hex: 0x14121F)
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 14)
                    .overlay(Color.black.opacity(0.3))
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Color(hex: 0x2E2A45)
            }
        }
        .task(id: coverURL) {
            guard artName == nil,
                  let raw = coverURL?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else { return }
            if let cached = RexRemoteImageCache.shared.image(for: raw) {
                image = cached
                return
            }
            if let loaded = await RexRemoteImageCache.shared.load(raw), !Task.isCancelled {
                image = loaded
            }
        }
    }
}
