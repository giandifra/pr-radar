import Foundation

enum CIStatus: String, Sendable {
    case success = "SUCCESS"
    case pending = "PENDING"
    case failure = "FAILURE"
    case error = "ERROR"
    case expected = "EXPECTED"
    case unknown

    init(raw: String?) {
        guard let raw, let value = CIStatus(rawValue: raw.uppercased()) else {
            self = .unknown
            return
        }
        self = value
    }

    var isPassing: Bool {
        self == .success
    }

    var isFailing: Bool {
        self == .failure || self == .error
    }
}

struct PullRequest: Identifiable, Equatable, Sendable {
    let id: String
    let number: Int
    let title: String
    let url: URL
    let repositoryName: String
    let repositoryFullName: String
    let authorLogin: String
    let isBotAuthor: Bool
    let isDraft: Bool
    let createdAt: Date
    let updatedAt: Date
    let additions: Int
    let deletions: Int
    let changedFiles: Int
    let approvalsCount: Int
    let changesRequestedCount: Int
    let hasViewerApproved: Bool
    let hasViewerReviewed: Bool
    let hasViewerRequestedChanges: Bool
    let isViewerRequested: Bool
    let isViewerAuthor: Bool
    let headCommitOid: String
    let ciStatus: CIStatus

    func openURL(openFilesTab: Bool) -> URL {
        guard openFilesTab else { return url }
        return url.appendingPathComponent("files")
    }

    var totalChangedLines: Int {
        additions + deletions
    }

    var isSmallPR: Bool {
        totalChangedLines <= 150
    }

    var ageHours: Int {
        max(0, Int(Date().timeIntervalSince(createdAt) / 3600))
    }

    var formattedAge: String {
        let interval = max(0, Date().timeIntervalSince(createdAt))
        let minutes = Int(interval / 60)
        if minutes < 60 {
            return "\(max(1, minutes))m"
        }
        let hours = minutes / 60
        if hours < 24 {
            return "\(hours)h"
        }
        let days = hours / 24
        return "\(days)g"
    }

    func missingApprovals(required: Int) -> Int {
        max(0, required - approvalsCount)
    }

    func isMissingOneApproval(required: Int) -> Bool {
        !isDraft
            && !isViewerAuthor
            && !hasViewerApproved
            && changesRequestedCount == 0
            && missingApprovals(required: required) == 1
    }

    func isReadyToMerge(required: Int) -> Bool {
        !isDraft
            && changesRequestedCount == 0
            && approvalsCount >= required
            && !ciStatus.isFailing
    }
}
