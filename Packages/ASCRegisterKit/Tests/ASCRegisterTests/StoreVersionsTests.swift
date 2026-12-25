// StoreVersionsTests — pure (no-network) coverage for the selection that
// `ASCRegister store-versions` feeds to `mise run release:tag` (#1061):
// which appStoreVersions count as "reached the App Store", and which build
// number each one shipped.

import Foundation
import Testing
@testable import ASCRegister

@Suite("StoreVersions")
internal struct StoreVersionsTests {

    /// One appStoreVersion resource plus its optional `build` pointer.
    private struct Version {
        let id: String
        let platform: String
        let version: String
        let state: String
        let buildId: String?
    }

    /// Decode a JSON:API body shaped like
    /// `GET /v1/apps/{id}/appStoreVersions?include=build`.
    private func response(
        _ versions: [Version], builds: [String: String]
    ) throws -> APICollectionWithIncluded {
        let data: [[String: Any]] = versions.map { version in
            let buildPointer: Any = version.buildId.map { ["type": "builds", "id": $0] } ?? NSNull()
            return [
                "id": version.id,
                "type": "appStoreVersions",
                "attributes": [
                    "platform": version.platform,
                    "versionString": version.version,
                    "appVersionState": version.state,
                ],
                "relationships": [
                    "build": ["data": buildPointer],
                ],
            ]
        }
        let included: [[String: Any]] = builds.map { id, number in
            ["id": id, "type": "builds", "attributes": ["version": number]]
        }
        let body = try JSONSerialization.data(withJSONObject: ["data": data, "included": included])
        return try APICollectionWithIncluded.decode(from: body, path: "/test", status: 200)
    }

    @Test("an app that never shipped yields no rows")
    internal func neverShipped() throws {
        let rows = StoreVersions.rows(
            from: try response([
                Version(id: "v1", platform: "IOS", version: "2.6.0", state: "DEVELOPER_REJECTED", buildId: "b1"),
                Version(id: "v2", platform: "MAC_OS", version: "2.6.0", state: "PREPARE_FOR_SUBMISSION", buildId: nil),
            ], builds: ["b1": "202609030317"]),
            filter: .all
        )
        #expect(rows.isEmpty)
    }

    @Test("live and replaced versions are kept with their build numbers")
    internal func liveAndReplaced() throws {
        let rows = StoreVersions.rows(
            from: try response([
                Version(id: "v3", platform: "IOS", version: "2.7.0", state: "READY_FOR_DISTRIBUTION", buildId: "b3"),
                Version(id: "v2", platform: "IOS", version: "2.6.0", state: "REPLACED_WITH_NEW_VERSION", buildId: "b2"),
                Version(id: "v4", platform: "IOS", version: "2.8.0", state: "PENDING_DEVELOPER_RELEASE", buildId: "b4"),
            ], builds: ["b2": "202612010000", "b3": "202612200000", "b4": "202612240000"]),
            filter: .all
        )
        #expect(rows == [
            StoreVersions.Row(
                platform: "ios", versionString: "2.7.0", state: "READY_FOR_DISTRIBUTION",
                buildNumber: "202612200000", versionId: "v3"
            ),
            StoreVersions.Row(
                platform: "ios", versionString: "2.6.0", state: "REPLACED_WITH_NEW_VERSION",
                buildNumber: "202612010000", versionId: "v2"
            ),
        ])
    }

    @Test("legacy appStoreState READY_FOR_SALE counts as live")
    internal func legacyState() throws {
        let body = try JSONSerialization.data(withJSONObject: ["data": [[
            "id": "v1", "type": "appStoreVersions",
            "attributes": ["platform": "MAC_OS", "versionString": "2.6.0", "appStoreState": "READY_FOR_SALE"],
        ]]])
        let rows = StoreVersions.rows(
            from: try APICollectionWithIncluded.decode(from: body, path: "/test", status: 200),
            filter: .all
        )
        #expect(rows.map(\.platform) == ["macos"])
        #expect(rows.first?.buildNumber == nil)
    }

    @Test("platform filter drops the other platform")
    internal func platformFilter() throws {
        let rows = StoreVersions.rows(
            from: try response([
                Version(id: "v1", platform: "IOS", version: "2.6.0", state: "READY_FOR_DISTRIBUTION", buildId: "b1"),
                Version(id: "v2", platform: "MAC_OS", version: "2.6.0", state: "READY_FOR_DISTRIBUTION", buildId: "b2"),
            ], builds: ["b1": "1", "b2": "2"]),
            filter: .macos
        )
        #expect(rows.map(\.versionId) == ["v2"])
    }

    @Test("a platform with no tf/* spelling (TV_OS) is dropped under --platform all")
    internal func unknownPlatformDropped() throws {
        let rows = StoreVersions.rows(
            from: try response([
                Version(id: "v1", platform: "TV_OS", version: "1.0", state: "READY_FOR_DISTRIBUTION", buildId: "b1"),
            ], builds: ["b1": "1"]),
            filter: .all
        )
        #expect(rows.isEmpty)
    }

    @Test("a row prints as one tab-separated line, '-' for a missing build or version")
    internal func tsvLine() {
        let row = StoreVersions.Row(
            platform: "macos", versionString: "2.6.0", state: "READY_FOR_SALE", buildNumber: nil, versionId: "v1"
        )
        #expect(row.tsvLine == "macos\t2.6.0\tREADY_FOR_SALE\t-\tv1")
        let noVersion = StoreVersions.Row(
            platform: "ios", versionString: "", state: "READY_FOR_SALE", buildNumber: "7", versionId: "v2"
        )
        #expect(noVersion.tsvLine == "ios\t-\tREADY_FOR_SALE\t7\tv2")
    }
}
