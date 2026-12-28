import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct TopicsManagementView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Topic.name) private var topics: [Topic]

    /// Op de naam die de gebruiker ziet, zoals op Vandaag (#243); `topic.name` is voor een
    /// standaardonderwerp de Engelse sleutel en zou anders een andere volgorde geven.
    private var sortedTopics: [Topic] {
        topics.sorted {
            TopicRowView.displayName(of: $0).localizedCaseInsensitiveCompare(TopicRowView.displayName(of: $1))
                == .orderedAscending
        }
    }

    @State private var showAddTopic = false
    @State private var topicToEdit: Topic?
    @State private var opslagFout: OpslagFoutmelding?
    @State private var showImportPicker = false
    @State private var importMelding: String?

    var body: some View {
        Group {
            if topics.isEmpty {
                emptyState
            } else {
                topicList
            }
        }
        .navigationTitle("Onderwerpen")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Onderwerp toevoegen", systemImage: "plus") {
                    showAddTopic = true
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ShareLink(
                        item: TopicExportDocument(data: TopicIO.export(topics)),
                        preview: SharePreview("fableflux-onderwerpen.json")
                    ) {
                        Label("Onderwerpen exporteren", systemImage: "square.and.arrow.up")
                    }
                    Button("Onderwerpen importeren", systemImage: "square.and.arrow.down") {
                        showImportPicker = true
                    }
                    Divider()
                    Button("Standaardonderwerpen herstellen", systemImage: "arrow.counterclockwise") {
                        restoreDefaultTopics()
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showAddTopic) {
            TopicEditView(topic: nil)
        }
        .sheet(item: $topicToEdit) { topic in
            TopicEditView(topic: topic)
        }
        .fileImporter(
            isPresented: $showImportPicker,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
        .alert(
            "Onderwerpen",
            isPresented: Binding(get: { importMelding != nil }, set: { if !$0 { importMelding = nil } })
        ) {
            Button("Oké", role: .cancel) {}
        } message: {
            Text(importMelding ?? "")
        }
        .opslagFoutmelding($opslagFout)
    }

    /// Zet ontbrekende standaardonderwerpen terug en vult ontbrekende standaardtrefwoorden
    /// aan; eigen onderwerpen, namen en favorieten blijven staan (#243).
    private func restoreDefaultTopics() {
        guard let added = try? TopicClusteringService.installDefaultTopics(context: modelContext) else {
            importMelding = "De standaardonderwerpen konden niet worden hersteld."
            return
        }
        guard modelContext.saveOrReport("de standaardonderwerpen te herstellen", melding: &opslagFout) else { return }
        importMelding =
            added == 0
            ? "Alle standaardonderwerpen stonden er al; ontbrekende trefwoorden zijn aangevuld."
            : "\(added) standaardonderwerp\(added == 1 ? "" : "en") hersteld."
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        guard let url = try? result.get().first else { return }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else {
            importMelding = "Het bestand kon niet worden gelezen."
            return
        }
        let added = TopicIO.importTopics(from: data, existing: topics, context: modelContext)
        guard modelContext.saveOrReport("de onderwerpen te importeren", melding: &opslagFout) else { return }
        importMelding =
            added == 0
            ? "Geen nieuwe onderwerpen gevonden — mogelijk stonden ze al in de lijst."
            : "\(added) onderwerp\(added == 1 ? "" : "en") geïmporteerd."
    }

    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "tag")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)
            Text("Nog geen onderwerpen")
                .font(.title2.bold())
            Text(
                "Vandaag maakt alleen samenvattingen voor de onderwerpen in deze lijst. Voeg een onderwerp toe of zet de standaardonderwerpen terug."
            )
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
            .padding(.horizontal)
            Button("Onderwerp toevoegen") { showAddTopic = true }
                .buttonStyle(.borderedProminent)
            Button("Standaardonderwerpen herstellen") { restoreDefaultTopics() }
        }
        .padding()
    }

    private var topicList: some View {
        List {
            ForEach(sortedTopics) { topic in
                TopicRowView(topic: topic)
                    .contentShape(Rectangle())
                    .onTapGesture { topicToEdit = topic }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            modelContext.delete(topic)
                            modelContext.saveOrReport("het onderwerp te verwijderen", melding: &opslagFout)
                        } label: {
                            Label("Verwijderen", systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            topic.isLiked.toggle()
                            modelContext.saveOrReport("het onderwerp te wijzigen", melding: &opslagFout)
                        } label: {
                            Label(
                                topic.isLiked ? "Favoriet verwijderen" : "Favoriet maken",
                                systemImage: topic.isLiked ? "heart.slash" : "heart.fill")
                        }
                        .tint(topic.isLiked ? .gray : .pink)
                    }
            }
        }
    }
}

struct TopicRowView: View {
    let topic: Topic

    /// Dezelfde naam als op Vandaag: een standaardonderwerp in de samenvattingstaal (#243).
    static func displayName(of topic: Topic) -> String {
        TopicCluster.displayName(for: topic.name, language: TopicCluster.currentSummaryLanguage)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(Self.displayName(of: topic))
                    .font(.headline)
                if topic.isLiked {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.pink)
                        .font(.caption)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            if !topic.keywords.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(topic.keywords.prefix(8), id: \.self) { kw in
                            Text(kw)
                                .font(.caption2)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(.blue.opacity(0.15), in: Capsule())
                                .foregroundStyle(.blue)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}
