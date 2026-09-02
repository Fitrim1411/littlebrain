//
//  AppSchema.swift
//  meboost
//

import Foundation
import SwiftData

/// Versioned from the start so later field changes migrate instead of
/// wiping the store (15J.1).
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [Note.self, Card.self, ReviewLog.self]
    }
}

enum AppMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

enum AppSchema {
    static let appGroupID = "group.com.fitrimaharani.meboost"

    /// The store lives in the App Group so extensions can read it later.
    /// Only the main app ever opens this container (15D.1).
    static func makeContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration = ModelConfiguration(
            schema: schema,
            groupContainer: .identifier(appGroupID)
        )
        return try ModelContainer(
            for: schema,
            migrationPlan: AppMigrationPlan.self,
            configurations: configuration
        )
    }
}
