//
//  AppSchema.swift
//  littlebrain
//

import Foundation
import SwiftData

/// Versioned from the start so later field changes migrate instead of
/// wiping the store (15J.1).
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [Note.self, Card.self, ReviewLog.self, AgentTrace.self]
    }
}

/// One version, deliberately.
///
/// A second `VersionedSchema` listing the same model types fails at launch
/// with "Duplicate version checksums detected" — versions are distinguished by
/// their models, so a real second version means duplicating every `@Model`
/// definition. That is the right cost for a change that renames or removes a
/// field, and far too much for one that only adds.
///
/// Additive changes migrate on their own, provided each new property has a
/// default in its declaration. `Note.modelText` and `Note.modelLanguage` (17.1)
/// were added this way. Adding a stage here is for the first change that
/// cannot be additive.
enum AppMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

enum AppSchema {
    /// The user's own iCloud, so notes outlive the app being deleted (15J.5).
    ///
    /// Named after the bundle ID for the same reason the App Group is: a
    /// CloudKit container can never be renamed or deleted once it exists.
    nonisolated static let cloudKitContainer = "iCloud.com.fitrimaharani.meboost"

    /// The store lives in the App Group so extensions can read it later.
    /// Only the main app ever opens this container (15D.1).
    ///
    /// Explicitly `nonisolated`: under `SWIFT_DEFAULT_ACTOR_ISOLATION =
    /// MainActor` this would be main-actor bound, and `AppContainer.shared`
    /// has to be reachable from an App Intent, which is not. Opening a store
    /// is not main-actor work and `ModelContainer` is `Sendable`, so this is
    /// the isolation stated correctly rather than relaxed.
    ///
    /// Signed out of iCloud, this is still an ordinary local store. It
    /// uploads what it holds once an account appears.
    nonisolated static func makeContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration = ModelConfiguration(
            schema: schema,
            groupContainer: .identifier(AppGroup.identifier),
            cloudKitDatabase: .private(cloudKitContainer)
        )
        return try ModelContainer(
            for: schema,
            migrationPlan: AppMigrationPlan.self,
            configurations: configuration
        )
    }
}
