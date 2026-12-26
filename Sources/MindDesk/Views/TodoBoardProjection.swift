import Foundation
import MindDeskCore

/// A read-only resolution. Opening the panel must never create a group.
struct TodoBoardGroups {
    static let defaultTitle = "Default"
    let ordered: [WorkspaceTodoGroupModel]
    let fallback: WorkspaceTodoGroupModel?
    let selected: WorkspaceTodoGroupModel?
    private let byID: [String: WorkspaceTodoGroupModel]
    private let fallbackID: String?

    init(_ groups: [WorkspaceTodoGroupModel], selectedID: String?, defaultID: String?,
         target: WorkspaceTodoModel? = nil) {
        let records = groups.map {
            TodoBoardOrderRecord(id: $0.id, title: $0.title, isPinned: $0.isPinned, sortIndex: $0.sortIndex)
        }
        let lookup = Dictionary(groups.lazy.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        byID = lookup
        ordered = TodoBoardOrdering.ordered(records).compactMap { lookup[$0.id] }
        fallback = defaultID.flatMap { lookup[$0] }
            ?? groups.first { $0.title == Self.defaultTitle }
            ?? ordered.first
        fallbackID = fallback?.id
        if let target {
            selected = target.groupId.flatMap { lookup[$0] } ?? fallback
        } else {
            selected = selectedID.flatMap { lookup[$0] } ?? ordered.first
        }
    }

    func effectiveID(_ id: String?) -> String? {
        if let id, byID[id] != nil { return id }
        return fallbackID
    }

    func canRename(_ group: WorkspaceTodoGroupModel) -> Bool {
        group.id != fallback?.id || group.title != Self.defaultTitle
    }

    func group(for task: WorkspaceTodoModel) -> WorkspaceTodoGroupModel? {
        task.groupId.flatMap { byID[$0] } ?? fallback
    }
}

/// Collect counts and the selected group's rows once, outside geometry and divider updates.
/// A nil selection with no groups still has visible tasks (e.g. from the organizer).
struct TodoBoardProjection {
    let groups: TodoBoardGroups
    let target: WorkspaceTodoModel?
    let open: [WorkspaceTodoModel]
    let done: [WorkspaceTodoModel]
    private(set) var linkedResources: [String: ResourcePinModel] = [:]
    private(set) var openCounts: [String: Int] = [:]
    private(set) var completedCount = 0

    init(groups: [WorkspaceTodoGroupModel], todos: [WorkspaceTodoModel], resources: [ResourcePinModel],
         selectedID: String?, defaultID: String?, showsDone: Bool, targetTaskID: String? = nil) {
        target = targetTaskID.flatMap { id in todos.first { $0.id == id } }
        self.groups = TodoBoardGroups(groups, selectedID: selectedID, defaultID: defaultID, target: target)
        let selected = self.groups.selected?.id
        var selectedOpen: [WorkspaceTodoModel] = []
        var completed: [(task: WorkspaceTodoModel, date: Date)] = []
        var resourceIDs = Set<String>()
        for task in todos {
            if task.isCompleted {
                completedCount += 1
                guard showsDone else { continue }
                completed.append((task, task.completedAt ?? task.updatedAt))
            } else {
                let id = self.groups.effectiveID(task.groupId)
                if let id { openCounts[id, default: 0] += 1 }
                guard id == selected else { continue }
                selectedOpen.append(task)
            }
            if let id = task.linkedResourceId { resourceIDs.insert(id) }
        }
        open = Self.ordered(selectedOpen)
        completed.sort { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            let comparison = lhs.task.title.localizedStandardCompare(rhs.task.title)
            return comparison == .orderedSame ? lhs.task.id < rhs.task.id : comparison == .orderedAscending
        }
        done = completed.map(\.task)
        if !resourceIDs.isEmpty {
            for resource in resources {
                let id = resource.id
                if resourceIDs.remove(id) != nil { linkedResources[id] = resource }
                if resourceIDs.isEmpty { break }
            }
        }
    }

    static func ordered(_ items: [WorkspaceTodoModel]) -> [WorkspaceTodoModel] {
        guard items.count > 1 else { return items }
        let records = items.map {
            TodoBoardOrderRecord(id: $0.id, title: $0.title, isPinned: $0.isPinned, sortIndex: $0.sortIndex)
        }
        let byID = Dictionary(items.lazy.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return TodoBoardOrdering.ordered(records).compactMap { byID[$0.id] }
    }
}

enum TodoBoardChange {
    enum Destination {
        case done
        case open(String?)
        case group(String)
    }

    /// The Done column spans groups. Dropping on a group changes membership only.
    static func move(_ task: WorkspaceTodoModel, to destination: Destination, at now: Date = .now) -> Bool {
        let completed: Bool
        let groupID: String?
        switch destination {
        case .done:
            completed = true
            groupID = task.groupId
        case .open(let id):
            completed = false
            groupID = id
        case .group(let id):
            completed = task.isCompleted
            groupID = id
        }
        let changedStatus = task.isCompleted != completed
        guard changedStatus || task.groupId != groupID else { return false }
        if changedStatus {
            task.isCompleted = completed
            task.completedAt = completed ? now : nil
        } else if completed && task.completedAt == nil {
            // Older tasks used updatedAt as the completion date.
            task.completedAt = task.updatedAt
        }
        if task.groupId != groupID { task.groupId = groupID }
        task.updatedAt = now
        return true
    }
}
