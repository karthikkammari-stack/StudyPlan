//
//  IgniteApp.swift
//  Ignite
//
//  Created by Karthik Kammari on 10/11/26.
//

import SwiftUI
import GoogleSignIn
import AuthenticationServices
import UIKit

@MainActor
final class IgniteAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        StudyNotificationDelegate.configure()
        return true
    }
}

@main
struct IgniteApp: App {
    @UIApplicationDelegateAdaptor(IgniteAppDelegate.self) private var appDelegate
    init() { StudyNotificationDelegate.configure() }
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            IgniteAccessRoot()
                .font(.body).fontDesign(.default)
                .preferredColorScheme(IgniteAppearance.shared.scheme)
                .tint(ReferenceStyle.orange)
                .buttonStyle(.plain)
                .disclosureGroupStyle(ReferenceDisclosureStyle())
                .task {
                    if UserDefaults.standard.object(forKey: "ignite.appearance") != nil || UserDefaults.standard.object(forKey: "ignite.theme") != nil {
                        await IgniteAppearance.shared.synchronizeIcon()
                    }
                }
                .onOpenURL { url in
                    guard IgniteAgeAccess.allowed else { return }
                    _ = GIDSignIn.sharedInstance.handle(url)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        Task {
                            if UserDefaults.standard.object(forKey: "ignite.appearance") != nil || UserDefaults.standard.object(forKey: "ignite.theme") != nil {
                                await IgniteAppearance.shared.synchronizeIcon()
                            }
                            if IgniteAgeAccess.allowed { await StudyAccount.shared.checkAppleAuthorization() }
                        }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: ASAuthorizationAppleIDProvider.credentialRevokedNotification)) { _ in
                    guard IgniteAgeAccess.allowed else { return }
                    Task { await StudyAccount.shared.checkAppleAuthorization() }
                }
        }
        .backgroundTask(.appRefresh(CanvasAutoSync.taskID)) {
            guard IgniteAgeAccess.allowed else { return }
            await CanvasAutoSync.shared.schedule()
            await GoogleCalendarSync.shared.scheduleBackgroundRefresh()
            await CanvasAutoSync.shared.refresh(force: true)
            await GoogleCalendarSync.shared.refresh(force: true)
        }
    }
}
