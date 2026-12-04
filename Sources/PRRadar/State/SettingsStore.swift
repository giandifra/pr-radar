import Foundation
import Combine

enum SnoozeRule: Codable, Equatable {
    case untilDate(Date)
    case untilNewCommit(String)
}

@MainActor
final class SettingsStore: ObservableObject {
    private enum Keys {
        static let organization = "prradar.organization"
        static let reposFilter = "prradar.reposFilter"
        static let ignoredAuthors = "prradar.ignoredAuthors"
        static let pinnedPRIDs = "prradar.pinnedPRIDs"
        static let snoozedPRs = "prradar.snoozedPRs"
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

        // Working hours schedule
        static let workingHoursEnabled = "prradar.workingHours.enabled"
        static let workingHoursStartMinutes = "prradar.workingHours.startMinutes"
        static let workingHoursEndMinutes = "prradar.workingHours.endMinutes"
        static let pauseOnWeekends = "prradar.workingHours.pauseOnWeekends"

        // UI preferences
        static let popoverListHeight = "prradar.ui.popoverListHeight"
    }

    private let defaults = UserDefaults.standard

    @Published var organization: String {
        didSet { defaults.set(organization, forKey: Keys.organization) }
    }

    @Published var reposFilterRaw: String {
        didSet { defaults.set(reposFilterRaw, forKey: Keys.reposFilter) }
    }

    @Published var ignoredAuthorsRaw: String {
        didSet { defaults.set(ignoredAuthorsRaw, forKey: Keys.ignoredAuthors) }
    }

    @Published var pinnedPRIDs: Set<String> {
        didSet { defaults.set(Array(pinnedPRIDs), forKey: Keys.pinnedPRIDs) }
    }

    @Published var snoozedPRs: [String: SnoozeRule] {
        didSet {
            if let data = try? JSONEncoder().encode(snoozedPRs) {
                defaults.set(data, forKey: Keys.snoozedPRs)
            }
        }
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

    // MARK: - Working Hours Schedule

    @Published var workingHoursEnabled: Bool {
        didSet { defaults.set(workingHoursEnabled, forKey: Keys.workingHoursEnabled) }
    }

    @Published var workingHoursStartMinutes: Int {
        didSet { defaults.set(workingHoursStartMinutes, forKey: Keys.workingHoursStartMinutes) }
    }

    @Published var workingHoursEndMinutes: Int {
        didSet { defaults.set(workingHoursEndMinutes, forKey: Keys.workingHoursEndMinutes) }
    }

    @Published var pauseOnWeekends: Bool {
        didSet { defaults.set(pauseOnWeekends, forKey: Keys.pauseOnWeekends) }
    }

    // MARK: - UI Preferences

    static let defaultPopoverListHeight: Double = 400

    @Published var popoverListHeight: Double {
        didSet { defaults.set(popoverListHeight, forKey: Keys.popoverListHeight) }
    }

    init() {
        self.organization = defaults.string(forKey: Keys.organization) ?? ""
        self.reposFilterRaw = defaults.string(forKey: Keys.reposFilter) ?? ""
        self.ignoredAuthorsRaw = defaults.string(forKey: Keys.ignoredAuthors) ?? ""
        self.pinnedPRIDs = Set(defaults.stringArray(forKey: Keys.pinnedPRIDs) ?? [])
        if let snoozeData = defaults.data(forKey: Keys.snoozedPRs),
           let decoded = try? JSONDecoder().decode([String: SnoozeRule].self, from: snoozeData) {
            self.snoozedPRs = decoded
        } else {
            self.snoozedPRs = [:]
        }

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

        self.workingHoursEnabled = defaults.object(forKey: Keys.workingHoursEnabled) as? Bool ?? false
        self.workingHoursStartMinutes = defaults.object(forKey: Keys.workingHoursStartMinutes) as? Int ?? (9 * 60)
        self.workingHoursEndMinutes = defaults.object(forKey: Keys.workingHoursEndMinutes) as? Int ?? (18 * 60 + 30)
        self.pauseOnWeekends = defaults.object(forKey: Keys.pauseOnWeekends) as? Bool ?? true

        let savedHeight = defaults.double(forKey: Keys.popoverListHeight)
        self.popoverListHeight = savedHeight >= 200 ? savedHeight : Self.defaultPopoverListHeight
    }

    var reposList: [String] {
        reposFilterRaw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var ignoredAuthorsSet: Set<String> {
        Set(
            ignoredAuthorsRaw
                .split(separator: ",")
                .map {
                    $0.trimmingCharacters(in: .whitespacesAndNewlines)
                        .trimmingCharacters(in: CharacterSet(charactersIn: "@"))
                        .lowercased()
                }
                .filter { !$0.isEmpty }
        )
    }

    func ignoreAuthor(_ login: String) {
        let normalized = login
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        guard !normalized.isEmpty else { return }
        guard !ignoredAuthorsSet.contains(normalized.lowercased()) else { return }

        let existing = ignoredAuthorsRaw.trimmingCharacters(in: .whitespacesAndNewlines)
        ignoredAuthorsRaw = existing.isEmpty ? normalized : "\(existing), \(normalized)"
    }

    func togglePin(prID: String) {
        if pinnedPRIDs.contains(prID) {
            pinnedPRIDs.remove(prID)
        } else {
            pinnedPRIDs.insert(prID)
            snoozedPRs.removeValue(forKey: prID)
        }
    }

    func snooze(prID: String, rule: SnoozeRule) {
        snoozedPRs[prID] = rule
        pinnedPRIDs.remove(prID)
    }

    func unsnooze(prID: String) {
        snoozedPRs.removeValue(forKey: prID)
    }

    func isSnoozed(_ pr: PullRequest) -> Bool {
        guard let rule = snoozedPRs[pr.id] else { return false }
        switch rule {
        case .untilDate(let date):
            return Date() < date
        case .untilNewCommit(let savedOid):
            return !savedOid.isEmpty && pr.headCommitOid == savedOid
        }
    }

    func pruneStalePRStates(activePRs: [PullRequest]) {
        let activeByID = Dictionary(uniqueKeysWithValues: activePRs.map { ($0.id, $0) })
        let activeIDs = Set(activeByID.keys)

        let prunedPins = pinnedPRIDs.intersection(activeIDs)
        if prunedPins != pinnedPRIDs {
            pinnedPRIDs = prunedPins
        }

        var updatedSnoozes = snoozedPRs
        for (id, _) in snoozedPRs {
            guard let pr = activeByID[id] else {
                updatedSnoozes.removeValue(forKey: id)
                continue
            }
            if !isSnoozed(pr) {
                updatedSnoozes.removeValue(forKey: id)
            }
        }
        if updatedSnoozes != snoozedPRs {
            snoozedPRs = updatedSnoozes
        }
    }

    // MARK: - Working Hours Helpers

    func isPausedForSchedule(at date: Date = Date()) -> Bool {
        guard workingHoursEnabled else { return false }

        let cal = Calendar.current
        if pauseOnWeekends && cal.isDateInWeekend(date) {
            return true
        }

        let comps = cal.dateComponents([.hour, .minute], from: date)
        let currentMinutes = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)

        if workingHoursStartMinutes <= workingHoursEndMinutes {
            let isWithin = currentMinutes >= workingHoursStartMinutes && currentMinutes < workingHoursEndMinutes
            return !isWithin
        } else {
            // Overnight range (e.g., 22:00 -> 06:00)
            let isWithin = currentMinutes >= workingHoursStartMinutes || currentMinutes < workingHoursEndMinutes
            return !isWithin
        }
    }

    var formattedStartTime: String {
        Self.formatMinutes(workingHoursStartMinutes)
    }

    var formattedEndTime: String {
        Self.formatMinutes(workingHoursEndMinutes)
    }

    var workingHoursStartDate: Date {
        get { Self.dateFromMinutes(workingHoursStartMinutes) }
        set { workingHoursStartMinutes = Self.minutesFromDate(newValue) }
    }

    var workingHoursEndDate: Date {
        get { Self.dateFromMinutes(workingHoursEndMinutes) }
        set { workingHoursEndMinutes = Self.minutesFromDate(newValue) }
    }

    private static func formatMinutes(_ totalMinutes: Int) -> String {
        let clamped = max(0, min(23 * 60 + 59, totalMinutes))
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }

    private static func dateFromMinutes(_ totalMinutes: Int) -> Date {
        let cal = Calendar.current
        let clamped = max(0, min(23 * 60 + 59, totalMinutes))
        return cal.date(bySettingHour: clamped / 60, minute: clamped % 60, second: 0, of: Date()) ?? Date()
    }

    private static func minutesFromDate(_ date: Date) -> Int {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    }
}
