import SwiftUI

enum MainSection: String, CaseIterable, Identifiable {
    case explore = "Explore", map = "Map", community = "Community", saved = "Saved", profile = "Profile"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .explore: "safari"
        case .map: "map"
        case .community: "bubble.left.and.bubble.right"
        case .saved: "bookmark"
        case .profile: "person.crop.circle"
        }
    }
}

struct RootTabView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var environment: AppEnvironment
    @State private var showingContribute = false
    @State private var columns: NavigationSplitViewVisibility = .all

    var body: some View {
        Group {
            if sizeClass == .regular {
                NavigationSplitView(columnVisibility: $columns) {
                    List(MainSection.allCases, selection: $router.section) { section in
                        Label(section.rawValue, systemImage: section.symbol)
                            .tag(section)
                    }
                    .navigationTitle("Third Spaces")
                    .accessibilityIdentifier("main-sidebar")
                } detail: {
                    sectionView(router.section ?? .explore)
                }
                .navigationSplitViewStyle(.balanced)
            } else {
                TabView(selection: $router.section) {
                    ForEach(MainSection.allCases) { section in
                        sectionView(section)
                            .tabItem { Label(section.rawValue, systemImage: section.symbol) }
                            .tag(Optional(section))
                    }
                }
                .toolbarBackground(FieldGuide.Palette.surface, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
            }
        }
        .tint(FieldGuide.Palette.action)
        .foregroundStyle(FieldGuide.Palette.primary)
        .sheet(isPresented: $showingContribute) { ContributeMenu() }
        .alert("Local storage problem", isPresented: Binding(get: { environment.persistenceError != nil }, set: { if !$0 { environment.persistenceError = nil } })) {
            Button("OK") { environment.persistenceError = nil }
        } message: { Text(environment.persistenceError ?? "") }
    }

    @ViewBuilder private func sectionView(_ section: MainSection) -> some View {
        // A fixed strip, not a safe-area inset: an inset here re-entered layout during navigation
        // transitions and hung the main thread (CommunityJourneyTests, 2026-11-10).
        VStack(spacing: 0) {
            switch section {
            case .explore: ExploreView()
            case .map: PlacesMapView()
            case .community: CommunityFeedView()
            case .saved: SavedPlacesView()
            case .profile: ProfileView()
            }
            HStack {
                Spacer(minLength: 0)
                Button { showingContribute = true } label: {
                    Label("Add or contribute", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FieldGuide.Palette.onAction)
                        .padding(.horizontal, FieldGuide.Spacing.base)
                        .frame(minHeight: 48)
                        .background(FieldGuide.Palette.action, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                // Persistent chrome, like the tab bar: capped so it can't cover the content at the
                // largest accessibility sizes. The same label is announced in full by VoiceOver.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
            .padding(.horizontal, FieldGuide.Spacing.base)
            .padding(.vertical, FieldGuide.Spacing.xs)
            .background(FieldGuide.Palette.canvas)
        }
    }
}
