import SwiftUI
import QuizKit

/// Экран зала на Apple TV: выбор ведущего в сети, затем — вопросы.
struct HallRootView: View {
    @State private var browser = HallBrowser()
    @State private var client: HallClient?
    @State private var autoConnected = false

    var body: some View {
        Group {
            if let client {
                HallPlayingView(client: client)
                    .onExitCommand {
                        client.disconnect()
                        self.client = nil
                    }
            } else {
                HostPickerView(hosts: browser.hosts, errorMessage: browser.errorMessage) { connect(to: $0) }
            }
        }
        .onAppear { browser.start() }
        .onChange(of: browser.hosts) { _, hosts in
            // TODO(решение): если в сети ровно один ведущий — подключаемся сами (один раз), чтобы не искать пульт.
            if client == nil, !autoConnected, hosts.count == 1, let host = hosts.first {
                autoConnected = true
                connect(to: host)
            }
        }
    }

    private func connect(to host: HallBrowser.Host) {
        let client = HallClient(host: host)
        client.connect()
        self.client = client
    }
}

/// Список ведущих в сети.
struct HostPickerView: View {
    let hosts: [HallBrowser.Host]
    let errorMessage: String?
    let onSelect: (HallBrowser.Host) -> Void

    var body: some View {
        VStack(spacing: 40) {
            Text("Экран зала").qzLabelStyle(size: 18)
            Text(hosts.isEmpty ? "Ищем ведущего в этой сети…" : "Выберите игру")
                .font(QZFont.display(48))
                .foregroundStyle(QZColor.text)
                .multilineTextAlignment(.center)
            if let errorMessage {
                Text(verbatim: errorMessage)
                    .font(QZFont.body(26))
                    .foregroundStyle(QZColor.error)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 1100)
            }
            if hosts.isEmpty {
                ProgressView().tint(QZColor.accent)
                Text("Откройте игру на пульте ведущего. Apple TV и пульт должны быть в одной сети Wi‑Fi.")
                    .font(QZFont.body(26))
                    .foregroundStyle(QZColor.textMuted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 1100)
            } else {
                VStack(spacing: 20) {
                    ForEach(hosts) { host in
                        Button { onSelect(host) } label: {
                            HStack(spacing: 24) {
                                Image(systemName: "dot.radiowaves.left.and.right")
                                Text(verbatim: host.name).font(QZFont.display(32))
                                Spacer()
                            }
                            .frame(width: 1000)
                            .padding(.vertical, 12)
                        }
                    }
                }
            }
        }
        .padding(80)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .qzScreenBackground()
    }
}

/// Идущая игра: экран зала во весь экран и маленькие подсказки о связи и загрузке.
struct HallPlayingView: View {
    let client: HallClient

    var body: some View {
        HallScreenView(state: client.state, media: HallMediaContext(
            image: { [images = client.images] id in images[id] },
            player: client.player.player,
            isPlaying: client.player.isPlaying,
            elapsed: client.player.elapsed,
            clipLength: client.player.clipLength
        ))
        .ignoresSafeArea()
        .overlay(alignment: .bottom) { statusBar }
    }

    @ViewBuilder
    private var statusBar: some View {
        let text: String? = switch client.status {
        case .connecting: String(localized: "Подключаемся…")
        case .reconnecting: String(localized: "Связь с ведущим потеряна. Переподключаемся…")
        case .failed(let message): message
        case .connected:
            if case .waiting = client.state, client.total > 0, client.loaded < client.total {
                String(localized: "Загружаем медиа: \(client.loaded) из \(client.total)")
            } else {
                nil
            }
        }
        if let text {
            Text(verbatim: text)
                .font(QZFont.mono(22, medium: true))
                .foregroundStyle(client.status == .connected ? QZColor.textMuted : QZColor.warning)
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .background(QZColor.panel, in: Capsule())
                .overlay { Capsule().strokeBorder(QZColor.line, lineWidth: 1) }
                .padding(.bottom, 48)
        }
    }
}

#Preview("Поиск ведущего") {
    HostPickerView(hosts: [], errorMessage: nil) { _ in }
}

#Preview("Ошибка сети") {
    HostPickerView(hosts: [], errorMessage: "Нет доступа к локальной сети. Разрешите его в Настройках → Конфиденциальность → Локальная сеть.") { _ in }
}
