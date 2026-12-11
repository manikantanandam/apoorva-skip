//
//  ManagementViewModels.swift
//  ApoorvaAdminCore
//

import Foundation
import Observation
import ApoorvaModels

@MainActor
@Observable
public final class OrganizationsViewModel {
    public private(set) var organizations: [AdminOrgSummary] = []
    public private(set) var isLoading = false
    public private(set) var errorMessage: String?
    public var searchText = ""

    @ObservationIgnored private let service: AdminOrgService
    @ObservationIgnored private let actor: AdminActor

    public init(service: AdminOrgService, actor: AdminActor) {
        self.service = service
        self.actor = actor
    }

    public var filtered: [AdminOrgSummary] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return organizations }
        return organizations.filter { $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query) }
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            organizations = try await service.listOrganizations()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Returns whether the change went through; the error is left in `errorMessage` otherwise.
    public func setStatus(of org: AdminOrgSummary, to status: AdminOrgStatus, reason: String) async -> Bool {
        do {
            try await service.setStatus(orgId: org.id, to: status, reason: reason, actor: actor)
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

@MainActor
@Observable
public final class UsersViewModel {
    public private(set) var users: [AdminUserSummary] = []
    public private(set) var isLoading = false
    public private(set) var errorMessage: String?
    public var searchText = ""

    @ObservationIgnored private let service: AdminUserService
    @ObservationIgnored private let actor: AdminActor

    public init(service: AdminUserService, actor: AdminActor) {
        self.service = service
        self.actor = actor
    }

    public var filtered: [AdminUserSummary] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return users }
        return users.filter {
            $0.email.localizedCaseInsensitiveContains(query) || $0.name.localizedCaseInsensitiveContains(query)
                || $0.id.localizedCaseInsensitiveContains(query)
        }
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            users = try await service.listUsers()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func setRole(of user: AdminUserSummary, to role: AppUserRole, reason: String) async -> Bool {
        await run { try await self.service.setRole(userId: user.id, to: role, reason: reason, actor: self.actor) }
    }

    public func setDisabled(_ user: AdminUserSummary, _ disabled: Bool, reason: String) async -> Bool {
        await run { try await self.service.setDisabled(userId: user.id, disabled, reason: reason, actor: self.actor) }
    }

    private func run(_ change: () async throws -> Void) async -> Bool {
        do {
            try await change()
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

@MainActor
@Observable
public final class AuditLogViewModel {
    public private(set) var events: [AdminAuditEvent] = []
    public private(set) var isLoading = false
    public private(set) var errorMessage: String?
    public var searchText = ""

    @ObservationIgnored private let service: AdminAuditService
    @ObservationIgnored private let data: AdminDataService
    @ObservationIgnored private let actor: AdminActor

    public init(service: AdminAuditService, data: AdminDataService, actor: AdminActor) {
        self.service = service
        self.data = data
        self.actor = actor
    }

    /// Reverses a data edit. Returns whether it went through; otherwise the reason is in `errorMessage`.
    public func undo(_ event: AdminAuditEvent, reason: String) async -> Bool {
        do {
            try await data.undo(eventId: event.id, reason: reason, actor: actor)
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    public var filtered: [AdminAuditEvent] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return events }
        return events.filter {
            $0.summary.localizedCaseInsensitiveContains(query) || $0.actorName.localizedCaseInsensitiveContains(query)
                || $0.target.localizedCaseInsensitiveContains(query) || $0.action.localizedCaseInsensitiveContains(query)
        }
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            events = try await service.recentEvents()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
