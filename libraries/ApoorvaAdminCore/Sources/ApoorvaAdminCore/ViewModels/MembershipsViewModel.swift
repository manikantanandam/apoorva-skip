//
//  MembershipsViewModel.swift
//  ApoorvaAdminCore
//

import Foundation
import Observation
import ApoorvaModels

@MainActor
@Observable
public final class MembershipsViewModel {
    public enum Mode: String, CaseIterable, Identifiable, Sendable {
        case byOrganization = "By Organization"
        case byUser = "By User"

        public var id: String { rawValue }
    }

    public var mode: Mode = .byOrganization
    public private(set) var organizations: [AdminOrgSummary] = []
    public private(set) var users: [AdminUserSummary] = []
    /// Members of the selected org (By Organization mode).
    public private(set) var members: [AdminMemberRow] = []
    /// Orgs of the selected user (By User mode).
    public private(set) var userOrgs: [AdminUserOrgRow] = []
    public private(set) var isLoading = false
    public private(set) var errorMessage: String?
    public var searchText = ""

    @ObservationIgnored private let service: AdminMembershipService
    @ObservationIgnored private let orgService: AdminOrgService
    @ObservationIgnored private let userService: AdminUserService
    @ObservationIgnored private let actor: AdminActor

    public init(service: AdminMembershipService, orgService: AdminOrgService, userService: AdminUserService,
                actor: AdminActor) {
        self.service = service
        self.orgService = orgService
        self.userService = userService
        self.actor = actor
    }

    public var filteredOrganizations: [AdminOrgSummary] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return organizations }
        return organizations.filter { $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query) }
    }

    public var filteredUsers: [AdminUserSummary] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return users }
        return users.filter {
            $0.email.localizedCaseInsensitiveContains(query) || $0.name.localizedCaseInsensitiveContains(query)
                || $0.id.localizedCaseInsensitiveContains(query)
        }
    }

    /// Users not yet in `orgId`, for the "add user" picker.
    public func candidates(for orgId: String) -> [AdminUserSummary] {
        users.filter { !$0.assignedOrgIds.contains(orgId) && !$0.isDisabled }
    }

    /// Orgs `userId` isn't in yet, for the "add to organization" picker.
    public func candidateOrgs(for userId: String) -> [AdminOrgSummary] {
        let joined = Set(userOrgs.map(\.orgId))
        return organizations.filter { !joined.contains($0.id) && !$0.isDeleted }
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let orgs = orgService.listOrganizations()
            async let allUsers = userService.listUsers()
            (organizations, users) = try await (orgs, allUsers)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func loadMembers(of orgId: String) async {
        do {
            members = try await service.members(of: orgId)
            errorMessage = nil
        } catch {
            members = []
            errorMessage = error.localizedDescription
        }
    }

    public func loadOrgs(of userId: String) async {
        do {
            userOrgs = try await service.orgs(of: userId)
            errorMessage = nil
        } catch {
            userOrgs = []
            errorMessage = error.localizedDescription
        }
    }

    /// Returns whether the change went through; the error is left in `errorMessage` otherwise.
    public func add(userId: String, toOrg orgId: String, role: OrgRole, reason: String) async -> Bool {
        await run {
            try await self.service.add(userId: userId, toOrg: orgId, role: role, reason: reason, actor: self.actor)
        }
    }

    public func remove(userId: String, fromOrg orgId: String, reason: String) async -> Bool {
        await run {
            try await self.service.remove(userId: userId, fromOrg: orgId, reason: reason, actor: self.actor)
        }
    }

    public func setRole(userId: String, inOrg orgId: String, to role: OrgRole, reason: String) async -> Bool {
        await run {
            try await self.service.setRole(userId: userId, inOrg: orgId, to: role, reason: reason, actor: self.actor)
        }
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
