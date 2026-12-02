import Foundation

enum AuthSource: Equatable, Sendable {
    case manualPAT
    case ghCLI
    case none

    var displayLabel: String {
        switch self {
        case .manualPAT:
            return "Personal Access Token (Keychain)"
        case .ghCLI:
            return "GitHub CLI (gh auth token)"
        case .none:
            return "Non autenticato"
        }
    }
}

struct ResolvedAuth: Sendable {
    let token: String
    let source: AuthSource
}

enum AuthService {
    private static let ghCandidatePaths = [
        "/opt/homebrew/bin/gh",
        "/usr/local/bin/gh",
        "/usr/bin/gh"
    ]

    static func resolveAuth() async -> ResolvedAuth? {
        if let manualToken = KeychainHelper.loadToken() {
            return ResolvedAuth(token: manualToken, source: .manualPAT)
        }

        if let ghToken = await readGitHubCLIToken() {
            return ResolvedAuth(token: ghToken, source: .ghCLI)
        }

        return nil
    }

    private static func readGitHubCLIToken() async -> String? {
        await Task.detached(priority: .utility) {
            for path in ghCandidatePaths where FileManager.default.isExecutableFile(atPath: path) {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: path)
                process.arguments = ["auth", "token"]

                let stdout = Pipe()
                let stderr = Pipe()
                process.standardOutput = stdout
                process.standardError = stderr

                do {
                    try process.run()
                    process.waitUntilExit()
                    guard process.terminationStatus == 0 else { continue }

                    let data = stdout.fileHandleForReading.readDataToEndOfFile()
                    if let token = String(data: data, encoding: .utf8)?
                        .trimmingCharacters(in: .whitespacesAndNewlines),
                       !token.isEmpty {
                        return token
                    }
                } catch {
                    continue
                }
            }
            return nil
        }.value
    }
}
