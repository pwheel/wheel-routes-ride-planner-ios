//
//  TripNamingTests.swift
//  Wheel RoutesTests
//

import Testing
@testable import Wheel_Routes

struct TripNamingTests {
    @Test func titleWithoutStartIsTo() {
        #expect(TripNaming.title(startName: nil, endName: "Mill Road Cafe") == "To Mill Road Cafe")
    }

    @Test func titleWithStartUsesArrow() {
        #expect(TripNaming.title(startName: "Station", endName: "Grantchester") == "Station → Grantchester")
    }
}
