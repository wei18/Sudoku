// `ASCRegister store-versions` — READ-ONLY. Lists every appStoreVersion of one
// app that reached the App Store, with the build number it shipped, so
// `mise run release:tag` can turn each one into a `release/*` git tag (#1061).
//
// Output contract (stdout, one line per version, nothing else on stdout). This
// is the one definition of the row format; `mise-tasks/release/tag` reads it:
//   <ios|macos>\t<versionString or ->\t<state>\t<build number or ->\t<appStoreVersion id>
// An empty field is written as "-": bash `read` with IFS=$'\t' merges
// consecutive tabs, so an empty field would shift the columns after it.
// No line at all means nothing has reached the store. That is a correct answer,
// not an error: the command still exits 0.

import Foundation

internal enum StoreVersions {

    internal struct Row: Sendable, Equatable {
        internal let platform: String       // MetadataPlatform raw value, the tf/* tag spelling
        internal let versionString: String
        internal let state: String
        internal let buildNumber: String?   // CFBundleVersion; nil when ASC returned no build
        internal let versionId: String

        internal var tsvLine: String {
            [platform, versionString.isEmpty ? "-" : versionString, state, buildNumber ?? "-", versionId]
                .joined(separator: "\t")
        }
    }

    /// Rows for every version in `MetadataRemoteState.onStoreStates` whose
    /// platform `filter` selects. A platform with no `MetadataPlatform` case
    /// (for example TV_OS) is dropped: no tf/* tag can exist for it.
    internal static func rows(from response: APICollectionWithIncluded, filter: MetadataPlatform) -> [Row] {
        let buildNumbers = Dictionary(
            response.included.filter { $0.type == "builds" }.map { ($0.id, $0.attributes["version"]) },
            uniquingKeysWith: { first, _ in first }
        )
        return response.data.compactMap { version in
            let token = version.ascPlatformToken
            let state = version.appStoreVersionState
            guard filter.matches(platformToken: token),
                  MetadataRemoteState.onStoreStates.contains(state),
                  let platform = MetadataPlatform.allCases.first(where: { $0 != .all && $0.ascTokens.contains(token) })
            else { return nil }
            let buildId = response.relationships[version.id]?["build"]?.first
            return Row(
                platform: platform.rawValue,
                versionString: version.attributes["versionString"] ?? "",
                state: state,
                buildNumber: buildId.flatMap { buildNumbers[$0] ?? nil },
                versionId: version.id
            )
        }
    }
}

extension APIResource {

    /// An appStoreVersion's ASC platform token. A version with no `platform`
    /// attribute is the legacy single-platform shape, which is iOS.
    internal var ascPlatformToken: String {
        attributes["platform"] ?? "IOS"
    }

    /// An appStoreVersion's state: the modern `appVersionState` when ASC
    /// returns it, else the legacy `appStoreState`.
    internal var appStoreVersionState: String {
        attributes["appVersionState"] ?? attributes["appStoreState"] ?? ""
    }
}

extension ASCClient {

    /// GET every appStoreVersion of the app with its attached build side-loaded.
    /// `build` must be listed in `fields[appStoreVersions]` or ASC omits the
    /// relationship pointer that ties a version to its included build.
    /// One page of 200 (the API maximum) with no pagination: each app has one
    /// version per release per platform, so 200 is years away.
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

    internal static func runStoreVersions(args: [String]) async throws {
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
        for row in StoreVersions.rows(from: response, filter: platform) {
            print(row.tsvLine)
        }
    }
}
