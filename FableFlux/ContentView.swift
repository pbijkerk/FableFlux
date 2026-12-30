import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query private var feeds: [Feed]
    @Query private var topics: [Topic]

    @State private var refreshService = FeedRefreshService()
    @State private var clusteringService = TopicClusteringService()

    @State private var clusters: [TopicCluster] = []
    /// Gekozen schil (`InterfaceMode`); Klassiek tenzij de gebruiker Leesregister kiest.
    @AppStorage(AppConfiguration.UserDefaultsKeys.interfaceMode)
    private var interfaceModeRaw = AppConfiguration.defaultInterfaceMode
    /// Start op de starttab van de opgeslagen schil: Vandaag (Klassiek) of Feeds (Leesregister).
    @State private var selectedTab = InterfaceMode(
        storedValue: UserDefaults.standard.string(forKey: AppConfiguration.UserDefaultsKeys.interfaceMode)
    ).initialTab
    /// Telt op bij een herhaalde tik op de tab Artikelen; de lijst scrolt dan naar boven.
    @State private var articlesScrollToTop = 0
    @State private var lastClusteredAt: Date? = nil
    /// Resultaat van een feed-toevoeging via `rssreader://add` (#203), getoond als korte alert.
    @State private var feedToevoegMelding: FeedToevoegMelding? = nil
    /// De aflevering die via de mini-speler is geopend (#233).
    @State private var nowPlayingItem: FeedItem? = nil

    var body: some View {
        TabView(selection: $selectedTab) {
            SummaryListView(
                clusters: $clusters,
                isLoading: clusteringService.isClustering || refreshService.isRefreshing,
                onRefresh: { await refreshAndCluster(force: true) }
            )
            .tag(AppConfiguration.TabID.vandaag)

            articlesTab
                .tag(AppConfiguration.TabID.artikelen)

            LaterView()
                .tag(AppConfiguration.TabID.later)
        }
        .floatingTabBar(
            selection: $selectedTab,
            tabs: appTabs(for: interfaceMode),
            onReselect: { tab in
                if tab == AppConfiguration.TabID.artikelen { articlesScrollToTop += 1 }
            },
            onOpenNowPlaying: openNowPlaying
        )
        // Wisselen van schil laat de gekozen bestemming staan (de tab-ID's zijn gelijk);
        // alleen een onbekende tab valt terug op de starttab van de nieuwe schil.
        .onChange(of: interfaceModeRaw) {
            selectedTab = interfaceMode.resolvedTab(selectedTab)
        }
        .sheet(item: $nowPlayingItem) { item in
            NavigationStack {
                ItemDetailView(item: item)
                    // Geen tabbalk boven een sheet (#236).
                    .environment(\.floatingBarTop, nil)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Sluit") { nowPlayingItem = nil }
                        }
                    }
            }
        }
        .appThemeTint()
        // Wat je deze sessie hebt gezien, wordt bij naar de achtergrond gaan de nieuwe
        // "Hier was je gebleven" (#225). Zo verspringt de lijn niet terwijl je leest.
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                ReadingMarkerStore.standard.commitAll()
                AudioPlaybackService.shared.savePosition()
            }
            // Downloads die op de achtergrond klaar kwamen, meteen tonen.
            if phase == .active { PodcastDownloadService.shared.refreshDownloadedFromDisk() }
        }
        .task {
            // Vóór het eerste clusteren: Vandaag haalt zijn onderwerpen uit de instellingen (#243).
            TopicClusteringService.seedDefaultTopicsIfNeeded(context: modelContext)
            AudioPlaybackService.shared.attach(context: modelContext)
            PodcastDownloadService.shared.restore()
            PodcastDownloadService.shared.performMaintenance(context: modelContext)
            await refreshAndCluster()
        }
        .onOpenURL { url in
            // rssreader://add?url=<feed-url> (#203): sneltoevoegen zonder Share Sheet, bv.
            // vanuit Spotlight, Snelkoppelingen of een geplakte link in Safari. Elke andere
            // rssreader://-aanroep (OAuth-callback) blijft bij de bestaande routering; alleen
            // dit pad met host "add" wordt hier afgevangen.
            guard url.scheme == "rssreader", url.host == "add" else {
                OAuthCallbackHandler.shared.handle(url: url)
                return
            }
            Task { await handleAddFeedURL(url) }
        }
        .alert(item: $feedToevoegMelding) { melding in
            Alert(
                title: Text(melding.titel),
                message: Text(melding.bericht),
                dismissButton: .default(Text("Oké"))
            )
        }
    }

    private var interfaceMode: InterfaceMode { InterfaceMode(storedValue: interfaceModeRaw) }

    /// Tab 1: de bestaande artikelstroom (Klassiek) of het Leesregister (Feeds). Beide krijgen
    /// dezelfde verversservice, naar-boven-trigger en samenvattingsronde.
    @ViewBuilder
    private var articlesTab: some View {
        switch interfaceMode {
        case .klassiek:
            AllArticlesView(
                refreshService: refreshService,
                scrollToTopTrigger: articlesScrollToTop,
                onRefreshComplete: { await regenerateSummaries() }
            )
        case .leesregister:
            LeesregisterView(
                refreshService: refreshService,
                scrollToTopTrigger: articlesScrollToTop,
                onRefreshComplete: { await regenerateSummaries() }
            )
        }
    }

    private func openNowPlaying() {
        guard let id = AudioPlaybackService.shared.current?.id else { return }
        var descriptor = FetchDescriptor<FeedItem>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        nowPlayingItem = try? modelContext.fetch(descriptor).first
    }

    /// Verwerkt `rssreader://add?url=<feed-url>`: geeft de meegegeven URL door aan de
    /// bestaande feed-toevoeglogica (`FeedAddingService`, #201) en toont een korte melding
    /// bij succes of fout. Geen tussenscherm, net als de Share Extension (#201).
    private func handleAddFeedURL(_ url: URL) async {
        guard
            let rawURL = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "url" })?.value,
            !rawURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            feedToevoegMelding = FeedToevoegMelding(
                titel: "Feed toevoegen mislukt",
                bericht: "Geen geldige url-parameter meegegeven. Gebruik rssreader://add?url=<feed-url>.",
                isSucces: false
            )
            return
        }

        do {
            let feed = try await FeedAddingService.addFeed(from: rawURL, context: modelContext)
            // Volledige verversing erbovenop, zoals bij AddFeedView: bronbeoordeling,
            // mapindeling en consistente ontdubbeling.
            await refreshService.refresh(feed: feed, context: modelContext)
            feedToevoegMelding = FeedToevoegMelding(
                titel: "Feed toegevoegd",
                bericht: "'\(feed.title)' is toegevoegd aan FableFlux.",
                isSucces: true
            )
        } catch let error as FeedAddError {
            feedToevoegMelding = FeedToevoegMelding(
                titel: "Feed toevoegen mislukt",
                bericht: error.errorDescription ?? "Feed kon niet worden toegevoegd.",
                isSucces: false
            )
        } catch {
            feedToevoegMelding = FeedToevoegMelding(
                titel: "Feed toevoegen mislukt",
                bericht: "Feed kon niet worden toegevoegd: \(error.localizedDescription)",
                isSucces: false
            )
        }
    }

    /// `force` slaat de debounce over: bij een expliciete pull vraagt de gebruiker er zelf
    /// om en hoort hij een nieuw resultaat te zien, ook binnen twee minuten.
    private func refreshAndCluster(force: Bool = false) async {
        await refreshService.refreshAll(feeds: feeds, context: modelContext)
        // Nieuwe afleveringen downloaden en opgeruimde afleveringen hun bestand afnemen (#233).
        PodcastDownloadService.shared.performMaintenance(context: modelContext)

        let shouldCluster =
            force
            || (lastClusteredAt.map { Date().timeIntervalSince($0) > AppConfiguration.clusteringDebounce } ?? true)
        guard shouldCluster else { return }

        // regenerateSummaries() zet lastClusteredAt zelf, op het moment dat de clustering
        // klaar is. Hier niets meer overschrijven: dat zou de klok terugzetten naar vóór
        // het ophalen en clusteren, waardoor de debounce te vroeg vervalt.
        await regenerateSummaries()
    }

    private func regenerateSummaries() async {
        // Alleen feeds die de gebruiker in de samenvatting wil; hun artikelen blijven
        // wel gewoon zichtbaar in Artikelen en Bewaard.
        // Alleen artikelen binnen het recentheidsvenster: een samenvatting van "Vandaag"
        // hoort niet uit de volle bewaarperiode te putten (#89).
        // Eén query met venster en feedkeuze in het predicaat (#120). Mislukt die, dan de
        // oude route: trager, maar de samenvatting blijft werken.
        let recenteItems: [FeedItem]
        do {
            recenteItems = try modelContext.fetch(TopicClusteringService.summaryItemsDescriptor())
        } catch {
            recenteItems = TopicClusteringService.withinSummaryWindow(
                feeds.filter { $0.includedInSummary }.flatMap { $0.items }
            )
        }
        let apiKey =
            KeychainService.load(forKey: AppConfiguration.KeychainKeys.claudeAPIKey)
            ?? UserDefaults.standard.string(forKey: AppConfiguration.UserDefaultsKeys.claudeAPIKey)
            ?? ""
        // nil betekent: verdrongen door een nieuwere ronde of geannuleerd. Het bestaande
        // resultaat laten staan; de ronde die won werkt de samenvatting zelf bij.
        guard
            let result = await clusteringService.cluster(
                items: recenteItems,
                // Vers opgehaald: `topics` (@Query) kan direct na de seed nog leeg zijn (#243).
                savedTopics: (try? modelContext.fetch(FetchDescriptor<Topic>())) ?? topics,
                claudeAPIKey: apiKey.isEmpty ? nil : apiKey
            )
        else { return }

        clusters = result
        lastClusteredAt = Date()
    }
}

/// Feedback over een feed-toevoeging via het `rssreader://add`-URL-schema (#203), getoond
/// als korte alert — zelfde eenmalige presentatiepatroon als `OpslagFoutmelding`
/// (`PersistenceService.swift`), maar voor zowel een succes- als een foutmelding.
struct FeedToevoegMelding: Identifiable {
    let id = UUID()
    let titel: String
    let bericht: String
    let isSucces: Bool
}
