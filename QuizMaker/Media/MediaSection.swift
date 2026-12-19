import SwiftUI
import SwiftData
import PhotosUI
import AVKit
import QuizKit

/// Блок медиа в карточке вопроса: что приложить, ссылка-подсказка и зона прикрепления.
struct MediaSection: View {
    let question: Question

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("Медиа").qzLabelStyle()
                if !question.hasAllMedia {
                    QZChip("Нет файла", color: QZColor.warning)
                }
            }
            if let hint = question.mediaHint {
                Label { Text(verbatim: hint) } icon: { Image(systemName: question.type.symbol) }
                    .font(QZFont.body(14))
                    .foregroundStyle(QZColor.text)
            }
            // Ссылка от Claude — только подсказка, где найти материал. Приложение ничего не скачивает.
            if let link = question.mediaLinkHint, let url = URL(string: link) ?? URL(string: link.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? "") {
                Link(destination: url) {
                    Label("Где найти: \(url.host() ?? link)", systemImage: "arrow.up.right.square")
                        .font(QZFont.body(13))
                }
                .tint(QZColor.textMuted)
            }

            switch question.type.mediaKind {
            case .image:
                imageSlots
            case .audio, .video:
                TimedMediaView(question: question, kind: question.type.mediaKind)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(QZColor.panel, in: RoundedRectangle(cornerRadius: QZRadius.card))
        .overlay { RoundedRectangle(cornerRadius: QZRadius.card).strokeBorder(QZColor.line, lineWidth: 1) }
    }

    @ViewBuilder
    private var imageSlots: some View {
        if question.type.mediaSlots == 1 {
            ImageSlotView(question: question, slot: 0, label: nil, isCorrect: false)
                .frame(maxWidth: 360)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                ForEach(0..<question.type.mediaSlots, id: \.self) { slot in
                    ImageSlotView(question: question, slot: slot, label: Self.letters[slot],
                                  isCorrect: slot == question.correctIndex)
                }
            }
        }
    }

    static let letters = ["A", "B", "C", "D"]
}

// MARK: - Слот картинки

struct ImageSlotView: View {
    let question: Question
    let slot: Int
    /// «A»–«D» для «Четырёх картинок».
    let label: String?
    let isCorrect: Bool

    @Environment(MediaController.self) private var media
    @State private var pickerItem: PhotosPickerItem?
    @State private var thumbnail: CGImage?
    @State private var isDropTargeted = false

    private var asset: MediaAsset? { question.media(inSlot: slot) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            preview
            controls
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            pickerItem = nil
            Task {
                do {
                    if let data = try await item.loadTransferable(type: Data.self) {
                        media.attachImage(data, to: question, slot: slot)
                    }
                } catch {
                    media.report(error)
                }
            }
        }
        .task(id: asset?.id) {
            thumbnail = asset.flatMap { Thumbnail.make(from: $0.data) }
        }
    }

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: QZRadius.card)
                .fill(QZColor.background)
            if let thumbnail {
                Image(decorative: thumbnail, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else if media.isBusy(question, slot: slot) {
                ProgressView()
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "photo.badge.plus").font(.system(size: 22))
                    Text("Перетащите или выберите").font(QZFont.body(12))
                }
                .foregroundStyle(QZColor.textMuted)
            }
        }
        .aspectRatio(question.type == .fourImages ? 1 : 16 / 9, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: QZRadius.card))
        .overlay {
            RoundedRectangle(cornerRadius: QZRadius.card)
                .strokeBorder(borderColor, style: StrokeStyle(lineWidth: isCorrect || isDropTargeted ? 2 : 1,
                                                              dash: asset == nil && !isDropTargeted ? [5, 4] : []))
        }
        .overlay(alignment: .topLeading) {
            if let label {
                HStack(spacing: 4) {
                    Text(verbatim: label).font(QZFont.mono(12, medium: true))
                    if isCorrect { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
                }
                .foregroundStyle(isCorrect ? QZColor.onAccent : QZColor.text)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(isCorrect ? question.type.accent : QZColor.surface, in: Capsule())
                .padding(8)
                .accessibilityLabel(Text(isCorrect ? "Картинка \(label), верная" : "Картинка \(label)"))
            }
        }
        .dropDestination(for: ImagePayload.self) { items, _ in
            guard let first = items.first else { return false }
            media.attachImage(first.data, to: question, slot: slot)
            return true
        } isTargeted: { isDropTargeted = $0 }
    }

    private var borderColor: Color {
        if isDropTargeted { return QZColor.accent }
        if isCorrect { return question.type.accent }
        return QZColor.lineMuted
    }

    private var controls: some View {
        HStack(spacing: 6) {
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Image(systemName: "photo.on.rectangle").frame(width: 44, height: 36)
            }
            .accessibilityLabel(Text("Выбрать из медиатеки"))

            Button {
                media.requestFile(for: question, slot: slot, kind: .image)
            } label: {
                Image(systemName: "folder").frame(width: 44, height: 36)
            }
            .accessibilityLabel(Text("Выбрать файл"))

            PasteButton(payloadType: ImagePayload.self) { [media, question, slot] items in
                guard let first = items.first else { return }
                Task { @MainActor in media.attachImage(first.data, to: question, slot: slot) }
            }
            .labelStyle(.iconOnly)
            .buttonBorderShape(.roundedRectangle(radius: QZRadius.control))

            Spacer(minLength: 0)
            if let asset {
                Button(role: .destructive) {
                    media.remove(asset, from: question)
                } label: {
                    Image(systemName: "trash").frame(width: 44, height: 36)
                }
                .accessibilityLabel(Text("Удалить картинку"))
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(QZColor.text)
    }
}

// MARK: - Аудио и видео

struct TimedMediaView: View {
    let question: Question
    let kind: MediaKind

    @Environment(MediaController.self) private var media
    @State private var player = ClipPlayer()
    @State private var fileURL: URL?
    @State private var duration: Double?
    @State private var videoItem: PhotosPickerItem?

    private var asset: MediaAsset? { question.media(inSlot: 0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let asset {
                attached(asset)
            } else if media.isBusy(question, slot: 0) {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Проверяем файл…").font(QZFont.body(14)).foregroundStyle(QZColor.textMuted)
                }
            } else {
                Text(kind == .audio ? "MP3, M4A или WAV. По умолчанию играет 0–30 сек."
                                    : "MP4 или MOV со звуком. По умолчанию играет 0–15 сек.")
                    .font(QZFont.body(13))
                    .foregroundStyle(QZColor.textMuted)
            }
            pickers
        }
        .onChange(of: videoItem) { _, item in
            guard let item else { return }
            videoItem = nil
            Task {
                do {
                    if let movie = try await item.loadTransferable(type: PickedMovie.self) {
                        media.attachTimed(from: movie.url, kind: .video, to: question,
                                          securityScoped: false, temporaryCopy: true)
                    }
                } catch {
                    media.report(error)
                }
            }
        }
        .task(id: asset?.id) {
            player.stop()
            fileURL = nil
            duration = nil
            guard let asset, let url = try? asset.fileURL() else { return }
            fileURL = url
            duration = try? await MediaInspector.inspect(url).duration
            player.load(url, at: asset.clipStart ?? 0)
        }
        .onDisappear { player.stop() }
    }

    @ViewBuilder
    private func attached(_ asset: MediaAsset) -> some View {
        if kind == .video {
            VideoPlayer(player: player.player)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: QZRadius.card))
                .frame(maxWidth: 480)
        }
        if let duration, let fileURL {
            ClipEditor(asset: asset, duration: duration, accent: question.type.accent) { start in
                if kind == .video { player.seek(to: start) }
            }
            HStack(spacing: 10) {
                Button {
                    if player.isPlaying {
                        player.stop()
                    } else if let clip = asset.clip {
                        player.play(fileURL, clip: clip)
                    }
                } label: {
                    Label(player.isPlaying ? "Стоп" : (kind == .audio ? "Прослушать фрагмент" : "Смотреть фрагмент"),
                          systemImage: player.isPlaying ? "stop.fill" : "play.fill")
                }
                .buttonStyle(QZButtonStyle(.primary, accent: question.type.accent))

                Button(role: .destructive) {
                    player.stop()
                    media.remove(asset, from: question)
                } label: {
                    Label("Удалить", systemImage: "trash")
                }
                .buttonStyle(.qzDestructive)
            }
        } else {
            ProgressView()
        }
    }

    private var pickers: some View {
        HStack(spacing: 10) {
            Button {
                media.requestFile(for: question, slot: 0, kind: kind)
            } label: {
                Label(asset == nil ? "Выбрать файл" : "Заменить файл", systemImage: "folder")
            }
            .buttonStyle(.qzSecondary)

            if kind == .video {
                PhotosPicker(selection: $videoItem, matching: .videos) {
                    Label("Из медиатеки", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(.qzSecondary)
            }
        }
    }
}

/// Начало и конец фрагмента.
struct ClipEditor: View {
    let asset: MediaAsset
    let duration: Double
    let accent: Color
    /// Вызывается при сдвиге начала — чтобы видео показало кадр.
    var onStartChanged: (Double) -> Void = { _ in }

    private var clip: ClipRange {
        asset.clip ?? ClipRange.defaultRange(for: asset.kind, duration: duration) ?? ClipRange(start: 0, end: duration)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Фрагмент").qzLabelStyle()
                Spacer()
                Text(verbatim: clip.label).font(QZFont.mono(12, medium: true)).foregroundStyle(QZColor.text)
            }
            row(title: "Начало", value: clip.start) { value in
                asset.clip = ClipRange(start: value, end: max(clip.end, value + ClipRange.minimumLength)).clamped(toDuration: duration)
                onStartChanged(asset.clip?.start ?? value)
            }
            row(title: "Конец", value: clip.end) { value in
                asset.clip = ClipRange(start: min(clip.start, value - ClipRange.minimumLength), end: value).clamped(toDuration: duration)
            }
            Text(verbatim: "Длина файла: \(ClipRange.clock(duration))")
                .font(QZFont.mono(11))
                .foregroundStyle(QZColor.textMuted)
        }
    }

    private func row(title: LocalizedStringKey, value: Double, set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 12) {
            Text(title).font(QZFont.body(13)).foregroundStyle(QZColor.textMuted).frame(width: 64, alignment: .leading)
            Slider(value: Binding(get: { value }, set: set), in: 0...max(duration, 0.5), step: 0.5)
                .tint(accent)
                .accessibilityLabel(Text(title))
                .accessibilityValue(Text(verbatim: ClipRange.clock(value)))
            Text(verbatim: ClipRange.clock(value)).font(QZFont.mono(12)).foregroundStyle(QZColor.text).frame(width: 44)
        }
    }
}
