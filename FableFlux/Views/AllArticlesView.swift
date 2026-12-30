import OSLog
import SwiftData
import SwiftUI

private let articleListLogger = Logger(
    subsystem: AppConfiguration.LogSubsystem.main,
    category: AppConfiguration.LogSubsystem.Category.persistence
)

struct AllArticlesView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppConfiguration.UserDefaultsKeys.hideReadArticles) private var hideReadArticles = false
    @AppStorage(AppConfiguration.UserDefaultsKeys.articlesFolderFilter) private var folderFilterID = ""
    @AppStorage(AppConfiguration.UserDefaultsKeys.articleLoadLimit)
    private var maximum = AppConfiguration.defaultArticleLoadLimit

    @Query(sort: \FeedFolder.sortOrder) private var folders: [FeedFolder]
    @Query private var feeds: [Feed]

    var refreshService: FeedRefreshService
    /// Wijzigt bij een herhaalde tik op de tab; de lijst scrolt dan naar het nieuwste artikel.
    var scrollToTopTrigger = 0
    var onRefreshComplete: () async -> Void

    @State private var showFeedManagement = false

    /// Hoeveel artikelen de lijst nu ophaalt. Groeit terwijl je naar beneden scrolt, tot
    /// hooguit `maximum`, en begint opnieuw zodra een filter wijzigt — dan kijk je immers
    /// naar een andere lijst.
    @State private var limit = AppConfiguration.articlePageSize

    /// Telt op bij een herhaalde tik op de actieve mapchip.
    @State private var chipScrollToTop = 0

    /// Lege string of een verwijderde map betekent: geen filter.
    private var activeFolder: FeedFolder? {
        guard !folderFilterID.isEmpty else { return nil }
        return folders.first { $0.id.uuidString == folderFilterID }
    }

    /// De id's van de feeds in de actieve map, of `nil` als er geen mapfilter staat.
    /// Dit loopt over de feeds (tientallen), niet over de artikelen (duizenden): het
    /// artikelenscherm filterde eerder per artikel op `$0.feed?.folder?.id`, en elke
    /// stap daarvan laadde een `Feed` en een `FeedFolder` in vanuit de database — op
    /// de main thread (#108).
    private var activeFeedIDs: [UUID]? {
        guard let activeFolder else { return nil }
        return feeds.filter { $0.folder?.id == activeFolder.id }.map(\.id)
    }

    var body: some View {
        NavigationStack {
            ArticleListView(
                hideRead: hideReadArticles,
                feedIDs: activeFeedIDs,
                limit: limit,
                maximum: maximum,
                scrollToTop: scrollToTopTrigger + chipScrollToTop,
                markerScope: ReadingMarkerStore.allArticlesScope(folderID: activeFolder?.id),
                onReachEnd: {
                    limit = ArticleFilter.nextLimit(
                        after: limit, pageSize: AppConfiguration.articlePageSize, maximum: maximum)
                },
                onRefresh: { await refreshFeeds() },
                emptyState: { emptyState }
            )
            .onChange(of: hideReadArticles) { limit = AppConfiguration.articlePageSize }
            .onChange(of: folderFilterID) { limit = AppConfiguration.articlePageSize }
            // Een lager maximum geldt meteen, ook voor wat al geladen is. Een hoger maximum
            // laadt meteen een pagina bij als het oude al bereikt was: de laatste rij is dan
            // al verschenen, dus zijn `onAppear` vraagt niet vanzelf om meer.
            .onChange(of: maximum) { oudMaximum, nieuwMaximum in
                limit =
                    limit >= oudMaximum && nieuwMaximum > oudMaximum
                    ? ArticleFilter.nextLimit(
                        after: limit, pageSize: AppConfiguration.articlePageSize, maximum: nieuwMaximum)
                    : min(limit, nieuwMaximum)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if !folders.isEmpty {
                    filterBar
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Artikelen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if refreshService.isRefreshing {
                        ProgressView()
                    } else {
                        Button("Vernieuwen", systemImage: "arrow.clockwise") {
                            Task { await refreshFeeds() }
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Feeds beheren", systemImage: "list.bullet.rectangle") {
                            showFeedManagement = true
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .navigationDestination(isPresented: $showFeedManagement) {
                FeedListView(
                    refreshService: refreshService,
                    onRefreshComplete: onRefreshComplete
                )
            }
        }
    }

    /// Drie situaties met een eigen uitleg: geen feeds, een filter dat niets oplevert,
    /// of feeds die (nog) geen artikelen hebben.
    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "newspaper")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)

            if feeds.isEmpty {
                Text("Nog geen feeds")
                    .font(.title2.bold())
                Text("Voeg RSS-feeds toe; hun artikelen verschijnen hier.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                Button("Feeds beheren") { showFeedManagement = true }
                    .buttonStyle(.borderedProminent)
            } else if let activeFolder {
                Text("Geen artikelen in \(activeFolder.name)")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Text("De feeds in deze map hebben nog geen artikelen. Kies \"Alle\" om alles te zien.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                Button("Toon alle artikelen") { folderFilterID = "" }
                    .buttonStyle(.bordered)
            } else {
                Text("Nog geen artikelen")
                    .font(.title2.bold())
                Text(
                    hideReadArticles
                        ? "Alles is gelezen. Vernieuw om nieuwe artikelen op te halen."
                        : "Vernieuw om artikelen op te halen."
                )
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal)
            }
        }
        .padding()
    }

    private func refreshFeeds() async {
        await refreshService.refreshAll(feeds: feeds, context: modelContext)
        await onRefreshComplete()
    }

    /// Staat buiten het scrollgebied (safe-area inset), dus blijft staan tijdens het scrollen.
    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(title: "Alle", id: "")
                ForEach(folders) { folder in
                    filterChip(title: folder.name, id: folder.id.uuidString)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(.ultraThinMaterial)
    }

    private func filterChip(title: String, id: String) -> some View {
        let isActive = (activeFolder?.id.uuidString ?? "") == id

        return Button {
            if isActive { chipScrollToTop += 1 }
            folderFilterID = id
        } label: {
            Text(title)
                .font(Theme.categoryLabel(13))
                .foregroundStyle(isActive ? Color.white : Theme.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background {
                    if isActive {
                        Capsule().fill(.tint)
                    } else {
                        Capsule().fill(Theme.card)
                            .overlay(Capsule().strokeBorder(Theme.textSecondary.opacity(0.25), lineWidth: 1))
                    }
                }
        }
        .buttonStyle(.plain)
    }
}

enum LeesregisterGroup: Hashable {
    case all
    case folder(UUID)
    case unfiled

    var storageKey: String {
        switch self {
        case .all: ""
        case .folder(let id): id.uuidString
        case .unfiled: "overig"
        }
    }

    var archiveMarkerScope: String {
        switch self {
        case .folder(let id): "register:archive:\(id.uuidString)"
        case .unfiled: "register:archive:overig"
        case .all: ReadingMarkerStore.allArticlesScope(folderID: nil)
        }
    }

    var previousMarkerScope: String? {
        guard case .folder(let id) = self else { return nil }
        return ReadingMarkerStore.folderScope(id)
    }

    static func ordered(folders: [UUID], hasUnfiled: Bool) -> [Self] {
        [.all] + folders.map(Self.folder) + (hasUnfiled ? [.unfiled] : [])
    }

    static func restore(_ key: String, folders: [UUID], hasUnfiled: Bool) -> Self {
        if key == Self.unfiled.storageKey, hasUnfiled { return .unfiled }
        if let id = UUID(uuidString: key), folders.contains(id) { return .folder(id) }
        return .all
    }
}

struct LeesregisterSelection: Equatable {
    var group: LeesregisterGroup
    var feedID: UUID? = nil

    func validated(in membership: [UUID: LeesregisterGroup]) -> Self {
        guard let feedID, membership[feedID] == group else { return Self(group: group) }
        return self
    }
}

// MARK: - Leesregister-scherm

/// Eén navigatiestack voor het register en de bestaande artikel- en beheerschermen.
struct LeesregisterView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \FeedFolder.sortOrder) private var folders: [FeedFolder]
    @Query(sort: \Feed.title) private var feeds: [Feed]
    // Klassiek houdt zijn eigen compacte mapfilter. Alleen de map, nooit de bron, wordt hersteld.
    @AppStorage("leesregister.lastGroup") private var storedGroup = ""
    @AppStorage(AppConfiguration.UserDefaultsKeys.hideReadArticles) private var hideRead = false
    @AppStorage(AppConfiguration.UserDefaultsKeys.articleLoadLimit) private var maximum = AppConfiguration
        .defaultArticleLoadLimit
    @State private var feedID: UUID?
    @State private var chipReselect = 0
    @State private var sheet: RegisterSheet?
    @State private var management = false

    let refreshService: FeedRefreshService
    let scrollToTopTrigger: Int
    let onRefreshComplete: () async -> Void

    init(refreshService: FeedRefreshService, scrollToTopTrigger: Int = 0, onRefreshComplete: @escaping () async -> Void)
    {
        self.refreshService = refreshService
        self.scrollToTopTrigger = scrollToTopTrigger
        self.onRefreshComplete = onRefreshComplete
    }

    private enum RegisterSheet: Int, Identifiable {
        case directory, settings, addFeed, importOPML, compact
        var id: Self { self }
    }

    var body: some View {
        let index = RegisterIndex(folders: folders, feeds: feeds)
        let group = LeesregisterGroup.restore(storedGroup, folders: folders.map(\.id), hasUnfiled: index.hasUnfiled)
        let selection = LeesregisterSelection(group: group, feedID: feedID).validated(in: index.membership)
        NavigationStack {
            VStack(spacing: 0) {
                registerBar(index, selection)
                timeline(index, selection)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(index.title(for: selection))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Section("Beheer en instellingen") {
                            Button("Feeds beheren", systemImage: "folder") { management = true }
                            Button("Instellingen", systemImage: "gearshape") { sheet = .settings }
                        }
                        Button("Feed toevoegen", systemImage: "plus") { sheet = .addFeed }
                        Button("OPML importeren", systemImage: "square.and.arrow.down") { sheet = .importOPML }
                        Divider()
                        Button("Compacte selectie", systemImage: "line.3.horizontal.decrease.circle") {
                            sheet = .compact
                        }
                        Toggle("Gelezen verbergen", isOn: $hideRead)
                        if selection.feedID == nil {
                            Button("Vernieuwen", systemImage: "arrow.clockwise") { Task { await refresh() } }
                                .disabled(refreshService.isRefreshing)
                        }
                    } label: {
                        Text("Beheer").accessibilityLabel("Beheer en instellingen")
                    }
                }
                if refreshService.isRefreshing {
                    ToolbarItem(placement: .topBarTrailing) { ProgressView().accessibilityLabel("Feeds vernieuwen") }
                }
            }
            .navigationDestination(isPresented: $management) {
                FeedListView(refreshService: refreshService, onRefreshComplete: onRefreshComplete)
            }
        }
        .sheet(item: $sheet) { route in
            switch route {
            case .directory: directory(index, selection)
            case .settings: SettingsView()
            case .addFeed:
                AddFeedView(refreshService: refreshService) { Task { await onRefreshComplete() } }
            case .importOPML:
                OPMLImportView(refreshService: refreshService) { Task { await onRefreshComplete() } }
            case .compact:
                // Eigen presentatie, geen stack in een stack. Deze route blijft exact de klassieke filter gebruiken.
                AllArticlesView(refreshService: refreshService, onRefreshComplete: onRefreshComplete)
                    .safeAreaInset(edge: .bottom) {
                        Button("Sluit compacte selectie") { sheet = nil }.frame(minHeight: 44)
                    }
                    .environment(\.floatingBarTop, nil)
            }
        }
        .onChange(of: selection, initial: true) { _, valid in
            if storedGroup != valid.group.storageKey { storedGroup = valid.group.storageKey }
            if feedID != valid.feedID { feedID = valid.feedID }
        }
    }

    @ViewBuilder
    private func timeline(_ index: RegisterIndex, _ selection: LeesregisterSelection) -> some View {
        let trigger = scrollToTopTrigger + chipReselect
        if let id = selection.feedID, let feed = index.sources[selection.group]?.first(where: { $0.id == id }) {
            FeedItemsView(
                feed: feed, refreshService: refreshService, scrollToTop: trigger, onRefreshComplete: onRefreshComplete
            )
            .id(id)
        } else if selection.group == .all {
            RegisterAllTimeline(hideRead: hideRead, maximum: maximum, scrollToTop: trigger, onRefresh: refresh) {
                if feeds.isEmpty {
                    ScrollView {
                        ContentUnavailableView {
                            Label("Nog geen feeds", systemImage: "newspaper")
                        } description: {
                            Text("Voeg een feed toe of importeer je bestaande abonnementen.")
                        } actions: {
                            Button("Feed toevoegen") { sheet = .addFeed }.buttonStyle(.borderedProminent)
                            Button("OPML importeren") { sheet = .importOPML }.buttonStyle(.bordered)
                        }
                    }
                } else {
                    ContentUnavailableView(
                        "Geen artikelen", systemImage: "newspaper",
                        description: Text(
                            hideRead ? "Er zijn geen ongelezen artikelen." : "Vernieuw om artikelen op te halen.")
                    )
                    .allowsHitTesting(false)
                }
            }
        } else {
            FolderItemsContent(
                title: index.title(for: selection), markerScope: selection.group.archiveMarkerScope,
                previousMarkerScope: selection.group.previousMarkerScope,
                feedIDs: index.sources[selection.group, default: []].map(\.id), hideRead: hideRead, scrollToTop: trigger
            )
            .id(selection.group)
            .refreshable { await refresh() }
        }
    }

    private func refresh() async {
        await refreshService.refreshAll(feeds: feeds, context: modelContext)
        await onRefreshComplete()
    }

    private func choose(_ next: LeesregisterSelection, from current: LeesregisterSelection) {
        if next == current { chipReselect += 1 }
        feedID = next.feedID
        storedGroup = next.group.storageKey
        sheet = nil
    }

    private func registerBar(_ index: RegisterIndex, _ selection: LeesregisterSelection) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                sheet = .directory
            } label: {
                Label("Inhoudsopgave", systemImage: "list.number")
                    .font(.headline).frame(minHeight: 44)
            }
            .padding(.horizontal)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(index.entries, id: \.group) { entry in
                            let active = selection.group == entry.group
                            Button {
                                choose(.init(group: entry.group), from: selection)
                            } label: {
                                HStack(spacing: 6) {
                                    if active { Image(systemName: "checkmark").accessibilityHidden(true) }
                                    Text(entry.name)
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 12).frame(minHeight: 44)
                                .background(entry.color.opacity(active ? 0.24 : 0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(active ? .isSelected : [])
                            .id(entry.group)
                        }
                    }
                    .padding(.horizontal)
                }
                .onChange(of: selection.group, initial: true) { _, group in proxy.scrollTo(group, anchor: .center) }
            }
            if !index.sources[selection.group, default: []].isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        sourceButton("Alle bronnen", id: nil, selection: selection)
                        ForEach(index.sources[selection.group, default: []]) { feed in
                            sourceButton(feed.title, id: feed.id, selection: selection)
                        }
                    }
                    .padding(.horizontal)
                }
                .accessibilityLabel("Bronfilter")
            }
        }
        .padding(.bottom, 6)
        .fixedSize(horizontal: false, vertical: true)
        .background(.thinMaterial)
    }

    private func sourceButton(_ title: String, id: UUID?, selection: LeesregisterSelection) -> some View {
        let active = selection.feedID == id
        return Button {
            choose(.init(group: selection.group, feedID: id), from: selection)
        } label: {
            HStack(spacing: 4) {
                if active { Image(systemName: "checkmark").accessibilityHidden(true) }
                Text(title)
            }
            .font(.subheadline).padding(.horizontal, 8).frame(minHeight: 44)
        }
        .buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }

    private func directory(_ index: RegisterIndex, _ selection: LeesregisterSelection) -> some View {
        NavigationStack {
            List {
                ForEach(Array(index.entries.enumerated()), id: \.element.group) { number, entry in
                    Section {
                        directoryButton(entry.name, selected: selection == .init(group: entry.group)) {
                            choose(.init(group: entry.group), from: selection)
                        } icon: {
                            Text("\(number + 1)").monospacedDigit().fontWeight(.bold)
                                .padding(7).background(entry.color.opacity(0.2), in: Circle())
                        }
                        ForEach(index.sources[entry.group, default: []]) { feed in
                            directoryButton(feed.title, selected: selection.feedID == feed.id) {
                                choose(.init(group: entry.group, feedID: feed.id), from: selection)
                            } icon: {
                                Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(.secondary)
                            }
                            .padding(.leading, 16)
                        }
                    }
                }
            }
            .navigationTitle("Inhoudsopgave")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Sluit") { sheet = nil } } }
        }
        .presentationDragIndicator(.visible)
    }

    private func directoryButton<Icon: View>(
        _ title: String, selected: Bool, action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        Button(action: action) {
            HStack {
                icon()
                Text(title).multilineTextAlignment(.leading)
                Spacer()
                if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
            .foregroundStyle(.primary).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// De twee ingangen gebruiken exact dezelfde volgorde en dezelfde indeling. Geen artikelrelaties laden.
private struct RegisterIndex {
    struct Entry {
        let group: LeesregisterGroup
        let name: String
        var color: Color { group == .all ? .accentColor : Theme.brandColor(for: group.storageKey) }
    }
    let entries: [Entry]
    let sources: [LeesregisterGroup: [Feed]]
    let membership: [UUID: LeesregisterGroup]
    var hasUnfiled: Bool { sources[.unfiled] != nil }

    init(folders: [FeedFolder], feeds: [Feed]) {
        var sources: [LeesregisterGroup: [Feed]] = [:]
        var membership: [UUID: LeesregisterGroup] = [:]
        for feed in feeds {
            let group = feed.folder.map { LeesregisterGroup.folder($0.id) } ?? .unfiled
            sources[group, default: []].append(feed)
            membership[feed.id] = group
        }
        self.sources = sources
        self.membership = membership
        let names = Dictionary(folders.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        entries = LeesregisterGroup.ordered(folders: folders.map(\.id), hasUnfiled: sources[.unfiled] != nil).map {
            group in
            let name: String =
                switch group {
                case .all: "Alle"
                case .unfiled: "Overig"
                case .folder(let id): names[id] ?? "Map"
                }
            return Entry(group: group, name: name)
        }
    }

    func title(for selection: LeesregisterSelection) -> String {
        if let id = selection.feedID, let feed = sources[selection.group]?.first(where: { $0.id == id }) {
            return feed.title
        }
        if selection.group == .all { return "Feeds" }
        return entries.first { $0.group == selection.group }?.name ?? "Feeds"
    }
}

private struct RegisterAllTimeline<Empty: View>: View {
    let hideRead: Bool
    let maximum: Int
    let scrollToTop: Int
    let onRefresh: () async -> Void
    let emptyState: () -> Empty
    @State private var limit = AppConfiguration.articlePageSize

    init(
        hideRead: Bool, maximum: Int, scrollToTop: Int, onRefresh: @escaping () async -> Void,
        @ViewBuilder emptyState: @escaping () -> Empty
    ) {
        self.hideRead = hideRead
        self.maximum = maximum
        self.scrollToTop = scrollToTop
        self.onRefresh = onRefresh
        self.emptyState = emptyState
    }

    var body: some View {
        ArticleListView(
            hideRead: hideRead, feedIDs: nil, limit: min(limit, maximum), maximum: maximum,
            scrollToTop: scrollToTop, markerScope: ReadingMarkerStore.allArticlesScope(folderID: nil),
            onReachEnd: {
                limit = ArticleFilter.nextLimit(
                    after: limit, pageSize: AppConfiguration.articlePageSize, maximum: maximum)
            },
            onRefresh: onRefresh, emptyState: emptyState
        )
        .onChange(of: hideRead) { limit = AppConfiguration.articlePageSize }
        .onChange(of: maximum) { old, new in
            limit =
                limit >= old && new > old
                ? ArticleFilter.nextLimit(after: limit, pageSize: AppConfiguration.articlePageSize, maximum: new)
                : min(limit, new)
        }
    }
}

/// De artikelenlijst zelf, met een `@Query` die het filteren aan SQLite overlaat.
///
/// Waarom dit een eigen view is: `@Query` krijgt zijn predicaat bij initialisatie, en
/// `@AppStorage`-waarden zijn daar nog niet beschikbaar. `AllArticlesView` leest de
/// instellingen en geeft ze hier als gewone parameters door; de `init` bouwt daarmee het
/// predicaat. Wijzigt een van die parameters, dan maakt SwiftUI de view opnieuw aan en
/// draait de query met het nieuwe predicaat (#108).
private struct ArticleListView<EmptyState: View>: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var items: [FeedItem]

    /// De gevraagde limiet. Zijn er precies zoveel artikelen geladen, dan kunnen er meer
    /// zijn; is het er minder, dan is dit het einde van de lijst.
    private let limit: Int
    private let maximum: Int
    private let scrollToTop: Int
    /// Sleutel van de leesmarkering voor deze lijst: alle artikelen, of één map (#225).
    private let markerScope: String
    private let predicate: Predicate<FeedItem>
    /// Wanneer `hasOlderArticles` opnieuw bepaald moet worden: bij een ander aantal, een
    /// ander filter of een ander maximum, en wanneer er bovenaan nieuwe artikelen bijkomen.
    private let olderArticlesCheck: OlderArticlesCheck
    private let onReachEnd: () -> Void
    private let onRefresh: () async -> Void
    private let emptyState: () -> EmptyState

    @State private var opslagFout: OpslagFoutmelding?

    /// Of er achter het maximum nog artikelen zijn. Pas bepaald als het maximum bereikt is;
    /// een lijst die vanzelf korter is, krijgt geen verwijzing naar oudere artikelen.
    @State private var hasOlderArticles = false

    init(
        hideRead: Bool,
        feedIDs: [UUID]?,
        limit: Int,
        maximum: Int,
        scrollToTop: Int,
        markerScope: String,
        onReachEnd: @escaping () -> Void,
        onRefresh: @escaping () async -> Void,
        @ViewBuilder emptyState: @escaping () -> EmptyState
    ) {
        self.limit = limit
        self.maximum = maximum
        self.scrollToTop = scrollToTop
        self.markerScope = markerScope
        self.predicate = ArticleFilter.predicate(hideRead: hideRead, feedIDs: feedIDs)
        self.olderArticlesCheck = OlderArticlesCheck(hideRead: hideRead, feedIDs: feedIDs, maximum: maximum)
        self.onReachEnd = onReachEnd
        self.onRefresh = onRefresh
        self.emptyState = emptyState

        _items = Query(ArticleFilter.descriptor(hideRead: hideRead, feedIDs: feedIDs, limit: limit))
    }

    var body: some View {
        ScrollViewReader { proxy in
            list
                .onChange(of: scrollToTop) {
                    guard let first = items.first else { return }
                    withAnimation { proxy.scrollTo(first.id, anchor: .top) }
                }
        }
    }

    private var list: some View {
        let dividerIndex = ReadingMarker.dividerIndex(
            dates: items.map(\.effectiveDate), marker: ReadingMarkerStore.standard.marker(for: markerScope))
        return List {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                VStack(spacing: 8) {
                    if index == dividerIndex, let marker = ReadingMarkerStore.standard.marker(for: markerScope) {
                        ReadingMarkerDivider(marker: marker)
                    }
                    ZStack {
                        ArticleCard(item: item, isOlder: dividerIndex.map { index >= $0 } ?? false)
                        // De ZStack met een onzichtbare link verbergt de disclosure-chevron
                        // die een List aan een NavigationLink hangt. De link geeft een waarde
                        // door in plaats van een destination: een destination-link bouwt zijn
                        // bestemming meteen op, dus elke gerealiseerde rij construeerde een
                        // volledige ArticlePageView met de hele lijst erin (#115).
                        NavigationLink(value: item.id) {
                            EmptyView()
                        }
                        .opacity(0)
                    }
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                // Bij de laatste rij een pagina bijladen. `items.count == limit` betekent
                // dat de database er precies zoveel gaf als gevraagd; dan zijn er
                // waarschijnlijk meer. Gaf hij er minder, dan is dit het einde.
                .onAppear {
                    ReadingMarkerStore.standard.noteSeen(item.effectiveDate, in: markerScope)
                    if item.id == items.last?.id, items.count == limit, limit < maximum {
                        onReachEnd()
                    }
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button {
                        item.isRead.toggle()
                        modelContext.saveOrLog("de gelezen-markering te bewaren")
                    } label: {
                        Label(
                            item.isRead ? "Ongelezen" : "Gelezen",
                            systemImage: item.isRead ? "envelope.badge" : "envelope.open"
                        )
                    }
                    .tint(.gray)
                }
                .readLaterSwipe(item, melding: $opslagFout)
                .contextMenu { LaterContextMenuButtons(item: item, melding: $opslagFout) }
            }

            if hasOlderArticles {
                Text("Oudere artikelen vind je via een map of feed.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .padding(.vertical, 12)
            }
        }
        .listStyle(.plain)
        .task(id: olderArticlesCheck.with(count: items.count, firstID: items.first?.id)) {
            hasOlderArticles = ArticleFilter.hasMore(
                than: items.count, maximum: maximum, predicate: predicate, in: modelContext)
        }
        .scrollContentBackground(.hidden)
        // Eén bestemming voor de hele lijst in plaats van één per rij. De index wordt
        // pas opgezocht wanneer er daadwerkelijk genavigeerd wordt; dat is één keer
        // lineair zoeken bij een tik, in plaats van werk bij elke update.
        // `VastgelegdeArtikelPagina` legt de lijst bij het openen vast: met "gelezen
        // verbergen" aan valt het geopende artikel anders uit `items` en blijft het
        // scherm leeg (#139).
        .navigationDestination(for: UUID.self) { id in
            VastgelegdeArtikelPagina(id: id, items: items, onReachEnd: onReachEnd)
        }
        .refreshable { await onRefresh() }
        // Overlay in plaats van een vervangende view: de lijst blijft bestaan, dus
        // pull-to-refresh werkt ook wanneer er nog niets te tonen is.
        .overlay {
            if items.isEmpty {
                emptyState()
            }
        }
        .overlay(alignment: .bottom) {
            if let dividerIndex {
                MarkAboveAsReadOverlay(itemsAbove: Array(items.prefix(dividerIndex)))
            }
        }
        .opslagFoutmelding($opslagFout)
    }
}

/// De sleutel voor het opnieuw bepalen van `hasOlderArticles` in `ArticleListView`.
private struct OlderArticlesCheck: Hashable {
    let hideRead: Bool
    let feedIDs: [UUID]?
    let maximum: Int
    var count = 0
    var firstID: UUID?

    func with(count: Int, firstID: UUID?) -> Self {
        var copy = self
        copy.count = count
        copy.firstID = firstID
        return copy
    }
}

/// Bouwt het predicaat voor de artikelenlijst.
///
/// Los van de view, en met opzet niet `private`: een fout in een `#Predicate` blijkt pas
/// als hij draait, niet bij het compileren. Zo kan een test hem tegen een echte
/// in-memory store uitvoeren en vangt CI een stukgelopen predicaat (#108).
///
/// De mapfilter gebruikt `if let feed = item.feed` en niet `item.feed?.id`. Een optionele
/// keten maakt de macro stuk: van `?.id` verwacht hij een `KeyPath<Feed, UUID?>` terwijl
/// `id` niet-optioneel is, en een `??` eromheen levert een `Optional<Bool>` op waar `&&`
/// een `Bool` wil. De `if`-vorm moet daarom de hele body van de closure zijn — als
/// deel van een grotere expressie is een `if` in Swift geen expressie.
enum ArticleFilter {

    /// De volledige beschrijving waarmee de artikelenlijst zijn artikelen ophaalt.
    ///
    /// `relationshipKeyPathsForPrefetching` is hier het punt. Elke kaart in de lijst leest
    /// `item.feed` (voor de kleur, het bronlabel en de bias-indicatoren) en
    /// `item.factCheckResults`. Zonder prefetching haalt SwiftData die per rij afzonderlijk
    /// op: één databaseleesactie per relatie per zichtbare rij, synchroon op de main thread.
    /// De meting bij #106 laat dat zien als `ArticleListView.body.get` → `libsqlite3` →
    /// `pread`, met een main thread die wacht op schijf in plaats van rekent. Met
    /// prefetching komen die relaties in één keer mee.
    /// - Parameter limit: hoeveel artikelen er hooguit worden opgehaald; `nil` is alles.
    static func descriptor(
        hideRead: Bool,
        feedIDs: [UUID]?,
        limit: Int? = nil
    ) -> FetchDescriptor<FeedItem> {
        var descriptor = FetchDescriptor<FeedItem>(
            predicate: predicate(hideRead: hideRead, feedIDs: feedIDs),
            sortBy: [SortDescriptor(\FeedItem.pubDate, order: .reverse)]
        )
        descriptor.relationshipKeyPathsForPrefetching = [\FeedItem.feed, \FeedItem.factCheckResults]
        descriptor.fetchLimit = limit
        return descriptor
    }

    /// De limiet na een bijlaadstap: één pagina erbij, maar nooit boven het maximum.
    static func nextLimit(after limit: Int, pageSize: Int, maximum: Int) -> Int {
        min(limit + pageSize, maximum)
    }

    /// Of de database achter de getoonde artikelen nog meer heeft. Telt alleen als het
    /// maximum bereikt is: daaronder laadt de lijst gewoon bij. `fetchCount` is één
    /// `COUNT`-query, zonder objecten in te laden.
    static func hasMore(
        than loaded: Int,
        maximum: Int,
        predicate: Predicate<FeedItem>,
        in context: ModelContext
    ) -> Bool {
        guard loaded >= maximum else { return false }
        do {
            return try context.fetchCount(FetchDescriptor(predicate: predicate)) > loaded
        } catch {
            articleListLogger.error(
                "Tellen van artikelen mislukt: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// - Parameters:
    ///   - hideRead: gelezen artikelen weglaten.
    ///   - feedIDs: alleen artikelen uit deze feeds; `nil` betekent geen mapfilter.
    static func predicate(hideRead: Bool, feedIDs: [UUID]?) -> Predicate<FeedItem> {
        switch (hideRead, feedIDs) {
        case (true, .some(let ids)):
            return #Predicate<FeedItem> { item in
                if let feed = item.feed {
                    item.isRead == false && ids.contains(feed.id)
                } else {
                    false
                }
            }
        case (false, .some(let ids)):
            return #Predicate<FeedItem> { item in
                if let feed = item.feed {
                    ids.contains(feed.id)
                } else {
                    false
                }
            }
        case (true, .none):
            return #Predicate<FeedItem> { item in item.isRead == false }
        case (false, .none):
            return #Predicate<FeedItem> { _ in true }
        }
    }
}
