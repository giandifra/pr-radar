import Foundation
import Combine

@MainActor
final class PRStore: ObservableObject {
    @Published private(set) var allPRs: [PullRequest] = []
    @Published private(set) var viewerLogin: String = ""
    @Published private(set) var authSource: AuthSource = .none
    @Published private(set) var isLoading: Bool = false
    @Published private(set) var isPausedBySchedule: Bool = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var lastUpdated: Date?

    let settings: SettingsStore
    private let githubService = GitHubService()
    private var timer: Timer?
    private var previousPRsByID: [String: PullRequest] = [:]
    private var notifiedStaleIDs: Set<String> = []
    private var hasCompletedInitialFetch = false

    init(settings: SettingsStore) {
        self.settings = settings
        self.isPausedBySchedule = settings.isPausedForSchedule()
        NotificationService.setupAndRequestPermissionIfPossible()
        scheduleTimer()
        Task {
            await refresh(manual: false)
        }
    }

    func rescheduleTimer() {
        isPausedBySchedule = settings.isPausedForSchedule()
        scheduleTimer()
    }

    func ignoreAuthor(_ login: String) {
        settings.ignoreAuthor(login)
        let lower = login.lowercased()
        allPRs.removeAll { $0.authorLogin.lowercased() == lower }
        previousPRsByID = previousPRsByID.filter { $0.value.authorLogin.lowercased() != lower }
    }

    func togglePin(_ pr: PullRequest) {
        settings.togglePin(prID: pr.id)
        objectWillChange.send()
    }

    func snooze(_ pr: PullRequest, rule: SnoozeRule) {
        settings.snooze(prID: pr.id, rule: rule)
        objectWillChange.send()
    }

    func unsnooze(_ pr: PullRequest) {
        settings.unsnooze(prID: pr.id)
        objectWillChange.send()
    }

    func unsnoozeAll() {
        settings.snoozedPRs.removeAll()
        objectWillChange.send()
    }

    func isPinned(_ pr: PullRequest) -> Bool {
        settings.pinnedPRIDs.contains(pr.id)
    }

    func isSnoozed(_ pr: PullRequest) -> Bool {
        settings.isSnoozed(pr)
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let interval = TimeInterval(max(1, settings.refreshIntervalMinutes) * 60)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refresh(manual: false)
            }
        }
    }

    func refresh(manual: Bool = true) async {
        isPausedBySchedule = settings.isPausedForSchedule()
        if !manual && isPausedBySchedule {
            return
        }

        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil

        defer { isLoading = false }

        guard let auth = await AuthService.resolveAuth() else {
            self.authSource = .none
            self.errorMessage = "Nessun token trovato. Esegui `gh auth login` oppure inserisci un Personal Access Token nelle impostazioni."
            return
        }

        self.authSource = auth.source

        do {
            let result = try await githubService.fetchOpenPullRequests(
                token: auth.token,
                organization: settings.organization,
                reposFilter: settings.reposList,
                ignoreDrafts: settings.ignoreDrafts,
                ignoreBots: settings.ignoreBots,
                ignoredAuthors: settings.ignoredAuthorsSet
            )

            self.viewerLogin = result.viewerLogin
            self.allPRs = result.pullRequests
            self.lastUpdated = Date()

            settings.pruneStalePRStates(activePRs: result.pullRequests)
            evaluateNotifications(current: result.pullRequests)
            hasCompletedInitialFetch = true
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    // MARK: - Categorized Lists

    private var activePRs: [PullRequest] {
        allPRs.filter { !settings.isSnoozed($0) }
    }

    /// PRs explicitly pinned by the user.
    var pinnedPRs: [PullRequest] {
        activePRs
            .filter { settings.pinnedPRIDs.contains($0.id) }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    /// PRs currently snoozed by the user.
    var snoozedPRs: [PullRequest] {
        allPRs
            .filter { settings.isSnoozed($0) }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    /// PRs missing exactly 1 approval (quick wins to unblock teammates).
    var missingOneApprovalPRs: [PullRequest] {
        let pinnedIDs = settings.pinnedPRIDs
        return activePRs
            .filter { !pinnedIDs.contains($0.id) && $0.isMissingOneApproval(required: settings.requiredApprovals) }
            .sorted { lhs, rhs in
                if lhs.ciStatus.isPassing != rhs.ciStatus.isPassing {
                    return lhs.ciStatus.isPassing
                }
                return lhs.totalChangedLines < rhs.totalChangedLines
            }
    }

    /// PRs where the current user was explicitly requested as reviewer (excluding those already in Missing 1 Approve).
    var needsYourReviewPRs: [PullRequest] {
        let excludedIDs = settings.pinnedPRIDs.union(Set(missingOneApprovalPRs.map(\.id)))
        return activePRs
            .filter { pr in
                !excludedIDs.contains(pr.id)
                    && !pr.isViewerAuthor
                    && !pr.hasViewerApproved
                    && pr.isViewerRequested
            }
            .sorted { $0.createdAt < $1.createdAt }
    }

    /// Other open team PRs not authored or approved by the current user yet.
    var otherTeamPRs: [PullRequest] {
        let excludedIDs = settings.pinnedPRIDs
            .union(Set(missingOneApprovalPRs.map(\.id)))
            .union(Set(needsYourReviewPRs.map(\.id)))
        return activePRs
            .filter { pr in
                !excludedIDs.contains(pr.id)
                    && !pr.isViewerAuthor
                    && !pr.hasViewerApproved
                    && pr.approvalsCount < settings.requiredApprovals
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// Current user's own open PRs.
    var yourPRs: [PullRequest] {
        let pinnedIDs = settings.pinnedPRIDs
        return activePRs
            .filter { !pinnedIDs.contains($0.id) && $0.isViewerAuthor }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Count shown in the macOS menu bar badge.
    var actionableCount: Int {
        let pinnedActionable = pinnedPRs.filter { !$0.isViewerAuthor && !$0.hasViewerApproved }.count
        return pinnedActionable + missingOneApprovalPRs.count + needsYourReviewPRs.count
    }

    var hasUrgentPRs: Bool {
        !missingOneApprovalPRs.isEmpty
            || pinnedPRs.contains { $0.isMissingOneApproval(required: settings.requiredApprovals) }
    }

    var hasVisiblePRs: Bool {
        !pinnedPRs.isEmpty
            || !missingOneApprovalPRs.isEmpty
            || !needsYourReviewPRs.isEmpty
            || !otherTeamPRs.isEmpty
            || !yourPRs.isEmpty
    }

    // MARK: - Notifications

    private struct PendingNotification {
        let id: String
        let title: String
        let body: String
        let url: URL
    }

    private func evaluateNotifications(current: [PullRequest]) {
        let currentByID = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })

        if !hasCompletedInitialFetch {
            // Seed snapshot without spamming at startup.
            previousPRsByID = currentByID
            for pr in current where isStaleCandidate(pr) {
                notifiedStaleIDs.insert(pr.id)
            }
            return
        }

        let required = settings.requiredApprovals
        let openFiles = settings.openFilesTab
        var notifications: [PendingNotification] = []

        for pr in current {
            if settings.isSnoozed(pr) {
                continue
            }
            let old = previousPRsByID[pr.id]
            let targetURL = pr.openURL(openFilesTab: openFiles)
            var notifiedForThisPR = false

            // 1. Missing 1 approval (transitioned into state or brand new)
            if settings.notifyMissingOneApproval,
               pr.isMissingOneApproval(required: required),
               !(old?.isMissingOneApproval(required: required) ?? false) {
                notifications.append(PendingNotification(
                    id: "last-approve-\(pr.id)",
                    title: "🔥 Manca 1 approve · \(pr.repositoryName)",
                    body: "#\(pr.number) \(pr.title) (di @\(pr.authorLogin))",
                    url: targetURL
                ))
                notifiedForThisPR = true
            }

            // 2. Review explicitly requested to you
            if !notifiedForThisPR,
               settings.notifyReviewRequested,
               !pr.isViewerAuthor,
               !pr.hasViewerApproved,
               pr.isViewerRequested,
               !(old?.isViewerRequested ?? false) {
                notifications.append(PendingNotification(
                    id: "review-req-\(pr.id)",
                    title: "👀 Review richiesta · \(pr.repositoryName)",
                    body: "#\(pr.number) \(pr.title) (di @\(pr.authorLogin))",
                    url: targetURL
                ))
                notifiedForThisPR = true
            }

            // 3. New team PR opened (even if you weren't explicitly requested)
            if !notifiedForThisPR,
               settings.notifyNewTeamPR,
               old == nil,
               !pr.isViewerAuthor,
               !pr.isDraft {
                notifications.append(PendingNotification(
                    id: "new-pr-\(pr.id)",
                    title: "📬 Nuova PR nel team · \(pr.repositoryName)",
                    body: "#\(pr.number) \(pr.title) (di @\(pr.authorLogin))",
                    url: targetURL
                ))
                notifiedForThisPR = true
            }

            // 4. Stale PR without approvals after X hours (one-shot reminder per session)
            if !notifiedForThisPR,
               settings.notifyStalePR,
               isStaleCandidate(pr),
               !notifiedStaleIDs.contains(pr.id) {
                notifiedStaleIDs.insert(pr.id)
                notifications.append(PendingNotification(
                    id: "stale-\(pr.id)",
                    title: "⏰ PR ferma da \(pr.formattedAge) senza review · \(pr.repositoryName)",
                    body: "#\(pr.number) \(pr.title) (di @\(pr.authorLogin))",
                    url: targetURL
                ))
                notifiedForThisPR = true
            }

            // 5. Updates on YOUR own PRs (ready to merge, changes requested, CI failed)
            if settings.notifyOwnPRUpdates, pr.isViewerAuthor, let old {
                if !old.isReadyToMerge(required: required) && pr.isReadyToMerge(required: required) {
                    notifications.append(PendingNotification(
                        id: "own-ready-\(pr.id)",
                        title: "✅ PR pronta al merge · \(pr.repositoryName)",
                        body: "#\(pr.number) \(pr.title) ha raggiunto \(pr.approvalsCount)/\(required) approve",
                        url: pr.url
                    ))
                } else if pr.changesRequestedCount > old.changesRequestedCount {
                    notifications.append(PendingNotification(
                        id: "own-changes-\(pr.id)-\(pr.changesRequestedCount)",
                        title: "🛠️ Changes requested · \(pr.repositoryName)",
                        body: "#\(pr.number) \(pr.title) richiede modifiche",
                        url: pr.url
                    ))
                } else if !old.ciStatus.isFailing && pr.ciStatus.isFailing {
                    notifications.append(PendingNotification(
                        id: "own-ci-fail-\(pr.id)-\(pr.headCommitOid)",
                        title: "❌ CI fallita · \(pr.repositoryName)",
                        body: "#\(pr.number) \(pr.title) ha controlli falliti",
                        url: pr.url
                    ))
                }
            }

            // 6. New commits pushed to a PR you already reviewed / requested changes on
            // Check both `pr` and `old` because GitHub's "Dismiss stale approvals" removes the approval from `latestOpinionatedReviews` on push.
            if !notifiedForThisPR,
               settings.notifyNewCommitsOnReviewedPR,
               !pr.isViewerAuthor,
               let old,
               (pr.hasViewerReviewed || old.hasViewerReviewed),
               !pr.headCommitOid.isEmpty,
               !old.headCommitOid.isEmpty,
               pr.headCommitOid != old.headCommitOid {
                let title: String
                if old.hasViewerApproved && !pr.hasViewerApproved {
                    title = "🔄 Nuovi commit (approve revocato) · \(pr.repositoryName)"
                } else if pr.hasViewerRequestedChanges || old.hasViewerRequestedChanges {
                    title = "🔄 Nuovi commit dopo le tue modifiche · \(pr.repositoryName)"
                } else {
                    title = "🔄 Nuovi commit su PR controllata · \(pr.repositoryName)"
                }
                notifications.append(PendingNotification(
                    id: "new-commit-\(pr.id)-\(pr.headCommitOid)",
                    title: title,
                    body: "#\(pr.number) \(pr.title) (di @\(pr.authorLogin))",
                    url: targetURL
                ))
            }
        }

        // Cap notifications per cycle to prevent storms.
        for item in notifications.prefix(5) {
            NotificationService.notify(
                title: item.title,
                body: item.body,
                identifier: item.id,
                url: item.url
            )
        }

        // Cleanup stale tracker for closed PRs.
        notifiedStaleIDs = notifiedStaleIDs.intersection(Set(currentByID.keys))
        previousPRsByID = currentByID
    }

    private func isStaleCandidate(_ pr: PullRequest) -> Bool {
        !pr.isViewerAuthor
            && !pr.isDraft
            && pr.approvalsCount == 0
            && pr.ageHours >= settings.staleHoursThreshold
    }
}
