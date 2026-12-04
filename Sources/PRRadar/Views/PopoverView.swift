import SwiftUI
import AppKit

struct PopoverView: View {
    @ObservedObject var store: PRStore
    @ObservedObject var settings: SettingsStore
    @ObservedObject var updateStore: UpdateStore
    @State private var showSettings = false
    @State private var showOtherTeamPRs = true
    @State private var showSnoozedPRs = false
    @State private var dragStartHeight: Double?
    @State private var isHoveringResizeHandle = false

    var body: some View {
        if showSettings {
            SettingsView(store: store, settings: store.settings, updateStore: updateStore) {
                showSettings = false
            }
        } else {
            mainContent
                .frame(width: 420)
        }
    }

    private var mainContent: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if let update = updateStore.availableUpdate {
                updateBanner(update)
                Divider()
            }

            if let error = store.errorMessage {
                errorBanner(error)
            } else if !store.hasVisiblePRs && store.snoozedPRs.isEmpty && !store.isLoading {
                emptyState
            } else if !store.hasVisiblePRs && store.snoozedPRs.isEmpty && store.isLoading {
                loadingState
            } else {
                prList
            }

            Divider()
            footer

            if store.hasVisiblePRs || !store.snoozedPRs.isEmpty {
                resizeHandle
            }
        }
        .onDisappear {
            NSCursor.arrow.set()
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .foregroundStyle(Color.accentColor)
                .font(.system(size: 14, weight: .semibold))

            VStack(alignment: .leading, spacing: 1) {
                Text("PR Radar")
                    .font(.system(size: 13, weight: .semibold))

                Text(scopeSubtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                Task { await store.refresh(manual: true) }
            } label: {
                if store.isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 16, height: 16)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                }
            }
            .buttonStyle(.borderless)
            .help("Aggiorna ora")
            .disabled(store.isLoading)

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
            }
            .buttonStyle(.borderless)
            .help("Impostazioni")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var scopeSubtitle: String {
        let org = store.settings.organization.trimmingCharacters(in: .whitespacesAndNewlines)
        let repos = store.settings.reposList
        if !repos.isEmpty {
            return repos.count == 1 ? repos[0] : "\(repos.count) repository filtrati"
        }
        if !org.isEmpty {
            return "org: \(org)"
        }
        return store.viewerLogin.isEmpty ? "Configura organizzazione" : "@\(store.viewerLogin) · involves:@me"
    }

    private func updateBanner(_ release: AppRelease) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill")
                .foregroundStyle(.blue)
                .font(.system(size: 13))

            VStack(alignment: .leading, spacing: 1) {
                Text("Nuova versione \(release.tagName) disponibile")
                    .font(.system(size: 11.5, weight: .semibold))
                if let msg = updateStore.statusMessage, updateStore.isInstalling {
                    Text(msg)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if updateStore.isInstalling {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button("Aggiorna") {
                    Task { await updateStore.installAvailableUpdate() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.blue.opacity(0.08))
    }

    private func errorBanner(_ message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 24))
                .foregroundStyle(.orange)

            Text(message)
                .font(.system(size: 12))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button("Apri Impostazioni") {
                    showSettings = true
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button("Riprova") {
                    Task { await store.refresh() }
                }
                .controlSize(.small)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private var loadingState: some View {
        VStack(spacing: 10) {
            ProgressView()
                .controlSize(.regular)
            Text("Caricamento PR in corso...")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 28))
                .foregroundStyle(.green)

            Text("Tutto pulito!")
                .font(.headline)

            if store.allPRs.isEmpty {
                Text("Nessuna PR aperta trovata per i filtri attuali.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Nessuna PR in attesa di tua review (\(store.allPRs.count) PR aperte già approvate).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }

    private var prList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !store.pinnedPRs.isEmpty {
                    sectionHeader(
                        title: "Fissate",
                        count: store.pinnedPRs.count,
                        systemImage: "pin.fill",
                        tint: .yellow
                    )
                    ForEach(store.pinnedPRs) { pr in
                        prRow(pr)
                    }
                }

                if !store.missingOneApprovalPRs.isEmpty {
                    sectionHeader(
                        title: "Manca 1 approve",
                        count: store.missingOneApprovalPRs.count,
                        systemImage: "flame.fill",
                        tint: .orange
                    )
                    ForEach(store.missingOneApprovalPRs) { pr in
                        prRow(pr)
                    }
                }

                if !store.needsYourReviewPRs.isEmpty {
                    sectionHeader(
                        title: "Review richiesta a te",
                        count: store.needsYourReviewPRs.count,
                        systemImage: "eye.fill",
                        tint: .blue
                    )
                    ForEach(store.needsYourReviewPRs) { pr in
                        prRow(pr)
                    }
                }

                if !store.otherTeamPRs.isEmpty {
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showOtherTeamPRs.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            sectionHeader(
                                title: "Altre PR aperte",
                                count: store.otherTeamPRs.count,
                                systemImage: "tray.full.fill",
                                tint: .secondary
                            )
                            Spacer()
                            Image(systemName: showOtherTeamPRs ? "chevron.down" : "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .padding(.trailing, 6)
                        }
                    }
                    .buttonStyle(.plain)

                    if showOtherTeamPRs {
                        ForEach(store.otherTeamPRs) { pr in
                            prRow(pr)
                        }
                    }
                }

                if !store.yourPRs.isEmpty {
                    sectionHeader(
                        title: "Le tue PR",
                        count: store.yourPRs.count,
                        systemImage: "person.fill",
                        tint: .purple
                    )
                    ForEach(store.yourPRs) { pr in
                        prRow(pr)
                    }
                }

                if !store.snoozedPRs.isEmpty {
                    HStack(spacing: 6) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                showSnoozedPRs.toggle()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                sectionHeader(
                                    title: "Silenziate",
                                    count: store.snoozedPRs.count,
                                    systemImage: "bell.slash.fill",
                                    tint: .secondary
                                )
                                Image(systemName: showSnoozedPRs ? "chevron.down" : "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Button("Riattiva tutte") {
                            store.unsnoozeAll()
                        }
                        .buttonStyle(.borderless)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 6)
                    }

                    if showSnoozedPRs {
                        ForEach(store.snoozedPRs) { pr in
                            prRow(pr)
                                .opacity(0.65)
                        }
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: clampedListHeight)
    }

    private var maxListHeight: Double {
        let screenHeight = Double(NSScreen.main?.visibleFrame.height ?? 900)
        return max(480, screenHeight * 0.78 - 120)
    }

    private var clampedListHeight: CGFloat {
        CGFloat(min(max(settings.popoverListHeight, 200), maxListHeight))
    }

    private var resizeHandle: some View {
        ZStack {
            Capsule()
                .fill(Color.secondary.opacity(isHoveringResizeHandle || dragStartHeight != nil ? 0.65 : 0.28))
                .frame(width: 38, height: 4)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 12)
        .contentShape(Rectangle())
        .help("Trascina per ridimensionare in altezza (doppio click per ripristinare)")
        .onHover { hovering in
            isHoveringResizeHandle = hovering
            if hovering {
                NSCursor.resizeUpDown.set()
            } else if dragStartHeight == nil {
                NSCursor.arrow.set()
            }
        }
        .onTapGesture(count: 2) {
            settings.popoverListHeight = SettingsStore.defaultPopoverListHeight
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    if dragStartHeight == nil {
                        dragStartHeight = settings.popoverListHeight
                        NSCursor.resizeUpDown.set()
                    }
                    let base = dragStartHeight ?? SettingsStore.defaultPopoverListHeight
                    let updated = base + Double(value.translation.height)
                    settings.popoverListHeight = min(max(updated, 200), maxListHeight)
                }
                .onEnded { _ in
                    dragStartHeight = nil
                    if !isHoveringResizeHandle {
                        NSCursor.arrow.set()
                    }
                }
        )
    }

    private func prRow(_ pr: PullRequest) -> some View {
        PRRowView(
            pr: pr,
            requiredApprovals: store.settings.requiredApprovals,
            openFilesTab: store.settings.openFilesTab,
            isPinned: store.isPinned(pr),
            isSnoozed: store.isSnoozed(pr),
            onTogglePin: { store.togglePin(pr) },
            onSnooze: { rule in store.snooze(pr, rule: rule) },
            onUnsnooze: { store.unsnooze(pr) },
            onIgnoreAuthor: pr.isViewerAuthor ? nil : { store.ignoreAuthor(pr.authorLogin) }
        )
    }

    private func sectionHeader(title: String, count: Int, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)

            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.secondary)

            Text("\(count)")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(tint.opacity(0.15))
                .foregroundStyle(tint)
                .clipShape(Capsule())
        }
        .padding(.horizontal, 6)
        .padding(.top, 2)
    }

    private var footer: some View {
        HStack {
            if store.isPausedBySchedule {
                Label("In pausa (riprende alle \(store.settings.formattedStartTime))", systemImage: "moon.zzz")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else if let lastUpdated = store.lastUpdated {
                Text("Aggiornato alle \(lastUpdated.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else {
                Text("In attesa di sincronizzazione...")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Esci") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.borderless)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}
