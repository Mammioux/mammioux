//
//  NewMammiouxApp.swift
//  NewMammioux
//
//  Created by Teresa Van Dusen on 8/11/20.
//

import SwiftUI

@main
struct NewMammiouxApp: App {
    let persistenceController: PersistenceController

    init() {
        // UI tests launch with "-ui-testing" to start from a clean state.
        let isUITesting = CommandLine.arguments.contains("-ui-testing")
        if isUITesting, let bundleID = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleID)
        }
        persistenceController = isUITesting ? PersistenceController(inMemory: true) : .shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
                .environment(UserSettings.shared)
        }
    }
}
