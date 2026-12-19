import Foundation
import Network
import Observation
import QuizKit

/// Поиск ведущих в локальной сети: Bonjour-сервис `_quizhall._tcp` с кодом комнаты в TXT-записи.
@MainActor
@Observable
final class HallBrowser {
    struct Host: Identifiable, Hashable {
        var id: String { name }
        let name: String
        let room: String?
        let endpoint: NWEndpoint
    }

    private(set) var hosts: [Host] = []
    private(set) var errorMessage: String?
    @ObservationIgnored private var browser: NWBrowser?

    func start() {
        guard browser == nil else { return }
        errorMessage = nil
        let parameters = NWParameters()
        parameters.includePeerToPeer = false
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: GameServer.serviceType, domain: nil), using: parameters)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            MainActor.assumeIsolated { self?.update(results) }
        }
        browser.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .failed, .waiting:
                    self?.errorMessage = String(localized: "Нет доступа к локальной сети. Разрешите его в Настройках → Конфиденциальность → Локальная сеть.")
                case .ready:
                    self?.errorMessage = nil
                default:
                    break
                }
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }

    private func update(_ results: Set<NWBrowser.Result>) {
        hosts = results.compactMap { result -> Host? in
            guard case .service(let name, _, _, _) = result.endpoint else { return nil }
            var room: String?
            if case .bonjour(let record) = result.metadata { room = record["room"] }
            return Host(name: name, room: room, endpoint: result.endpoint)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
