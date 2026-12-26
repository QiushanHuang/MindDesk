import Foundation
import MindDeskCore

struct ResourceAccessPresentation {
    let status: ResourceStatus
    let hasBookmark: Bool

    var requiresReconnect: Bool {
        !ResourceAuthorizationPolicy.canAccessFileSystem(status: status.rawValue, hasBookmarkData: hasBookmark)
    }

    var label: String {
        switch status {
        case .available: hasBookmark ? "Available" : "Access needed"
        case .unavailable: "Unavailable"
        case .staleAuthorization: "Access expired"
        case .missingVolume: "Not found"
        }
    }
}

/// Only a change to the target, its authorization, or explicit Refresh starts a new read.
struct ResourcePreviewRequest: Equatable, Sendable {
    let id: String
    let isFolder: Bool
    let path: String
    let bookmark: Data?
    let status: String
    let revision: Int

    init(_ resource: ResourcePinModel, revision: Int = 0) {
        id = resource.id
        isFolder = resource.targetType == .folder
        path = resource.lastResolvedPath
        bookmark = resource.securityScopedBookmarkData
        status = resource.statusRaw
        self.revision = revision
    }

    func contents(
        read: @escaping @Sendable (ResourcePreviewRequest) throws -> [FolderPreviewItem] = { request in
            try FolderPreviewService().contents(bookmarkData: request.bookmark,
                                                fallbackPath: request.path, statusRaw: request.status)
        }
    ) async throws -> [FolderPreviewItem] {
        try Task.checkCancellation()
        guard isFolder,
              ResourceAuthorizationPolicy.canAccessFileSystem(status: status, hasBookmarkData: bookmark != nil) else {
            throw WorkbenchError.reauthorizationRequired(path)
        }
        // Structured child tasks inherit cancellation when selection or view lifetime changes.
        return try await withThrowingTaskGroup(of: [FolderPreviewItem].self) { group in
            group.addTask(priority: .userInitiated) {
                try Task.checkCancellation()
                return try read(self)
            }
            let items = try await group.next() ?? []
            try Task.checkCancellation()
            return items
        }
    }
}
