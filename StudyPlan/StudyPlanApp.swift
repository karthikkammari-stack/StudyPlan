//
//  StudyPlanApp.swift
//  StudyPlan
//
//  Created by Karthik Kammari on 10/11/26.
//

import SwiftUI
import GoogleSignIn
import AuthenticationServices
import UIKit

@MainActor
final class StudyPlanAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        StudyNotificationDelegate.configure()
        return true
    }
}

@main
struct StudyPlanApp: App {
    @UIApplicationDelegateAdaptor(StudyPlanAppDelegate.self) private var appDelegate
    init() { StudyAccount.configure(); StudyNotificationDelegate.configure() }
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            StudyLaunchView()
                .onOpenURL { url in _ = GIDSignIn.sharedInstance.handle(url) }
                .task { StudyAccount.shared.start(); await StudyAccount.shared.checkAppleAuthorization() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await StudyAccount.shared.checkAppleAuthorization() } }
                }
                .onReceive(NotificationCenter.default.publisher(for: ASAuthorizationAppleIDProvider.credentialRevokedNotification)) { _ in
                    Task { await StudyAccount.shared.checkAppleAuthorization() }
                }
        }
        .backgroundTask(.appRefresh(CanvasAutoSync.taskID)) {
            await CanvasAutoSync.shared.schedule()
            await CanvasAutoSync.shared.refresh(force: true)
        }
    }
}
