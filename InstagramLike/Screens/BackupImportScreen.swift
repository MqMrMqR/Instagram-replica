import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Keep the selection and result on the same screen. Dismissing Files must
/// never have to present another sheet or push a navigation destination.
struct BackupImportScreen: View {
    @Binding var busy: Bool
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var picking = false
    @State private var selected: BackupFile?
    @State private var files: [URL] = []
    @State private var folderError: String?
    @State private var problem: String?
    @State private var restored = false

    private var folderPath: String {
        let app = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Instagram"
        return "On My iPhone → \(app) → \(BackupTransfer.folderName)"
    }

    var body: some View {
        Form {
            if restored {
                Section {
                    Label("Backup restored.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("Current account: @\(accounts.current.username)")
                    Button("Done") { dismiss() }
                }
            } else if let selected {
                Section("Selected file") {
                    Label(selected.url.lastPathComponent, systemImage: "doc.text")
                        .lineLimit(3).truncationMode(.middle)
                    LabeledContent("Size", value: selected.size.formatted(.byteCount(style: .file)))
                }
                if busy {
                    Section { ProgressView("Restoring backup… Keep the app open.") }
                } else {
                    Section {
                        if let problem { warning(problem) }
                        Text("Restoring replaces local accounts, posts, media, notes and conversations. Only restore a backup you trust.")
                        Button("Restore Backup", role: .destructive) { restore(selected) }
                        Button("Cancel", role: .cancel) {
                            selected.discardPickerCopy()
                            self.selected = nil
                            problem = nil
                            refresh()
                        }
                    } footer: {
                        Text("The file is checked before your data changes. If your current save is readable, you can undo the restore with Recover Previous Save.")
                    }
                }
            } else {
                Section {
                    Button {
                        KeyboardDismissal.dismiss()
                        problem = nil
                        picking = true
                    } label: {
                        Label("Choose Backup File", systemImage: "folder")
                    }
                    if let problem { warning(problem) }
                } footer: {
                    Text("Choose the JSON file you exported. You can review it before restoring.")
                }
                Section {
                    Text("If Files doesn't return your selection, copy the JSON file to this folder in the Files app, then return here and tap its name.")
                    Text(folderPath).font(.callout.weight(.semibold)).textSelection(.enabled)
                    if let folderError { warning(folderError) }
                    ForEach(files, id: \.self) { url in
                        Button { select(url, temporary: false) } label: {
                            Label(url.lastPathComponent, systemImage: "doc.text")
                                .lineLimit(3).truncationMode(.middle)
                        }
                    }
                    Button { refresh() } label: { Label("Refresh Folder", systemImage: "arrow.clockwise") }
                } header: {
                    Text("Import from device folder")
                } footer: {
                    Text("Files in this folder are visible in Files. Keep the original somewhere safe and remove the transfer copy after restoring.")
                }
            }
        }
        .navigationTitle("Import Backup")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(busy)
        .interactiveDismissDisabled(busy)
        .onAppear { refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && selected == nil && !restored { refresh() }
        }
        .sheet(isPresented: $picking, onDismiss: {
            if selected == nil && problem == nil {
                problem = "No file received. Try again or use the device folder below."
            }
        }) {
            BackupFilePicker { url in
                if let url { select(url, temporary: true) }
                picking = false
            }
        }
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
    }

    private func refresh() {
        do {
            files = try BackupTransfer.files(in: .documentsDirectory)
            folderError = nil
        } catch {
            files = []
            folderError = error.localizedDescription
        }
    }

    private func select(_ url: URL, temporary: Bool) {
        do {
            selected = try BackupFile(url: url, temporary: temporary)
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }

    private func restore(_ file: BackupFile) {
        guard !busy, !restored else { return }
        busy = true
        problem = nil
        Task {
            defer { busy = false }
            do {
                try await PreviewStudio.shared.restoreSave(file.url, accounts: accounts, social: social)
                file.discardPickerCopy()
                restored = true
                selected = nil
            } catch is DecodingError {
                problem = "This file does not match the expected backup format. Choose an exported InstagramLike save."
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}

// Import a copy so the app never depends on retaining an external file
// provider's security scope while the user reviews the backup.
private struct BackupFilePicker: UIViewControllerRepresentable {
    let complete: (URL?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(complete: complete) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let complete: (URL?) -> Void
        init(complete: @escaping (URL?) -> Void) { self.complete = complete }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            complete(urls.first)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            complete(nil)
        }
    }
}
