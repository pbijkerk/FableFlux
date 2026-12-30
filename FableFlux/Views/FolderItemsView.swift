import SwiftUI
import SwiftData

/// De artikelen van alle feeds in een map.
///
/// Dun omhulsel om `FolderItemsContent`: `@Query` krijgt zijn predicaat bij initialisatie,
/// en `@AppStorage` is daar nog niet beschikbaar. De feeds van de map zijn een lijst van
/// feeds, geen artikelen; die ophalen is goedkoop.
struct FolderItemsView: View {
    @AppStorage(AppConfiguration.UserDefaultsKeys.hideReadArticles) private var hideReadArticles = false
    let folder: FeedFolder

    var body: some View {
        FolderItemsContent(
            title: folder.name, markerScope: ReadingMarkerStore.folderScope(folder.id),
            feedIDs: folder.feeds.map(\.id), hideRead: hideReadArticles
        )
    }
}

/// Haalt de artikelen met één query op in plaats van `folder.feeds.flatMap { $0.items }`
/// (#136), wat bij elke hertekening alle artikelen van de map afzonderlijk laadde.
struct FolderItemsContent: View {
    @Environment(\.modelContext) private var modelContext
    let title: String
    let markerScope: String
    let previousMarkerScope: String?
    let scrollToTop: Int
    @Query private var sortedItems: [FeedItem]

    @State private var viewMode: ViewMode = .timeline
    @State private var eventClusters: [EventCluster] = []
    @State private var expandedClusters: Set<UUID> = []
    @State private var isClustering = false
    @State private var opslagFout: OpslagFoutmelding?
    @State private var geopend: MapArtikel?

    enum ViewMode { case timeline, events }

    init(
        title: String, markerScope: String, previousMarkerScope: String? = nil, feedIDs: [UUID], hideRead: Bool,
        scrollToTop: Int = 0
    ) {
        self.title = title
        self.previousMarkerScope = previousMarkerScope
        self.markerScope = markerScope
        self.scrollToTop = scrollToTop
        _sortedItems = Query(ArticleFilter.descriptor(hideRead: hideRead, feedIDs: feedIDs))
    }

    var body: some View {
        ScrollViewReader { proxy in
            Group {
                if viewMode == .timeline { timelineList } else { eventsView }
            }
            .onChange(of: scrollToTop) {
                let first = viewMode == .timeline ? sortedItems.first?.id : eventClusters.first?.id
                if let first { withAnimation { proxy.scrollTo(first, anchor: .top) } }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationDestination(item: $geopend) { artikel in
            VastgelegdeArtikelPagina(id: artikel.id, items: artikel.lijst)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Picker("Weergave", selection: $viewMode) {
                    Image(systemName: "list.bullet").accessibilityLabel("Tijdlijn").tag(ViewMode.timeline)
                    Image(systemName: "square.3.layers.3d").accessibilityLabel("Gebeurtenissen").tag(ViewMode.events)
                }
                .pickerStyle(.segmented)
                .frame(minWidth: 96, minHeight: 44)
            }
        }
        .task(id: viewMode) {
            if viewMode == .events { await buildClusters() }
        }
        .opslagFoutmelding($opslagFout)
    }

    // MARK: - Timeline

    private var timelineList: some View {
        let store = ReadingMarkerStore.standard
        let marker = store.marker(for: markerScope) ?? previousMarkerScope.flatMap { store.marker(for: $0) }
        let dividerIndex = ReadingMarker.dividerIndex(dates: sortedItems.map(\.effectiveDate), marker: marker)
        return List {
            ForEach(Array(sortedItems.enumerated()), id: \.element.id) { index, item in
                itemRow(
                    item: item, allItems: sortedItems, index: index,
                    divider: index == dividerIndex ? marker : nil,
                    isOlder: dividerIndex.map { index >= $0 } ?? false
                )
                .onAppear { ReadingMarkerStore.standard.noteSeen(item.effectiveDate, in: markerScope) }
            }
        }
        .overlay {
            if sortedItems.isEmpty {
                ContentUnavailableView("Geen artikelen in deze map", systemImage: "folder")
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if let dividerIndex {
                MarkAboveAsReadOverlay(itemsAbove: Array(sortedItems.prefix(dividerIndex)))
            }
        }
    }

    // MARK: - Events

    private var eventsView: some View {
        List {
            if isClustering {
                HStack {
                    ProgressView()
                    Text("Gebeurtenissen zoeken…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else if eventClusters.isEmpty {
                ContentUnavailableView(
                    "Geen gemeenschappelijke onderwerpen",
                    systemImage: "square.3.layers.3d.slash",
                    description: Text("Er zijn geen artikelen gevonden die door meerdere bronnen worden besproken.")
                )
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else {
                ForEach(eventClusters) { cluster in
                    Section {
                        if expandedClusters.contains(cluster.id) {
                            let allExpanded = cluster.items
                            ForEach(Array(allExpanded.enumerated()), id: \.element.id) { index, item in
                                itemRow(item: item, allItems: allExpanded, index: index)
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                        }
                    } header: {
                        StoryGroupHeaderView(
                            cluster: cluster,
                            isExpanded: expandedClusters.contains(cluster.id)
                        ) {
                            withAnimation(.spring(duration: 0.25)) {
                                if expandedClusters.contains(cluster.id) {
                                    expandedClusters.remove(cluster.id)
                                } else {
                                    expandedClusters.insert(cluster.id)
                                }
                            }
                        }
                        .id(cluster.id)
                        .listRowInsets(EdgeInsets())
                        .textCase(nil)
                    }
                }
            }
        }
    }

    // MARK: - Shared item row

    @ViewBuilder
    private func itemRow(
        item: FeedItem, allItems: [FeedItem], index: Int, divider: Date? = nil, isOlder: Bool = false
    ) -> some View {
        // Selectie in plaats van een NavigationLink: zie `FeedItemsView` (#139).
        Button {
            geopend = MapArtikel(id: item.id, lijst: allItems)
        } label: {
            VStack(spacing: 8) {
                if let divider { ReadingMarkerDivider(marker: divider) }
                ArticleCard(item: item, isOlder: isOlder)
            }
        }
        .buttonStyle(.plain)
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button {
                item.isRead.toggle()
                modelContext.saveOrLog("de gelezen-markering te bewaren")
            } label: {
                Label(
                    item.isRead ? "Ongelezen" : "Gelezen",
                    systemImage: item.isRead ? "envelope.badge" : "envelope.open")
            }
            .tint(.gray)
        }
        .readLaterSwipe(item, melding: $opslagFout)
        .contextMenu { LaterContextMenuButtons(item: item, melding: $opslagFout) }
    }

    // MARK: - Clustering

    private func buildClusters() async {
        isClustering = true
        defer { isClustering = false }
        let items = sortedItems
        let clusters = EventClusteringService.shared.cluster(items: items)
        eventClusters = clusters
        // Openklap de eerste cluster automatisch
        if let first = clusters.first {
            expandedClusters = [first.id]
        }
    }
}

/// Het geopende artikel in `FolderItemsView`, voor `navigationDestination(item:)`. Draagt
/// de lijst waar het artikel uit komt mee: de tijdlijn of de artikelen van de opengeklapte
/// gebeurtenissen.
struct MapArtikel: Hashable {
    let id: UUID
    let lijst: [FeedItem]
}
