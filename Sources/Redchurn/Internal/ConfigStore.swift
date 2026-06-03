import Foundation
import Combine

/// `@MainActor` Observable store that owns the cached remote config and the
/// `ready` flag exposed to controllers and SwiftUI components.
@MainActor
final class RedchurnConfigStore: ObservableObject {
    @Published private(set) var ready: Bool = false
    @Published private(set) var remoteConfig: RedchurnRemoteConfig?

    private let client: RedchurnAPIClient
    private let logger: RedchurnLogger
    private var bootstrapTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var pollInterval: TimeInterval
    private var autoRegister: Bool
    private var prefetchConfig: Bool
    private var lastRCUserId: String?

    init(
        client: RedchurnAPIClient,
        logger: RedchurnLogger,
        config: RedchurnConfig
    ) {
        self.client = client
        self.logger = logger
        self.pollInterval = config.versionPollInterval
        self.autoRegister = config.autoRegister
        self.prefetchConfig = config.prefetchConfig
        self.lastRCUserId = config.rcAppUserId
    }

    func bootstrap() {
        bootstrapTask?.cancel()
        bootstrapTask = Task { [weak self] in
            guard let self else { return }
            await self.runBootstrap()
        }
    }

    func reconfigure(config: RedchurnConfig) {
        ready = false
        remoteConfig = nil
        pollInterval = config.versionPollInterval
        autoRegister = config.autoRegister
        prefetchConfig = config.prefetchConfig
        lastRCUserId = config.rcAppUserId
        bootstrap()
    }

    func setRCAppUserId(_ value: String?) {
        lastRCUserId = value
    }

    func refreshConfig() async -> RedchurnRemoteConfig? {
        switch await client.fetchConfig(force: true) {
        case .success(let value):
            self.remoteConfig = value
            return value
        case .failure(let error):
            logger.log("refreshConfig failed: \(error.code.rawValue) \(error.message)")
            return nil
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    func startPollingIfNeeded() {
        guard pollInterval > 0, ready else { return }
        guard pollTask == nil else { return }

        pollTask = Task { [weak self] in
            guard let self else { return }
            // Hard floor of 15 s to keep network noise low if a host passes 1 s.
            let interval = max(15.0, self.pollInterval)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                if Task.isCancelled { break }
                await self.checkVersionAndRefresh()
            }
        }
    }

    func checkVersionAndRefresh() async {
        let cachedVersion = await client.cachedConfigVersion()
        switch await client.fetchVersion() {
        case .success(let response):
            if cachedVersion == nil || response.version != cachedVersion {
                if case .success(let refreshed) = await client.fetchConfig(force: true) {
                    self.remoteConfig = refreshed
                }
            }
        case .failure(let error):
            logger.log("version poll failed: \(error.code.rawValue)")
        }
    }

    // MARK: - Private

    private func runBootstrap() async {
        // Capture immutable values up-front so the task-group closures don't
        // need to reach back into MainActor-isolated mutable state.
        let apiClient = client
        let shouldRegister = autoRegister
        let shouldPrefetch = prefetchConfig
        let userIdSnapshot = lastRCUserId

        await withTaskGroup(of: RedchurnRemoteConfig?.self) { group in
            if shouldRegister {
                group.addTask {
                    _ = await apiClient.register(rcAppUserId: userIdSnapshot)
                    return nil
                }
            }
            if shouldPrefetch {
                group.addTask {
                    if case .success(let value) = await apiClient.fetchConfig() {
                        return value
                    }
                    return nil
                }
            }

            for await result in group {
                if let result {
                    remoteConfig = result
                }
            }
        }

        ready = true
        startPollingIfNeeded()
    }
}
