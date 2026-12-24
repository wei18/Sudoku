// `ASCRegister released-versions` — READ-ONLY. Lists every appStoreVersion of
// one app that reached the App Store, with the build number it shipped, so
// `mise run release:tag` can turn each one into a `release/*` git tag (#1061).
//
// Output contract (stdout, one line per version, nothing else on stdout):
//   <ios|macos>\t<versionString>\t<state>\t<build number or ->\t<appStoreVersion id>
// No line at all means nothing has reached the store. That is a correct answer,
// not an error: the command still exits 0.

import Foundation

internal enum ReleasedVersions {

    internal struct Row: Sendable, Equatable {
        internal let platform: String       // "ios" / "macos", the tf/* tag spelling
        internal let versionString: String
        internal let state: String
        internal let buildNumber: String?   // CFBundleVersion; nil when ASC returned no build
        internal let versionId: String

        internal var tsvLine: String {
            [platform, versionString, state, buildNumber ?? "-", versionId].joined(separator: "\t")
        }
    }

    /// States of a version that is on sale, or was on sale before a newer
    /// version replaced it or it was pulled. A version waiting for release
    /// (`PENDING_*`, `PROCESSING_FOR_*`) has not reached the store yet.
    /// Both the legacy `appStoreState` and the modern `appVersionState`
    /// spellings are accepted (see `MetadataRemoteState.releasedAppStoreStates`).
    internal static let storeStates: Set<String> = [
        "READY_FOR_SALE",               // legacy appStoreState
        "READY_FOR_DISTRIBUTION",       // modern appVersionState
        "REPLACED_WITH_NEW_VERSION",    // both
        "REMOVED_FROM_SALE",            // legacy only
    ]

    internal static func rows(from response: APICollectionWithIncluded, filter: MetadataPlatform) -> [Row] {
        let buildNumbers = Dictionary(
            response.included.filter { $0.type == "builds" }.map { ($0.id, $0.attributes["version"]) },
            uniquingKeysWith: { first, _ in first }
        )
        return response.data.compactMap { version in
            let platformToken = version.attributes["platform"] ?? "IOS"
            let state = version.attributes["appVersionState"] ?? version.attributes["appStoreState"] ?? ""
            guard filter.matches(platformToken: platformToken), storeStates.contains(state) else { return nil }
            let buildId = response.relationships[version.id]?["build"]?.first
            return Row(
                platform: tagPlatform(platformToken),
                versionString: version.attributes["versionString"] ?? "",
                state: state,
                buildNumber: buildId.flatMap { buildNumbers[$0] ?? nil },
                versionId: version.id
            )
        }
    }

    /// ASC platform token → the platform spelling `tf:upload` uses in its tags.
    private static func tagPlatform(_ token: String) -> String {
        switch token {
        case "IOS":    return "ios"
        case "MAC_OS": return "macos"
        default:       return token.lowercased()
        }
    }
}

extension ASCClient {

    /// GET every appStoreVersion of the app with its attached build side-loaded.
    /// `build` must be listed in `fields[appStoreVersions]` or ASC omits the
    /// relationship pointer that ties a version to its included build.
    internal func listAppStoreVersionsWithBuild(appId: String) async throws -> APICollectionWithIncluded {
        let path = "/v1/apps/\(appId)/appStoreVersions"
            + "?include=build"
            + "&fields[appStoreVersions]=versionString,appStoreState,appVersionState,platform,build"
            + "&fields[builds]=version"
            + "&limit=200"
        return try await getCollectionWithIncluded(path: path)
    }
}

extension ASCRegisterCLI {

    internal static func runReleasedVersions(args: [String]) async throws {
        let opts = Options.parse(args)
        let keyPath = try opts.required("key")
        let keyId = try opts.required("key-id")
        let issuer = try opts.required("issuer")
        let appName = try opts.required("app")
        let metadataDir = opts["metadata-dir"] ?? "docs/app-store/metadata"

        guard let app = MetadataApp(rawValue: appName) else {
            throw CLIError.invalidValue(flag: "--app", value: appName, allowed: MetadataApp.allCases.map(\.rawValue))
        }
        let platform = try parsePlatform(opts)
        let config = try MetadataConfig.load(app: app, metadataDir: metadataDir)
        guard let appId = opts["app-id"] ?? config.appMeta.appleId else {
            throw CLIError.missingFlag("app-id (no apple_id in \(app.rawValue)'s app-meta.yaml)")
        }
        guard let pem = try? String(contentsOf: URL(fileURLWithPath: keyPath), encoding: .utf8) else {
            throw CLIError.cannotReadFile(keyPath)
        }
        // `.plan` makes any mutate() print-and-skip; this command only GETs.
        let client = ASCClient(auth: ASCClient.Auth(keyId: keyId, issuerId: issuer, keyPEM: pem), mode: .plan)
        let response = try await client.listAppStoreVersionsWithBuild(appId: appId)
        for row in ReleasedVersions.rows(from: response, filter: platform) {
            print(row.tsvLine)
        }
    }
}
