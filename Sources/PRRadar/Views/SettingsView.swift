import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: PRStore
    @ObservedObject var settings: SettingsStore
    @ObservedObject var updateStore: UpdateStore
    let onClose: () -> Void

    @State private var manualTokenInput: String = ""
    @State private var hasStoredPAT: Bool = KeychainHelper.loadToken() != nil
    @State private var tokenFeedback: String?
    @State private var notificationStatus: NotificationPermissionStatus = .unknown
    @State private var testNotificationFeedback: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Impostazioni")
                    .font(.headline)
                Spacer()
                Button("Fine") {
                    store.rescheduleTimer()
                    Task { await store.refresh(manual: false) }
                    onClose()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Organization & Repos
                    VStack(alignment: .leading, spacing: 6) {
                        Text("GitHub Scope")
                            .font(.subheadline.weight(.semibold))

                        TextField("Organizzazione (es. my-org)", text: $settings.organization)
                            .textFieldStyle(.roundedBorder)

                        TextField("Repo opzionali separati da virgola (vuoto = tutta l'org)", text: $settings.reposFilterRaw)
                            .textFieldStyle(.roundedBorder)

                        TextField("Ignora autori (separati da virgola, es. user1, @user2)", text: $settings.ignoredAuthorsRaw)
                            .textFieldStyle(.roundedBorder)

                        Text("Se lasci vuoto sia org che repo, mostra le PR che ti coinvolgono (`involves:@me`).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Divider()

                    // Review Rules & Polling
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Regole & Aggiornamento")
                            .font(.subheadline.weight(.semibold))

                        Stepper(value: $settings.requiredApprovals, in: 1...5) {
                            HStack {
                                Text("Approve richiesti per merge:")
                                Spacer()
                                Text("\(settings.requiredApprovals)")
                                    .fontWeight(.semibold)
                            }
                        }

                        Picker("Controlla ogni:", selection: $settings.refreshIntervalMinutes) {
                            Text("1 minuto").tag(1)
                            Text("3 minuti").tag(3)
                            Text("5 minuti").tag(5)
                            Text("10 minuti").tag(10)
                        }
                        .pickerStyle(.menu)

                        Toggle("Ignora Draft PR", isOn: $settings.ignoreDrafts)
                        Toggle("Ignora Bot (Dependabot, Renovate)", isOn: $settings.ignoreBots)
                        Toggle("Apri direttamente la tab 'Files changed'", isOn: $settings.openFilesTab)
                    }

                    Divider()

                    // Working Hours Schedule
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Orario lavorativo")
                            .font(.subheadline.weight(.semibold))

                        Toggle("Controlla solo in orario lavorativo", isOn: $settings.workingHoursEnabled)

                        if settings.workingHoursEnabled {
                            HStack(spacing: 10) {
                                Text("Dalle")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                DatePicker(
                                    "",
                                    selection: $settings.workingHoursStartDate,
                                    displayedComponents: .hourAndMinute
                                )
                                .labelsHidden()
                                .frame(width: 82)

                                Text("alle")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                DatePicker(
                                    "",
                                    selection: $settings.workingHoursEndDate,
                                    displayedComponents: .hourAndMinute
                                )
                                .labelsHidden()
                                .frame(width: 82)

                                Spacer()
                            }
                            .padding(.leading, 16)

                            Toggle("Pausa nel weekend (Sab–Dom)", isOn: $settings.pauseOnWeekends)
                                .padding(.leading, 16)

                            Text("Fuori orario i controlli automatici e le notifiche restano in pausa. Il refresh manuale (↻) resta sempre attivo.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Divider()

                    // Notifications
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Notifiche macOS")
                            .font(.subheadline.weight(.semibold))

                        HStack(spacing: 6) {
                            Circle()
                                .fill(notificationStatus == .authorized ? Color.green : Color.orange)
                                .frame(width: 8, height: 8)
                            Text("Stato: \(notificationStatus.rawValue)")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Spacer()

                            Button("Impostazioni macOS") {
                                NotificationService.openSystemNotificationSettings()
                            }
                            .controlSize(.mini)

                            Button("Test") {
                                Task {
                                    testNotificationFeedback = await NotificationService.sendTestNotification()
                                    notificationStatus = await NotificationService.checkPermissionStatus()
                                }
                            }
                            .controlSize(.mini)
                        }

                        if let testNotificationFeedback {
                            Text(testNotificationFeedback)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Toggle("Manca 1 approve (quick win)", isOn: $settings.notifyMissingOneApproval)
                        Toggle("Review richiesta direttamente a te", isOn: $settings.notifyReviewRequested)
                        Toggle("Nuova PR aperta nel team", isOn: $settings.notifyNewTeamPR)
                        Toggle("PR ferma senza review", isOn: $settings.notifyStalePR)

                        if settings.notifyStalePR {
                            Picker("Avvisa se ferma da:", selection: $settings.staleHoursThreshold) {
                                Text("2 ore").tag(2)
                                Text("4 ore").tag(4)
                                Text("8 ore").tag(8)
                                Text("24 ore").tag(24)
                            }
                            .pickerStyle(.menu)
                            .padding(.leading, 16)
                        }

                        Toggle("Aggiornamenti tue PR (pronta, changes, CI)", isOn: $settings.notifyOwnPRUpdates)
                        Toggle("Nuovi commit su PR già controllata", isOn: $settings.notifyNewCommitsOnReviewedPR)
                    }

                    Divider()

                    // Authentication
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Autenticazione GitHub")
                            .font(.subheadline.weight(.semibold))

                        HStack(spacing: 6) {
                            Circle()
                                .fill(store.authSource == .none ? Color.red : Color.green)
                                .frame(width: 8, height: 8)
                            Text("Sorgente attiva: \(store.authSource.displayLabel)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        SecureField("Personal Access Token manuale (opzionale)", text: $manualTokenInput)
                            .textFieldStyle(.roundedBorder)

                        HStack {
                            Button("Salva PAT nel Keychain") {
                                KeychainHelper.saveToken(manualTokenInput)
                                hasStoredPAT = KeychainHelper.loadToken() != nil
                                manualTokenInput = ""
                                tokenFeedback = hasStoredPAT ? "Token salvato nel Keychain." : nil
                                Task { await store.refresh() }
                            }
                            .disabled(manualTokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .controlSize(.small)

                            if hasStoredPAT {
                                Button("Rimuovi PAT (usa gh CLI)") {
                                    KeychainHelper.deleteToken()
                                    hasStoredPAT = false
                                    tokenFeedback = "PAT rimosso. Torno a gh CLI."
                                    Task { await store.refresh() }
                                }
                                .controlSize(.small)
                            }
                        }

                        if let tokenFeedback {
                            Text(tokenFeedback)
                                .font(.caption)
                                .foregroundStyle(.green)
                        }

                        Text("Per org con SAML SSO, autorizza il PAT su GitHub o usa `gh auth login` con SSO abilitato.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Divider()

                    // Updates
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Aggiornamenti")
                            .font(.subheadline.weight(.semibold))

                        HStack {
                            Text("Versione attuale: v\(updateStore.currentVersion)")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Spacer()

                            if let release = updateStore.availableUpdate {
                                Button(updateStore.isInstalling ? "Installazione..." : "Aggiorna a \(release.tagName)") {
                                    Task { await updateStore.installAvailableUpdate() }
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(updateStore.isInstalling)
                            } else {
                                Button(updateStore.isChecking ? "Controllo..." : "Check for Updates") {
                                    Task { await updateStore.checkForUpdates(manual: true) }
                                }
                                .controlSize(.small)
                                .disabled(updateStore.isChecking)
                            }
                        }

                        if let status = updateStore.statusMessage {
                            Text(status)
                                .font(.caption)
                                .foregroundStyle(updateStore.availableUpdate != nil ? .blue : .secondary)
                        }
                    }
                }
                .padding(.trailing, 4)
            }
        }
        .padding(14)
        .frame(width: 420, height: 520)
        .task {
            notificationStatus = await NotificationService.checkPermissionStatus()
        }
    }
}
