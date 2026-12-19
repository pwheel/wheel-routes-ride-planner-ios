//
//  SafetyNoticeTests.swift
//  Wheel RoutesTests
//

import Foundation
import Testing
@testable import Wheel_Routes

struct SafetyNoticeTests {
    private let defaults = UserDefaults(suiteName: "SafetyNoticeTests-\(UUID().uuidString)")!

    // Includes someone upgrading from a build without the notice: no stored value.
    @Test func newInstallIsNotAccepted() {
        #expect(SafetyNoticeAcceptance(defaults: defaults).isAccepted == false)
    }

    @Test func acceptPersistsAcrossInstances() {
        SafetyNoticeAcceptance(defaults: defaults).accept()
        #expect(SafetyNoticeAcceptance(defaults: defaults).isAccepted)
        #expect(defaults.bool(forKey: SafetyNoticeAcceptance.defaultsKey))
    }
}
