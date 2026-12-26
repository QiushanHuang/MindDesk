import Foundation
import MindDeskCore
import SwiftData

/// Finder resolution and reconnect both change the same reference. Preserve
/// the live instance as well as the stored record when a write fails.
@MainActor
enum ResourceAccessMetadata {
    private struct PendingEdits: LocalizedError {
        var errorDescription: String? { "Other edits are pending. Finish saving them and try again." }
    }

    static func persist(
        _ resource: ResourcePinModel, save: () throws -> Void, rollback: () -> Void,
        change: () -> Void
    ) throws {
        // Committing or rolling back this context would also affect unrelated edits.
        guard resource.modelContext?.hasChanges != true else { throw PendingEdits() }
        let oldPath = resource.lastResolvedPath
        let oldDisplay = resource.displayPath
        let oldName = resource.originalName
        let oldBookmark = resource.securityScopedBookmarkData
        let oldSearch = resource.searchText
        let oldStatus = resource.statusRaw
        let oldUpdate = resource.updatedAt
        let oldOpen = resource.lastOpenedAt
        change()
        do {
            try save()
        } catch {
            // On macOS 15, rollback() can clear hasChanges while a view still
            // holds an instance showing the rejected values. Restore it first.
            resource.lastResolvedPath = oldPath
            resource.displayPath = oldDisplay
            resource.originalName = oldName
            resource.securityScopedBookmarkData = oldBookmark
            resource.searchText = oldSearch
            resource.statusRaw = oldStatus
            resource.updatedAt = oldUpdate
            resource.lastOpenedAt = oldOpen
            rollback()
            throw error
        }
    }
}

@MainActor
enum ResourceFinderAccess {
    /// The return value describes the Finder action, independent of metadata persistence.
    @discardableResult
    static func show(_ resource: ResourcePinModel, open: Bool, in context: ModelContext, onStatus: (String) -> Void) -> Bool {
        let opensFolder = open && ResourceFinderRouting.doubleClickAction(forTargetType: resource.targetTypeRaw) == .open
        return perform(resource, actionName: opensFolder ? "Opened in Finder" : "Revealed in Finder",
                       markOpened: open, in: context, onStatus: onStatus) { url in
            if opensFolder { try FinderService().open(url) }
            else { try FinderService().reveal(url) }
        }
    }

    @discardableResult
    static func perform(
        _ resource: ResourcePinModel, actionName: String, markOpened: Bool = false, in context: ModelContext,
        onStatus: (String) -> Void, action: (URL) throws -> Void
    ) -> Bool {
        guard resource.modelContext === context, !resource.isDeleted else {
            onStatus("The resource is no longer available.")
            return false
        }
        let service = BookmarkService()
        let url: URL
        do {
            url = try service.resolveAuthorizedBookmark(resource.securityScopedBookmarkData,
                                                         fallbackPath: resource.lastResolvedPath,
                                                         statusRaw: resource.statusRaw).url
            try service.access(url) { try action(url) }
        } catch {
            let status = ResourceAccessStatusResolver.failureStatus(for: error, fallbackPath: resource.lastResolvedPath)
            // Preserve the original access error even if recording it fails.
            if resource.status != status {
                try? ResourceAccessMetadata.persist(resource, save: { try context.save() }, rollback: { context.rollback() }) {
                    resource.status = status
                }
            }
            onStatus(error.localizedDescription)
            return false
        }
        recordAccess(resource, path: url.path, actionName: actionName, markOpened: markOpened, onStatus: onStatus,
                     save: { try context.save() }, rollback: { context.rollback() })
        return true
    }

    static func recordAccess(_ resource: ResourcePinModel, path: String, actionName: String, markOpened: Bool = false,
                             onStatus: (String) -> Void, save: () throws -> Void, rollback: () -> Void) {
        let message = "\(actionName) \(resource.displayName)"
        do {
            try ResourceAccessMetadata.persist(resource, save: save, rollback: rollback) {
                if resource.lastResolvedPath != path || resource.displayPath != path {
                    resource.lastResolvedPath = path
                    resource.displayPath = path
                    resource.refreshSearchText()
                }
                resource.status = .available
                resource.updatedAt = .now
                if markOpened { resource.lastOpenedAt = resource.updatedAt }
            }
            onStatus(message)
        } catch {
            onStatus("\(message), but could not update metadata. \(error.localizedDescription)")
        }
    }
}
