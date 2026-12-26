import Foundation
import MindDeskCore

enum ResourceRemovalImpactMessage {
    static func text(displayName: String, cleanup: CleanupPlan) -> String {
        """
        This removes \(displayName) from MindDesk metadata only.

        Canvas cards removed: \(cleanup.canvasNodeIdsToDelete.count)
        Canvas links removed: \(cleanup.canvasEdgeIdsToDelete.count)
        Todo linked resources cleared: \(cleanup.todoIdsClearingLinkedResource.count)
        Command working directories cleared: \(cleanup.snippetIdsClearingWorkingDirectory.count)
        Alias records marked missing: \(cleanup.aliasIdsMarkingMissing.count)
        Finder items affected: 0
        """
    }
}

struct ResourceRemovalRequest: Identifiable {
    let resource: ResourcePinModel
    let displayName: String
    let cleanup: CleanupPlan

    let id: String
    private let path: String

    func isCurrent(resource current: ResourcePinModel, index: ReferenceIndex) -> Bool {
        current === resource && current.id == id && current.displayName == displayName &&
            current.displayPath == path && CleanupPlan.deletingResource(resourceId: id, index: index) == cleanup
    }

    var message: String {
        ResourceRemovalImpactMessage.text(displayName: displayName, cleanup: cleanup)
    }

    init(resource: ResourcePinModel, cleanup: CleanupPlan) {
        self.resource = resource
        self.id = resource.id
        self.path = resource.displayPath
        self.displayName = resource.displayName
        self.cleanup = cleanup
    }
}
