import Foundation
import Combine

enum RexResourceKind: String, CaseIterable, Codable, Identifiable {
    case webdav = "WebDAV"
    case smb = "SMB"
    case emby = "Emby"
    case jellyfin = "Jellyfin"
    case local = "本地文件夹"
    case dlna = "DLNA"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .webdav: return "globe"
        case .smb: return "desktopcomputer"
        case .emby: return "play.rectangle.fill"
        case .jellyfin: return "play.tv.fill"
        case .local: return "folder.fill"
        case .dlna: return "tv.fill"
        }
    }

    var tintHex: UInt32 {
        switch self {
        case .webdav: return 0x3A8DDE
        case .smb: return 0x6C8DE8
        case .emby: return 0x4C9D7E
        case .jellyfin: return 0x8B7BE8
        case .local: return 0xE8875A
        case .dlna: return 0xE86E9A
        }
    }

    var placeholder: String {
        switch self {
        case .webdav: return "https://example.com/dav"
        case .smb: return "smb://192.168.1.10/media"
        case .emby: return "http://192.168.1.10:8096"
        case .jellyfin: return "http://192.168.1.10:8096"
        case .local: return "/var/mobile/Media"
        case .dlna: return "http://192.168.1.10:8200"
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

    private let storageKey = "rex.resources.v1"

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
