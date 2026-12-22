//
//  Persistence.swift
//  NewMammioux
//
//  Created by Teresa Van Dusen on 8/28/20.
//

import CoreData

struct PersistenceController {
    static let shared = PersistenceController()

    static var preview: PersistenceController = {
        let result = PersistenceController(inMemory: true)
        let viewContext = result.container.viewContext
        // Two days of feedings, every 3 hours: left, then right, and a bottle every third feeding.
        func log(_ kind: EventType, _ method: FeedingMethod, _ date: Date, amountML: Int16 = 0) {
            let event = NursingEvent(context: viewContext)
            event.type = kind.rawValue
            event.source = method.rawValue
            event.timestamp = date
            event.amount = amountML
        }
        let now = Date()
        for feeding in 0..<16 {
            let start = now.addingTimeInterval(TimeInterval(-3 * 60 * 60 * (feeding + 1)))
            log(.startFeeding, .leftBreast, start)
            log(.stopFeeding, .leftBreast, start.addingTimeInterval(TimeInterval(8 * 60 + feeding * 30)))
            log(.startFeeding, .rightBreast, start.addingTimeInterval(TimeInterval(10 * 60)))
            log(.stopFeeding, .rightBreast, start.addingTimeInterval(TimeInterval(19 * 60)))
            if feeding % 3 == 0 {
                log(.startFeeding, .bottle, start.addingTimeInterval(TimeInterval(20 * 60)), amountML: 60)
                log(.stopFeeding, .bottle, start.addingTimeInterval(TimeInterval(30 * 60)), amountML: 45)
            }
        }
        do {
            try viewContext.save()
        } catch {
            // Replace this implementation with code to handle the error appropriately.
            // fatalError() causes the application to generate a crash log and terminate. You should not use this function in a shipping application, although it may be useful during development.
            let nsError = error as NSError
            fatalError("Unresolved error \(nsError), \(nsError.userInfo)")
        }
        return result
    }()

    let container: NSPersistentContainer

    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "NewMammioux")
        if inMemory {
            container.persistentStoreDescriptions.first!.url = URL(fileURLWithPath: "/dev/null")
        }
        container.loadPersistentStores(completionHandler: { (storeDescription, error) in
            if let error = error as NSError? {
                // Replace this implementation with code to handle the error appropriately.
                // fatalError() causes the application to generate a crash log and terminate. You should not use this function in a shipping application, although it may be useful during development.

                /*
                Typical reasons for an error here include:
                * The parent directory does not exist, cannot be created, or disallows writing.
                * The persistent store is not accessible, due to permissions or data protection when the device is locked.
                * The device is out of space.
                * The store could not be migrated to the current model version.
                Check the error message to determine what the actual problem was.
                */
                fatalError("Unresolved error \(error), \(error.userInfo)")
            }
        })
    }
}
