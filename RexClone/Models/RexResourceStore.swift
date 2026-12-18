import Foundation
import Combine

enum RexResourceCategory: String, CaseIterable, Identifiable {
    case cloud = "网盘与 NAS"
    case mediaServer = "媒体服务器"
    case music = "音乐"
    case device = "当前设备"

    var id: String { rawValue }

    var kinds: [RexResourceKind] {
        RexResourceKind.allCases.filter { $0.category == self }
    }
}

enum RexResourceKind: String, CaseIterable, Codable, Identifiable {
    // 网盘与 NAS
    case pan115 = "115"
    case webdav = "WebDAV"
    case smb = "SMB"
    case guangya = "光鸭云盘"
    case baidu = "百度云盘"
    case onedrive = "OneDrive"
    case nas = "NAS"
    case feiniu = "飞牛"

    // 媒体服务器
    case drivemby = "Drivemby"
    case emby = "Emby"
    case jellyfin = "Jellyfin"
    case plex = "Plex"

    // 音乐
    case navidrome = "Navidrome"
    case subsonic = "Subsonic"
    case appleMusic = "Apple Music"
    case audiobookshelf = "Audiobookshelf"

    // 当前设备
    case local = "当前设备"

    var id: String { rawValue }

    var category: RexResourceCategory {
        switch self {
        case .pan115, .webdav, .smb, .guangya, .baidu, .onedrive, .nas, .feiniu:
            return .cloud
        case .drivemby, .emby, .jellyfin, .plex:
            return .mediaServer
        case .navidrome, .subsonic, .appleMusic, .audiobookshelf:
            return .music
        case .local:
            return .device
        }
    }

    var symbol: String {
        switch self {
        case .pan115: return "externaldrive.fill"
        case .webdav: return "globe"
        case .smb: return "desktopcomputer"
        case .guangya, .baidu, .onedrive: return "cloud.fill"
        case .nas, .feiniu: return "server.rack"
        case .drivemby, .emby: return "play.rectangle.fill"
        case .jellyfin: return "play.tv.fill"
        case .plex: return "play.square.fill"
        case .navidrome, .subsonic: return "music.note.list"
        case .appleMusic: return "music.note"
        case .audiobookshelf: return "book.fill"
        case .local: return "folder.fill"
        }
    }

    var tintHex: UInt32 {
        switch self {
        case .pan115: return 0x3A8DDE
        case .webdav: return 0x5B8DFF
        case .smb: return 0x6C8DE8
        case .guangya, .baidu, .onedrive: return 0x4E9BF0
        case .nas, .feiniu: return 0x6C8DE8
        case .drivemby, .emby: return 0x4C9D7E
        case .jellyfin: return 0x8B7BE8
        case .plex: return 0xE8B85A
        case .navidrome, .subsonic: return 0xE8875A
        case .appleMusic: return 0xE85C6A
        case .audiobookshelf: return 0x8B6CF5
        case .local: return 0xE8875A
        }
    }

    var placeholder: String {
        switch self {
        case .pan115: return "115 账号 Cookie 或访问地址"
        case .webdav: return "https://example.com/dav"
        case .smb: return "smb://192.168.1.10/media"
        case .guangya: return "光鸭云盘访问地址"
        case .baidu: return "百度网盘访问地址"
        case .onedrive: return "OneDrive 访问地址"
        case .nas: return "nas://192.168.1.10"
        case .feiniu: return "http://192.168.1.10:5666"
        case .drivemby: return "http://192.168.1.10:8096"
        case .emby: return "http://192.168.1.10:8096"
        case .jellyfin: return "http://192.168.1.10:8096"
        case .plex: return "http://192.168.1.10:32400"
        case .navidrome: return "http://192.168.1.10:4533"
        case .subsonic: return "http://192.168.1.10:4040"
        case .appleMusic: return "Apple Music 媒体资料库"
        case .audiobookshelf: return "http://192.168.1.10:13378"
        case .local: return "/var/mobile/Media"
        }
    }
}

struct RexResource: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var kind: RexResourceKind
    var address: String
    var createdAt: Date
}

final class RexResourceStore: ObservableObject {
    static let shared = RexResourceStore()

    @Published private(set) var resources: [RexResource] = []

    private let storageKey = "rex.resources.v2"

    init() {
        load()
    }

    func add(name: String, kind: RexResourceKind, address: String) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedAddress.isEmpty else { return }
        let resource = RexResource(
            id: UUID(),
            name: trimmedName,
            kind: kind,
            address: trimmedAddress,
            createdAt: Date()
        )
        resources.append(resource)
        persist()
    }

    func remove(_ resource: RexResource) {
        resources.removeAll { $0.id == resource.id }
        persist()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let saved = try? JSONDecoder().decode([RexResource].self, from: data) else {
            resources = []
            return
        }
        resources = saved
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(resources) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}
