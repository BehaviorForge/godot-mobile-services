import Foundation
import UIKit
import GameKit

@_cdecl("bf_mobile_game_center")
func gameCenter(_ payload: UnsafePointer<CChar>) {
    let json = String(cString: payload)
    Task { @MainActor in
        guard let request = try? JSONDecoder().decode(Report.self, from: Data(json.utf8)) else { return }
        Center.shared.handle(request)
    }
}

private struct Report: Decodable {
    let action: String
    let id: String?
    let score: Int?
    let percent: Double?
}

@MainActor private final class Center: NSObject, GKGameCenterControllerDelegate {
    static let shared = Center()
    private var login: UIViewController?
    private var installed = false

    private var presenter: UIViewController? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?
            .windows.first { $0.isKeyWindow }?.rootViewController
    }

    func handle(_ report: Report) {
        let local = GKLocalPlayer.local
        if report.action == "authenticate" {
            if local.isAuthenticated { return }
            if let login, login.presentingViewController == nil {
                presenter?.present(login, animated: true)
            } else if !installed {
                installed = true
                local.authenticateHandler = { [weak self] view, _ in
                    Task { @MainActor in
                        self?.login = view
                        if let view { self?.presenter?.present(view, animated: true) }
                    }
                }
            }
            return
        }
        guard local.isAuthenticated else { return }
        let id = report.id ?? ""
        switch report.action {
        case "dashboard", "leaderboard":
            let view = id.isEmpty ? GKGameCenterViewController(state: .dashboard) :
                GKGameCenterViewController(leaderboardID: id, playerScope: .global, timeScope: .allTime)
            view.gameCenterDelegate = self
            presenter?.present(view, animated: true)
        case "achievement":
            guard !id.isEmpty else { return }
            let award = GKAchievement(identifier: id)
            award.percentComplete = min(100, max(0, report.percent ?? 100))
            award.showsCompletionBanner = true
            GKAchievement.report([award]) { error in
                if error != nil { NSLog("Game Center achievement report failed") }
            }
        case "score":
            guard !id.isEmpty, let score = report.score else { return }
            GKLeaderboard.submitScore(score, context: 0, player: local, leaderboardIDs: [id]) { error in
                if error != nil { NSLog("Game Center score submission failed") }
            }
        default: break
        }
    }

    nonisolated func gameCenterViewControllerDidFinish(_ controller: GKGameCenterViewController) {
        Task { @MainActor in controller.dismiss(animated: true) }
    }

    func share(_ text: String) {
        guard let root = presenter, root.presentedViewController == nil else { return }
        let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = root.view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: root.view.bounds.midX, y: root.view.bounds.midY, width: 1, height: 1)
        root.present(sheet, animated: true)
    }
}

@_cdecl("bf_mobile_gc_status")
func gcStatus() -> Int32 { GKLocalPlayer.local.isAuthenticated ? 1 : 0 }

@_cdecl("bf_mobile_share")
func shareText(_ raw: UnsafePointer<CChar>) {
    let text = String(cString: raw)
    Task { @MainActor in Center.shared.share(text) }
}
