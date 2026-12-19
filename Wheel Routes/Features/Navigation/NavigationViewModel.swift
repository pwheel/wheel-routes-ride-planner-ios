//
//  NavigationViewModel.swift
//  Wheel Routes
//

import AVFoundation
import Combine
import CoreLocation
import FerrostarCore
import FerrostarCoreFFI
import Foundation
import Observation
import UIKit

/// Drives one turn-by-turn session over a `FerrostarCore`: starts it from an
/// already-planned `Journey`, reports when the rider is off route, re-plans only when the
/// rider asks (`replan()`), mirrors the mute state, and keeps the screen awake while active.
///
/// Re-planning is manual on purpose: CycleStreets' API policy normally needs a paid key for
/// apps that re-plan automatically during a route, so Ferrostar is never allowed to. One instance per session. `MapView` creates it when the
/// rider taps Start.
@Observable
@MainActor
final class NavigationViewModel {
    static let rerouteFailedMessage = "Couldn't recalculate route"
    static let unnavigableRouteMessage = "This route can't be navigated."

    /// Starting values from the design spec, to be tuned during on-device testing.
    /// Fixes less accurate than this are ignored for deviation checks.
    static let deviationMinimumHorizontalAccuracy: UInt16 = 25
    /// How far (in metres) from the route line counts as off-route.
    static let maxAcceptableDeviationMetres: Double = 25

    private(set) var navigationState: NavigationState?
    private(set) var isMuted: Bool
    private(set) var rerouteErrorMessage: String?
    private(set) var startErrorMessage: String?
    /// True from a Re-plan tap until its request finishes.
    private(set) var isReplanning = false
    /// Latched the first time the trip completes, which also ends the session (see
    /// `handle(_:)`). Ending it clears `navigationState`, so this can't be derived from that.
    private(set) var hasArrived = false

    @ObservationIgnored private let core: FerrostarCore
    @ObservationIgnored private let journey: Journey
    @ObservationIgnored private let useMetric: Bool
    @ObservationIgnored private let locationProvider: LocationProviding
    @ObservationIgnored private let setIdleTimerDisabled: @MainActor (Bool) -> Void
    /// Held strongly here because `FerrostarCore.delegate` is weak.
    @ObservationIgnored private let coreDelegate = CoreDelegateProxy()
    @ObservationIgnored private var cancellables: Set<AnyCancellable> = []
    @ObservationIgnored private var isActive = false
    @ObservationIgnored private var replanTask: Task<Void, Never>?

    init(
        journey: Journey,
        apiClient: any APIClientProtocol,
        useMetric: Bool,
        isInitiallyMuted: Bool,
        locationProvider: LocationProviding,
        setIdleTimerDisabled: @escaping @MainActor (Bool) -> Void = { UIApplication.shared.isIdleTimerDisabled = $0 },
        speechSynthesizer: any SpeechSynthesizer = AVSpeechSynthesizer()
    ) {
        let rerouteProvider = WheelRoutesRerouteProvider(apiClient: apiClient, plan: journey.plan, useMetric: useMetric)
        self.journey = journey
        self.useMetric = useMetric
        self.locationProvider = locationProvider
        self.setIdleTimerDisabled = setIdleTimerDisabled
        self.isMuted = isInitiallyMuted
        self.core = FerrostarCore(
            customRouteProvider: rerouteProvider,
            locationProvider: locationProvider,
            navigationControllerConfig: Self.navigationControllerConfig,
            spokenInstructionObserver: SpokenInstructionObserver(synthesizer: speechSynthesizer, isMuted: isInitiallyMuted)
        )

        core.delegate = coreDelegate
        core.$state
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in self?.handle(state) }
            .store(in: &cancellables)
        core.spokenInstructionObserver.$isMuted
            .receive(on: DispatchQueue.main)
            .sink { [weak self] muted in self?.isMuted = muted }
            .store(in: &cancellables)
    }

    /// Converts the journey and starts the Ferrostar session. Safe to call more than once;
    /// only the first call of an active session does anything.
    func start() {
        guard !isActive else { return }
        do {
            let route = try JourneyRouteAdapter.route(from: journey, useMetric: useMetric)
            if let simulated = locationProvider as? SimulatedLocationProvider {
                try simulated.setSimulatedRoute(route)
            }
            try core.startNavigation(route: route)
            isActive = true
            setIdleTimerDisabled(true)
        } catch {
            startErrorMessage = Self.unnavigableRouteMessage
        }
    }

    /// Ends the session and lets the screen sleep again. Safe to call more than once.
    func stop() {
        guard isActive else { return }
        isActive = false
        replanTask?.cancel()
        core.stopNavigation()
        setIdleTimerDisabled(false)
    }

    func toggleMute() {
        core.spokenInstructionObserver.toggleMute()
    }

    /// Whether the rider's latest fix is too far from the route. Guidance stays on the
    /// original route meanwhile, so they can rejoin it.
    var isOffRoute: Bool {
        guard case .deviation = navigationState?.currentDeviation else { return false }
        return true
    }

    /// Sends one routing request from the rider's position to the remaining waypoints and,
    /// if it succeeds, follows the new route. Does nothing (returns `nil`) unless the session
    /// is active, the rider is off route and no re-plan is already in flight. A failure sets
    /// `rerouteErrorMessage` and is never retried automatically. The returned task lets
    /// callers await the outcome.
    @discardableResult
    func replan() -> Task<Void, Never>? {
        guard isActive, isOffRoute, !isReplanning,
              let waypoints = navigationState?.remainingWaypoints,
              let location = locationProvider.lastLocation
        else { return nil }
        isReplanning = true
        rerouteErrorMessage = nil
        let core = core
        let task = Task { [weak self] in
            let result: Result<[Route], Error>
            do {
                result = .success(try await core.getRoutes(initialLocation: location, waypoints: waypoints))
            } catch {
                result = .failure(error)
            }
            self?.finishReplan(with: result)
        }
        replanTask = task
        return task
    }

    nonisolated static func isComplete(_ tripState: TripState?) -> Bool {
        guard let tripState, case .complete = tripState else { return false }
        return true
    }

    /// Real GPS for rides. In DEBUG builds, the launch argument `-simulateNavigation` replays
    /// the route instead (`start()` loads it into the simulator), for checking navigation in
    /// the iOS Simulator without a GPX file.
    static func makeLocationProvider() -> LocationProviding {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-simulateNavigation") {
            return SimulatedLocationProvider()
        }
        #endif
        return CoreLocationProvider(activityType: .fitness, allowBackgroundLocationUpdates: false)
    }

    private func handle(_ state: NavigationState?) {
        navigationState = state
        // A failed re-plan's message is stale once the rider is back on the route.
        if state?.currentDeviation == .noDeviation {
            rerouteErrorMessage = nil
        }
        // Ferrostar's `.complete` doesn't stop GPS or speech, so end the session here rather
        // than waiting for Done, in case the rider pockets the phone at the destination.
        if !hasArrived, Self.isComplete(state?.tripState) {
            hasArrived = true
            stop()
        }
    }

    private func finishReplan(with result: Result<[Route], Error>) {
        isReplanning = false
        replanTask = nil
        // `stop()` during the request cancels it; a late result must not revive the session.
        guard isActive else { return }
        do {
            guard let route = try result.get().first else { throw WheelRoutesRerouteError.noDestination }
            try core.startNavigation(route: route)
        } catch {
            rerouteErrorMessage = Self.rerouteFailedMessage
        }
    }

    private static var navigationControllerConfig: SwiftNavigationControllerConfig {
        SwiftNavigationControllerConfig(
            waypointAdvance: .waypointWithinRange(50),
            stepAdvanceCondition: stepAdvanceDistanceEntryAndExit(
                distanceToEndOfStep: 20, distanceAfterEndOfStep: 5, minimumHorizontalAccuracy: 25
            ),
            arrivalStepAdvanceCondition: stepAdvanceDistanceToEndOfStep(distance: 15, minimumHorizontalAccuracy: 25),
            routeDeviationTracking: .staticThreshold(
                minimumHorizontalAccuracy: deviationMinimumHorizontalAccuracy,
                maxAcceptableDeviation: maxAcceptableDeviationMetres
            ),
            snappedLocationCourseFiltering: .snapToRoute
        )
    }
}

/// Tells Ferrostar never to re-plan by itself on deviation: re-planning is manual
/// (`NavigationViewModel.replan()`). Without a delegate, Ferrostar 0.57.0 would fetch and
/// accept a new route automatically.
private nonisolated final class CoreDelegateProxy: FerrostarCoreDelegate {
    func core(_: FerrostarCore, didStartWith _: Route) {}

    func core(
        _: FerrostarCore,
        correctiveActionForDeviation _: DeviationKind,
        remainingWaypoints _: [Waypoint]
    ) -> CorrectiveAction {
        .doNothing
    }

    func core(_: FerrostarCore, loadedAlternateRoutes _: [Route]) {}
}
