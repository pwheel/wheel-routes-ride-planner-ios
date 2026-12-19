import Foundation
import Observation

@Observable
@MainActor
final class SavedRoutesViewModel {
    /// Newest `savedAt` first.
    var routes: [SavedRoute] = []

    private let store: RouteStore

    init(store: RouteStore = RouteStore()) {
        self.store = store
    }

    /// The favourites shown on the home screen.
    var homeRoutes: [SavedRoute] { Array(routes.prefix(3)) }

    func load() {
        routes = ((try? store.loadAll()) ?? []).sorted { $0.savedAt > $1.savedAt }
    }

    @discardableResult
    func save(journey: Journey, name: String, startName: String?, endName: String?) -> SavedRoute {
        let route = journey.asSavedRoute(name: name, startName: startName, endName: endName)
        try? store.save(route)
        load()
        return route
    }

    func favourite(matching journey: Journey) -> SavedRoute? {
        routes.first { $0.journeyID == journey.number && $0.plan == journey.plan }
    }

    func rename(_ route: SavedRoute, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var updated = route
        updated.name = trimmed
        try? store.save(updated)
        load()
    }

    func delete(_ route: SavedRoute) {
        try? store.delete(id: route.id)
        load()
    }

    func delete(at offsets: IndexSet) {
        offsets.map { routes[$0].id }.forEach { try? store.delete(id: $0) }
        load()
    }

    static func defaultName(startName: String?, endName: String) -> String {
        TripNaming.title(startName: startName, endName: endName)
    }
}
