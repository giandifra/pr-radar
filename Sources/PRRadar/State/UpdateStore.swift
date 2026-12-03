import Foundation
import Combine

@MainActor
final class UpdateStore: ObservableObject {
    @Published private(set) var availableUpdate: AppRelease?
    @Published private(set) var isChecking: Bool = false
    @Published private(set) var isInstalling: Bool = false
    @Published private(set) var statusMessage: String?

    let currentVersion: String = UpdateService.currentVersion
    private var timer: Timer?

    init() {
        // Automatic check 5s after launch and every 12 hours thereafter.
        Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            await checkForUpdates(manual: false)
        }
        timer = Timer.scheduledTimer(withTimeInterval: 12 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.checkForUpdates(manual: false)
            }
        }
    }

    func checkForUpdates(manual: Bool) async {
        guard !isChecking, !isInstalling else { return }
        isChecking = true
        if manual {
            statusMessage = "Controllo aggiornamenti..."
        }
        defer { isChecking = false }

        do {
            if let latest = try await UpdateService.fetchLatestRelease(),
               UpdateService.isNewer(remote: latest.version, than: currentVersion) {
                self.availableUpdate = latest
                self.statusMessage = "Disponibile versione \(latest.tagName)!"
            } else {
                self.availableUpdate = nil
                if manual {
                    self.statusMessage = "PRRadar è già aggiornato (v\(currentVersion))."
                }
            }
        } catch {
            if manual {
                self.statusMessage = error.localizedDescription
            }
        }
    }

    func installAvailableUpdate() async {
        guard let release = availableUpdate, !isInstalling else { return }
        isInstalling = true
        statusMessage = "Download di \(release.tagName) in corso..."
        defer { isInstalling = false }

        do {
            try await UpdateService.downloadAndInstall(release: release)
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}
