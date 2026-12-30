import SwiftUI

// MARK: - Tab-definitie

struct FloatingTab: Identifiable {
    let id: Int
    let icon: String
    let title: String
}

/// De tabs in de volgorde en met de labels van de gekozen schil. ID's en iconen zijn per
/// bestemming vast; alleen `InterfaceMode` bepaalt volgorde en titel.
func appTabs(for mode: InterfaceMode) -> [FloatingTab] {
    mode.tabOrder.map { id in
        let icon: String
        switch id {
        case AppConfiguration.TabID.vandaag: icon = "newspaper"
        case AppConfiguration.TabID.artikelen: icon = "list.bullet.rectangle"
        default: icon = "clock"
        }
        return FloatingTab(id: id, icon: icon, title: mode.title(forTab: id))
    }
}

// MARK: - Zwevende tab bar

/// Luchtige, zwevende tab bar conform de PDF ("Floating Tab Bar").
/// Geselecteerde tab krijgt een gevulde pill in de accentkleur + haptische feedback.
struct FloatingTabBar: View {
    @Binding var selection: Int
    /// Volgorde en labels van de gekozen schil (`appTabs(for:)`).
    var tabs: [FloatingTab] = appTabs(for: .klassiek)
    /// Wordt aangeroepen als je op de al geselecteerde tab tikt.
    var onReselect: (Int) -> Void = { _ in }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(tabs) { tab in
                tabButton(tab)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule().strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.12), radius: 12, x: 0, y: 4)
        .padding(.horizontal, 24)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func tabButton(_ tab: FloatingTab) -> some View {
        let isSelected = selection == tab.id
        Button {
            guard selection != tab.id else {
                onReselect(tab.id)
                return
            }
            let generator = UIImpactFeedbackGenerator(style: .soft)
            generator.impactOccurred()
            withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) {
                selection = tab.id
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.icon)
                    .symbolVariant(isSelected ? .fill : .none)
                    .font(.system(size: 18, weight: .semibold))
                Text(tab.title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.white : Theme.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    Capsule().fill(.tint)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Container-modifier

/// Verbergt de native tab bar en plaatst de zwevende bar als bottom safe-area inset,
/// zodat scroll-content netjes boven de bar eindigt.
/// De mini-speler van de podcast (#233) staat in dezelfde inset, direct boven de bar.
struct FloatingTabBarContainer: ViewModifier {
    @Binding var selection: Int
    var tabs: [FloatingTab]
    var onReselect: (Int) -> Void
    var onOpenNowPlaying: () -> Void

    /// Gemeten bovenrand (globaal) van mini-speler + tabbalk samen (#236).
    @State private var barTop: CGFloat? = nil

    func body(content: Content) -> some View {
        let playback = AudioPlaybackService.shared
        content
            .toolbar(.hidden, for: .tabBar)
            .environment(\.floatingBarTop, barTop)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    MiniPlayerView(onOpen: onOpenNowPlaying)
                    FloatingTabBar(selection: $selection, tabs: tabs, onReselect: onReselect)
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: playback.showsMiniPlayer)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .global).minY
                } action: { minY in
                    barTop = minY
                }
            }
    }
}

// MARK: - Bovenrand van de zwevende balk

private struct FloatingBarTopKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    /// Globale y-positie van de bovenrand van de zwevende tabbalk, inclusief een eventuele
    /// mini-speler erboven. Schermen met eigen knoppen onderin (de actiecapsule van het
    /// leesscherm) rekenen hiermee uit hoe ver ze moeten opschuiven. Een vaste marge klopt
    /// niet: of de home-indicator meetelt, hangt af van of het scherm de onderste safe area
    /// negeert (de artikelpager wel, het losse leesscherm niet) (#236).
    /// `nil` waar geen tabbalk over het scherm ligt, zoals in een sheet.
    var floatingBarTop: CGFloat? {
        get { self[FloatingBarTopKey.self] }
        set { self[FloatingBarTopKey.self] = newValue }
    }
}

extension View {
    func floatingTabBar(
        selection: Binding<Int>, tabs: [FloatingTab] = appTabs(for: .klassiek),
        onReselect: @escaping (Int) -> Void = { _ in },
        onOpenNowPlaying: @escaping () -> Void = {}
    ) -> some View {
        modifier(
            FloatingTabBarContainer(
                selection: selection, tabs: tabs, onReselect: onReselect, onOpenNowPlaying: onOpenNowPlaying))
    }
}
