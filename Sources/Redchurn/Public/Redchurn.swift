import Foundation
import Combine
import UserNotifications

/// Main entry point. Configure once in your `@main` `init()` and consume from anywhere.
///
/// ```swift
/// @main
/// struct MyApp: App {
///   init() {
///     Redchurn.configure(
///       sdkKey: "rdchrn_live_...",
///       rcAppUserId: Purchases.shared.appUserID,
///       debug: true
///     )
///   }
///   var body: some Scene { WindowGroup { RootView() } }
/// }
/// ```
@MainActor
public final class Redchurn: ObservableObject {

    // MARK: - Shared instance

    public static let shared = Redchurn()

    /// Convenience wrapper around `Redchurn.shared.configure(...)`.
    @discardableResult
    public static func configure(
        sdkKey: String,
        rcAppUserId: String? = nil,
        apiBaseURL: String = RedchurnConstants.defaultAPIBaseURL,
        locale: String? = RedchurnConfig.detectDeviceLocale(),
        debug: Bool = false,
        autoRegister: Bool = true,
        prefetchConfig: Bool = true,
        versionPollInterval: TimeInterval = RedchurnConstants.versionPollInterval,
        configCacheTTL: TimeInterval = RedchurnConstants.configCacheTTL,
        notificationsEnabled: Bool = true,
        onError: (@Sendable (RedchurnError) -> Void)? = nil
    ) -> Redchurn {
        let config = RedchurnConfig(
            sdkKey: sdkKey,
            apiBaseURL: apiBaseURL,
            rcAppUserId: rcAppUserId,
            platform: .ios,
            locale: locale,
            debug: debug,
            autoRegister: autoRegister,
            prefetchConfig: prefetchConfig,
            versionPollInterval: versionPollInterval,
            configCacheTTL: configCacheTTL,
            notificationsEnabled: notificationsEnabled,
            onError: onError
        )
        shared.configure(config)
        return shared
    }

    // MARK: - Internal state

    private var config: RedchurnConfig
    private var apiClient: RedchurnAPIClient?
    private var configStore: RedchurnConfigStore?
    private var lifecycleObserver: RedchurnLifecycleObserver?
    private var logger: RedchurnLogger

    /// Tells whether the SDK has finished booting (register + prefetch).
    /// Observable for SwiftUI.
    @Published public private(set) var ready: Bool = false

    /// Latest remote config (workflows, offers, copy). `nil` until the first fetch lands.
    @Published public private(set) var remoteConfig: RedchurnRemoteConfig?

    private var cancellables: Set<AnyCancellable> = []

    private init() {
        self.config = RedchurnConfig(sdkKey: "")
        self.logger = RedchurnLogger(debug: false, onError: nil)
    }

    // MARK: - Configuration

    /// Configure with a full `RedchurnConfig`. Calling this again replaces the previous setup.
    public func configure(_ config: RedchurnConfig) {
        // Tear down any previous setup
        lifecycleObserver?.stop()
        configStore?.stopPolling()
        cancellables.removeAll()

        self.config = config
        self.logger = RedchurnLogger(debug: config.debug, onError: config.onError)

        guard config.isValid else {
            logger.log("Invalid SDK key — provider will run in no-op mode.")
            self.ready = true
            return
        }

        let client = RedchurnAPIClient(config: config, logger: logger)
        let store = RedchurnConfigStore(client: client, logger: logger, config: config)
        self.apiClient = client
        self.configStore = store

        // Mirror `ready` and `remoteConfig` from the store onto self.
        // We dispatch back to the MainActor explicitly to satisfy strict
        // concurrency in Swift 6 without losing iOS 15 compatibility.
        store.$ready
            .sink { [weak self] value in
                Task { @MainActor [weak self] in self?.ready = value }
            }
            .store(in: &cancellables)
        store.$remoteConfig
            .sink { [weak self] value in
                Task { @MainActor [weak self] in self?.remoteConfig = value }
            }
            .store(in: &cancellables)

        store.bootstrap()
        installLifecycleObserver()
    }

    /// Update the RevenueCat App User ID after the SDK has been configured
    /// (e.g. user logs in).
    public func setRCAppUserId(_ value: String?) {
        config.rcAppUserId = value
        configStore?.setRCAppUserId(value)
        let nextConfig = config
        Task {
            await apiClient?.updateConfig(nextConfig)
            if let value, !value.isEmpty {
                _ = await apiClient?.register(rcAppUserId: value)
            }
        }
    }

    public var rcAppUserId: String? { config.rcAppUserId }

    /// Force-refresh the remote config now. Returns the latest value or `nil` on failure.
    @discardableResult
    public func refreshConfig() async -> RedchurnRemoteConfig? {
        await configStore?.refreshConfig()
    }

    // MARK: - Lifecycle heartbeat

    private func installLifecycleObserver() {
        let observer = RedchurnLifecycleObserver { [weak self] in
            self?.sendForegroundHeartbeat()
        }
        lifecycleObserver = observer
        observer.start()
        // Initial heartbeat after bootstrap finishes
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.waitForReady()
            self.lifecycleObserver?.fireImmediate()
        }
    }

    private func sendForegroundHeartbeat() {
        guard let rcAppUserId = config.rcAppUserId, !rcAppUserId.isEmpty else { return }
        let platformRaw = config.platform.rawValue
        Task { @MainActor [weak self] in
            await self?.fireEvent(.init(
                type: .appOpen,
                rcAppUserId: rcAppUserId,
                metadata: ["platform": .string(platformRaw)]
            ))
            // Also re-check the remote config on foreground.
            await self?.configStore?.checkVersionAndRefresh()
        }
    }

    private func waitForReady() async {
        // Cheap poll-await: ready usually flips within ~50ms after `configure`.
        for _ in 0..<200 {
            if ready { return }
            try? await Task.sleep(nanoseconds: 50_000_000) // 50 ms
        }
    }

    // MARK: - API surface for controllers / advanced callers

    /// Track an arbitrary event (used internally by controllers). Returns true on success.
    @discardableResult
    public func fireEvent(_ payload: RedchurnEventPayload) async -> Bool {
        guard let apiClient else { return false }
        switch await apiClient.trackEvent(payload) {
        case .success: return true
        case .failure: return false
        }
    }

    /// Record a flow outcome.
    @discardableResult
    public func recordOutcome(_ payload: RedchurnOutcomePayload) async -> Bool {
        guard let apiClient else { return false }
        switch await apiClient.recordOutcome(payload) {
        case .success: return true
        case .failure: return false
        }
    }

    /// Fetch the active prompts for a given user.
    public func fetchPrompts(rcAppUserId: String) async -> [RedchurnPrompt] {
        guard let apiClient else { return [] }
        switch await apiClient.fetchPrompts(rcAppUserId: rcAppUserId) {
        case .success(let value): return value
        case .failure: return []
        }
    }

    /// Sync local notifications for a flow after eligibility is known.
    public func syncNotifications(
        flow: RedchurnFlow,
        rcAppUserId: String,
        eligible: Bool
    ) async -> RedchurnNotificationCoordinator.RedchurnNotificationSyncResult {
        await RedchurnNotificationCoordinator.shared.syncFlow(
            flow: flow,
            rcAppUserId: rcAppUserId,
            eligible: eligible,
            remoteConfig: remoteConfig,
            appName: remoteConfig?.app.name,
            enabled: config.notificationsEnabled
        )
    }

    public func cancelNotifications(flow: RedchurnFlow, rcAppUserId: String) async {
        await RedchurnNotificationCoordinator.shared.cancelFlow(
            flow: flow,
            rcAppUserId: rcAppUserId,
            remoteConfig: remoteConfig
        )
    }

    /// Returns `true` when the dashboard has the flow on **and** the in-app channel enabled.
    public func isFlowInAppEnabled(_ flow: RedchurnFlow) -> Bool {
        remoteConfig?.isFlowInAppEnabled(flow) ?? false
    }

    // MARK: - Server push (APNs)

    /// Register the APNs device token so Redchurn can deliver billing-recovery /
    /// win-back push even when the app is closed (unlike local notifications,
    /// which only fire if the SDK scheduled them while the app was running).
    ///
    /// Returns `true` when the token was accepted by the server.
    ///
    /// Call from `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)`.
    ///
    /// ```swift
    /// func application(_ app: UIApplication,
    ///   didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
    ///   Task { await Redchurn.shared.registerPushToken(token) }
    /// }
    /// ```
    @discardableResult
    public func registerPushToken(_ deviceToken: Data) async -> Bool {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        return await registerPushToken(hex)
    }

    /// Register an already hex-encoded APNs token. Returns `true` on success.
    @discardableResult
    public func registerPushToken(_ token: String) async -> Bool {
        guard let apiClient, !token.isEmpty else { return false }
        switch await apiClient.registerPushToken(token, provider: "apns") {
        case .success:
            return true
        case .failure:
            return false
        }
    }

    // MARK: - Dev test notification

    /// Dev helper: schedule an immediate *local* notification so you can preview
    /// the OS rendering on-device without waiting for a real billing event.
    /// Returns `true` if the notification was scheduled.
    @discardableResult
    public func scheduleTestNotification(
        title: String? = nil,
        body: String? = nil,
        after seconds: TimeInterval = 4
    ) async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard granted else { return false }

        let fallback = remoteConfig?.copies.billingRecovery.notifications?.first
        let content = UNMutableNotificationContent()
        content.title = title ?? fallback?.title ?? "Redchurn test"
        content.body = body ?? fallback?.message
            ?? "If you can read this, notifications are wired up correctly."
        content.sound = .default
        content.userInfo = ["redchurn": true, "flow": "billing_recovery", "stepKey": "test"]

        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(1, seconds),
            repeats: false
        )
        let request = UNNotificationRequest(
            identifier: "rcn_test_\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: trigger
        )

        do {
            try await UNUserNotificationCenter.current().add(request)
            return true
        } catch {
            return false
        }
    }

    /// Returns the cancel offers configured in the dashboard (non-empty offerKey only).
    public var cancelOffers: [RedchurnCancelOffer] {
        (remoteConfig?.cancelOffers ?? []).filter { !$0.offerKey.rawValue.isEmpty }
    }

    /// Returns the cancel-save copy block (or sensible defaults).
    public var cancelSaveCopy: RedchurnCancelSaveCopy {
        remoteConfig?.copies.cancelSave ?? .init(
            title: "Before you go",
            message: "Pick an option below instead of cancelling.",
            declineLabel: "Continue cancellation"
        )
    }

    public var cancelSaveStyle: RedchurnInAppStyle {
        RedchurnStyleParser.parse(cancelSaveCopy.style)
    }

    public var billingRecoveryStyle: RedchurnInAppStyle {
        RedchurnStyleParser.parse(remoteConfig?.copies.billingRecovery.style)
    }

    public var winBackStyle: RedchurnInAppStyle {
        RedchurnStyleParser.parse(remoteConfig?.copies.winBack.style)
    }

    /// Enabled cancel survey reasons from the remote config, if any.
    public var cancelSurveyReasons: [RedchurnCancelSurveyReason] {
        (remoteConfig?.cancelSurvey?.reasons ?? []).filter {
            !$0.reasonKey.isEmpty && !$0.label.isEmpty
        }
    }

    /// Internal accessor used by controllers — not stable.
    var _logger: RedchurnLogger { logger }
}
