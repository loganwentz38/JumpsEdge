//
//  AppDelegate.swift
//  JumpersEdge
//
//  Created by Logan Wentz on 1/15/26.
//

import UIKit
import CoreData

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Trigger Core Data stack initialization and seeding
        _ = AthleteStore.shared
        VideoStorage.prepareDirectory()

        // Global navigation bar appearance — Kinetic Lab dark theme
        let navBarAppearance = UINavigationBarAppearance()
        navBarAppearance.configureWithOpaqueBackground()
        navBarAppearance.backgroundColor = AppColors.surfaceContainerLow
        navBarAppearance.titleTextAttributes = [.foregroundColor: AppColors.onSurface]
        navBarAppearance.largeTitleTextAttributes = [.foregroundColor: AppColors.onSurface]

        UINavigationBar.appearance().standardAppearance = navBarAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navBarAppearance
        UINavigationBar.appearance().compactAppearance = navBarAppearance
        UINavigationBar.appearance().tintColor = AppColors.primaryContainer

        return true
    }

    func applicationWillTerminate(_ application: UIApplication) {
        // Failures are logged; there is nobody left to tell.
        try? CoreDataStack.shared.saveContext()
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }
}

