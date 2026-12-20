import SwiftUI

/// The app shell: one navigation stack rooted at the home screen. Everything else (search,
/// Places, recent and favourite trips, Settings, Itinerary) is pushed from `MapView`.
struct RootView: View {
    @Environment(\.apiClient) private var apiClient
    @Environment(\.locationService) private var locationService
    @Environment(\.locationSearchProvider) private var locationSearchProvider

    var body: some View {
        NavigationStack {
            MapView(apiClient: apiClient, locationService: locationService, locationSearchProvider: locationSearchProvider)
        }
    }
}
