//
//  File.swift
//  ApoorvaAppCore
//
//  Created by Manikanta Nandam on 04/10/26.
//

import Foundation
import SwiftUI
import ApoorvaModels
import ApoorvaModules
import ApoorvaServices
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

    #if !os(Android)
    /// Kept alive for the app's lifetime; Crashlytics reports ANRs itself on Android, so this is iOS only.
    private var hangMonitor: AppHangMonitor?
    #endif

    /// The single read path for app-level config. Local overrides persist regardless of build
    /// config — the Developer Settings screen that can set them is itself gated to debug builds
    /// (`makeFlagOverridesView()`).
    public lazy var featureFlagProvider = FeatureFlagProvider.live(isUITesting: UITestingConfig.isEnabled)

    /// Whether developer tools are offered (debug builds only).
    public var showsDeveloperTools: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    /// Developer row in More: always on debug builds, super admins only on release builds.
    public func showsDeveloperTools(for session: AppSession) -> Bool {
        showsDeveloperTools || session.isSuperAdmin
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
        let cursorKeys = SyncCursorCrashKeys(crashReporting: servicesContainer.crashReportingService)
        let syncStorage = offlineStorageContainer.syncStorage
        Task {
            await syncStorage.setCursorObserver { entity, timestamp, isWrite in
                cursorKeys.record(entity: entity, timestamp: timestamp, isWrite: isWrite)
            }
        }
        // Both environments collect: debug events go to the debug Firebase project (plist is per environment),
        // so they can be checked in DebugView without touching production stats.
        servicesContainer.analyticsService.setAnalyticsCollectionEnabled(true)
        #if !os(Android) && !DEBUG
        // Debug builds are excluded: a paused debugger looks like a hang.
        if !UITestingConfig.isEnabled {
            let monitor = AppHangMonitor(crashReporting: servicesContainer.crashReportingService,
                                         analytics: servicesContainer.analyticsService)
            monitor.start()
            hangMonitor = monitor
        }
        #endif
    }

    /// Callers gate access: debug builds always, release builds for super admins only (`showsDeveloperTools(for:)`).
    public func makeDeveloperSettingsViewModel() -> DeveloperSettingsViewModel? {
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
    }

    public func makeFlagOverridesView() -> AnyView? {
        featureFlagProvider.makeOverridesView(onChange: { [weak self] in self?.onConfigChanged?() })
    }

    public func makeLogViewerViewModel() -> LogViewerViewModel? {
        LogViewerViewModel(logBuffer: logBuffer, fileLogSink: fileLogSink)
    }
}
