//
//  File.swift
//  ApoorvaAppCore
//
//  Created by Manikanta Nandam on 04/10/26.
//

import Foundation
import ApoorvaModels
import ApoorvaModules
import ApoorvaUtilities
import ApoorvaEnvironment
import ApoorvaFeatureFlags
import ManiLogger

private let logger = AppLogger(category: .app)

@MainActor
public class AppContainer {
    public let environmentStore = EnvironmentStore()
    public let environment: AppEnvironment
    public let developerTools: DeveloperToolsProtocol = DeveloperTools()
    /// Set by `AppCoordinator`; fired when a debug override or fetch may have changed an effective config value.
    public var onConfigChanged: (() -> Void)?
    public let logBuffer: LogBuffer
    public let fileLogSink: FileLogSink
    public let servicesContainer = ServicesContainer()
    public let offlineStorageContainer: OfflineStorageContainer
    public lazy var repositoryContainer = RepositoryContainer(
        servicesContainer: servicesContainer,
        offlineStorageContainer: offlineStorageContainer
    )
    // Feature containers are grouped and lazy-loaded
    public lazy var modulesContainer = ModulesContainer(
        servicesContainer: servicesContainer,
        repositoryContainer: repositoryContainer,
        environment: environment
    )
    /// The signed-in member's org, store, role, flags and plan — read by every screen.
    public lazy var appSession = AppSession(
        settingsRepository: repositoryContainer.settingsRepository,
        storeRepository: repositoryContainer.storeRepository,
        memberRepository: repositoryContainer.memberRepository,
        saleRepository: repositoryContainer.saleRepository,
        developerTools: developerTools,
        analyticsService: servicesContainer.analyticsService,
        crashReportingService: servicesContainer.crashReportingService,
        featureFlagProvider: featureFlagProvider
    )

    public let themeStore = ThemeStore()

    /// The single read path for app-level config. Local overrides persist via
    /// `UserDefaultsFeatureFlagOverrideStore` regardless of build config — the Developer Settings
    /// screen that can set them is itself gated to debug builds (`makeFlagOverridesViewModel()`).
    public lazy var featureFlagManager = FeatureFlagManager(
        service: servicesContainer.remoteConfigService,
        overrideStore: UserDefaultsFeatureFlagOverrideStore()
    )

    /// The read-only facade `AppSession` (and anything else outside `ApoorvaFeatureFlags`) reads
    /// flags through; Developer Settings reads/writes `featureFlagManager` directly instead.
    public lazy var featureFlagProvider = FeatureFlagProvider(manager: featureFlagManager)

    /// Whether developer tools are offered (debug builds only).
    public var showsDeveloperTools: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    public var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    public init() {
        let environment = environmentStore.current
        self.environment = environment
        // Sinks are registered before anything else is built so early launch logs are captured.
        let logBuffer = LogBuffer()
        let fileLogSink = FileLogSink(directory: FileLogSink.defaultDirectory())
        LogSinks.shared.configure(
            sinks: [logBuffer, fileLogSink],
            minimumLevel: environment == .production ? .info : .debug
        )
        self.logBuffer = logBuffer
        self.fileLogSink = fileLogSink
        self.offlineStorageContainer = OfflineStorageContainer(environment: environment)
        LogSinks.shared.add(CrashReportingLogSink(crashReportingService: servicesContainer.crashReportingService))
        logger.info("App launched: environment=\(environment) version=\(appVersion) session=\(LogSinks.shared.sessionId)")
        servicesContainer.crashReportingService.setLaunchContext(appVersion: appVersion, buildFlavor: environment.rawValue)
        servicesContainer.analyticsService.setAnalyticsCollectionEnabled(environment == .production)
    }

    /// Developer settings are only offered in debug builds.
    public func makeDeveloperSettingsViewModel() -> DeveloperSettingsViewModel? {
        #if DEBUG
        let database = offlineStorageContainer.skipSqlDatabase
        return DeveloperSettingsViewModel(
            authService: servicesContainer.authService,
            environmentStore: environmentStore,
            tools: developerTools,
            // Delete rows in place: removing the file leaves the open connection and any -wal/-shm files behind.
            clearLocalDatabase: {
                do {
                    try await database.clearAllLocalData()
                } catch {
                    logger.error("clearLocalDatabase failed: \(error.localizedDescription)")
                }
            },
            terminateApp: { exit(0) }
        )
        #else
        return nil
        #endif
    }

    public func makeFlagOverridesViewModel() -> FlagOverridesViewModel? {
        #if DEBUG
        return FlagOverridesViewModel(featureFlagManager: featureFlagManager,
                                      onChange: { [weak self] in self?.onConfigChanged?() })
        #else
        return nil
        #endif
    }

    public func makeLogViewerViewModel() -> LogViewerViewModel? {
        #if DEBUG
        return LogViewerViewModel(logBuffer: logBuffer, fileLogSink: fileLogSink)
        #else
        return nil
        #endif
    }
}
