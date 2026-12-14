import Foundation
import Photos
import SwiftUI

struct SavedState: Codable {
    var reviewed: [String]
    var pending: [String]
    var lastSession: Date?
    var oldestFirst: Bool
}

struct Decision {
    let id: String
    let deleted: Bool
}


final class PhotoStore: ObservableObject {
    @Published var authStatus: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published var queue: [PHAsset] = []
    @Published var index: Int = 0
    @Published var totalImages: Int = 0
    @Published var reviewed: Set<String> = []
    @Published var pendingDelete: [String] = []
    @Published var lastSession: Date?
    @Published var oldestFirst: Bool = true
    @Published var isLoading: Bool = false
    @Published var message: String?
    @Published var history: [Decision] = []
    @Published var sessionKept: Int = 0
    @Published var sessionDeleted: Int = 0

    init() {
        load()
    }

    // MARK: - Valori calcolati

    var current: PHAsset? {
        index < queue.count ? queue[index] : nil
    }

    var remaining: Int {
        max(0, queue.count - index)
    }

    var hasAccess: Bool {
        authStatus == .authorized || authStatus == .limited
    }

    var lastSessionText: String {
        guard let d = lastSession else { return "mai" }
        return d.formatted(date: .abbreviated, time: .shortened)
    }

    // MARK: - Permessi

    func requestAccess() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            DispatchQueue.main.async {
                self.authStatus = status
                if status == .authorized || status == .limited {
                    self.refresh()
                }
            }
        }
    }

    // MARK: - Caricamento foto

    func refresh() {
        guard hasAccess else { return }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: oldestFirst)]
        let result = PHAsset.fetchAssets(with: options)
        let alreadyReviewed = reviewed
        isLoading = true
        DispatchQueue.global(qos: .userInitiated).async {
            var list: [PHAsset] = []
            list.reserveCapacity(result.count)
            result.enumerateObjects { asset, _, _ in
                if !alreadyReviewed.contains(asset.localIdentifier) {
                    list.append(asset)
                }
            }
            let finalList = list
            let total = result.count
            DispatchQueue.main.async {
                self.queue = finalList
                self.index = 0
                self.totalImages = total
                self.isLoading = false
            }
        }
    }

    // MARK: - Sessione

    func startSession() {
        index = 0
        history = []
        sessionKept = 0
        sessionDeleted = 0
        message = nil
    }

    func decide(delete: Bool) {
        guard let asset = current else { return }
        let id = asset.localIdentifier
        reviewed.insert(id)
        if delete {
            pendingDelete.append(id)
            sessionDeleted += 1
        } else {
            sessionKept += 1
        }
        history.append(Decision(id: id, deleted: delete))
        index += 1
        lastSession = Date()
        save()
    }

    func undo() {
        guard index > 0, let last = history.popLast() else { return }
        index -= 1
        reviewed.remove(last.id)
        if last.deleted {
            pendingDelete.removeAll { $0 == last.id }
            sessionDeleted = max(0, sessionDeleted - 1)
        } else {
            sessionKept = max(0, sessionKept - 1)
        }
        save()
    }

    func endSession() {
        if index > 0 {
            queue = Array(queue.dropFirst(index))
        }
        index = 0
        history = []
        if !pendingDelete.isEmpty {
            commitDeletions()
        }
    }

    // MARK: - Eliminazione

    func commitDeletions() {
        let ids = pendingDelete
        guard !ids.isEmpty else { return }
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        let found = assets.count
        if found == 0 {
            pendingDelete = []
            save()
            return
        }
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.deleteAssets(assets)
        }) { success, _ in
            DispatchQueue.main.async {
                if success {
                    let done = Set(ids)
                    self.pendingDelete.removeAll { done.contains($0) }
                    self.message = "Eliminate \(found) foto. Restano 30 giorni in \"Eliminati di recente\"."
                } else {
                    self.message = "Eliminazione annullata: le foto restano in attesa."
                }
                self.save()
            }
        }
    }

    func restorePending() {
        for id in pendingDelete {
            reviewed.remove(id)
        }
        pendingDelete = []
        message = "Le foto in attesa sono tornate tra quelle da controllare."
        save()
        refresh()
    }

    func resetProgress() {
        reviewed = []
        pendingDelete = []
        lastSession = nil
        message = "Progressi azzerati."
        save()
        refresh()
    }

    // MARK: - Salvataggio

    private static var fileURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("stato.json")
    }

    func save() {
        let state = SavedState(
            reviewed: Array(reviewed),
            pending: pendingDelete,
            lastSession: lastSession,
            oldestFirst: oldestFirst
        )
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: Self.fileURL, options: .atomic)
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: Self.fileURL),
              let state = try? JSONDecoder().decode(SavedState.self, from: data) else { return }
        reviewed = Set(state.reviewed)
        pendingDelete = state.pending
        lastSession = state.lastSession
        oldestFirst = state.oldestFirst
    }
}
