import SwiftUI
import AppKit

struct PRRowView: View {
    let pr: PullRequest
    let requiredApprovals: Int
    let openFilesTab: Bool

    @State private var isHovering = false

    var body: some View {
        Button {
            NSWorkspace.shared.open(pr.openURL(openFilesTab: openFilesTab))
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 8) {
                    ciDot
                        .padding(.top, 4)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(pr.title)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        HStack(spacing: 6) {
                            Text("\(pr.repositoryName) #\(pr.number)")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)

                            Text("·")
                                .foregroundStyle(.tertiary)

                            Text("@\(pr.authorLogin)")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer(minLength: 4)

                    approvalBadge
                }

                HStack(spacing: 8) {
                    Label(pr.formattedAge, systemImage: "clock")
                        .font(.system(size: 10.5))
                        .foregroundStyle(pr.ageHours >= 24 ? Color.orange : Color.secondary)

                    Text("+\(pr.additions) -\(pr.deletions)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)

                    if pr.isSmallPR && !pr.isViewerAuthor {
                        Text("Quick win")
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.green.opacity(0.15))
                            .foregroundStyle(.green)
                            .clipShape(Capsule())
                    }

                    if pr.isViewerAuthor && pr.isReadyToMerge(required: requiredApprovals) {
                        Text("Pronta al merge")
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.blue.opacity(0.15))
                            .foregroundStyle(.blue)
                            .clipShape(Capsule())
                    }

                    Spacer()

                    if isHovering {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.leading, 16)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isHovering ? Color.primary.opacity(0.07) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }

    @ViewBuilder
    private var ciDot: some View {
        let color: Color = {
            switch pr.ciStatus {
            case .success: return .green
            case .pending, .expected: return .orange
            case .failure, .error: return .red
            case .unknown: return .gray.opacity(0.5)
            }
        }()

        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .help("CI: \(pr.ciStatus.rawValue)")
    }

    private var approvalBadge: some View {
        let isUrgent = pr.isMissingOneApproval(required: requiredApprovals)
        let isApproved = pr.approvalsCount >= requiredApprovals

        let fg: Color = {
            if pr.changesRequestedCount > 0 { return .red }
            if isApproved { return .green }
            if isUrgent { return .orange }
            return .secondary
        }()

        let bg: Color = {
            if pr.changesRequestedCount > 0 { return .red.opacity(0.14) }
            if isApproved { return .green.opacity(0.14) }
            if isUrgent { return .orange.opacity(0.18) }
            return .secondary.opacity(0.12)
        }()

        return HStack(spacing: 3) {
            Image(systemName: pr.changesRequestedCount > 0 ? "xmark.circle.fill" : "checkmark.circle.fill")
                .font(.system(size: 10))
            Text("\(pr.approvalsCount)/\(requiredApprovals)")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .foregroundStyle(fg)
        .background(bg)
        .clipShape(Capsule())
    }
}
