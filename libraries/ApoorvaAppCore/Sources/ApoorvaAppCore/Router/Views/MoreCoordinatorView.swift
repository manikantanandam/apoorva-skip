import SwiftUI
import ApoorvaModules
import ApoorvaModels

struct MoreCoordinatorView: View {
    let tabs: HomeTabsCoordinator
    @Bindable var coordinator: MoreCoordinator
    let container: AppContainer
    /// Store and Settings tabs share these destinations; only the root menu differs.
    let mode: MoreMenuMode
    @State var counts = MoreMenuCounts()
    @State var memberCount = 0
    @State var lastSync: Date?
    @State var billsViewModel: BillsViewModel
    @State var customerListViewModel: CustomerListViewModel

    init(tabs: HomeTabsCoordinator, coordinator: MoreCoordinator, container: AppContainer, mode: MoreMenuMode = .store) {
        self.tabs = tabs
        self.coordinator = coordinator
        self.container = container
        self.mode = mode
        _billsViewModel = State(initialValue: container.modulesContainer.makeBillsViewModel())
        _customerListViewModel = State(initialValue: container.modulesContainer.makeCustomerListViewModel())
    }

    private var session: AppSession { container.appSession }
    private var screenName: String { mode == .store ? "store" : "settings" }

    var body: some View {
        NavigationStack(path: $coordinator.path) {
            MoreMenuView(
                mode: mode,
                session: session,
                counts: counts,
                showsDeveloper: container.showsDeveloperTools(for: session),
                invitations: container.modulesContainer.invitationsViewModel,
                onSelect: select
            )
            .toolbar(.hidden, for: .navigationBar)
            .trackScreen(screenName)
            .navigationDestination(for: MoreRoute.self) { route in
                destination(for: route)
                    .trackScreen(route, in: screenName)
            }
            .task { if mode == .store { await loadCounts() } }
        }
        .sheet(item: $coordinator.presentedSheet) { route in
            NavigationStack {
                destination(for: route)
                    .trackScreen(route, in: screenName)
            }
        }
        .sheet(isPresented: $coordinator.isPresentingBillFilters) {
            NavigationStack {
                BillFiltersView(viewModel: billsViewModel, onClose: { coordinator.dismissBillFilters() })
                    .trackScreen("bills_filters")
            }
            .presentationDetents([.large])
        }
        .onChange(of: tabs.isPresentingNewBill) { _, isPresenting in
            if !isPresenting { Task { await billsViewModel.load() } }
        }
    }

    private func select(_ item: MoreMenuItem) {
        switch item {
        case .orders: coordinator.push(.sell(.orders))
        case .heldBills: coordinator.push(.sell(.heldBills))
        case .warranty: coordinator.push(.sell(.warranty))
        case .inventory: coordinator.push(.stock(.inventory(.list)))
        case .suppliers: coordinator.push(.stock(.suppliers))
        case .reorder: coordinator.push(.stock(.reorder))
        case .cashflow: coordinator.push(.money(.cashflowDay(date: Date())))
        case .cashflowAnalytics: coordinator.push(.money(.cashflowAnalytics))
        case .expenses: coordinator.push(.money(.expenses))
        case .summary: coordinator.push(.money(.dailySummary))
        case .bills: coordinator.push(.sales(.bills))
        case .salesReports: coordinator.push(.sales(.salesReports))
        case .salesAnalytics: coordinator.push(.sales(.salesAnalytics))
        case .progressReports: coordinator.push(.sales(.progressReports(page: 0, granularity: .monthly)))
        case .inventoryReports: coordinator.push(.sales(.inventoryReports))
        case .customers: coordinator.push(.customers(.list))
        case .customerOffers: coordinator.push(.customers(.offers))
        case .staff: coordinator.push(.people(.staff))
        case .attendance: coordinator.push(.people(.attendance))
        case .salary: coordinator.push(.people(.salary))
        case .account: coordinator.push(.settings(.account))
        case .appearance: coordinator.push(.settings(.appearance))
        case .admin: coordinator.push(.admin(.home))
        case .console: coordinator.push(.console(.home))
        case .help: tabs.present(.help)
        case .developer: coordinator.push(.developer(.hub))
        }
    }

    private func loadCounts() async {
        let repositories = container.repositoryContainer
        let heldBills = (try? await repositories.heldBillRepository.getHeldBills().count) ?? 0
        let lowStock = (try? await repositories.inventoryRepository.getInventoryItems().filter(\.isLowStock).count) ?? 0
        counts = MoreMenuCounts(heldBills: heldBills, reorder: lowStock)
        memberCount = (try? await repositories.memberRepository.all().count) ?? 0
        lastSync = await repositories.syncEngine.lastSuccessfulSync
    }

    @ViewBuilder
    private func destination(for route: MoreRoute) -> some View {
        switch route {
        case .settings(let settingsRoute):
            settingsDestination(for: settingsRoute)
        case .admin(let adminRoute):
            adminDestination(for: adminRoute)
        case .developer(let developerRoute):
            DeveloperRouteView(route: developerRoute, container: container,
                               push: { coordinator.push(.developer($0)) })
        case .sell(let sellRoute):
            sellDestination(for: sellRoute)
        case .sales(let salesRoute):
            salesDestination(for: salesRoute)
        case .stock(.inventory(let inventoryRoute)):
            inventoryDestination(for: inventoryRoute)
        case .stock(let stockRoute):
            stockDestination(for: stockRoute)
        case .money(.transactions):
            CashflowTransactionListView(viewModel: container.modulesContainer.makeCashflowTransactionListViewModel())
        case .money(let moneyRoute):
            moneyDestination(for: moneyRoute)
        case .people(let peopleRoute):
            peopleDestination(for: peopleRoute)
        case .customers(let customersRoute):
            customersDestination(for: customersRoute)
        default:
            NotBuiltView(PlaceholderScreen(title(for: route)))
        }
    }

    @ViewBuilder
    private func sellDestination(for route: SellRoute) -> some View {
        switch route {
        case .orders:
            Retained(container.modulesContainer.makeOrdersViewModel()) { viewModel in
                OrdersListView(viewModel: viewModel,
                               onAdd: { coordinator.push(.sell(.orderAdd)) },
                               onSelect: { order in coordinator.push(.sell(.orderDetail(orderId: order.id))) })
            }
        case .orderAdd:
            Retained(container.modulesContainer.makeOrderFormViewModel(session: session)) { viewModel in
                OrderFormView(viewModel: viewModel) { order in
                    coordinator.pop()
                    coordinator.push(.sell(.orderDetail(orderId: order.id)))
                }
            }
        case .orderDetail(let orderId):
            Retained(container.modulesContainer.makeOrderDetailViewModel(orderId: orderId, session: session)) { viewModel in
                OrderDetailView(viewModel: viewModel, canDeliver: tabs.canCreateBill) { cart in tabs.startBill(with: cart) }
            }
        case .heldBills:
            HeldBillsView(viewModel: container.modulesContainer.makeHeldBillsViewModel()) { bill in
                tabs.startBill(with: PosCart(items: bill.items,
                                             customerPhone: bill.customerPhone.isEmpty ? nil : bill.customerPhone,
                                             customerName: bill.customerName.isEmpty ? nil : bill.customerName),
                               heldBillId: bill.id)
            }
        case .warranty:
            Retained(container.modulesContainer.makeWarrantyViewModel(actorId: session.actorId)) { viewModel in
                WarrantyView(viewModel: viewModel)
            }
        }
    }

    @ViewBuilder
    private func settingsDestination(for route: SettingsRoute) -> some View {
        switch route {
        case .hub:
            SettingsHubView(session: session) { item in
                coordinator.push(.settings(settingsRoute(for: item)))
            }
        case .appearance:
            AppearanceView(session: session, themeStore: container.themeStore)
        case .account:
            ProfileView(
                viewModel: container.modulesContainer.makeProfileViewModel(),
                canManageTeam: session.can(.admin),
                onSelectOrganization: { coordinator.present(.admin(.selectOrganization)) },
                onShowOrganizations: { coordinator.push(.admin(.stores)) },
                onShowTeamMembers: { coordinator.push(.admin(.members)) },
                onShowOrganizationDetails: { coordinator.push(.admin(.organizationDetails)) }
            )
        default:
            NotBuiltView(PlaceholderScreen(title(for: .settings(route))))
        }
    }

    private func settingsRoute(for item: SettingsItem) -> SettingsRoute {
        switch item {
        case .appearance: .appearance
        case .tax: .tax
        case .receipts: .receipts
        case .payments: .payments
        case .printer: .printer
        case .language: .language
        case .backup: .backup
        case .account: .account
        case .plan: .plan
        case .devices: .devices
        case .signInMethods: .signInMethods
        }
    }

    @ViewBuilder
    private func adminDestination(for route: AdminRoute) -> some View {
        switch route {
        case .home:
            AdminHomeView(session: session, memberCount: memberCount, lastSync: lastSync) { item in
                switch item {
                case .stores: coordinator.push(.admin(.stores))
                case .organization: coordinator.push(.admin(.organizationDetails))
                case .members: coordinator.push(.admin(.members))
                case .permissions: coordinator.push(.admin(.permissions))
                case .theme: coordinator.push(.admin(.theme))
                case .features: coordinator.push(.admin(.features))
                case .audit: coordinator.push(.admin(.audit))
                }
            }
        case .selectOrganization:
            OrganizationListView(viewModel: container.modulesContainer.makeOrganizationListViewModel(),
                                 invitations: container.modulesContainer.invitationsViewModel)
        case .stores:
            // Store management isn't built yet. Keep it separate from organization selection.
            NotBuiltView(PlaceholderScreen(title(for: .admin(route))))
        case .members:
            UserListView(viewModel: container.modulesContainer.makeUserListViewModel(),
                         onAddMember: session.can(.admin) ? { coordinator.push(.admin(.memberAdd)) } : nil)
        case .organizationDetails:
            OrganizationDetailsView(viewModel: container.modulesContainer.makeOrganizationDetailsViewModel(session: session))
        case .memberAdd:
            // Retained: the form's state lives in the view model, which must survive this view being rebuilt.
            Retained(container.modulesContainer.makeAddMemberViewModel(stores: session.stores)) { viewModel in
                AddMemberView(viewModel: viewModel, onDone: { coordinator.pop() })
            }
        default:
            NotBuiltView(PlaceholderScreen(title(for: .admin(route))))
        }
    }

    @ViewBuilder
    private func inventoryDestination(for route: InventoryRoute) -> some View {
        let canEdit = session.can(.editInventory) && session.inventoryFlags.edit
        switch route {
        case .list:
            Retained(container.modulesContainer.makeInventoryViewModel()) { viewModel in
                InventoryView(viewModel: viewModel,
                              onSelect: { item in coordinator.push(.stock(.inventory(.item(itemId: item.id)))) },
                              onAdd: canEdit ? { coordinator.push(.stock(.inventory(.add))) } : nil,
                              canCount: canEdit,
                              canReorder: session.inventoryFlags.reorder,
                              canStockCount: session.inventoryFlags.stockCount,
                              canImportFromCsv: session.inventoryFlags.importFromCsv,
                              onMenu: { menu in
                                  switch menu {
                                  case .categories: coordinator.push(.stock(.inventory(.categories)))
                                  case .bulkImport: coordinator.push(.stock(.inventory(.bulkImport)))
                                  case .reorder: coordinator.push(.stock(.reorder))
                                  case .suppliers: coordinator.push(.stock(.suppliers))
                                  case .stockCount: coordinator.push(.stock(.inventory(.stockCount)))
                                  case .stockCountHistory: coordinator.push(.stock(.inventory(.stockCountHistory)))
                                  case .initialStock: coordinator.push(.stock(.inventory(.initialStock)))
                                  }
                              })
            }
        case .add:
            Retained(container.modulesContainer.makeItemFormViewModel(itemId: nil)) { viewModel in
                ItemFormView(viewModel: viewModel, showsWholesale: session.billingFlags.wholesalePrice, showsWarranty: session.billingFlags.warranty) { item in
                    coordinator.pop()
                    coordinator.push(.stock(.inventory(.item(itemId: item.id))))
                }
            }
        case .edit(let itemId):
            Retained(container.modulesContainer.makeItemFormViewModel(itemId: itemId)) { viewModel in
                ItemFormView(viewModel: viewModel, showsWholesale: session.billingFlags.wholesalePrice, showsWarranty: session.billingFlags.warranty,
                             onSaved: { _ in coordinator.pop() },
                             onDeleted: { coordinator.path = [.stock(.inventory(.list))] })
            }
        case .item(let itemId):
            Retained(container.modulesContainer.makeInventoryItemViewModel(itemId: itemId)) { viewModel in
                InventoryItemView(viewModel: viewModel, canEdit: canEdit,
                                  onAdjust: { coordinator.push(.stock(.inventory(.adjust(itemId: itemId)))) },
                                  onEdit: { coordinator.push(.stock(.inventory(.edit(itemId: itemId)))) })
            }
        case .adjust(let itemId):
            Retained(container.modulesContainer.makeStockAdjustViewModel(itemId: itemId, actorId: session.actorId)) { viewModel in
                StockAdjustView(viewModel: viewModel) { coordinator.pop() }
            }
        case .categories:
            Retained(container.modulesContainer.makeCategoriesViewModel()) { viewModel in
                CategoriesView(viewModel: viewModel)
            }
        case .bulkImport:
            Retained(container.modulesContainer.makeItemImportViewModel()) { viewModel in
                ItemImportView(viewModel: viewModel) { _ in coordinator.pop() }
            }
        case .stockCount:
            Retained(container.modulesContainer.makeStockCountViewModel(actorId: session.actorId)) { viewModel in
                StockCountView(viewModel: viewModel, onPause: { coordinator.pop() }) { sessionId in
                    coordinator.path = [.stock(.inventory(.list)), .stock(.inventory(.stockCountReport(sessionId: sessionId)))]
                }
            }
        case .stockCountResume(let sessionId):
            Retained(container.modulesContainer.makeStockCountViewModel(actorId: session.actorId)) { viewModel in
                StockCountView(viewModel: viewModel, resumeSessionId: sessionId, onPause: { coordinator.pop() }) { sessionId in
                    coordinator.path = [.stock(.inventory(.list)), .stock(.inventory(.stockCountReport(sessionId: sessionId)))]
                }
            }
        case .stockCountHistory:
            Retained(container.modulesContainer.makeStockCountHistoryViewModel()) { viewModel in
                StockCountHistoryView(viewModel: viewModel) { sessionId, isFinished in
                    coordinator.push(.stock(.inventory(isFinished ? .stockCountReport(sessionId: sessionId) : .stockCountResume(sessionId: sessionId))))
                }
            }
        case .stockCountReport(let sessionId):
            Retained(container.modulesContainer.makeStockCountReportViewModel(sessionId: sessionId, actorId: session.actorId)) { viewModel in
                StockCountReportView(viewModel: viewModel) { sessionId in
                    coordinator.push(.stock(.inventory(.stockCountResume(sessionId: sessionId))))
                }
            }
        case .initialStock:
            InitialStockView(viewModel: container.modulesContainer.makeInitialStockViewModel(),
                             onAddManually: { coordinator.push(.stock(.inventory(.add))) },
                             onImported: { _ in coordinator.pop() },
                             onSkip: { coordinator.pop() })
        }
    }

    @ViewBuilder
    private func stockDestination(for route: StockRoute) -> some View {
        switch route {
        case .inventory(let inventoryRoute):
            inventoryDestination(for: inventoryRoute)
        case .suppliers:
            Retained(container.modulesContainer.makeSuppliersViewModel()) { viewModel in
                SuppliersView(viewModel: viewModel,
                              onAdd: { coordinator.push(.stock(.supplierAdd)) },
                              onSelect: { supplier in coordinator.push(.stock(.supplierDetail(supplierId: supplier.id))) })
            }
        case .supplierAdd:
            Retained(container.modulesContainer.makeSupplierFormViewModel()) { viewModel in
                SupplierFormView(viewModel: viewModel) { supplier in
                    coordinator.pop()
                    coordinator.push(.stock(.supplierDetail(supplierId: supplier.id)))
                }
            }
        case .supplierDetail(let supplierId):
            Retained(container.modulesContainer.makeSupplierDetailViewModel(supplierId: supplierId, actorId: session.actorId)) { viewModel in
                SupplierDetailView(viewModel: viewModel) { coordinator.push(.stock(.purchaseAdd(supplierId: supplierId))) }
            }
        case .purchaseAdd(let supplierId, let lines):
            Retained(container.modulesContainer.makePurchaseFormViewModel(supplierId: supplierId, lines: lines, actorId: session.actorId)) { viewModel in
                PurchaseFormView(viewModel: viewModel,
                                 onSaved: { _ in coordinator.pop() },
                                 onAddSupplier: { coordinator.push(.stock(.supplierAdd)) })
            }
        case .reorder:
            Retained(container.modulesContainer.makeReorderViewModel(session: session)) { viewModel in
                ReorderView(viewModel: viewModel) { supplierId, lines in
                    coordinator.push(.stock(.purchaseAdd(supplierId: supplierId, lines: lines)))
                }
            }
        }
    }

    @ViewBuilder
    private func moneyDestination(for route: MoneyRoute) -> some View {
        switch route {
        case .cashflowDay(let date):
            Retained(container.modulesContainer.makeCashDayViewModel(date: date)) { viewModel in
                // Closing is open to everyone for now (the dayClose permission isn't enforced here); restrictions come back later.
                CashDayView(viewModel: viewModel, canClose: true,
                            onAdd: { coordinator.push(.money(.cashflowAdd(date: viewModel.date))) },
                            onClose: { coordinator.push(.money(.cashflowClose(date: viewModel.date))) },
                            onHistory: { coordinator.push(.money(.cashflowHistory)) },
                            onEdit: { entry in coordinator.push(.money(.cashflowEdit(entryId: entry.id))) })
            }
        case .cashflowEdit(let entryId):
            Retained(container.modulesContainer.makeCashEntryEditViewModel(entryId: entryId, actorId: session.actorId)) { viewModel in
                CashEntryEditView(viewModel: viewModel) { coordinator.pop() }
            }
        case .cashflowAdd:
            Retained(container.modulesContainer.makeCashEntryViewModel(actorId: session.actorId)) { viewModel in
                CashEntryView(viewModel: viewModel) { coordinator.pop() }
            }
        case .cashflowClose(let date):
            Retained(container.modulesContainer.makeDayCloseViewModel(date: date, session: session)) { viewModel in
                DayCloseView(viewModel: viewModel) {
                    coordinator.pop()
                    coordinator.push(.money(.dailySummary))
                }
            }
        case .cashflowHistory:
            Retained(container.modulesContainer.makeCashHistoryViewModel(actorId: session.actorId)) { viewModel in
                CashHistoryView(viewModel: viewModel, canReopen: session.can(.dayReopen)) { date in
                    coordinator.push(.money(.cashflowDay(date: date)))
                }
            }
        case .transactions:
            CashflowTransactionListView(viewModel: container.modulesContainer.makeCashflowTransactionListViewModel())
        case .expenses:
            Retained(container.modulesContainer.makeExpensesViewModel()) { viewModel in
                ExpensesView(viewModel: viewModel,
                             onAdd: { coordinator.push(.money(.expenseAdd(expenseId: nil))) },
                             onSelect: { expense in coordinator.push(.money(.expenseAdd(expenseId: expense.id))) })
            }
        case .expenseAdd(let expenseId):
            Retained(container.modulesContainer.makeExpenseFormViewModel(expenseId: expenseId, actorId: session.actorId)) { viewModel in
                ExpenseFormView(viewModel: viewModel) { coordinator.pop() }
            }
        case .dailySummary:
            Retained(container.modulesContainer.makeDailySummaryViewModel(session: session)) { viewModel in
                DailySummaryView(viewModel: viewModel)
            }
        case .cashflowAnalytics:
            Retained(container.modulesContainer.makeCashflowAnalyticsViewModel()) { viewModel in
                CashflowAnalyticsView(viewModel: viewModel)
            }
        }
    }

    @ViewBuilder
    private func salesDestination(for route: SalesRoute) -> some View {
        switch route {
        case .bills:
            BillsListView(viewModel: billsViewModel,
                          onSelect: { sale in coordinator.push(.sales(.billDetail(billId: sale.id))) },
                          onFilters: { coordinator.presentBillFilters() })
                .toolbar(.hidden, for: .navigationBar)
                .onAppear { Task { await billsViewModel.load() } }
        case .billDetail(let billId):
            BillDetailView(
                session: session,
                viewModel: container.modulesContainer.makeBillDetailViewModel(saleId: billId),
                onReprint: { sale in coordinator.push(.sales(.billReceipt(billId: sale.id))) },
                onCancel: { sale in coordinator.push(.sales(.billCancel(billId: sale.id))) },
                onEdit: { sale in coordinator.push(.sales(.billEdit(billId: sale.id))) },
                onReturn: { sale in
                    tabs.newBillCoordinator.path = [.returnExchange(billId: sale.id)]
                    tabs.newBillTapped()
                },
                onCollect: { sale in tabs.showCustomers(.collect(phone: sale.customerPhone)) },
                onLocked: { reason in tabs.showLocked(reason) }
            )
        case .billCancel(let billId):
            Retained(container.modulesContainer.makeCancelBillViewModel(saleId: billId, actorId: session.actorId)) { viewModel in
                CancelBillView(viewModel: viewModel) { coordinator.pop() }
            }
        case .billEdit(let billId):
            if session.billingFlags.edit {
                Retained(container.modulesContainer.makeBillEditViewModel(saleId: billId, actorId: session.actorId)) { viewModel in
                    BillEditView(viewModel: viewModel) { coordinator.pop() }
                }
            } else {
                ManiMissingView(title: "Editing bills is turned off")
            }
        case .billReceipt(let billId):
            Retained(container.modulesContainer.makeReceiptViewModel(saleId: billId, session: session)) { viewModel in
                ReceiptPreviewView(viewModel: viewModel, printerName: session.settings.receipt.printerName)
            }
        case .salesReports:
            Retained(container.modulesContainer.makeSalesReportsViewModel(session: session)) { viewModel in
                SalesReportsView(viewModel: viewModel,
                                 canExport: session.can(.exportReports) && session.insightsFlags.export)
            }
        case .salesAnalytics:
            Retained(container.modulesContainer.makeSalesAnalyticsViewModel()) { viewModel in
                SalesAnalyticsView(viewModel: viewModel)
            }
        case .inventoryReports:
            Retained(container.modulesContainer.makeInventoryReportsViewModel()) { viewModel in
                InventoryReportsView(viewModel: viewModel)
            }
        case let .progressReports(page, granularity):
            Retained(container.modulesContainer.makeProgressReportsViewModel(
                showsCashflow: session.cashflowFlags.enabled, page: page, granularity: granularity)) { viewModel in
                ProgressReportsView(viewModel: viewModel) { page, granularity in
                    coordinator.push(.sales(.progressReports(page: page, granularity: granularity)))
                }
            }
        }
    }

    @ViewBuilder
    private func peopleDestination(for route: PeopleRoute) -> some View {
        switch route {
        case .staff:
            Retained(container.modulesContainer.makeInsightsViewModel(session: session)) { viewModel in
                InsightsView(viewModel: viewModel, tab: .staff, isServiceShop: session.vertical.billingStyle == .services,
                             canExport: session.can(.exportReports) && session.insightsFlags.export)
            }
        case .attendance:
            Retained(container.modulesContainer.makeAttendanceViewModel(actorId: session.actorId)) { viewModel in
                AttendanceView(viewModel: viewModel, canMark: session.can(.markAttendance))
            }
        case .salary:
            Retained(container.modulesContainer.makeSalaryViewModel(actorId: session.actorId)) { viewModel in
                SalaryView(viewModel: viewModel)
            }
        }
    }

    @ViewBuilder
    private func customersDestination(for route: CustomersRoute) -> some View {
        switch route {
        case .list:
            CustomerListView(
                viewModel: customerListViewModel,
                onSelectCustomer: { customer in coordinator.push(.customers(.detail(phone: customer.phone))) },
                onAddCustomer: { coordinator.push(.customers(.add)) },
                onImport: { coordinator.push(.customers(.importContacts)) }
            )
            .navigationTitle("Customers")
            .task { await customerListViewModel.prepareDate() }
        case .detail(let phone):
            Retained(container.modulesContainer.makeCustomerDetailViewModel(phone: phone)) { viewModel in
                CustomerDetailView(
                    viewModel: viewModel,
                    canCollect: true,
                    canCreateBill: session.billingFlags.create,
                    onCollect: { coordinator.push(.customers(.collect(phone: phone))) },
                    onReminder: { coordinator.push(.customers(.reminder(phone: phone))) },
                    onStatement: { coordinator.push(.customers(.statement(phone: phone))) },
                    onEdit: { coordinator.push(.customers(.edit(phone: phone))) },
                    onNewBill: { customer in
                        tabs.startBill(with: PosCart(customerPhone: customer.phone, customerName: customer.name,
                                                     priceTier: customer.priceTier))
                    },
                    onBill: { saleId in tabs.showBill(saleId) }
                )
            }
        case .add:
            Retained(container.modulesContainer.makeCustomerFormViewModel(phone: nil)) { viewModel in
                CustomerFormView(viewModel: viewModel, showsCredit: session.billingFlags.creditSales,
                                 showsWholesale: session.billingFlags.wholesalePrice) { customer in
                    coordinator.path = [.customers(.list), .customers(.detail(phone: customer.phone))]
                }
            }
        case .edit(let phone):
            Retained(container.modulesContainer.makeCustomerFormViewModel(phone: phone)) { viewModel in
                CustomerFormView(viewModel: viewModel, showsCredit: session.billingFlags.creditSales,
                                 showsWholesale: session.billingFlags.wholesalePrice) { _ in coordinator.pop() }
            }
        case .collect(let phone):
            Retained(container.modulesContainer.makeCollectDueViewModel(phone: phone, actorId: session.actorId)) { viewModel in
                CollectDueView(viewModel: viewModel) { coordinator.pop() }
            }
        case .reminder(let phone):
            Retained(container.modulesContainer.makeDueReminderViewModel(phone: phone, session: session)) { viewModel in
                DueReminderView(viewModel: viewModel) { coordinator.pop() }
            }
        case .statement(let phone):
            Retained(container.modulesContainer.makeStatementViewModel(phone: phone, session: session)) { viewModel in
                StatementView(viewModel: viewModel)
            }
        case .importContacts:
            Retained(container.modulesContainer.makeImportContactsViewModel()) { viewModel in
                ImportContactsView(viewModel: viewModel) { _ in coordinator.pop() }
            }
        case .offers:
            Retained(container.modulesContainer.makeOffersViewModel(session: session)) { viewModel in
                OffersView(viewModel: viewModel)
            }
        }
    }

    private func title(for route: MoreRoute) -> String {
        switch route {
        case .sell(let r): return "\(r)".capitalized
        case .sales(let r): return "\(r)".capitalized
        case .stock(let r): return "\(r)".capitalized
        case .money(let r): return "\(r)".capitalized
        case .people(let r): return "\(r)".capitalized
        case .customers(let r): return "\(r)".capitalized
        case .settings(let r): return "\(r)".capitalized
        case .admin(let r): return "\(r)".capitalized
        case .console(let r): return "\(r)".capitalized
        case .developer(let r): return "\(r)".capitalized
        case .help: return "Help"
        }
    }
}
