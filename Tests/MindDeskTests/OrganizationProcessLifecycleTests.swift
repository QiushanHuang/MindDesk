import Darwin
import XCTest
@testable import MindDesk

@MainActor
final class OrganizationProcessLifecycleTests: XCTestCase {
    func testCancellationAndTimeoutStopTheLaunchersTermIgnoringChild() async throws {
        for cancel in [true, false] {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("organizer-child-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            let wrapper = directory.appendingPathComponent("local-fixture")
            let marker = wrapper.appendingPathExtension("pid")
            // A short-lived child guarantees even a failed test cannot leave a
            // permanent process. Only the private fixture directory is touched.
            let body = """
            #!/bin/sh
            /bin/sh -c 'trap "" TERM; echo $$ > "$1"; exec /bin/sleep 1.6' child "$0.pid" &
            wait "$!"
            """
            try Data((body + "\n").utf8).write(to: wrapper)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: wrapper.path)
            let other = directory.appendingPathComponent("independent-fixture")
            let sibling = """
            #!/bin/sh
            /bin/sleep 0.8
            /usr/bin/printf '%s' '{"summary":"Independent","groups":[],"tasks":[]}' >result.json
            """
            try Data((sibling + "\n").utf8).write(to: other)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: other.path)
            let independent = CodexOrganizationService(executableURL: other, timeout: 3)
            async let unaffected = independent.generate(request: sampleRequest(.summarize))
            let service = CodexOrganizationService(executableURL: wrapper, timeout: cancel ? 3 : 0.4)
            let task = Task { try await service.generate(request: sampleRequest(.summarize)) }
            defer { task.cancel() }
            let deadline = ContinuousClock.now.advanced(by: .seconds(1))
            var childPID: pid_t?
            while childPID == nil && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(10))
                if let text = try? String(contentsOf: marker, encoding: .utf8) {
                    childPID = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
            let pid = try XCTUnwrap(childPID)
            let child = try XCTUnwrap(identity(pid))
            if cancel { task.cancel() }
            do {
                _ = try await task.value
                XCTFail("Expected the request to stop")
            } catch is CancellationError {
                XCTAssertTrue(cancel)
            } catch OrganizationError.timedOut {
                XCTAssertFalse(cancel)
            }
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertNotEqual(identity(pid), child, "The wrapper exited but its own child survived")
            let otherResult = try await unaffected
            XCTAssertEqual(otherResult.summary, "Independent")
            if identity(pid) == child { try await Task.sleep(for: .seconds(1.7)) }
        }
    }

    private func identity(_ pid: pid_t) -> String? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
        guard pid > 1, proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size,
              info.pbi_status != SZOMB else { return nil }
        return "\(info.pbi_start_tvsec)-\(info.pbi_start_tvusec)"
    }
}
