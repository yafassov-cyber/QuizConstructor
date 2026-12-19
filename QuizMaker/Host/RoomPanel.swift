import SwiftUI
import QuizKit

/// Комната на пульте: QR-код и ссылка для телефонов, игроки, экраны зала и переключатель звука.
struct RoomPanel: View {
    let session: GameSession
    @State private var copied: String?

    private var engine: GameEngine { session.engine }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch session.serverStatus {
            case .starting:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Открываем комнату…").font(QZFont.body(14)).foregroundStyle(QZColor.textMuted)
                }
            case .failed(let message):
                QZFieldMessage(message, color: QZColor.error)
                Button("Повторить", systemImage: "arrow.clockwise") {
                    Task { await session.openRoom() }
                }
                .buttonStyle(.qzSecondary)
            case .running:
                if session.mode.acceptsPlayers { joinBlock }
                players
                hallsBlock
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .qzCard()
    }

    // MARK: - Вход для игроков

    @ViewBuilder
    private var joinBlock: some View {
        Text("Вход для игроков").qzLabelStyle()
        HStack(alignment: .top, spacing: 16) {
            if let url = session.playURL, let qr = QRCode.image(for: url) {
                Image(decorative: qr, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 148, height: 148)
                    .padding(10)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: QZRadius.control))
                    .accessibilityLabel(Text("QR-код для входа в игру"))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Отсканируйте камерой телефона или откройте ссылку в браузере. Телефоны — в той же сети Wi‑Fi.")
                    .font(QZFont.body(14)).foregroundStyle(QZColor.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                if let url = session.playURL { linkRow(url) }
                HStack(spacing: 6) {
                    Text("Код комнаты").qzLabelStyle()
                    Text(verbatim: session.roomCode).font(QZFont.mono(18, medium: true)).foregroundStyle(QZColor.text)
                }
            }
        }
    }

    private func linkRow(_ url: String) -> some View {
        Button {
            Pasteboard.copy(url)
            copied = url
        } label: {
            HStack(spacing: 6) {
                Text(verbatim: url)
                    .font(QZFont.mono(13))
                    .foregroundStyle(QZColor.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: copied == url ? "checkmark" : "doc.on.doc")
                    .foregroundStyle(copied == url ? QZColor.accent : QZColor.textMuted)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Скопировать ссылку"))
    }

    // MARK: - Игроки

    @ViewBuilder
    private var players: some View {
        if session.mode.acceptsPlayers {
            let rows = session.playerRows
            let answered = rows.filter(\.hasAnswered).count
            HStack {
                Text(session.mode == .teams ? "Капитаны" : "Игроки").qzLabelStyle()
                Spacer()
                if case .question = engine.phase {
                    Text(verbatim: "Ответили \(answered) из \(rows.count)").font(QZFont.mono(12, medium: true))
                        .foregroundStyle(QZColor.textMuted)
                } else {
                    Text(verbatim: "\(rows.count)").font(QZFont.mono(12, medium: true)).foregroundStyle(QZColor.textMuted)
                }
            }
            if rows.isEmpty {
                Text("Пока никто не подключился.").font(QZFont.body(14)).foregroundStyle(QZColor.textMuted)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(rows) { row in playerChip(row) }
                }
            }
        }
    }

    private func playerChip(_ row: GameSession.PlayerRow) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(row.isConnected ? QZColor.accent : QZColor.textMuted)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: row.team ?? row.name)
                    .font(QZFont.body(14, medium: true)).foregroundStyle(QZColor.text).lineLimit(1)
                if row.team != nil {
                    Text(verbatim: row.name).font(QZFont.body(12)).foregroundStyle(QZColor.textMuted).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if row.hasAnswered {
                Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(QZColor.accent)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(QZColor.surface, in: RoundedRectangle(cornerRadius: QZRadius.control))
        .overlay { RoundedRectangle(cornerRadius: QZRadius.control).strokeBorder(QZColor.line, lineWidth: 1) }
        .opacity(row.isConnected ? 1 : 0.55)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(row.isConnected ? (row.hasAnswered ? "ответил" : "в игре") : "не в сети"))
    }

    // MARK: - Экраны зала

    @ViewBuilder
    private var hallsBlock: some View {
        Text("Экраны зала").qzLabelStyle()
        if session.halls.isEmpty {
            Text("Откройте «Квиз · Зал» на Apple TV или ссылку ниже в браузере телевизора.")
                .font(QZFont.body(14)).foregroundStyle(QZColor.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            ForEach(Array(session.halls.enumerated()), id: \.element.id) { index, hall in
                HStack(spacing: 8) {
                    Image(systemName: hall.isReady ? "checkmark.circle.fill" : "arrow.down.circle")
                        .foregroundStyle(hall.isReady ? QZColor.accent : QZColor.warning)
                    Text(verbatim: "Экран \(index + 1)").font(QZFont.body(14, medium: true)).foregroundStyle(QZColor.text)
                    Spacer()
                    Text(verbatim: hall.isReady ? String(localized: "Готов") : "\(hall.loaded) / \(hall.total)")
                        .font(QZFont.mono(12, medium: true)).foregroundStyle(QZColor.textMuted)
                }
            }
        }
        if let url = session.hallURL { linkRow(url) }
        Toggle(isOn: Binding(get: { session.soundOnHost }, set: { session.soundOnHost = $0 })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Звук на этом устройстве").font(QZFont.body(15, medium: true)).foregroundStyle(QZColor.text)
                Text("Выключите, если звук играет экран зала — чтобы не было эха.")
                    .font(QZFont.body(12)).foregroundStyle(QZColor.textMuted)
            }
        }
        .tint(QZColor.accent)
    }
}

#Preview("Комната") {
    let session = GameSession(quiz: PreviewData.insertedQuiz(), settings: .default, mode: .individual, teamNames: [])
    ScrollView {
        RoomPanel(session: session).padding(20)
    }
    .qzScreenBackground()
    .task { await session.openRoom() }
    .modelContainer(PreviewData.emptyContainer)
}
