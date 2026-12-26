import Foundation
import MindDeskCore
import XCTest

final class TerminalCommandTests: XCTestCase {
    func testFailedDirectoryChangeStopsEveryLineAndConditionalList() throws {
        let missing = "/private/tmp/MindDesk-missing-\(UUID().uuidString)"
        for shell in ["/bin/zsh", "/bin/bash"] {
            for command in ["pwd\nprintf second", "pwd; printf second", "pwd || printf fallback", "pwd & printf second"] {
                let rendered = ShellQuoter.terminalCommand(command: command, workingDirectory: missing)
                let result = try execute(rendered, shell: shell)
                XCTAssertNotEqual(result.status, 0)
                XCTAssertEqual(result.output, "", "\(shell) advanced beyond a failed cd")
            }
        }
    }

    func testReviewedScriptPreservesQuotingCommentsAndLineBreaksInBothMacShells() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("MindDesk's Example\nFolder \(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let command = """
        # Test comment
        printf '%s\\n' "$PWD"
        printf '%s\\n' "it's 例子" 'c:\\folder'
        """
        let prefill = ShellQuoter.terminalPrefillCommand(command: command, workingDirectory: folder.path)
        XCTAssertEqual(prefill, ShellQuoter.terminalCommand(command: command, workingDirectory: folder.path))
        XCTAssertNil(prefill.rangeOfCharacter(from: .controlCharacters.union(.newlines)))
        for shell in ["/bin/zsh", "/bin/bash"] {
            let result = try execute(prefill, shell: shell)
            XCTAssertEqual(result.status, 0)
            XCTAssertEqual(result.output, "\(folder.path)\nit's 例子\nc:\\folder\n")
        }
    }

    func testControlKeysInPathsAndInputNeverReachKeystrokeLiterally() {
        let prefill = ShellQuoter.terminalPrefillCommand(
            command: "printf hi\u{2028}\t\r\n\u{001b}\u{0003}",
            workingDirectory: "/Demo/one\r\ntwo\u{2029}"
        )
        XCTAssertNil(prefill.rangeOfCharacter(from: .controlCharacters.union(.newlines)))
    }

    private func execute(_ input: String, shell: String) throws -> (status: Int32, output: String) {
        let fixture = Process()
        fixture.executableURL = URL(fileURLWithPath: shell)
        fixture.environment = ["PATH": "/usr/bin:/bin", "LANG": "en_US.UTF-8"]
        fixture.arguments = (shell == "/bin/zsh" ? ["-f"] : ["--noprofile", "--norc"]) + ["-c", input]
        let pipe = Pipe()
        fixture.standardOutput = pipe
        fixture.standardError = FileHandle.nullDevice
        try fixture.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        fixture.waitUntilExit()
        return (fixture.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
