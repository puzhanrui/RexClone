import SwiftUI

struct DetailView: View {
    let item: MediaItem
    @EnvironmentObject private var router: RexRouter
    @State private var playing = false
    @State private var toast: String?

    var body: some View {
        ZStack(alignment: .top) {
            Color(hex: 0x0D0C14).ignoresSafeArea()

            RexArt(name: item.art, contentMode: .fill)
                .frame(maxWidth: .infinity)
                .frame(height: 520)
                .clipped()
                .overlay(
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.15),
                            Color.black.opacity(0.35),
                            Color(hex: 0x0D0C14).opacity(0.96),
                            Color(hex: 0x0D0C14)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .ignoresSafeArea(edges: .top)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    topBar

                    Spacer().frame(height: 340)

                    Text(item.title)
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)

                    Text(item.originalTitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.55))

                    metaRow

                    HStack(spacing: 12) {
                        ForEach(item.ratings) { r in
                            HStack(spacing: 4) {
                                Text(r.source)
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1.5)
                                    .background(RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.18)))
                                Text(r.value)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundColor(.white)
                            }
                        }
                    }

                    Text(item.overview)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(.white.opacity(0.85))
                        .lineSpacing(5)

                    actionButtons

                    infoCard
                    castSection

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }

            if let toast = toast {
                VStack {
                    Spacer()
                    RexToast(text: toast).padding(.bottom, 36)
                }
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private var topBar: some View {
        HStack {
            Button {
                router.pop()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.black.opacity(0.42)))
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                showToast("已添加到待看")
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.black.opacity(0.42)))
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 6)
    }

    private var metaRow: some View {
        HStack(spacing: 8) {
            Text(String(item.year))
            Text("·")
            Text(item.region)
            Text("·")
            Text(item.genres.joined(separator: " / "))
            Text("·")
            Text(item.durationText)
        }
        .font(.system(size: 12.5, weight: .medium))
        .foregroundColor(.white.opacity(0.72))
    }

    private var actionButtons: some View {
        HStack(spacing: 12) {
            Button {
                playing = true
                showToast("正在播放 \(item.title)")
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 15, weight: .bold))
                    Text(primaryPlayTitle)
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(Capsule().fill(Color.white))
            }
            .buttonStyle(RexPressStyle())

            Button {
                showToast("下载已加入队列")
            } label: {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(Color.white.opacity(0.14)))
            }
            .buttonStyle(.plain)
        }
    }

    private var primaryPlayTitle: String {
        if item.episodeCount > 1 {
            return "开始播放 第1集"
        }
        return "开始播放"
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            detailRow(label: "导演", value: item.director)
            RexDivider()
            detailRow(label: "类型", value: item.genres.joined(separator: " / "))
            RexDivider()
            detailRow(label: "地区", value: item.region)
            RexDivider()
            detailRow(label: "集数", value: item.episodeCount > 1 ? "\(item.episodeCount) 集" : "电影")
            RexDivider()
            detailRow(label: "上映", value: item.dateLine)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.1), lineWidth: 1)
        )
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.5))
                .frame(width: 48, alignment: .leading)
            Text(value)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.88))
            Spacer()
        }
    }

    private var castSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("演员")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(.white)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(item.cast, id: \.self) { name in
                        VStack(spacing: 7) {
                            ZStack {
                                Circle().fill(
                                    LinearGradient(
                                        colors: [Color(hex: 0x3B3558), Color(hex: 0x1E1B2E)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                Text(String(name.prefix(1)))
                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.8))
                            }
                            .frame(width: 56, height: 56)
                            Text(name)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.8))
                                .lineLimit(1)
                                .frame(width: 70)
                        }
                    }
                }
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { if toast == text { toast = nil } }
        }
    }
}
