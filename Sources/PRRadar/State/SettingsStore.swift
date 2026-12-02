import Foundation
import Combine

@MainActor
final class SettingsStore: ObservableObject {
    private enum Keys {
        static let organization = "prradar.organization"
        static let reposFilter = "prradar.reposFilter"
        static let requiredApprovals = "prradar.requiredApprovals"
        static let refreshIntervalMinutes = "prradar.refreshIntervalMinutes"
        static let ignoreDrafts = "prradar.ignoreDrafts"
        static let ignoreBots = "prradar.ignoreBots"
        static let openFilesTab = "prradar.openFilesTab"

        // Notification preferences
        static let notifyMissingOneApproval = "prradar.notify.missingOneApproval"
        static let notifyReviewRequested = "prradar.notify.reviewRequested"
        static let notifyNewTeamPR = "prradar.notify.newTeamPR"
        static let notifyStalePR = "prradar.notify.stalePR"
        static let staleHoursThreshold = "prradar.notify.staleHoursThreshold"
        static let notifyOwnPRUpdates = "prradar.notify.ownPRUpdates"
        static let notifyNewCommitsOnReviewedPR = "prradar.notify.newCommitsOnReviewedPR"
    }

    private let defaults = UserDefaults.standard

    @Published var organization: String {
        didSet { defaults.set(organization, forKey: Keys.organization) }
    }

    @Published var reposFilterRaw: String {
        didSet { defaults.set(reposFilterRaw, forKey: Keys.reposFilter) }
    }

    @Published var requiredApprovals: Int {
        didSet { defaults.set(requiredApprovals, forKey: Keys.requiredApprovals) }
    }

    @Published var refreshIntervalMinutes: Int {
        didSet { defaults.set(refreshIntervalMinutes, forKey: Keys.refreshIntervalMinutes) }
    }

    @Published var ignoreDrafts: Bool {
        didSet { defaults.set(ignoreDrafts, forKey: Keys.ignoreDrafts) }
    }

    @Published var ignoreBots: Bool {
        didSet { defaults.set(ignoreBots, forKey: Keys.ignoreBots) }
    }

    @Published var openFilesTab: Bool {
        didSet { defaults.set(openFilesTab, forKey: Keys.openFilesTab) }
    }

    // MARK: - Notification Toggles

    @Published var notifyMissingOneApproval: Bool {
        didSet { defaults.set(notifyMissingOneApproval, forKey: Keys.notifyMissingOneApproval) }
    }

    @Published var notifyReviewRequested: Bool {
        didSet { defaults.set(notifyReviewRequested, forKey: Keys.notifyReviewRequested) }
    }

    @Published var notifyNewTeamPR: Bool {
        didSet { defaults.set(notifyNewTeamPR, forKey: Keys.notifyNewTeamPR) }
    }

    @Published var notifyStalePR: Bool {
        didSet { defaults.set(notifyStalePR, forKey: Keys.notifyStalePR) }
    }

    @Published var staleHoursThreshold: Int {
        didSet { defaults.set(staleHoursThreshold, forKey: Keys.staleHoursThreshold) }
    }

    @Published var notifyOwnPRUpdates: Bool {
        didSet { defaults.set(notifyOwnPRUpdates, forKey: Keys.notifyOwnPRUpdates) }
    }

    @Published var notifyNewCommitsOnReviewedPR: Bool {
        didSet { defaults.set(notifyNewCommitsOnReviewedPR, forKey: Keys.notifyNewCommitsOnReviewedPR) }
    }

    init() {
        self.organization = defaults.string(forKey: Keys.organization) ?? ""
        self.reposFilterRaw = defaults.string(forKey: Keys.reposFilter) ?? ""

        let savedApprovals = defaults.integer(forKey: Keys.requiredApprovals)
        self.requiredApprovals = savedApprovals > 0 ? savedApprovals : 2

        let savedInterval = defaults.integer(forKey: Keys.refreshIntervalMinutes)
        self.refreshIntervalMinutes = savedInterval > 0 ? savedInterval : 3

        self.ignoreDrafts = defaults.object(forKey: Keys.ignoreDrafts) as? Bool ?? true
        self.ignoreBots = defaults.object(forKey: Keys.ignoreBots) as? Bool ?? true
        self.openFilesTab = defaults.object(forKey: Keys.openFilesTab) as? Bool ?? true

        self.notifyMissingOneApproval = defaults.object(forKey: Keys.notifyMissingOneApproval) as? Bool ?? true
        self.notifyReviewRequested = defaults.object(forKey: Keys.notifyReviewRequested) as? Bool ?? true
        self.notifyNewTeamPR = defaults.object(forKey: Keys.notifyNewTeamPR) as? Bool ?? true
        self.notifyStalePR = defaults.object(forKey: Keys.notifyStalePR) as? Bool ?? true

        let savedStaleHours = defaults.integer(forKey: Keys.staleHoursThreshold)
        self.staleHoursThreshold = savedStaleHours > 0 ? savedStaleHours : 4

        self.notifyOwnPRUpdates = defaults.object(forKey: Keys.notifyOwnPRUpdates) as? Bool ?? true
        self.notifyNewCommitsOnReviewedPR = defaults.object(forKey: Keys.notifyNewCommitsOnReviewedPR) as? Bool ?? true
    }

    var reposList: [String] {
        reposFilterRaw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
