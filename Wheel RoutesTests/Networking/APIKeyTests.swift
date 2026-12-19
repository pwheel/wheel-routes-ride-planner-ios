//
//  APIKeyTests.swift
//  Wheel RoutesTests
//

import Foundation
import Testing
@testable import Wheel_Routes

struct APIKeyTests {

    @Test func testAPIKeyLoadsFromBundle() throws {
        let key = try APIKey.load()
        #expect(!key.isEmpty)
    }

    @Test func loadsNamedFileAndTrimsIt() throws {
        let bundle = try makeReleaseLikeBundle(liveKey: "live-key\r\n")
        #expect(try APIKey.load(from: bundle) == "live-key")
    }

    @Test func missingLiveKeyDoesNotFallBackToDev() throws {
        let bundle = try makeReleaseLikeBundle(liveKey: nil)
        #expect(throws: APIKey.Error.fileNotFound) { try APIKey.load(from: bundle) }
    }

    @Test func blankLiveKeyDoesNotFallBackToDev() throws {
        let bundle = try makeReleaseLikeBundle(liveKey: " \n")
        #expect(throws: APIKey.Error.empty) { try APIKey.load(from: bundle) }
    }

    /// A bundle that names `APIKey_live`, as a Release build does, but also holds a dev key.
    private func makeReleaseLikeBundle(liveKey: String?) throws -> Bundle {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "APIKeyTests-\(UUID().uuidString).bundle")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let info = try PropertyListSerialization.data(
            fromPropertyList: ["APIKeyFileName": "APIKey_live"], format: .xml, options: 0)
        try info.write(to: directory.appending(path: "Info.plist"))
        try Data("dev-key".utf8).write(to: directory.appending(path: "APIKey_dev.txt"))
        if let liveKey {
            try Data(liveKey.utf8).write(to: directory.appending(path: "APIKey_live.txt"))
        }
        return try #require(Bundle(url: directory))
    }

}
