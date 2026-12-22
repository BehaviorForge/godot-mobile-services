import Foundation
import StoreKit

// The native side never exposes account identifiers or transaction payloads.
typealias EventSink = @convention(c) (UnsafePointer<CChar>) -> Void

@_cdecl("bf_mobile_store_start")
func startStore(_ name: UnsafePointer<CChar>, _ firstPaidBuild: Int64, _ output: @escaping EventSink) {
    let productID = String(cString: name)
    Task { @MainActor in
        let store = Store(productID, firstPaidBuild, output)
        Store.active?.listener?.cancel()
        Store.active = store
        store.listen()
        await store.run("refresh")
    }
}

@_cdecl("bf_mobile_store_request")
func requestStore(_ action: UnsafePointer<CChar>) {
    let command = String(cString: action)
    Task { @MainActor in await Store.active?.run(command) }
}

@_cdecl("bf_mobile_store_stop")
func stopStore() {
    Task { @MainActor in
        Store.active?.listener?.cancel()
        Store.active = nil
    }
}

@MainActor
private final class Store {
    static var active: Store?
    let id: String
    let cutoff: Int64
    let output: EventSink
    var product: Product?
    var listener: Task<Void, Never>?
    private var entitled = false
    private var grandfathered = false
    private var purchasing = false

    init(_ id: String, _ cutoff: Int64, _ output: @escaping EventSink) {
        self.id = id
        self.cutoff = cutoff
        self.output = output
    }

    private func send(_ action: String, _ result: String, price: String = "") {
        guard Store.active === self,
              let data = try? JSONSerialization.data(withJSONObject: [
                  "action": action, "result": result, "price": price
              ]) else { return }
        String(decoding: data, as: UTF8.self).withCString { output($0) }
    }

    private func publish() {
        send("access", grandfathered ? "early" : (entitled ? "owned" : "trial"))
    }

    // Only the matching non-consumable is handled and finished here.
    private func accept(_ item: VerificationResult<Transaction>, action: String) async {
        guard item.unsafePayloadValue.productID == id else {
            if action == "purchase" { send(action, "unverified") }
            return
        }
        guard case .verified(let transaction) = item, transaction.productType == .nonConsumable else {
            send(action, "unverified")
            return
        }
        entitled = transaction.revocationDate == nil
        publish()
        send(action, entitled ? "success" : "revoked")
        await transaction.finish()
    }

    func listen() {
        listener = Task { [weak self] in
            for await item in Transaction.updates {
                guard !Task.isCancelled else { return }
                await self?.accept(item, action: "update")
            }
        }
        Task { [weak self] in
            for await item in Transaction.unfinished {
                await self?.accept(item, action: "update")
            }
        }
    }

    private func refreshAccess() async -> Bool {
        var eligible = false
        if cutoff > 0 {
            do {
                guard case .verified(let app) = try await AppTransaction.shared else {
                    send("access", "unverified")
                    return false
                }
                if app.environment == .production {
                    guard let build = Int64(app.originalAppVersion), build > 0 else {
                        send("access", "unverified")
                        return false
                    }
                    eligible = build < cutoff
                }
            } catch {
                send("access", "unverified")
                return false
            }
        }
        var owned = false
        for await item in Transaction.currentEntitlements where item.unsafePayloadValue.productID == id {
            guard case .verified(let transaction) = item, transaction.productType == .nonConsumable else {
                send("access", "unverified")
                return false
            }
            owned = transaction.revocationDate == nil
        }
        grandfathered = eligible
        entitled = owned
        publish()
        return true
    }

    func run(_ action: String) async {
        do {
            switch action {
            case "refresh":
                guard !purchasing, await refreshAccess(), !grandfathered, !entitled else { return }
                let products = try await Product.products(for: [id])
                product = products.first { $0.id == id && $0.type == .nonConsumable }
                send("product", product == nil ? "unavailable" : "ready", price: product?.displayPrice ?? "")
            case "restore":
                try await AppStore.sync()
                guard await refreshAccess() else { return send(action, "unverified") }
                send(action, entitled || grandfathered ? "success" : "empty")
            case "purchase":
                guard !purchasing, let product else { return send(action, "unavailable") }
                purchasing = true
                defer { purchasing = false }
                guard await refreshAccess() else { return send(action, "unverified") }
                guard !grandfathered && !entitled else { return send(action, "already_owned") }
                switch try await product.purchase() {
                case .success(let item): await accept(item, action: action)
                case .pending: send(action, "pending")
                case .userCancelled: send(action, "cancelled")
                @unknown default: send(action, "unavailable")
                }
            default: break
            }
        } catch StoreKitError.userCancelled {
            send(action, "cancelled")
        } catch {
            send(action == "refresh" ? "product" : action, "unavailable")
        }
    }
}
