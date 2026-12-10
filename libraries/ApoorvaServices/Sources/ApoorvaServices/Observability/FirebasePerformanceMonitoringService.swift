//
//  FirebasePerformanceMonitoringService.swift
//  ApoorvaServices
//

import SkipFirebasePerformance

/// Thin seam over `Performance` so the trace lifecycle can be tested without Firebase.
protocol PerformanceTraceBackend: Sendable {
    /// Starts a trace; the returned closure stops it (nil when Firebase declined to create one).
    func startTrace(_ name: String) -> (@Sendable () -> Void)?
}

public final class FirebasePerformanceMonitoringService: PerformanceMonitoringServicing {

    private let backend: PerformanceTraceBackend

    public convenience init() {
        self.init(backend: FirebasePerformanceBackend())
    }

    init(backend: PerformanceTraceBackend) {
        self.backend = backend
    }

    public func measure<T>(_ traceName: String, _ operation: @Sendable () async throws -> T) async rethrows -> T {
        let stop = backend.startTrace(traceName)
        defer { stop?() }
        return try await operation()
    }
}

// MARK: - Firebase adapter (SDK calls only, no logic)

#if os(macOS)
// Firebase Performance has no macOS slice (the admin console builds for macOS): traces are a no-op there.
struct FirebasePerformanceBackend: PerformanceTraceBackend {
    func startTrace(_ name: String) -> (@Sendable () -> Void)? { nil }
}
#else
private struct SendableTrace: @unchecked Sendable {
    let value: Trace
}

struct FirebasePerformanceBackend: PerformanceTraceBackend {
    func startTrace(_ name: String) -> (@Sendable () -> Void)? {
        #if os(Android)
        guard let trace = Performance.sharedInstance().trace(name: name) else { return nil }
        trace.start()
        #else
        guard let trace = Performance.startTrace(name: name) else { return nil }
        #endif
        let sendable = SendableTrace(value: trace)
        return { sendable.value.stop() }
    }
}
#endif
