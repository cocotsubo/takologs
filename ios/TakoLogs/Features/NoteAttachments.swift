import SwiftUI
import PhotosUI
import AVFoundation
import UniformTypeIdentifiers
import QuickLook

/// Lot 04 : stockage local des pièces jointes des notes (dossier Application Support/NoteMedia, non synchronisé).
enum NoteMedia {
    static var folder: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("NoteMedia", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static func url(_ a: NoteAttachment) -> URL { folder.appendingPathComponent(a.fileName) }

    static func save(_ data: Data, ext: String, kind: NoteAttachment.Kind, originalName: String = "") -> NoteAttachment? {
        let name = UUID().uuidString + "." + ext
        do {
            try data.write(to: folder.appendingPathComponent(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return NoteAttachment(kind: kind, fileName: name, originalName: originalName)
        } catch { return nil }
    }

    static func importFile(_ src: URL) -> NoteAttachment? {
        let access = src.startAccessingSecurityScopedResource()
        defer { if access { src.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: src) else { return nil }
        return save(data, ext: src.pathExtension.isEmpty ? "bin" : src.pathExtension, kind: .file, originalName: src.lastPathComponent)
    }

    static func delete(_ a: NoteAttachment) { try? FileManager.default.removeItem(at: url(a)) }
}

/// Enregistreur de note vocale.
@MainActor
final class VoiceRecorder: NSObject, ObservableObject {
    @Published var recording = false
    @Published var denied = false
    private var recorder: AVAudioRecorder?
    private var fileURL: URL?

    func start() async {
        let ok = await AVAudioApplication.requestRecordPermission()
        guard ok else { denied = true; return }
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .mixWithOthers])
        try? s.setActive(true)
        let url = NoteMedia.folder.appendingPathComponent(UUID().uuidString + ".m4a")
        let settings: [String: Any] = [AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1,
                                       AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue]
        recorder = try? AVAudioRecorder(url: url, settings: settings)
        fileURL = url
        recording = recorder?.record() ?? false
    }

    /// Arrête et renvoie la pièce jointe.
    func stop() -> NoteAttachment? {
        recorder?.stop()
        recording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        guard let url = fileURL, FileManager.default.fileExists(atPath: url.path) else { return nil }
        fileURL = nil
        return NoteAttachment(kind: .audio, fileName: url.lastPathComponent)
    }
}

/// Barre d'ajout de pièces jointes (photo, vocal, fichier) pour une note en cours d'écriture.
struct AttachmentPicker: View {
    @Binding var attachments: [NoteAttachment]
    @StateObject private var rec = VoiceRecorder()
    @State private var photoItem: PhotosPickerItem?
    @State private var importing = false
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label(TL("Photo", "Photo"), systemImage: "photo").font(.tako(.footnote, weight: .semibold))
                }
                .buttonStyle(.glass)
                Button {
                    if rec.recording { if let a = rec.stop() { attachments.append(a) } }
                    else { Task { await rec.start() } }
                } label: {
                    Label(rec.recording ? TL("Stop", "Stop") : TL("Vocal", "Voice"), systemImage: rec.recording ? "stop.circle.fill" : "mic.fill")
                        .font(.tako(.footnote, weight: .semibold))
                        .foregroundStyle(rec.recording ? p.danger : p.foreground)
                }
                .buttonStyle(.glass)
                Button { importing = true } label: {
                    Label(TL("Fichier", "File"), systemImage: "paperclip").font(.tako(.footnote, weight: .semibold))
                }
                .buttonStyle(.glass)
            }
            if rec.denied {
                Text(TL("Micro refusé : autorise-le dans Réglages iOS › TakoLogs.", "Microphone denied: allow it in iOS Settings › TakoLogs."))
                    .font(.tako(.caption2)).foregroundStyle(p.danger)
            }
            if !attachments.isEmpty { AttachmentStrip(attachments: attachments, onDelete: { a in NoteMedia.delete(a); attachments.removeAll { $0.id == a.id } }) }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data), let jpg = img.jpegData(compressionQuality: 0.8),
                   let a = NoteMedia.save(jpg, ext: "jpg", kind: .photo) {
                    attachments.append(a)
                }
                photoItem = nil
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let u = urls.first, let a = NoteMedia.importFile(u) { attachments.append(a) }
        }
    }
}

/// Aperçu des pièces jointes d'une note ; un toucher ouvre l'aperçu iOS (photo, lecture audio, document).
struct AttachmentStrip: View {
    let attachments: [NoteAttachment]
    var onDelete: ((NoteAttachment) -> Void)? = nil
    @State private var preview: URL?
    @Environment(\.palette) private var p

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(attachments) { a in
                    Button { preview = NoteMedia.url(a) } label: { thumb(a) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            if let onDelete { Button(role: .destructive) { onDelete(a) } label: { Label(T("common.delete"), systemImage: "trash") } }
                        }
                }
            }
        }
        .quickLookPreview($preview)
    }

    @ViewBuilder
    private func thumb(_ a: NoteAttachment) -> some View {
        switch a.kind {
        case .photo:
            if let img = UIImage(contentsOfFile: NoteMedia.url(a).path) {
                Image(uiImage: img).resizable().scaledToFill().frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else { placeholder("photo") }
        case .audio: placeholder("waveform")
        case .file: placeholder("doc.fill", text: a.originalName)
        }
    }

    private func placeholder(_ icon: String, text: String = "") -> some View {
        VStack(spacing: 2) {
            Image(systemName: icon).font(.tako(.headline)).foregroundStyle(p.accent)
            if !text.isEmpty { Text(text).font(.tako(.caption2)).lineLimit(1) }
        }
        .frame(width: 56, height: 56)
        .glassCard(radius: 12)
    }
}
