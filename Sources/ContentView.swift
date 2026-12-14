import SwiftUI
import Photos

struct ContentView: View {
    @StateObject private var store = PhotoStore()
    @State private var showSession = false
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            Group {
                switch store.authStatus {
                case .authorized, .limited:
                    mainView
                case .notDetermined:
                    accessView
                default:
                    deniedView
                }
            }
            .navigationTitle("Pulizia Foto")
        }
        .fullScreenCover(isPresented: $showSession, onDismiss: {
            store.endSession()
        }) {
            SwipeView(store: store) {
                showSession = false
            }
        }
        .onAppear {
            store.refresh()
        }
    }

    // MARK: - Schermata principale

    private var mainView: some View {
        List {
            Section {
                statRow("Da controllare", store.isLoading ? "…" : "\(store.remaining)")
                statRow("Già controllate", "\(store.reviewed.count)")
                statRow("Ultima sessione", store.lastSessionText)
            }

            Section {
                Picker("Ordine", selection: $store.oldestFirst) {
                    Text("Dalle più vecchie").tag(true)
                    Text("Dalle più recenti").tag(false)
                }
                .onChange(of: store.oldestFirst) { _ in
                    store.save()
                    store.refresh()
                }

                Button {
                    store.startSession()
                    showSession = true
                } label: {
                    Label("Inizia sessione", systemImage: "play.fill")
                        .font(.headline)
                }
                .disabled(store.isLoading || store.remaining == 0)
            } footer: {
                Text("Scorri a sinistra per eliminare, a destra per tenere. Le foto scartate vengono eliminate tutte insieme quando premi Fine.")
            }

            if !store.pendingDelete.isEmpty {
                Section {
                    Button(role: .destructive) {
                        store.commitDeletions()
                    } label: {
                        Label("Elimina ora", systemImage: "trash")
                    }
                    Button {
                        store.restorePending()
                    } label: {
                        Label("Non eliminarle, rimettile da controllare", systemImage: "arrow.uturn.backward")
                    }
                } header: {
                    Text("In attesa di eliminazione: \(store.pendingDelete.count)")
                }
            }

            if let msg = store.message {
                Section {
                    Text(msg)
                        .foregroundStyle(.secondary)
                }
            }

            if store.authStatus == .limited {
                Section {
                    Text("Hai dato accesso solo ad alcune foto. Per controllarle tutte: Impostazioni → Pulizia Foto → Foto → Accesso completo.")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            Section {
                Button("Azzera i progressi", role: .destructive) {
                    confirmReset = true
                }
            } footer: {
                Text("Le foto eliminate restano 30 giorni in \"Eliminati di recente\" nell'app Foto.")
            }
        }
        .refreshable {
            store.refresh()
        }
        .confirmationDialog("Vuoi davvero ricominciare da capo? Tutte le foto torneranno da controllare.",
                            isPresented: $confirmReset,
                            titleVisibility: .visible) {
            Button("Azzera", role: .destructive) {
                store.resetProgress()
            }
            Button("Annulla", role: .cancel) {}
        }
    }

    private func statRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    // MARK: - Permessi

    private var accessView: some View {
        VStack(spacing: 20) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 64))
                .foregroundStyle(.pink)
            Text("Per funzionare l'app deve poter vedere ed eliminare le tue foto.")
                .multilineTextAlignment(.center)
            Button("Consenti accesso alle foto") {
                store.requestAccess()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }

    private var deniedView: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("Accesso alle foto negato.\nVai in Impostazioni → Pulizia Foto → Foto e scegli \"Accesso completo\".")
                .multilineTextAlignment(.center)
            Button("Apri Impostazioni") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.bordered)
        }
        .padding()
    }
}
