import Foundation

public enum ShellQuoter {
    public static func singleQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public static func appleScriptString(_ value: String) -> String {
        var parts: [String] = []
        var segment = ""

        func flushSegment() {
            guard !segment.isEmpty else { return }
            parts.append(quotedAppleScriptSegment(segment))
            segment = ""
        }

        for scalar in value.unicodeScalars {
            switch scalar.value {
            case 13, 8232, 8233:
                flushSegment()
                parts.append("character id \(scalar.value)")
            default:
                segment.unicodeScalars.append(scalar)
            }
        }
        flushSegment()

        if parts.isEmpty {
            return "\"\""
        }
        return parts.joined(separator: " & ")
    }

    private static func quotedAppleScriptSegment(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"\(escaped)\""
    }

    public static func changeDirectoryCommand(workingDirectory: String) -> String {
        "cd -- \(singleLineArgument(workingDirectory))"
    }

    public static func terminalCommand(command: String, workingDirectory: String) -> String {
        let cd = changeDirectoryCommand(workingDirectory: workingDirectory)
        guard !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return cd }
        // The shell must see one right-hand side of &&, even for multiline scripts,
        // comments, pipelines, background jobs or fallback lists. Quote the entire
        // reviewed script as data until cd succeeds. Keep simple commands readable.
        if command.unicodeScalars.allSatisfy({ simpleCharacters.contains($0) }) {
            return "\(cd) && \(command)"
        }
        return "\(cd) && builtin eval -- \(singleLineArgument(command))"
    }

    public static func terminalPrefillCommand(command: String, workingDirectory: String) -> String {
        terminalCommand(command: command, workingDirectory: workingDirectory)
    }

    private static let simpleCharacters = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 +-,./_:=@%"
    )

    /// Bash and zsh decode ANSI-C quoting only after the input is submitted.
    /// Literal line breaks, tabs or control keys must never reach keystroke.
    private static func singleLineArgument(_ value: String) -> String {
        let special = CharacterSet.controlCharacters.union(.newlines)
        guard value.unicodeScalars.contains(where: special.contains) else { return singleQuote(value) }
        var output = "$'"
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\\": output += "\\\\"
            case "'": output += "\\'"
            case "\n": output += "\\n"
            case "\r": output += "\\r"
            case "\t": output += "\\t"
            default:
                if special.contains(scalar) {
                    for byte in String(scalar).utf8 { output += String(format: "\\%03o", byte) }
                } else {
                    output.unicodeScalars.append(scalar)
                }
            }
        }
        return output + "'"
    }
}
