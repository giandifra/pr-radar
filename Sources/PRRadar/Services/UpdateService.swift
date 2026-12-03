import Foundation
import AppKit

struct AppRelease: Equatable, Sendable {
    let version: String
    let tagName: String
    let htmlURL: URL
    let dmgURL: URL?
}

enum UpdateServiceError: LocalizedError {
    case invalidResponse
    case httpError(Int)
    case noDMGAsset
    case mountFailed
    case appNotFoundInDMG

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Risposta non valida da GitHub Releases."
        case .httpError(let code):
            return "Impossibile controllare gli aggiornamenti (HTTP \(code))."
        case .noDMGAsset:
            return "Nessun file .dmg trovato nella release."
        case .mountFailed:
            return "Impossibile montare il file .dmg scaricato."
        case .appNotFoundInDMG:
            return "PRRadar.app non trovata dentro il .dmg."
        }
    }
}

enum UpdateService {
    private static let latestReleaseEndpoint = URL(
        string: "https://api.github.com/repos/giandifra/pr-radar/releases/latest"
    )!

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }

    static func fetchLatestRelease() async throws -> AppRelease? {
        var request = URLRequest(url: latestReleaseEndpoint)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("PRRadar/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UpdateServiceError.invalidResponse
        }
        if http.statusCode == 404 {
            // Repository has no published releases yet.
            return nil
        }
        guard (200...299).contains(http.statusCode) else {
            throw UpdateServiceError.httpError(http.statusCode)
        }

        let dto = try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
        guard let htmlURL = URL(string: dto.htmlUrl) else {
            throw UpdateServiceError.invalidResponse
        }

        let dmgURL = dto.assets
            .first(where: { $0.name.lowercased().hasSuffix(".dmg") })
            .flatMap { URL(string: $0.browserDownloadUrl) }

        let normalizedVersion = dto.tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
        return AppRelease(
            version: normalizedVersion,
            tagName: dto.tagName,
            htmlURL: htmlURL,
            dmgURL: dmgURL
        )
    }

    static func isNewer(remote: String, than local: String) -> Bool {
        let rParts = versionComponents(remote)
        let lParts = versionComponents(local)
        let maxCount = max(rParts.count, lParts.count)
        for i in 0..<maxCount {
            let r = i < rParts.count ? rParts[i] : 0
            let l = i < lParts.count ? lParts[i] : 0
            if r != l {
                return r > l
            }
        }
        return false
    }

    private static func versionComponents(_ version: String) -> [Int] {
        version
            .trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
            .split(separator: "-")
            .first
            .map { $0.split(separator: ".").compactMap { Int($0) } } ?? []
    }

    /// Downloads the release DMG and performs an in-place self-update if running from a writable `.app` bundle.
    /// Falls back to opening the DMG or GitHub Release page otherwise.
    static func downloadAndInstall(release: AppRelease) async throws {
        guard let dmgURL = release.dmgURL else {
            await MainActor.run {
                _ = NSWorkspace.shared.open(release.htmlURL)
            }
            return
        }

        let (tempDownloadedURL, response) = try await URLSession.shared.download(from: dmgURL)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw UpdateServiceError.httpError(http.statusCode)
        }

        let fm = FileManager.default
        let stableDMGPath = "/tmp/PRRadar-\(release.version).dmg"
        let stableDMGURL = URL(fileURLWithPath: stableDMGPath)
        try? fm.removeItem(at: stableDMGURL)
        try fm.moveItem(at: tempDownloadedURL, to: stableDMGURL)

        let currentAppURL = Bundle.main.bundleURL
        let canSelfReplace = currentAppURL.pathExtension == "app"
            && fm.isWritableFile(atPath: currentAppURL.deletingLastPathComponent().path)

        guard canSelfReplace else {
            await MainActor.run {
                _ = NSWorkspace.shared.open(stableDMGURL)
            }
            return
        }

        // Mount DMG silently and verify PRRadar.app exists before terminating current process.
        let mountPoint = "/tmp/PRRadar-mount-\(UUID().uuidString)"
        try fm.createDirectory(atPath: mountPoint, withIntermediateDirectories: true)

        let attachExit = await runProcess(
            "/usr/bin/hdiutil",
            arguments: ["attach", stableDMGPath, "-nobrowse", "-quiet", "-mountpoint", mountPoint]
        )
        guard attachExit == 0 else {
            try? fm.removeItem(atPath: mountPoint)
            throw UpdateServiceError.mountFailed
        }

        let sourceAppPath = "\(mountPoint)/PRRadar.app"
        guard fm.fileExists(atPath: sourceAppPath) else {
            _ = await runProcess("/usr/bin/hdiutil", arguments: ["detach", mountPoint, "-quiet"])
            try? fm.removeItem(atPath: mountPoint)
            throw UpdateServiceError.appNotFoundInDMG
        }

        // Spawn a detached shell script to swap the bundle, clear quarantine, clean up, and relaunch.
        let targetAppPath = currentAppURL.path
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let script = """
        while kill -0 \(currentPID) 2>/dev/null; do sleep 0.2; done
        rm -rf "\(targetAppPath)"
        ditto "\(sourceAppPath)" "\(targetAppPath)"
        xattr -cr "\(targetAppPath)" 2>/dev/null || true
        hdiutil detach "\(mountPoint)" -quiet 2>/dev/null || true
        rm -rf "\(mountPoint)" "\(stableDMGPath)"
        open "\(targetAppPath)"
        """

        let updater = Process()
        updater.executableURL = URL(fileURLWithPath: "/bin/sh")
        updater.arguments = ["-c", script]
        try updater.run()

        await MainActor.run {
            NSApplication.shared.terminate(nil)
        }
    }

    private static func runProcess(_ executable: String, arguments: [String]) async -> Int32 {
        await Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            do {
                try process.run()
                process.waitUntilExit()
                return process.terminationStatus
            } catch {
                return -1
            }
        }.value
    }
}

// MARK: - GitHub Release DTOs

private struct GitHubReleaseDTO: Decodable {
    let tagName: String
    let htmlUrl: String
    let assets: [GitHubAssetDTO]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlUrl = "html_url"
        case assets
    }
}

private struct GitHubAssetDTO: Decodable {
    let name: String
    let browserDownloadUrl: String

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadUrl = "browser_download_url"
    }
}
