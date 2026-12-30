import Foundation

/// Centrale configuratie voor de hele app — voorkomt magic numbers en duplicatie.
enum AppConfiguration {

    // MARK: - Content thresholds

    /// Minimum aantal tekens voor "substantial content" in reader mode
    static let minimumContentLength = 200

    /// Maximum aantal feeds dat parallel ververst kan worden
    static let maxParallelRefreshes = 10

    /// Ruimte die het eerste element vrij moet houden van de zwevende iOS 26-navigatiebalk.
    /// Die balk zweeft over de inhoud, dus wat bovenaan begint verdwijnt er anders achter.
    static let floatingNavBarClearance = 72

    /// Witruimte tussen de laatste artikelregel en de bovenrand van wat er onderin over het
    /// leesscherm ligt (actiecapsule, mini-speler, tabbalk) (#241).
    static let readerBottomGap: CGFloat = 16

    /// Onderste scroll-inset van het leesscherm zolang de balken onderin nog niet gemeten
    /// zijn. Ruim genoeg voor capsule + tabbalk; de gemeten waarde vervangt hem (#241).
    static let readerBottomInsetFallback: CGFloat = 160

    /// Minimale tijd tussen twee automatische clusteringrondes. Geldt niet wanneer de
    /// gebruiker zelf om een refresh vraagt (pull-to-refresh).
    static let clusteringDebounce: TimeInterval = 120

    /// Hoe ver de samenvatting op Vandaag terugkijkt. 48 uur houdt "gisteren en vandaag"
    /// binnen bereik — een dag overslaan kost geen nieuws — terwijl artikelen uit de rest
    /// van de bewaarperiode buiten de samenvatting blijven (#89).
    static let summaryWindow: TimeInterval = 48 * 3600

    /// Hoeveel artikelen de lijst in één keer ophaalt, en met hoeveel hij groeit zodra je
    /// het einde nadert. Zonder begrenzing komt de hele bewaarperiode in één fetch van
    /// schijf — de meting bij #106 liet zien dat dat de main thread seconden laat wachten
    /// op I/O. Vijftig is ruim een schermvulling, zodat je de grens zelden voelt.
    static let articlePageSize = 50

    /// Hoeveel artikelen de lijst hooguit laadt. `List` houdt per update een administratie
    /// over al zijn rijen bij, en die groeit mee met het aantal geladen rijen: de meting bij
    /// #165 liet per cel ruim 10× zoveel werk zien bij 300 rijen als bij 50. Tot 300 bleef dat
    /// klein; daarboven is niet gemeten. Oudere artikelen blijven bereikbaar via de map- en
    /// feedweergaven, die niet pagineren.
    static let defaultArticleLoadLimit = 300

    /// De keuzes in Instellingen. Veelvouden van `articlePageSize`, zodat het bijladen
    /// precies op het maximum uitkomt.
    static let articleLoadLimitOptions = [100, 200, 300, 500]

    /// Hoeveel een publicatiedatum vóór mag lopen op de klok voordat hij ongeloofwaardig is.
    /// Een uitgever met een afwijkende klok of een tijdzone die net verkeerd wordt opgegeven
    /// scheelt hooguit uren; een datum die verder in de toekomst ligt komt uit een verkeerd
    /// gelezen veld, niet uit de werkelijkheid.
    static let maxFutureDateSkew: TimeInterval = 24 * 3600

    // MARK: - Retention

    /// Standaard aantal dagen dat artikelen bewaard blijven (als feed geen eigen instelling heeft)
    static let defaultRetentionDays = 30

    /// Standaardtermijn van Lees later in dagen (#224).
    static let defaultReadLaterDays = 14

    // MARK: - Podcasts (#233)

    enum Podcast {
        /// Hoeveel van de nieuwste, nog niet uitgeluisterde afleveringen per feed automatisch
        /// klaarstaan.
        static let autoDownloadCount = 3

        /// Hoelang een download na het uitluisteren blijft staan. Een dag geeft ruimte om
        /// iets terug te luisteren, zonder dat de opslag vol raakt.
        static let keepAfterFinished: TimeInterval = 24 * 3600

        /// Sprongen voor terug/vooruit, gelijk aan Apple Podcasts.
        static let skipBackward: TimeInterval = 15
        static let skipForward: TimeInterval = 30

        /// Hoe vaak de luisterpositie tijdens het afspelen wordt bewaard.
        static let positionSaveInterval: TimeInterval = 10

        /// Een positie binnen deze marge van het einde telt als uitgeluisterd; een positie
        /// daarvóór als nog niet begonnen.
        static let finishedMargin: TimeInterval = 20
        static let minimumResumePosition: TimeInterval = 5

        static let playbackRates: [Float] = [0.8, 1.0, 1.2, 1.5, 1.8, 2.0]

        /// Identifier van de achtergrond-`URLSession`. Moet stabiel blijven: iOS koppelt
        /// lopende downloads na een herstart van de app hieraan terug.
        static let backgroundSessionIdentifier = "com.peterbijkerk.rssreader.podcast-downloads"

        /// Hoogte van de mini-speler boven de tabbalk.
        static let miniPlayerHeight: CGFloat = 64
    }

    // MARK: - API & Network

    /// Timeout voor artikel-extractie (in seconden)
    static let articleExtractionTimeout: TimeInterval = 30

    /// Timeout voor netwerk-requests (in seconden)
    static let networkTimeout: TimeInterval = 30

    /// Maximum aantal artikelen per Claude summary request
    static let maxArticlesPerSummary = 10

    /// Maximum aantal tokens voor Claude responses
    static let claudeMaxTokens = 600

    // MARK: - UI

    /// Standaard fontsize voor artikel-weergave
    static let defaultArticleFontSize = 17

    /// Standaard lettertypefamilie voor artikel-weergave
    static let defaultArticleFontFamily = "charter"

    /// Standaard lettertypefamilie voor de feedlijst (#194) — los van articleFontFamily,
    /// zodat lijst en leesscherm onafhankelijk van elkaar instelbaar zijn.
    static let defaultFeedListFontFamily = "system"

    /// Standaard schaalfactor voor de Feeds-lijst (tekst + iconen)
    static let defaultFeedListScale: Double = 1.0

    /// Standaard tekstgrootte voor bronanalyse (bias-balk, betrouwbaarheid, fact-check)
    static let defaultAnalysisTextSize = 12

    /// Maximale breedte van een bron-chip in de samenvatting (begrenst lange titels)
    static let summarySourceChipMaxWidth: CGFloat = 220

    /// Aantal beweringen dat een Vandaag-kaart standaard toont vóór "Toon meer"
    static let summaryCardCollapsedStatementCount = 3

    // MARK: - Clustering

    /// Minimum aantal trefwoord-treffers (op woordgrens) voordat een artikel aan
    /// zijn best scorende onderwerp wordt toegewezen. Onder deze drempel volgt
    /// geen toewijzing. Standaard 1: dankzij de woordgrens-matching valt de ruis
    /// van deelstring-treffers (bijv. "ai" in "email") al weg, dus is één echte
    /// hele-woord-treffer een betekenisvol signaal en behoudt recall. Verhoog naar
    /// 2 om toevalsruis strenger te weren ten koste van dekking.
    static let minimumClusterScore = 1

    /// Om de hoeveel artikelen de clustering-lus op annulering controleert. De check
    /// is goedkoop maar niet gratis; per artikel controleren levert bij duizenden
    /// artikelen onnodige overhead, terwijl deze stap ruim binnen één frame blijft.
    static let clusteringCancellationCheckInterval = 64

    // MARK: - UserDefaults Keys

    enum UserDefaultsKeys {
        static let retentionDays = "defaultRetentionDays"
        /// Termijn van Lees later in dagen; 0 = nooit verlopen (#224).
        static let readLaterDays = "readLaterDays"
        /// Lijstweergave "Beeld eerst" of "Compact" (`ArticleListStyle`, #225).
        static let articleListStyle = "articleListStyle"
        /// Afbeeldingen laden: altijd of alleen via wifi (`ImageLoadPolicy`, #225).
        static let imageLoadPolicy = "imageLoadPolicy"
        /// Leesmarkeringen per lijst (#225): getoond en "deze sessie gezien".
        static let readingMarkersCommitted = "readingMarkersCommitted"
        static let readingMarkersPending = "readingMarkersPending"
        static let claudeAPIKey = "claudeAPIKey"  // legacy – gebruik Keychain
        static let articleFontSize = "articleFontSize"
        static let articleFontFamily = "articleFontFamily"
        static let feedListFontFamily = "feedListFontFamily"
        static let hideReadArticles = "hideReadArticles"
        static let feedCountMode = "feedCountMode"
        static let previewLineCount = "previewLineCount"
        static let showArticleThumbnails = "showArticleThumbnails"
        static let summaryLanguage = "summaryLanguage"
        /// Of de standaardonderwerpen al eenmalig als `Topic` zijn aangemaakt (#243).
        static let defaultTopicsSeeded = "defaultTopicsSeeded"
        static let feedListScale = "feedListScale"
        static let summaryLength = "summaryLength"
        static let showBiasIndicators = "showBiasIndicators"
        static let analysisTextSize = "analysisTextSize"
        /// UUID-string van de actieve mapfilter op de artikelstroom; leeg = alle mappen.
        static let articlesFolderFilter = "articlesFolderFilter"
        /// Maximum aantal artikelen dat de artikelenlijst laadt (#180).
        static let articleLoadLimit = "articleLoadLimit"
        /// Gekozen `AppTheme` (rawValue): bepaalt app-icoon en accentkleur.
        static let appTheme = "appTheme"
        /// Podcasts ook via mobiele data downloaden (#233); standaard alleen via wifi.
        static let podcastAllowsCellular = "podcastAllowsCellular"
        /// Gekozen afspeelsnelheid voor podcasts (#233).
        static let podcastPlaybackRate = "podcastPlaybackRate"
        /// Gekozen schil (`InterfaceMode`, rawValue): Klassiek of Leesregister.
        static let interfaceMode = "interfaceMode"
    }

    // MARK: - Tabs

    /// Stabiele tab-ID's per bestemming, gelijk in beide schillen. Alleen volgorde, label en
    /// starttab verschillen; selectie, terugtikken en navigatiestacks hangen aan deze ID's.
    enum TabID {
        static let vandaag = 0
        /// Artikelen in Klassiek, Feeds in Leesregister.
        static let artikelen = 1
        static let later = 2
    }

    /// Zonder keuze blijft de bestaande schil actief; Leesregister is opt-in.
    static let defaultInterfaceMode = InterfaceMode.klassiek.rawValue

    // MARK: - Summary length

    enum SummaryLength: String, CaseIterable {
        case kort = "kort"
        case normaal = "normaal"
        case uitgebreid = "uitgebreid"

        var label: String {
            switch self {
            case .kort: return "Kort (2–3 zinnen)"
            case .normaal: return "Normaal (4–6 zinnen)"
            case .uitgebreid: return "Uitgebreid (8–10 zinnen)"
            }
        }

        var sentenceInstruction: (nl: String, en: String) {
            switch self {
            case .kort:
                return (
                    "Schrijf een samenvatting van 2 tot 3 zinnen in het Nederlands die de kern beschrijft. Wees feitelijk en objectief.",
                    "Write a summary of 2 to 3 sentences in English describing the core theme. Be factual and objective."
                )
            case .normaal:
                return (
                    "Schrijf een samenvatting van 4 tot 6 zinnen in het Nederlands die de belangrijkste thema's en ontwikkelingen beschrijft. Wees feitelijk en objectief.",
                    "Write a summary of 4 to 6 sentences in English describing the main themes and developments. Be factual and objective."
                )
            case .uitgebreid:
                return (
                    "Schrijf een samenvatting van 8 tot 10 zinnen in het Nederlands die de belangrijkste thema's, ontwikkelingen en achtergronden uitgebreid beschrijft. Wees feitelijk en objectief.",
                    "Write a summary of 8 to 10 sentences in English describing the main themes, developments and context in detail. Be factual and objective."
                )
            }
        }

        var maxTokens: Int {
            switch self {
            case .kort: return 300
            case .normaal: return 600
            case .uitgebreid: return 1000
            }
        }

        var localSnippetCount: Int {
            switch self {
            case .kort: return 2
            case .normaal: return 5
            case .uitgebreid: return 8
            }
        }
    }

    static let defaultSummaryLength = SummaryLength.normaal.rawValue

    // MARK: - Keychain Keys

    /// Aantal dagen dat een fact-check resultaat geldig blijft vóór hercontrole
    static let factCheckCacheDays: Double = 7

    enum KeychainKeys {
        static let claudeAPIKey = "claudeAPIKey"
        static let googleFactCheckAPIKey = "googleFactCheckAPIKey"
        static func mastodonToken(instanceURL: String, accountID: String) -> String {
            "mastodon.token.\(instanceURL).\(accountID)"
        }
    }

    // MARK: - App Group

    /// Identifier van de App Group die de hoofdapp en FableFluxShareExtension delen (#201),
    /// zodat ze dezelfde SwiftData-store kunnen lezen/schrijven. Moet overeenkomen met de
    /// group in `FableFlux.entitlements` en `FableFluxShareExtension.entitlements`.
    enum AppGroup {
        static let identifier = "group.com.peterbijkerk.rssreader"
    }

    // MARK: - Logging

    enum LogSubsystem {
        static let main = "com.peterbijkerk.fableflux"

        enum Category {
            static let networking = "networking"
            static let clustering = "clustering"
            static let mastodon = "mastodon"
            static let feed = "feed"
            static let extraction = "extraction"
            static let persistence = "persistence"
            static let audio = "audio"
        }
    }
}

// MARK: - Weergavevoorkeur

/// Lokale keuze tussen de bestaande schil en het Leesregister (invoeringsplan, stap 2).
/// Bepaalt alleen presentatievolgorde, labels en starttab van de tabbalk; de tab-ID's
/// (`AppConfiguration.TabID`) en alle onderliggende schermen blijven gelijk.
enum InterfaceMode: String, CaseIterable, Identifiable {
    case klassiek
    case leesregister

    /// Een ontbrekende of onbekende waarde valt terug op Klassiek.
    init(storedValue: String?) {
        self = storedValue.flatMap(InterfaceMode.init(rawValue:)) ?? .klassiek
    }

    var id: String { rawValue }

    var label: String {
        switch self {
        case .klassiek: return "Klassiek"
        case .leesregister: return "Leesregister"
        }
    }

    /// Tab-ID's in de volgorde waarin de tabbalk ze toont.
    var tabOrder: [Int] {
        typealias Tab = AppConfiguration.TabID
        switch self {
        case .klassiek: return [Tab.vandaag, Tab.artikelen, Tab.later]
        case .leesregister: return [Tab.artikelen, Tab.later, Tab.vandaag]
        }
    }

    /// Tab waarop de app start: Vandaag in Klassiek, Feeds in Leesregister.
    var initialTab: Int {
        switch self {
        case .klassiek: return AppConfiguration.TabID.vandaag
        case .leesregister: return AppConfiguration.TabID.artikelen
        }
    }

    func title(forTab id: Int) -> String {
        switch id {
        case AppConfiguration.TabID.vandaag: return "Vandaag"
        case AppConfiguration.TabID.artikelen: return self == .leesregister ? "Feeds" : "Artikelen"
        default: return "Later"
        }
    }

    /// De tab na een wissel of herstel: een bestaande tab blijft staan, een onbekende ID
    /// valt terug op de starttab van deze schil.
    func resolvedTab(_ id: Int) -> Int { tabOrder.contains(id) ? id : initialTab }
}
