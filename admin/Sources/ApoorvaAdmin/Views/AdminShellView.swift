//
//  AdminShellView.swift
//  ApoorvaAdmin
//

import SwiftUI
import ApoorvaAdminCore
import ApoorvaModels

/// Sidebar sections. The management ones are in delivery order (docs/decisions/admin-app.md phases).
enum AdminSection: String, CaseIterable, Identifiable {
    case organizations = "Organizations"
    case users = "Users"
    case dataBrowser = "Data Browser"
    case migrations = "Migrations"
    case reports = "Reports"
    case platformConfig = "Platform Config"
    case audit = "Audit Log"
    case profile = "Profile"
    case settings = "Settings"

    var id: String { rawValue }

    static let management: [AdminSection] = [
        .organizations, .users, .dataBrowser, .migrations, .reports, .platformConfig, .audit
    ]
    static let account: [AdminSection] = [.profile, .settings]

    var systemImage: String {
        switch self {
        case .organizations: "building.2"
        case .users: "person.2"
        case .dataBrowser: "tablecells"
        case .migrations: "arrow.triangle.2.circlepath"
        case .reports: "chart.bar"
        case .platformConfig: "slider.horizontal.3"
        case .audit: "list.bullet.rectangle"
        case .profile: "person.crop.circle"
        case .settings: "gearshape"
        }
    }

    /// Delivery phase a placeholder section lands in.
    var phase: Int {
        switch self {
        case .organizations, .users, .audit, .profile, .settings: 2
        case .dataBrowser: 3
        case .migrations: 4
        case .reports: 5
        case .platformConfig: 6
        }
    }
}

struct AdminShellView: View {
    @Bindable var session: AdminSessionModel
    let user: AppUser
    @State private var selection: AdminSection? = .organizations
    @State private var orgs: OrganizationsViewModel
    @State private var users: UsersViewModel
    @State private var audit: AuditLogViewModel
    @State private var browser: DataBrowserViewModel
    @State private var migrations: MigrationsViewModel
    @State private var reports: ReportsViewModel
    private let services: AdminServices
    private let actor: AdminActor

    init(session: AdminSessionModel, user: AppUser, services: AdminServices) {
        self.session = session
        self.user = user
        self.services = services
        let actor = AdminActor(user: user)
        self.actor = actor
        _orgs = State(initialValue: OrganizationsViewModel(service: services.orgs, actor: actor))
        _users = State(initialValue: UsersViewModel(service: services.users, actor: actor))
        _audit = State(initialValue: AuditLogViewModel(service: services.audit, data: services.data, actor: actor))
        _browser = State(initialValue: DataBrowserViewModel(data: services.data, orgService: services.orgs))
        _migrations = State(initialValue: MigrationsViewModel(service: services.migrations, orgService: services.orgs,
                                                              actor: actor))
        _reports = State(initialValue: ReportsViewModel(service: services.reports))
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case .organizations: OrganizationsView(session: session, model: orgs)
        case .users: UsersView(session: session, model: users)
        case .dataBrowser: DataBrowserView(session: session, services: services, actor: actor, model: browser)
        case .migrations: MigrationsView(session: session, model: migrations)
        case .reports: ReportsView(model: reports)
        case .audit: AuditLogView(session: session, model: audit)
        case .profile: ProfileView(user: user, session: session)
        case .settings: SettingsView(session: session)
        case .some(let section):
            ContentUnavailableView(section.rawValue, systemImage: section.systemImage,
                                   description: Text("Coming in phase \(section.phase)."))
        case .none:
            ContentUnavailableView("Select a section", systemImage: "sidebar.left")
        }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section {
                    ForEach(AdminSection.management) { section in
                        Label(section.rawValue, systemImage: section.systemImage).tag(section)
                    }
                }
                Section("Account") {
                    ForEach(AdminSection.account) { section in
                        Label(section.rawValue, systemImage: section.systemImage).tag(section)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210)
        } detail: {
            detail
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                EnvironmentBadge(environment: session.environment)
            }
            ToolbarItem {
                Toggle("Read-only", systemImage: "lock", isOn: $session.isReadOnly)
                    .toggleStyle(.button)
                    .help("Blocks every write in the console")
            }
            ToolbarItem {
                Menu(user.email) {
                    Button("Profile") { selection = .profile }
                    Button("Settings") { selection = .settings }
                    Divider()
                    Button("Sign Out") { session.signOut() }
                }
            }
        }
        .frame(minWidth: 900, minHeight: 560)
    }
}

struct EnvironmentBadge: View {
    let environment: AdminEnvironment

    private var tint: Color {
        switch environment {
        case .production: .red
        case .debug: .green
        }
    }

    var body: some View {
        Text(environment.displayName.uppercased())
            .font(.caption.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.2), in: Capsule())
            .foregroundStyle(tint)
    }
}
