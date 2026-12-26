import Foundation

/// Only identifies an already paired canvas. Navigation cannot import, export or mutate it.
public struct WorkweftNavigation: Equatable, Sendable {
    public let pairID: String
    public let projectID: String
    public let workspaceID: String
    public let nodeID: String?

    public init(url: URL) throws {
        guard url.scheme == "minddesk", url.host == "workweft", url.path.isEmpty,
              url.user == nil, url.password == nil, url.port == nil, url.fragment == nil,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              items.allSatisfy({ ["pair", "project", "workspace", "node"].contains($0.name) }),
              Set(items.map(\.name)).count == items.count else {
            throw WorkweftBridgeError("Invalid exact paired-canvas link.")
        }
        func identity(_ key: String) throws -> String {
            guard let value = items.first(where: { $0.name == key })?.value,
                  !value.isEmpty, value.count <= 200,
                  !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
                throw WorkweftBridgeError("Missing or invalid paired-canvas identity: \(key).")
            }
            return value
        }
        pairID = try identity("pair")
        projectID = try identity("project")
        workspaceID = try identity("workspace")
        nodeID = items.contains(where: { $0.name == "node" }) ? try identity("node") : nil
    }
}
