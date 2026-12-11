//
//  ApoorvaAdminApp.swift
//  ApoorvaAdmin
//

import SwiftUI
import ApoorvaAdminCore

@main
struct ApoorvaAdminApp: App {
    private let launch: AdminLaunch

    init() {
        let environment = AdminFirebaseConfig.environment
        if let failure = AdminFirebaseConfig.configure(environment) {
            launch = .failed(failure)
        } else {
            launch = .ready(AdminContainer(environment: environment))
        }
    }

    var body: some Scene {
        WindowGroup("Apoorva Admin") {
            switch launch {
            case .ready(let container):
                AdminRootView(session: container.session, services: container.services)
            case .failed(let message):
                ConfigurationErrorView(message: message)
            }
        }
        .defaultSize(width: 1100, height: 720)
    }
}

private enum AdminLaunch {
    case ready(AdminContainer)
    case failed(String)
}
