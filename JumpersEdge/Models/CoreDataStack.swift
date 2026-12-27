//
//  CoreDataStack.swift
//  JumpersEdge
//
//  Created by Logan Wentz on 3/9/26.
//

import CoreData
import os

class CoreDataStack {
    static let shared = CoreDataStack()

    let persistentContainer: NSPersistentContainer

    /// Loaded once and shared, because Core Data can't tell which entity a class
    /// belongs to when the same model is loaded twice (as tests would).
    private static let model: NSManagedObjectModel = {
        guard let url = Bundle(for: CoreDataStack.self).url(forResource: "JumpersEdge", withExtension: "momd"),
              let model = NSManagedObjectModel(contentsOf: url) else {
            fatalError("The Core Data model is missing from the app")
        }
        return model
    }()

    /// Pass a `storeURL` to use a store other than the app's own, for tests.
    init(storeURL: URL? = nil) {
        persistentContainer = NSPersistentContainer(name: "JumpersEdge", managedObjectModel: Self.model)
        if let storeURL {
            persistentContainer.persistentStoreDescriptions = [NSPersistentStoreDescription(url: storeURL)]
        }

        // Enable lightweight migration
        if let description = persistentContainer.persistentStoreDescriptions.first {
            description.setOption(true as NSNumber, forKey: NSMigratePersistentStoresAutomaticallyOption)
            description.setOption(true as NSNumber, forKey: NSInferMappingModelAutomaticallyOption)
        }

        persistentContainer.loadPersistentStores { _, error in
            if let error = error {
                fatalError("Core Data failed to load: \(error.localizedDescription)")
            }
        }
        persistentContainer.viewContext.automaticallyMergesChangesFromParent = true

        // V4 replaced takeoffAngle (0–90°) with strideLength. In case an angle was ever
        // stored as a stride, anything over 10 is reset to 0, meaning undetectable
        // (kept strides are at most 3.5 m). This runs at every launch and normally
        // finds nothing: migrating from V2 or V3 already starts strides at 0.
        let context = persistentContainer.viewContext
        let batchUpdate = NSBatchUpdateRequest(entityName: "JumpAnalysisEntity")
        batchUpdate.predicate = NSPredicate(format: "strideLength > 10.0")
        batchUpdate.propertiesToUpdate = ["strideLength": 0.0]
        batchUpdate.resultType = .updatedObjectIDsResultType
        _ = try? context.execute(batchUpdate)
    }

    var context: NSManagedObjectContext {
        return persistentContainer.viewContext
    }

    /// Saves any changes. If saving fails, the changes are undone, so what's on
    /// screen can't differ from what's stored, and the error is thrown.
    func saveContext() throws {
        let context = persistentContainer.viewContext
        if context.hasChanges {
            do {
                try context.save()
            } catch {
                Logger.coreData.error("Core Data save error: \(error.localizedDescription)")
                context.rollback()
                throw error
            }
        }
    }
}
