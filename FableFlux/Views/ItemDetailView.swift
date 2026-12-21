import SwiftUI
import SwiftData
import WebKit
import AVKit
import SafariServices

struct ItemDetailView: View {
    @Environment(\.modelContext) private var modelContext
    /// Bovenrand van de zwevende tabbalk + mini-speler; `nil` in een sheet (#236).
    @Environment(\.floatingBarTop) private var floatingBarTop
    let item: FeedItem

    /// Of dit de pagina is die de gebruiker daadwerkelijk bekijkt. De artikelpager bouwt de
    /// buurpagina's vooraf op, zodat hun tekst er al staat tijdens het vegen (#149). Wat
    /// niet voor een buurpagina hoort, hangt aan deze vlag: de knoppen in de navigatiebalk
    /// (die stonden anders dubbel, #98), de titel (#174), de fact-check — netwerkwerk voor
    /// een pagina die je misschien nooit ziet (#106) — en de gelezen-markering.
    ///
    /// `ArticlePageView` geeft alleen de zichtbare pagina `true` mee. Standaard `true`,
    /// zodat het scherm losstaand — vanuit de samenvatting — ongewijzigd werkt.
    var isActive = true

    /// Naar het volgende artikel in dezelfde lijst (knop › in de actiecapsule, #226). `nil`
    /// als er geen volgend artikel is of het scherm losstaand is geopend.
    var onNext: (() -> Void)? = nil

    @AppStorage(AppConfiguration.UserDefaultsKeys.articleFontSize) private var articleFontSize = AppConfiguration
        .defaultArticleFontSize
    @AppStorage(AppConfiguration.UserDefaultsKeys.articleFontFamily) private var articleFontFamily = AppConfiguration
        .defaultArticleFontFamily
    @AppStorage(AppConfiguration.UserDefaultsKeys.showBiasIndicators) private var showBiasIndicators = true

    /// Globale onderrand van dit scherm, om de actiecapsule boven de tabbalk te houden (#236).
    @State private var ownBottom: CGFloat = 0
    /// Globale bovenrand van wat er onderin over het artikel ligt: actiecapsule, contextlip en
    /// de kaart "Uitgelezen", en daaronder mini-speler en tabbalk (#241).
    @State private var bottomOverlayTop: CGFloat?
    /// Globale onderrand van de webview. Die negeert de onderste safe area en loopt dus
    /// onder de balken door, ook als dit scherm zelf boven de tabbalk ophoudt (#241).
    @State private var readerBottom: CGFloat = 0

    @State private var displayHTML: String = ""
    /// Laatst opgebouwde body-inhoud (RSS of geëxtraheerd web-artikel), los van het lettertype.
    /// Zo kan een wijziging in Instellingen de HTML herbouwen zonder opnieuw te extraheren en
    /// zonder een geëxtraheerd artikel terug te zetten naar de RSS-samenvatting (#195).
    @State private var currentContent: String? = nil
    @State private var currentArticleLink: String? = nil
    @State private var isExtracting = false
    @State private var extractionFailed = false
    @State private var showingVideoPlayer = false
    @State private var safariItem: IdentifiableURL? = nil
    @State private var readingProgress: Double = 0
    @State private var opslagFout: OpslagFoutmelding?
    /// Of `currentContent` het volledige web-artikel is (geëxtraheerd of uit de lokale
    /// kopie), en niet de feedtekst. Alleen dan is het de betere tekst om te bewaren (#224).
    @State private var hasFullArticle = false
    /// De kaart "Uitgelezen, bewaren?" is voor dit artikel weggeklikt (#224).
    @State private var finishCardDismissed = false
    /// Na "Klaar": het oude Lees later-moment, voor ongedaan maken.
    @State private var undoReadLaterAddedAt: Date?
    @StateObject private var extractor = ArticleExtractorService()
    /// Andere artikelen over hetzelfde verhaal, voor de contextlaag (#226).
    @State private var relatedItems: [FeedItem] = []
    @State private var showContext = false
    @State private var showReadingSettings = false

    private var articleURL: URL? {
        guard let link = item.link else { return nil }
        return URL(string: link)
    }

    /// Accentkleur van de bron — bepaalt de leesvoortgangsbalk.
    private var brand: Color {
        Theme.brandColor(for: item.feed?.title ?? item.feed?.url ?? "")
    }

    private var canExtract: Bool {
        !item.isVideoItem && !item.isAudioItem
            && item.feed?.isMastodonFeed != true
            && articleURL != nil
    }

    /// Of er een strip bovenaan staat (bronduiding en/of tag-editor) die eigen
    /// topmarge nodig heeft om niet achter de zwevende navigatiebalk te verdwijnen.
    ///
    /// De bronduiding staat sinds #226 niet meer bovenaan maar in de contextlaag: lezen
    /// gaat voor, context op verzoek.
    private var showsTopStrip: Bool {
        isActive && item.isSaved
    }

    /// Afstand van de actiecapsule tot de onderrand van dit scherm: net boven de zwevende
    /// tabbalk (en mini-speler). Gemeten i.p.v. een vaste 84pt, omdat de onderrand van dit
    /// scherm in de pager tot de schermrand loopt (home-indicator telt mee) en losstaand
    /// niet — de vaste marge liet de capsule in de pager achter de tabbalk vallen (#236).
    private var actionCapsuleBottomPadding: CGFloat {
        let gap: CGFloat = 10
        guard let floatingBarTop, ownBottom > 0 else { return 16 }
        return max(ownBottom - floatingBarTop, 0) + gap
    }

    /// Onderste scroll-inset van de webview: alles wat onder de bovenrand van de capsule
    /// valt, plus wat lucht. De vaste 160px onderaan de HTML was te weinig zodra de
    /// mini-speler erbij kwam; de laatste regels bleven dan achter de balken (#241).
    private var readerBottomInset: CGFloat {
        guard isActive, let bottomOverlayTop, readerBottom > 0 else {
            return AppConfiguration.readerBottomInsetFallback
        }
        return max(readerBottom - bottomOverlayTop, 0) + AppConfiguration.readerBottomGap
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                if isActive, item.isSaved {
                    TagEditorStrip(item: item)
                }
            }
            // De vaste marge die ook de video/audio-player en het web-artikel gebruiken
            // om onder de zwevende navigatiebalk vrij te komen (#63) — zonder deze marge
            // tekent de eerste strip zich achter de statusbalk/notch, onleesbaar (#215).
            // Alleen toegepast als er écht een strip staat: anders krijgt de inhoud
            // hieronder dubbele marge (die regelt zijn eigen top-ruimte al zelf). Een
            // kleine extra marge (+12) omdat de strip anders direct tegen de onderrand
            // van de zwevende balk aan plakt — de video/audio/web-inhoud heeft zelf nog
            // wat eigen witruimte (kop, speler-chrome) die dat verschil opvangt.
            .padding(.top, showsTopStrip ? CGFloat(AppConfiguration.floatingNavBarClearance) + 12 : 0)
            Group {
                if item.isAudioItem {
                    audioLayout
                } else if item.isVideoItem {
                    videoLayout
                } else {
                    readerLayout
                }
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .global).maxY
            } action: { maxY in
                readerBottom = maxY
            }
        }
        // Ook het artikel zelf: tot de webview zijn eerste frame tekent, toont een
        // achtergrondloze VStack de systeemstandaard in plaats van de appkleur.
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .top) { readingProgressBar }
        .overlay(alignment: .bottom) {
            if isActive {
                VStack(spacing: 10) {
                    finishedReadingOverlay
                    contextLip
                    actionCapsule
                }
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .global).minY
                } action: { minY in
                    bottomOverlayTop = minY
                }
                .padding(.bottom, actionCapsuleBottomPadding)
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .global).maxY
        } action: { maxY in
            ownBottom = maxY
        }
        .sheet(isPresented: $showContext) {
            ArticleContextSheet(item: item, related: relatedItems)
                // Geen tabbalk boven een sheet (#236).
                .environment(\.floatingBarTop, nil)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .task(id: isActive) {
            guard isActive, showBiasIndicators else { return }
            relatedItems = StoryContext.relatedItems(for: item, context: modelContext)
        }
        // De titel alleen voor de zichtbare pagina, net als de knoppen. De pager bouwt ook de
        // buren op; zetten die alle drie een titel, dan is niet bepaald welke SwiftUI toont en
        // liep de feednaam een artikel achter (#174). Via een lege achtergrond en niet met een
        // `if` om de hele view: die zou bij elke veeg de pagina opnieuw opbouwen, webview en
        // al. Een titel uit een achtergrond komt gewoon in de navigatiebalk terecht.
        .background {
            if isActive {
                Color.clear.navigationTitle(item.sourceTitle ?? "Artikel")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        // Geen eigen .toolbarBackground: op iOS 26 is de balk een zwevende capsule die
        // zelf een scroll-edge-effect over de inhoud legt. Een afgedwongen materiaal
        // verdringt dat effect, waardoor tekst er scherp doorheen komt (#63).
        .toolbar { toolbarContent }
        .sheet(item: $safariItem) { item in
            SafariVideoPlayer(url: item.url).ignoresSafeArea()
        }
        .opslagFoutmelding($opslagFout)
        // De HTML uit de feedtekst is lokaal werk en laadt meteen, ook voor een buurpagina:
        // dan staat de tekst er al als je naar dat artikel veegt (#149).
        .task { await loadContent() }
        // De fact-check is netwerkwerk en alleen voor de zichtbare pagina. `task(id:)` en
        // niet `task`: hij start zodra deze pagina de zichtbare wordt en wordt afgebroken
        // zodra je doorveegt.
        .task(id: isActive) {
            guard isActive else { return }
            await FactCheckService.shared.checkItem(item, context: modelContext)
        }
        // Gelezen is wat je bekeken hebt, niet wat naast je scherm klaarstond.
        .onChange(of: isActive, initial: true) { _, active in
            guard active, !item.isRead else { return }
            item.isRead = true
            modelContext.saveOrLog("de gelezen-markering te bewaren")
        }
        // Een lettertype- of tekstgrootte-wijziging in Instellingen moet ook doorwerken op
        // een al geopend artikelscherm, niet alleen bij een volgende keer openen (#195).
        .onChange(of: articleFontFamily) { rebuildDisplayHTML() }
        .onChange(of: articleFontSize) { rebuildDisplayHTML() }
    }

    // MARK: - Audio layout

    @ViewBuilder
    private var audioLayout: some View {
        if item.directAudioURL != nil {
            VStack(spacing: 0) {
                // Vrij van de zwevende iOS 26-balk: de speler staat bovenaan en werd
                // er anders door afgesneden (#63). Alleen de volle marge nodig als er
                // geen strip (bronduiding/tags) boven staat die dat al regelt (#215).
                PodcastPlayerView(item: item)
                    .padding(.top, showsTopStrip ? 0 : CGFloat(AppConfiguration.floatingNavBarClearance))
                ReaderWebView(
                    html: displayHTML,
                    baseURL: articleURL,
                    onLoadFullArticle: articleURL != nil ? { Task { await extractFromWeb() } } : nil,
                    onOpenURL: openInAppBrowser,
                    onScrollProgress: { readingProgress = $0 },
                    bottomInset: readerBottomInset
                )
            }
            .ignoresSafeArea(edges: .bottom)
            // Zolang dit de zichtbare pagina is, hoeft de mini-speler deze aflevering niet
            // óók te tonen (#233). Alleen de eigen id wissen: bij vegen kan de volgende
            // pagina zich al hebben aangemeld.
            .onChange(of: isActive, initial: true) { _, active in
                if active {
                    AudioPlaybackService.shared.visibleDetailItemID = item.id
                } else if AudioPlaybackService.shared.visibleDetailItemID == item.id {
                    AudioPlaybackService.shared.visibleDetailItemID = nil
                }
            }
            .onDisappear {
                if AudioPlaybackService.shared.visibleDetailItemID == item.id {
                    AudioPlaybackService.shared.visibleDetailItemID = nil
                }
            }
        }
    }

    // MARK: - Video layout

    @ViewBuilder
    private var videoLayout: some View {
        if let videoURL = item.directVideoURL {
            nativePlayerLayout(videoURL: videoURL)
        } else if let playerURL = item.videoPlayerURL {
            safariPlayerLayout(playerURL: playerURL)
        }
    }

    private func safariPlayerLayout(playerURL: URL) -> some View {
        VStack(spacing: 0) {
            VideoPlayButton(isPresented: $showingVideoPlayer, playerURL: playerURL)
                .padding(.top, showsTopStrip ? 0 : CGFloat(AppConfiguration.floatingNavBarClearance))
            ReaderWebView(
                html: descriptionHTML, baseURL: articleURL, onOpenURL: openInAppBrowser,
                bottomInset: readerBottomInset)
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func nativePlayerLayout(videoURL: URL) -> some View {
        VStack(spacing: 0) {
            NativeVideoPlayer(url: videoURL)
                .frame(height: UIScreen.main.bounds.width * 9 / 16)
                .padding(.top, showsTopStrip ? 0 : CGFloat(AppConfiguration.floatingNavBarClearance))
            if !displayHTML.isEmpty {
                ReaderWebView(
                    html: displayHTML, baseURL: articleURL, onOpenURL: openInAppBrowser,
                    bottomInset: readerBottomInset)
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    // MARK: - Reader layout

    private var readerLayout: some View {
        ZStack {
            ReaderWebView(
                html: displayHTML,
                baseURL: articleURL,
                onLoadFullArticle: articleURL != nil ? { Task { await extractFromWeb() } } : nil,
                onOpenURL: openInAppBrowser,
                onScrollProgress: { readingProgress = $0 },
                bottomInset: readerBottomInset
            )
            .ignoresSafeArea(edges: .bottom)

            if isExtracting {
                LoadingOverlay(message: "Artikel laden…")
            }
        }
    }

    /// Flinterdunne leesvoortgangsbalk bovenin, in de accentkleur van de bron.
    @ViewBuilder
    private var readingProgressBar: some View {
        GeometryReader { geo in
            Rectangle()
                .fill(brand)
                .frame(width: geo.size.width * readingProgress, height: 3)
                .animation(.linear(duration: 0.1), value: readingProgress)
        }
        .frame(height: 3)
        .allowsHitTesting(false)
    }

    private func openInAppBrowser(_ url: URL) {
        safariItem = IdentifiableURL(url: url)
    }

    /// De URL hoort alleen te gelden voor de knoppen die hem nodig hebben. Eerder stond de
    /// hele groep achter `let url = articleURL`, waardoor een artikel zonder link — een
    /// Mastodon-bericht zonder externe verwijzing — helemaal geen knoppen kreeg, ook geen
    /// bewaarknop (#118). Juist zo'n bericht wil je kunnen bewaren.
    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if isActive {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if extractionFailed, articleURL != nil {
                    Button {
                        Task { await extractFromWeb() }
                    } label: {
                        Label("Opnieuw laden", systemImage: "arrow.clockwise")
                    }
                    .disabled(isExtracting)
                }

                // Bewaren, Lees later en Delen staan sinds #226 onderin, in de actiecapsule.
                if let url = articleURL {
                    Button {
                        safariItem = IdentifiableURL(url: url)
                    } label: {
                        Label("Open in browser", systemImage: "safari")
                    }
                }
            }
        }
    }

    /// Platte-tekstversie voor 'Delen': titel + de volledige artikeltekst (geëxtraheerd
    /// web-artikel indien geladen, anders de RSS-samenvatting) als platte tekst, met de
    /// link als laatste regel. Zo krijgen apps als Notes of Drafts bij 'Delen' de inhoud
    /// zelf, niet alleen een link (#204). `currentContent` is de HTML die ook `displayHTML`
    /// voedt — dus bij een al uitgeklapt artikel gaat de volledige tekst mee, niet alleen
    /// de samenvatting.
    private var shareText: String {
        var parts = [item.title]
        let body = FeedItem.plainText(from: currentContent ?? item.sanitisedHTML)
        if !body.isEmpty { parts.append(body) }
        if let url = articleURL { parts.append(url.absoluteString) }
        return parts.joined(separator: "\n\n")
    }

    // MARK: - Rustig lezen: actiecapsule en contextlaag (#226)

    /// Totale leestijd van wat er nu staat (feedtekst of volledig artikel).
    private var totalMinutes: Int? {
        guard let currentContent, !item.isVideoItem, !item.isAudioItem else { return nil }
        return ArticleHTMLBuilder.readingMinutes(forHTML: currentContent)
    }

    /// "nog X min": wat er bij deze leesvoortgang nog over is.
    private var remainingMinutesText: String? {
        guard let totalMinutes else { return nil }
        let left = Int((Double(totalMinutes) * (1 - readingProgress)).rounded(.up))
        return left <= 0 ? "uitgelezen" : "nog \(left) min"
    }

    /// Acties onderin, binnen bereik van de duim (Fitts). Elke knop 44×44 pt.
    private var actionCapsule: some View {
        HStack(spacing: 2) {
            if let remainingMinutesText {
                Text(remainingMinutesText)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .accessibilityLabel("Leestijd: \(remainingMinutesText)")
            }
            capsuleButton("textformat.size", label: "Leesinstellingen") { showReadingSettings = true }
                .popover(isPresented: $showReadingSettings) {
                    ReadingSettingsPopover().presentationCompactAdaptation(.popover)
                }
            if !item.isSaved {
                capsuleButton(
                    item.readLaterAddedAt != nil ? "clock.fill" : "clock",
                    label: item.readLaterAddedAt != nil ? "Uit Lees later" : "Lees later"
                ) {
                    LaterActions.toggleReadLater(item, context: modelContext, melding: &opslagFout)
                }
            }
            capsuleButton(
                item.isSaved ? "bookmark.fill" : "bookmark",
                label: item.isSaved ? "Verwijder uit Bewaard" : "Bewaar artikel"
            ) { toggleSaved() }
            shareMenu
            if let onNext {
                capsuleButton("chevron.right", label: "Volgend artikel", action: onNext)
            }
        }
        .padding(.horizontal, 6)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
    }

    private func capsuleButton(_ systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.body.weight(.medium))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var shareMenu: some View {
        if let url = articleURL {
            Menu {
                ShareLink(item: url) { Text("Alleen link") }
                ShareLink(item: shareText) { Text("Link + tekst") }
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.body.weight(.medium))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delen")
        } else {
            ShareLink(item: shareText) {
                Image(systemName: "square.and.arrow.up")
                    .font(.body.weight(.medium))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delen")
        }
    }

    /// Het lipje van de contextlaag: alleen als er iets te tonen is — een verhaalgroep of
    /// een factcheck (#226). Tik of veeg omhoog om te openen.
    @ViewBuilder
    private var contextLip: some View {
        if let label = ArticleContextSheet.lipLabel(
            relatedCount: relatedSourceCount, hasFactCheck: !item.factCheckResults.isEmpty,
            hasSourceRating: showBiasIndicators && item.feed?.biasScore != nil)
        {
            Button {
                showContext = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.up")
                        .font(.caption2.weight(.bold))
                    Text(label)
                        .font(.footnote.weight(.semibold))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: Capsule())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(
                DragGesture(minimumDistance: 12).onEnded { value in
                    if value.translation.height < -12 { showContext = true }
                }
            )
            .accessibilityLabel(label)
            .accessibilityHint("Opent de context: andere bronnen, betrouwbaarheid en factcheck")
        }
    }

    /// Aantal bronnen in het verhaal, inclusief deze.
    private var relatedSourceCount: Int {
        guard !relatedItems.isEmpty else { return 0 }
        var feeds = Set(relatedItems.compactMap { $0.feed?.id })
        if let own = item.feed?.id { feeds.insert(own) }
        return feeds.count
    }

    // MARK: - Lees later / Bewaard (#224)

    /// Bewaren met de best beschikbare tekst. Is het volledige artikel nog niet geladen,
    /// dan wordt het op de achtergrond opgehaald voor de lokale kopie, zonder het scherm
    /// te verversen.
    private func toggleSaved() {
        let wasSaved = item.isSaved
        LaterActions.toggleSaved(
            item, contentHTML: hasFullArticle ? currentContent : nil, deleteOrphan: false, context: modelContext,
            melding: &opslagFout)
        guard !wasSaved, item.isSaved, !hasFullArticle, canExtract, let url = articleURL else { return }
        Task {
            guard let html = try? await extractor.extract(from: url), !html.isEmpty, item.isSaved else { return }
            item.savedContentHTML = html
            modelContext.saveOrLog("de volledige tekst van het bewaarde artikel op te slaan")
        }
    }

    private var showsFinishCard: Bool {
        isActive && item.readLaterAddedAt != nil && !item.isSaved && !finishCardDismissed
            && readingProgress >= 0.97
    }

    @ViewBuilder
    private var finishedReadingOverlay: some View {
        if showsFinishCard {
            HStack(spacing: 12) {
                Text("Uitgelezen. Bewaren?")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Button("Bewaren") {
                    LaterActions.save(
                        item, contentHTML: hasFullArticle ? currentContent : nil, context: modelContext,
                        melding: &opslagFout)
                    finishCardDismissed = true
                }
                .buttonStyle(.borderedProminent)
                .accessibilityHint("Zet het artikel in Bewaard, zonder termijn")
                Button("Klaar") {
                    undoReadLaterAddedAt = item.readLaterAddedAt
                    ReadLater.removeFromReadLater(item)
                    modelContext.saveOrReport("het artikel uit Lees later te halen", melding: &opslagFout)
                    finishCardDismissed = true
                }
                .buttonStyle(.bordered)
                .accessibilityHint("Haalt het artikel uit Lees later")
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal, 16)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let previous = undoReadLaterAddedAt {
            HStack(spacing: 12) {
                Text("Uit Lees later gehaald")
                    .font(.subheadline)
                Spacer(minLength: 0)
                Button("Ongedaan maken") {
                    item.readLaterAddedAt = previous
                    modelContext.saveOrReport("het artikel terug in Lees later te zetten", melding: &opslagFout)
                    undoReadLaterAddedAt = nil
                }
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal, 16)
            .task {
                try? await Task.sleep(for: .seconds(5))
                undoReadLaterAddedAt = nil
            }
        }
    }

    // MARK: - HTML helpers

    private var descriptionHTML: String {
        ArticleHTMLBuilder.build(
            content: item.sanitisedHTML.isEmpty
                ? "<p><em>Geen beschrijving beschikbaar.</em></p>"
                : item.sanitisedHTML,
            title: item.title,
            feedName: item.sourceTitle,
            date: item.pubDate,
            authorAvatarURL: item.authorAvatarURL,
            fontSize: articleFontSize,
            fontFamily: articleFontFamily,
            topPadding: htmlTopPadding
        )
    }

    /// Hoofdfoto voor de reader-layout (#226): de lokaal bewaarde afbeelding als die er is
    /// (offline), anders de afbeelding uit de feed of van de pagina. Niet bij Mastodon, audio
    /// en video: daar staat het beeld al in de inhoud of in de speler.
    private var heroImageSource: String? {
        guard !item.isAudioItem, !item.isVideoItem, item.feed?.isMastodonFeed != true else { return nil }
        if let data = item.savedImageData, data.count < 3_000_000 {
            return "data:image/jpeg;base64,\(data.base64EncodedString())"
        }
        return item.imageURL
    }

    /// De webview staat alleen bij de reader-layout bovenaan; bij audio en video zit er
    /// een speler boven die de balk al vrijhoudt. Staat er al een strip (bronduiding/tags)
    /// boven de hele pagina, dan heeft die de marge al geregeld — anders ontstaat er een
    /// dubbele, te grote witruimte boven de titel (#215).
    private var htmlTopPadding: Int {
        if item.isAudioItem || item.isVideoItem { return 16 }
        return showsTopStrip ? 16 : AppConfiguration.floatingNavBarClearance
    }

    // MARK: - Content laden

    private func escapeHTML(_ string: String) -> String {
        string.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    private func loadContent() async {
        guard !item.isVideoItem else { return }
        let articleLink = item.feed?.isMastodonFeed == true ? nil : item.link
        var rssHTML = item.sanitisedHTML
        // Artikelen die vóór de escaping-fix zijn opgeslagen bevatten de onbewerkte URL;
        // daarom telt zowel de ge-escapete als de onbewerkte vorm als "staat er al in".
        if item.feed?.isMastodonFeed == true,
            let imgURL = item.enclosureURL,
            !rssHTML.contains(escapeHTML(imgURL)),
            !rssHTML.contains(imgURL)
        {
            rssHTML +=
                "\n<img src=\"\(escapeHTML(imgURL))\" alt=\"\" style=\"max-width:100%;border-radius:8px;margin:8px 0;display:block;\">"
        }
        // Een bewaard artikel met een volledige lokale kopie toont die: dan blijft het
        // leesbaar als de webpagina verdwijnt of het toestel offline is (#224).
        if item.isSaved, let saved = item.savedContentHTML, !saved.isEmpty, saved != item.sanitisedHTML {
            currentArticleLink = nil
            currentContent = saved
            hasFullArticle = true
            rebuildDisplayHTML()
            return
        }
        currentArticleLink = articleLink
        currentContent =
            rssHTML.isEmpty
            ? "<p><em>Geen samenvatting beschikbaar. Tik op de titel om het volledige artikel te lezen.</em></p>"
            : rssHTML
        rebuildDisplayHTML()
    }

    private func extractFromWeb(url: URL? = nil) async {
        guard let url = url ?? articleURL else { return }
        isExtracting = true
        extractionFailed = false
        do {
            let html = try await extractor.extract(from: url)
            currentArticleLink = nil
            currentContent = html.isEmpty ? "<p><em>Geen inhoud gevonden.</em></p>" : html
            hasFullArticle = !html.isEmpty
            rebuildDisplayHTML()
            // Bewaard? Dan de lokale kopie bijwerken met de volledige tekst (#224).
            if item.isSaved, !html.isEmpty {
                item.savedContentHTML = html
                modelContext.saveOrLog("de volledige tekst van het bewaarde artikel op te slaan")
            }
        } catch {
            extractionFailed = true
        }
        isExtracting = false
    }

    /// Herbouwt `displayHTML` uit de laatst geladen inhoud (`currentContent`), zonder opnieuw
    /// te laden of te extraheren. Nodig zodat een lettertype-/tekstgrootte-wijziging in
    /// Instellingen ook doorwerkt op een al geopend artikelscherm (#195), zonder een
    /// geëxtraheerd web-artikel terug te zetten naar de RSS-samenvatting.
    private func rebuildDisplayHTML() {
        guard let currentContent else { return }
        displayHTML = ArticleHTMLBuilder.build(
            content: currentContent,
            title: item.title,
            feedName: item.sourceTitle,
            date: item.pubDate,
            articleLink: currentArticleLink,
            authorAvatarURL: item.authorAvatarURL,
            fontSize: articleFontSize,
            fontFamily: articleFontFamily,
            topPadding: htmlTopPadding,
            heroImageURL: heroImageSource,
            heroCaption: item.imageCaption,
            heroCredit: item.imageCredit,
            readingMinutes: totalMinutes
        )
    }
}

// MARK: - ArticleHTMLBuilder

/// Bouwt het volledige HTML-document voor de reader-weergave.
/// Geïsoleerd van de view zodat dit los getest en hergebruikt kan worden.
enum ArticleHTMLBuilder {

    static func build(
        content: String,
        title: String,
        feedName: String?,
        date: Date?,
        articleLink: String? = nil,
        authorAvatarURL: String? = nil,
        fontSize: Int = AppConfiguration.defaultArticleFontSize,
        fontFamily: String = AppConfiguration.defaultArticleFontFamily,
        topPadding: Int = AppConfiguration.floatingNavBarClearance,
        heroImageURL: String? = nil,
        heroCaption: String? = nil,
        heroCredit: String? = nil,
        readingMinutes: Int? = nil
    ) -> String {
        let dateStr: String
        if let date {
            let fmt = DateFormatter()
            fmt.dateStyle = .long
            fmt.timeStyle = .none
            fmt.locale = Locale.current
            dateStr = fmt.string(from: date)
        } else {
            dateStr = ""
        }

        let meta = [feedName, dateStr].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
        let metaLine = [dateStr, readingMinutes.map { "\($0) min leestijd" }]
            .compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
        let heroHTML = heroFigure(
            url: heroImageURL, caption: heroCaption, credit: heroCredit, content: content)
        let bodyFont: String
        switch fontFamily {
        case "charter": bodyFont = "Charter, Georgia, 'Times New Roman', serif"
        case "newyork": bodyFont = "'New York', Georgia, serif"
        case "georgia": bodyFont = "Georgia, 'Times New Roman', serif"
        default: bodyFont = "-apple-system, 'SF Pro Text', sans-serif"
        }

        // Categorie-/bron-label boven de titel in de accentkleur van de bron; bij een
        // Mastodon-bericht met het profielicoon van de auteur ervoor (#192, zelfde patroon
        // als de artikelkaart, #186).
        let avatarHTML =
            authorAvatarURL.flatMap { $0.isEmpty ? nil : $0 }
            .map { "<img class=\"category-avatar\" src=\"\(escape($0))\" alt=\"\">" } ?? ""
        let categoryHTML =
            (feedName?.isEmpty == false)
            ? "<p class=\"category-label\">\(avatarHTML)\(escape(feedName!.uppercased()))</p>"
            : ""

        return """
            <!DOCTYPE html>
            <html>
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=5">
            <style>
            /* Retro Future — warme tinten, tijdschrift-leesomgeving */
            :root {
                --text:      #1C1C1E;
                --bg:        #F4F3EF;   /* Cream Sand */
                --card:      #FDFDFB;   /* Alabaster */
                --secondary: #6E6A62;
                --accent:    #FF9500;   /* Rich Amber */
                --link:      #C0631F;
                --code-bg:   rgba(0,0,0,0.05);
                --border:    rgba(0,0,0,0.10);
            }
            @media (prefers-color-scheme: dark) {
                :root {
                    --text:      #F2F2F7;
                    --bg:        #121214;   /* Velvet Night */
                    --card:      #1E1E22;   /* Onyx */
                    --secondary: #A8A29A;
                    --accent:    #FFB340;   /* Neon Amber */
                    --link:      #FFB340;
                    --code-bg:   rgba(255,255,255,0.07);
                    --border:    rgba(255,255,255,0.12);
                }
            }
            * { box-sizing: border-box; margin: 0; padding: 0; }
            html { background: var(--bg); }
            body {
                font-family: \(bodyFont);
                font-size: \(fontSize)px;
                /* Rustig lezen (#226): regelafstand 1,5 */
                line-height: 1.5;
                color: var(--text);
                background: var(--bg);
                /* Bovenmarge komt van buiten: bij de reader-layout staat de webview
                   bovenaan en moet de tekst vrij van de zwevende balk beginnen; bij audio
                   en video staat er een speler boven en is die ruimte niet nodig (#63). */
                /* De ruimte voor actiecapsule, mini-speler en tabbalk onderaan is een
                   gemeten scroll-inset van de webview, geen vaste marge hier (#241). */
                padding: \(topPadding)px 20px 24px;
                /* Kolom van ±65 tekens, in `ch` zodat hij met de lettergrootte meeschaalt
                   in plaats van een vaste 680px (#226). Gemeten: `1ch` is de breedte van een
                   "0", breder dan een gemiddelde letter; 56ch geeft ±65 tekens per regel. */
                max-width: 56ch;
                margin: 0 auto;
                word-break: break-word;
                -webkit-text-size-adjust: 100%;
            }
            .category-label { font-family: -apple-system, sans-serif; font-size: 0.72em; font-weight: 800; letter-spacing: 0.12em; color: var(--accent); margin-bottom: 0.5em; display: flex; align-items: center; gap: 6px; }
            .category-avatar { width: 18px; height: 18px; border-radius: 50%; object-fit: cover; flex-shrink: 0; }
            .article-title { font-family: Charter, Georgia, serif; font-size: 1.7em; font-weight: 900; line-height: 1.18; margin-bottom: 0.35em; letter-spacing: -0.01em; }
            .article-meta { font-size: 0.8em; color: var(--secondary); margin-bottom: 1.8em; padding-bottom: 1.2em; border-bottom: 1px solid var(--border); }
            h1, h2, h3, h4, h5, h6 { font-family: Charter, Georgia, serif; font-weight: 800; line-height: 1.3; margin: 1.5em 0 0.45em; }
            h1 { font-size: 1.4em; } h2 { font-size: 1.2em; } h3 { font-size: 1.05em; }
            p { margin: 0.95em 0; }
            a { color: var(--link); text-decoration: none; border-bottom: 1px solid color-mix(in srgb, var(--link) 35%, transparent); }
            a:active { opacity: 0.6; }
            img, video { max-width: 100%; height: auto; border-radius: 14px; margin: 0.8em 0; display: block; }
            figure { margin: 1.2em 0; }
            figcaption, .wp-caption-text, .caption { font-size: 0.8em; color: var(--secondary); text-align: center; margin-top: 0.4em; }
            blockquote { border-left: 3px solid var(--accent); padding: 0.3em 0 0.3em 1.1em; color: var(--secondary); margin: 1.2em 0; font-style: italic; }
            pre { background: var(--code-bg); padding: 14px; border-radius: 12px; overflow-x: auto; font-size: 0.85em; line-height: 1.5; margin: 1em 0; }
            code { font-family: 'SF Mono', Menlo, monospace; font-size: 0.875em; background: var(--code-bg); padding: 2px 5px; border-radius: 4px; }
            pre code { background: none; padding: 0; border-radius: 0; }
            ul, ol { padding-left: 1.4em; margin: 0.9em 0; }
            li { margin: 0.35em 0; }
            table { width: 100%; border-collapse: collapse; font-size: 0.9em; margin: 1em 0; overflow-x: auto; display: block; }
            th, td { border: 1px solid var(--border); padding: 8px 12px; text-align: left; }
            th { background: var(--code-bg); font-weight: 600; }
            hr { border: none; border-top: 1px solid var(--border); margin: 1.6em 0; }
            .article-title-link { text-decoration: none; color: inherit; display: block; }
            .article-title-link:active .article-title { opacity: 0.6; }
            .read-full-hint { font-family: -apple-system, sans-serif; font-size: 13px; font-weight: 600; color: var(--accent); margin-top: 2px; margin-bottom: 18px; border: none; }
            /* Linkpreview onder een Mastodon-bericht (#186) */
            a.link-card { display: block; color: inherit; border: 1px solid var(--border); border-radius: 14px; overflow: hidden; margin: 1em 0; background: var(--card); }
            .link-card img { width: 100%; max-height: 220px; object-fit: cover; margin: 0; border-radius: 0; }
            .link-card-body { display: block; padding: 10px 14px; font-family: -apple-system, sans-serif; font-size: 0.85em; line-height: 1.4; }
            .link-card-title { display: block; font-weight: 700; }
            .link-card-description { display: block; color: var(--secondary); margin-top: 2px; }
            .link-card-host { display: block; color: var(--secondary); font-size: 0.85em; margin-top: 4px; }
            /* Hoofdfoto met bijschrift en fotobron (#226) */
            figure.hero { margin: 0 0 1.6em; }
            figure.hero img { width: 100%; margin: 0; }
            figure.hero figcaption { text-align: left; margin-top: 0.5em; line-height: 1.4; }
            figure.hero .credit { opacity: 0.8; }
            </style>
            </head>
            <body>
            \(articleLink != nil ? "<a href=\"rssreader://load-full-article\" class=\"article-title-link\">" : "")
            \(categoryHTML)
            <h1 class="article-title">\(escape(title))</h1>
            \(articleLink != nil ? "<p class=\"read-full-hint\">Tik voor het volledige artikel ›</p></a>" : "")
            \(meta.isEmpty && metaLine.isEmpty ? "" : "<p class=\"article-meta\">\(escape(metaLine))</p>")
            \(heroHTML)
            \(content)
            </body>
            </html>
            """
    }

    /// De hoofdfoto boven de tekst, met bijschrift en fotobron als die er zijn (#226). Leeg
    /// als er geen afbeelding is (geen placeholder) of als de tekst dezelfde afbeelding al
    /// bevat: dan zou hij er dubbel staan.
    static func heroFigure(url: String?, caption: String?, credit: String?, content: String) -> String {
        guard let url, !url.isEmpty, !contentContainsImage(url, content: content) else { return "" }
        let captionParts = [
            caption.flatMap { $0.isEmpty ? nil : "<span>\(escape($0))</span>" },
            credit.flatMap { $0.isEmpty ? nil : "<span class=\"credit\">Foto: \(escape($0))</span>" },
        ].compactMap { $0 }
        let figcaption =
            captionParts.isEmpty ? "" : "<figcaption>\(captionParts.joined(separator: " · "))</figcaption>"
        return
            "<figure class=\"hero\"><img src=\"\(escape(url))\" alt=\"\(escape(caption ?? ""))\">\(figcaption)</figure>"
    }

    /// Of de artikeltekst dezelfde afbeelding al toont. Vergeleken op bestandsnaam, zonder
    /// query: feeds geven vaak een andere maat (`?w=1200`) van dezelfde foto mee.
    static func contentContainsImage(_ url: String, content: String) -> Bool {
        if url.hasPrefix("data:") { return false }
        let file = URL(string: url)?.lastPathComponent ?? url
        guard file.count > 4 else { return content.contains(url) }
        return content.contains(file)
    }

    /// Leestijd in minuten bij ±230 woorden per minuut (lezen op een scherm), minstens 1.
    static func readingMinutes(forHTML html: String) -> Int {
        let words = FeedItem.plainText(from: html).split(whereSeparator: \.isWhitespace).count
        return max(1, Int((Double(words) / 230).rounded()))
    }

    static func escape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

// MARK: - Hulp-views

/// Chip-editor voor tags op een bewaard item (#215): bestaande tags als verwijderbare
/// chips, een invoerveld, en autocomplete-suggesties uit eerder gebruikte tags over alle
/// artikelen. Alleen getoond wanneer het item bewaard is (zie `ItemDetailView.body`).
private struct TagEditorStrip: View {
    @Environment(\.modelContext) private var modelContext
    let item: FeedItem

    @State private var inputText = ""
    @State private var opslagFout: OpslagFoutmelding?

    private var suggestions: [String] {
        TagService.suggestions(for: inputText, excluding: item, context: modelContext)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                if !item.effectiveTags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(item.effectiveTags, id: \.self) { tag in
                                tagChip(tag)
                            }
                        }
                    }
                }
                HStack(spacing: 4) {
                    Image(systemName: "tag")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                    TextField("Tag toevoegen…", text: $inputText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.caption)
                        .onSubmit(commitInput)
                }
                .frame(minWidth: 120)
            }

            if !suggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(suggestions, id: \.self) { suggestion in
                            Button {
                                addTag(suggestion)
                            } label: {
                                Text(suggestion)
                                    .font(.caption2)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(.secondary.opacity(0.15), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.card)
        .overlay(alignment: .bottom) { Divider() }
        .opslagFoutmelding($opslagFout)
    }

    private func tagChip(_ tag: String) -> some View {
        HStack(spacing: 4) {
            Text(tag)
                .font(.caption2)
            Button {
                TagService.removeTag(tag, from: item)
                modelContext.saveOrReport("de tag te verwijderen", melding: &opslagFout)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption2)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(.blue.opacity(0.15), in: Capsule())
        .foregroundStyle(.blue)
    }

    private func commitInput() {
        addTag(inputText)
        inputText = ""
    }

    private func addTag(_ raw: String) {
        guard TagService.addTag(raw, to: item, context: modelContext) else { return }
        modelContext.saveOrReport("de tag op te slaan", melding: &opslagFout)
    }
}

private struct VideoPlayButton: View {
    @Binding var isPresented: Bool
    let playerURL: URL

    var body: some View {
        Button {
            isPresented = true
        } label: {
            ZStack {
                Rectangle()
                    .fill(Color.black)
                    .aspectRatio(16 / 9, contentMode: .fit)
                VStack(spacing: 10) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 60))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: 8)
                    Text("Tik om af te spelen")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
        }
        .buttonStyle(.plain)
        .fullScreenCover(isPresented: $isPresented) {
            SafariVideoPlayer(url: playerURL).ignoresSafeArea()
        }
    }
}

private struct LoadingOverlay: View {
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct IdentifiableURL: Identifiable {
    let id = UUID()
    let url: URL
}

// MARK: - SafariVideoPlayer

struct SafariVideoPlayer: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let config = SFSafariViewController.Configuration()
        config.entersReaderIfAvailable = false
        config.barCollapsingEnabled = true
        let vc = SFSafariViewController(url: url, configuration: config)
        vc.dismissButtonStyle = .close
        return vc
    }

    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

// MARK: - ReaderWebView

struct ReaderWebView: UIViewRepresentable {
    let html: String
    let baseURL: URL?
    var onLoadFullArticle: (() -> Void)? = nil
    var onOpenURL: ((URL) -> Void)? = nil
    var onScrollProgress: ((Double) -> Void)? = nil
    /// Wat er onderin over de webview ligt (actiecapsule, mini-speler, tabbalk). Als
    /// scroll-inset en niet in de HTML, zodat een andere hoogte — de mini-speler die
    /// verschijnt — geen herlaadbeurt van het artikel kost (#241).
    var bottomInset: CGFloat = 0

    func makeUIView(context: Context) -> WKWebView {
        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = false

        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences = prefs

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.navigationDelegate = context.coordinator
        wv.scrollView.delegate = context.coordinator
        wv.scrollView.contentInsetAdjustmentBehavior = .automatic
        // Ondoorzichtig, met dezelfde kleur als de HTML-achtergrond (Theme.background en
        // --bg delen hun waarden). Een doorzichtige webview geeft het scroll-edge-effect
        // niets om overheen te vervagen; de tekst kwam er dan recht doorheen (#63).
        wv.isOpaque = true
        wv.backgroundColor = UIColor(Theme.background)
        wv.scrollView.backgroundColor = UIColor(Theme.background)
        // Een webview zonder geladen document tekent zichzelf wit: met `isOpaque = true`
        // schildert WebKit, en de `backgroundColor` hierboven komt er niet doorheen. Sinds
        // #107 laadt een buurpagina zijn HTML pas wanneer hij de zichtbare wordt, dus was
        // die witte vlek tijdens het vegen zichtbaar — in beide kleurmodi, want het is
        // WebKits wit en niet dat van de app. Een leeg document met dezelfde achtergrond
        // dekt de periode tot de echte HTML er is.
        wv.loadHTMLString(Self.leegDocument, baseURL: nil)
        applyBottomInset(to: wv.scrollView)
        return wv
    }

    private func applyBottomInset(to scrollView: UIScrollView) {
        guard scrollView.contentInset.bottom != bottomInset else { return }
        scrollView.contentInset.bottom = bottomInset
        scrollView.verticalScrollIndicatorInsets.bottom = bottomInset
    }

    /// Dezelfde waarden als `--bg` in `ArticleHTMLBuilder` en `Theme.background`.
    private static let leegDocument = """
        <!doctype html><html><head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
          html, body { margin: 0; height: 100%; background: #F4F3EF; }
          @media (prefers-color-scheme: dark) { html, body { background: #121214; } }
        </style>
        </head><body></body></html>
        """

    func updateUIView(_ wv: WKWebView, context: Context) {
        applyBottomInset(to: wv.scrollView)
        guard html != context.coordinator.lastHTML else { return }
        context.coordinator.lastHTML = html
        context.coordinator.initialLoadDone = false
        wv.loadHTMLString(html, baseURL: baseURL)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onLoadFullArticle: onLoadFullArticle,
            onOpenURL: onOpenURL,
            onScrollProgress: onScrollProgress)
    }

    class Coordinator: NSObject, WKNavigationDelegate, UIScrollViewDelegate {
        var lastHTML: String = ""
        var initialLoadDone = false
        let onLoadFullArticle: (() -> Void)?
        let onOpenURL: ((URL) -> Void)?
        let onScrollProgress: ((Double) -> Void)?

        init(
            onLoadFullArticle: (() -> Void)?,
            onOpenURL: ((URL) -> Void)?,
            onScrollProgress: ((Double) -> Void)? = nil
        ) {
            self.onLoadFullArticle = onLoadFullArticle
            self.onOpenURL = onOpenURL
            self.onScrollProgress = onScrollProgress
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard let onScrollProgress else { return }
            let scrollable = scrollView.contentSize.height - scrollView.bounds.height
            guard scrollable > 1 else {
                onScrollProgress(0)
                return
            }
            let raw = scrollView.contentOffset.y / scrollable
            onScrollProgress(min(max(raw, 0), 1))
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            initialLoadDone = true
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            initialLoadDone = true
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            if url.scheme == "rssreader" {
                onLoadFullArticle?()
                decisionHandler(.cancel)
            } else if (url.scheme == "https" || url.scheme == "http") && initialLoadDone {
                if let onOpenURL {
                    onOpenURL(url)
                } else {
                    UIApplication.shared.open(url)
                }
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
    }
}
