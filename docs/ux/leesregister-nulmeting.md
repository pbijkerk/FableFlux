# Nulmeting Leesregister — routecontrole

Referentie: `dbca0c1` vóór de wijziging. Deze inventaris is uit de bestaande Swift-bron gehaald. Dit is **geen geslaagde toesteltest**. De regels noemen ingangen/bediening; controleer ook vervolgschermen, conditionele menuopties, systeemgebaren en achtergrondgedrag op het toestel.

## Vergelijking met één testbibliotheek

Gebruik een apart simulatorprofiel. Leg eerst de klassieke uitkomsten vast, schakel dan op hetzelfde profiel om en terug. Kies twee mappen met twee bronnen, een lege map, een bron zonder map, meer artikelen in één map dan de laadlimiet, één gelezen artikel, een tijdelijke leeslater-vermelding en een blijvend bewaard artikel met tag. Gebruik ook een podcastdownload, een video, een bron zonder afbeelding en een artikel zonder externe link. Geen productiefeed verwijderen.

| Proef | Verwacht | Klassiek / Leesregister / terug |
|---|---|---|
| Oudste artikel van de volle map | Zelfde artikel via volledige map, niet afhankelijk van compacte laadlimiet | open / open / open |
| Herstart en hernoem actieve map | Zelfde map-ID; verwijderen geeft Alle zonder verlies van feeds | open / open / open |
| Tijdlijn → artikel → verder bladeren → terug | Zelfde selectie, markering en volgorde | open / open / open |
| Tijdelijke lijst, archief, tags en JSON | Zelfde inhoud, termijn en tags; geen duplicaten | open / open / open |
| Podcast tijdens tabwissel | Blijft spelen; minispeler bereikbaar, geen afgedekte knoppen | open / open / open |
| Verversen, externe invoer, accounts en instellingen | Zelfde resultaat, geen dubbele sync of nieuwe sleutelvraag | open / open / open |
| Smal scherm, XL-tekst, donker en VoiceOver | Naam en selectiestatus hoorbaar, alle acties bereikbaar | open / open / open |

## Bestaande bediening per scherm

Regelnummers verwijzen naar de referentiecommit, niet naar een toekomstige build. Bij gebaren/knoppen zonder tekst op de eerste regel: controleer de volledige closure.

### ContentView — Start, terugkeer uit achtergrond en URL-open
`FableFlux/ContentView.swift`

- L56: `Button("Sluit") { nowPlayingItem = nil }`
- L80: `.onOpenURL { url in`

### FloatingTabBar — Onderbalk en minispeler
`FableFlux/DesignSystem/FloatingTabBar.swift`

- L46: `Button {`

### AddFeedView — Beheer → bestaande vervolgschermen
`FableFlux/Views/AddFeedView.swift`

- L19: `TextField("https://example.com/feed.xml", text: $urlText)`
- L33: `Button(action: addFeed) {`
- L51: `Button("Annuleren") { dismiss() }`

### AllArticlesView — Feeds → Alle; via beheer naar de klassieke artikellijst
`FableFlux/Views/AllArticlesView.swift`

- L92: `Button("Vernieuwen", systemImage: "arrow.clockwise") {`
- L98: `Menu {`
- L99: `Button("Feeds beheren", systemImage: "list.bullet.rectangle") {`
- L132: `Button("Feeds beheren") { showFeedManagement = true }`
- L142: `Button("Toon alle artikelen") { folderFilterID = "" }`
- L183: `return Button {`
- L287: `NavigationLink(value: item.id) {`
- L305: `.swipeActions(edge: .trailing, allowsFullSwipe: true) {`
- L306: `Button {`
- L318: `.contextMenu { LaterContextMenuButtons(item: item, melding: $opslagFout) }`
- L346: `.refreshable { await onRefresh() }`

### ArticleCards — Bestaand vervolgscherm via artikel, lijst of samenvatting
`FableFlux/Views/ArticleCards.swift`

- L334: `Button("Ongedaan maken") {`
- L348: `Button {`

### ArticleContextSheet — Artikel → Context
`FableFlux/Views/ArticleContextSheet.swift`

- L75: `NavigationLink {`
- L136: `Button {`
- L146: `Button {`
- L153: `Picker("Lettertype", selection: $fontFamily) {`

### BiasBarView — Bestaand vervolgscherm via artikel, lijst of samenvatting
`FableFlux/Views/BiasBarView.swift`

- L31: `Button {`
- L177: `Button("Sluiten") { dismiss() }`

### FactCheckChipView — Bestaand vervolgscherm via artikel, lijst of samenvatting
`FableFlux/Views/FactCheckChipView.swift`

- L28: `Button {`
- L72: `Link("Bekijk beoordeling →", destination: url)`

### FactCheckWarningView — Bestaand vervolgscherm via artikel, lijst of samenvatting
`FableFlux/Views/FactCheckWarningView.swift`

- L59: `Button {`
- L103: `Link("Bekijk beoordeling →", destination: url)`

### FeedItemsView — Feeds → Inhoudsopgave → bron; ook via Feeds beheren
`FableFlux/Views/FeedItemsView.swift`

- L48: `Button {`
- L63: `.swipeActions(edge: .trailing, allowsFullSwipe: true) {`
- L64: `Button {`
- L76: `.contextMenu {`
- L78: `Button {`
- L87: `Menu {`
- L88: `ShareLink(item: url) {`
- L91: `ShareLink(item: item.shareText) {`
- L107: `.refreshable {`
- L120: `Button("Vernieuwen", systemImage: "arrow.clockwise") {`

### FeedListView — Feeds → Beheer → Feeds beheren
`FableFlux/Views/FeedListView.swift`

- L51: `Button("Gereed") {`
- L57: `Button("Vernieuwen", systemImage: "arrow.clockwise") {`
- L63: `Menu {`
- L64: `Button("Feed toevoegen", systemImage: "plus") {`
- L67: `Button("OPML importeren", systemImage: "square.and.arrow.down") {`
- L70: `ShareLink(`
- L77: `Button("Folders beheren", systemImage: "folder.badge.gear") {`
- L80: `Button("Volgorde wijzigen", systemImage: "arrow.up.arrow.down") {`
- L102: `Button("Verwijderen", role: .destructive) { delete(feed: feed) }`
- L103: `Button("Annuleren", role: .cancel) {}`
- L166: `Button("Feed toevoegen") { showAddFeed = true }`
- L168: `Button("OPML importeren") { showOPMLImport = true }`
- L180: `.onMove(perform: moveFolders)`
- L202: `.refreshable { await refreshFeeds() }`
- L236: `NavigationLink(destination: FeedItemsView(feed: feed, refreshService: refreshService)) {`
- L239: `.swipeActions(edge: .trailing) {`
- L240: `Button(role: .destructive) {`
- L247: `.swipeActions(edge: .leading) {`
- L248: `Button {`
- L258: `.contextMenu {`
- L259: `Menu("Verplaats naar folder") {`
- L260: `Button {`
- L268: `Button {`
- L277: `Button {`
- L337: `NavigationLink(destination: FolderItemsView(folder: folder)) {`
- L361: `Button {`

### FeedSettingsView — Beheer → bestaande vervolgschermen
`FableFlux/Views/FeedSettingsView.swift`

- L63: `Toggle("Meenemen in samenvatting", isOn: $includedInSummary)`
- L75: `Toggle("Nieuwe afleveringen automatisch downloaden", isOn: $autoDownloadEpisodes)`
- L87: `Picker("Opruimen na", selection: $selectedDays) {`
- L120: `Button("Gereed") { save() }`
- L123: `Button("Annuleer") { dismiss() }`

### FolderItemsView — Feeds → map; ook via Feeds beheren
`FableFlux/Views/FolderItemsView.swift`

- L59: `Picker("Weergave", selection: $viewMode) {`
- L156: `Button {`
- L168: `.swipeActions(edge: .trailing, allowsFullSwipe: true) {`
- L169: `Button {`
- L180: `.contextMenu { LaterContextMenuButtons(item: item, melding: $opslagFout) }`

### FolderManagementView — Beheer → bestaande vervolgschermen
`FableFlux/Views/FolderManagementView.swift`

- L34: `.onMove(perform: moveFolders)`
- L41: `Button("Gereed") { dismiss() }`
- L45: `Button {`
- L51: `Button("Toevoegen", systemImage: "plus") {`
- L59: `TextField("Naam", text: $newFolderName)`
- L60: `Button("Toevoegen") { addFolder() }`
- L62: `Button("Annuleren", role: .cancel) {}`
- L73: `TextField("Naam", text: $renameText)`
- L74: `Button("Opslaan") { applyRename() }`
- L75: `Button("Annuleren", role: .cancel) { folderToRename = nil }`
- L80: `Button("Verwijderen", role: .destructive) { deleteFolder(folder) }`
- L81: `Button("Annuleren", role: .cancel) {}`
- L153: `.swipeActions(edge: .trailing) {`
- L155: `Button(role: .destructive, action: onDelete) {`
- L158: `Button(action: onRename) {`
- L164: `.contextMenu {`
- L166: `Button("Hernoemen", systemImage: "pencil", action: onRename)`
- L167: `Button("Verwijderen", systemImage: "trash", role: .destructive, action: onDelete)`

### ItemDetailView — Elke artikellijst → open artikel
`FableFlux/Views/ItemDetailView.swift`

- L340: `Button {`
- L350: `Button {`
- L426: `Button(action: action) {`
- L439: `Menu {`
- L440: `ShareLink(item: url) { Text("Alleen link") }`
- L441: `ShareLink(item: shareText) { Text("Link + tekst") }`
- L451: `ShareLink(item: shareText) {`
- L469: `Button {`
- L531: `Button("Bewaren") {`
- L539: `Button("Klaar") {`
- L557: `Button("Ongedaan maken") {`
- L928: `TextField("Tag toevoegen…", text: $inputText)`
- L941: `Button {`
- L967: `Button {`
- L998: `Button {`

### LaterActions — Bestaand vervolgscherm via artikel, lijst of samenvatting
`FableFlux/Views/LaterActions.swift`

- L22: `content.swipeActions(edge: .leading, allowsFullSwipe: true) {`
- L24: `Button {`
- L45: `Button {`
- L54: `Button {`

### LaterView — Later → Lees later / Bewaard
`FableFlux/Views/LaterView.swift`

- L60: `Picker("Lijst", selection: $section) {`
- L77: `Menu {`
- L78: `ShareLink(`
- L85: `Button("Artikelen importeren", systemImage: "square.and.arrow.down") {`
- L94: `.fileImporter(`
- L105: `Button("Oké", role: .cancel) {}`
- L139: `.swipeActions(edge: .trailing, allowsFullSwipe: true) {`
- L140: `Button(role: .destructive) {`
- L147: `.swipeActions(edge: .leading, allowsFullSwipe: true) {`
- L148: `Button {`
- L155: `.contextMenu { LaterContextMenuButtons(item: item, melding: $opslagFout) }`
- L195: `.swipeActions(edge: .trailing, allowsFullSwipe: true) {`
- L196: `Button(role: .destructive) {`
- L210: `.searchable(text: $searchText, prompt: "Zoek op tag")`
- L218: `NavigationLink(destination: ArticlePageView(items: items, initialIndex: index)) {`
- L259: `Button("Verlengen") {`
- L264: `Button("Bewaren") {`

### MastodonSetupView — Beheer → bestaande vervolgschermen
`FableFlux/Views/MastodonSetupView.swift`

- L290: `TextField("bijv. fosstodon.org", text: $vm.instanceURLText)`
- L304: `Button {`
- L348: `Button("Annuleren") { dismiss() }`
- L353: `Button("Gereed") { dismiss() }`

### OPMLImportView — Beheer → bestaande vervolgschermen
`FableFlux/Views/OPMLImportView.swift`

- L34: `Button("Annuleren") { dismiss() }`
- L38: `Button("Importeer (\(selectedFeeds.count))") {`
- L45: `.fileImporter(`
- L72: `Button("Bestand kiezen") {`
- L84: `Button(selectedFeeds.count == parsedFeeds.count ? "Niets selecteren" : "Alles selecteren") {`
- L120: `.onTapGesture {`

### PodcastPlayerView — Bestaand vervolgscherm via artikel, lijst of samenvatting
`FableFlux/Views/PodcastPlayerView.swift`

- L42: `Slider(`
- L76: `Button {`
- L98: `Button {`
- L107: `Menu {`
- L108: `Picker("Afspeelsnelheid", selection: Binding(get: { playback.rate }, set: { playback.setRate($0) })) {`
- L130: `Button {`
- L173: `Button {`
- L180: `Button {`
- L188: `Button {`
- L209: `Menu {`
- L210: `Button(role: .destructive) {`
- L240: `Button(action: onOpen) {`
- L263: `Button {`
- L272: `Button {`
- L302: `.contextMenu {`
- L303: `Button(role: .destructive) {`

### SettingsView — Vandaag of Feeds → Instellingen
`FableFlux/Views/SettingsView.swift`

- L142: `Button("Gereed") { dismiss() }`
- L258: `return Button {`
- L307: `Toggle("Verberg gelezen artikelen", isOn: $hideReadArticles)`
- L308: `Picker("Lijstweergave", selection: $articleListStyle) {`
- L311: `Toggle("Toon afbeeldingen", isOn: $showArticleThumbnails)`
- L313: `Picker("Afbeeldingen laden", selection: $imageLoadPolicy) {`
- L317: `Picker("Teller per feed", selection: $feedCountMode) {`
- L321: `Stepper("Regels voorvertoning: \(previewLineCount)", value: $previewLineCount, in: 1...5)`
- L322: `Picker("Artikelen in de lijst", selection: $articleLoadLimit) {`
- L350: `Picker("Lettertype artikelen", selection: $articleFontFamily) {`
- L356: `Picker("Lettertype feedlijst", selection: $feedListFontFamily) {`
- L362: `Button("Herstel standaardwaarden") {`
- L381: `Picker("Taal", selection: $summaryLanguage) {`
- L385: `Picker("Lengte", selection: $summaryLength) {`
- L395: `Button("Claude API-sleutel aanvragen") {`
- L421: `Toggle("Toon bronanalyse op artikelkaarten", isOn: $showBiasIndicators)`
- L448: `Picker("Termijn", selection: $readLaterDays) {`
- L466: `Picker("Opruimen na", selection: $defaultRetentionDays) {`
- L484: `Toggle("Downloaden via mobiele data", isOn: $podcastAllowsCellular)`
- L489: `Button("Alle downloads verwijderen", role: .destructive) {`
- L497: `Button("Verwijder downloads", role: .destructive) {`
- L525: `NavigationLink {`
- L540: `.onDelete { indexSet in`
- L552: `Button {`
- L600: `TextField(placeholder, text: text)`
- L604: `SecureField(placeholder, text: text)`
- L608: `Button {`
- L637: `Slider(value: $percent, in: 80...150, step: 5)`

### StoryGroupHeaderView — Bestaand vervolgscherm via artikel, lijst of samenvatting
`FableFlux/Views/StoryGroupHeaderView.swift`

- L9: `Button(action: onTap) {`

### SummaryDetailView — Vandaag → onderwerp
`FableFlux/Views/SummaryDetailView.swift`

- L64: `Button {`
- L106: `NavigationLink(destination: ItemDetailView(item: item)) {`
- L126: `Button {`
- L132: `Button("Favoriet maken") {`

### SummaryListView — Vandaag
`FableFlux/Views/SummaryListView.swift`

- L22: `.refreshable { await onRefresh() }`
- L27: `Button("Instellingen", systemImage: "gearshape") {`
- L123: `NavigationLink(destination: SummaryDetailView(cluster: cluster)) {`
- L135: `Button {`

### TopicEditView — Beheer → bestaande vervolgschermen
`FableFlux/Views/TopicEditView.swift`

- L37: `Button("Annuleren") { dismiss() }`
- L40: `Button("Bewaren") { save() }`
- L53: `TextField("bijv. Kunstmatige intelligentie", text: $name)`
- L59: `Toggle("Markeer als favoriet", isOn: $isLiked)`
- L68: `TextField("Trefwoord toevoegen…", text: $newKeyword)`
- L73: `Button("Toevoegen", action: addKeyword)`
- L95: `Button {`
- L104: `.onDelete { indexSet in`

### TopicsManagementView — Beheer → bestaande vervolgschermen
`FableFlux/Views/TopicsManagementView.swift`

- L35: `Button("Onderwerp toevoegen", systemImage: "plus") {`
- L40: `Menu {`
- L41: `ShareLink(`
- L47: `Button("Onderwerpen importeren", systemImage: "square.and.arrow.down") {`
- L51: `Button("Standaardonderwerpen herstellen", systemImage: "arrow.counterclockwise") {`
- L65: `.fileImporter(`
- L76: `Button("Oké", role: .cancel) {}`
- L127: `Button("Onderwerp toevoegen") { showAddTopic = true }`
- L129: `Button("Standaardonderwerpen herstellen") { restoreDefaultTopics() }`
- L139: `.onTapGesture { topicToEdit = topic }`
- L140: `.swipeActions(edge: .trailing) {`
- L141: `Button(role: .destructive) {`
- L148: `.swipeActions(edge: .leading) {`
- L149: `Button {`

## Beslisregel

Vergelijk per bediening het zichtbare resultaat met het referentiescherm. Noteer toestel/iOS, bewijs en afwijking. Ook bij één ontbrekende ingang, onverwacht dataverschil of niet-uitgevoerde kritieke proef: geen standaardwissel. De volledige procescriteria staan in het [invoeringsplan](invoeringsplan-leesregister_v0.1_concept.md).
