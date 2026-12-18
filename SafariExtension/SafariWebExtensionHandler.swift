import Foundation
import SafariServices

@objc(SafariWebExtensionHandler)
public final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    private static let messageNotificationName = Notification.Name("com.local.SpaceLookUp.safariMessage")
    private static let replyNotificationName = Notification.Name("com.local.SpaceLookUp.safariReply")

    public func beginRequest(with context: NSExtensionContext) {
        let request = context.inputItems.first as? NSExtensionItem
        let message = request?.userInfo?[SFExtensionMessageKey] as? [String: Any]

        let action = (message?["action"] as? String) ?? "cmdCtrlD"
        let requestId = UUID().uuidString

        var payload: [String: Any] = [
            "action": action,
            "requestId": requestId
        ]
        if let text = message?["text"] as? String {
            payload["text"] = text
        }
        if let distAbove = message?["distAbove"] as? NSNumber {
            payload["distAbove"] = distAbove.doubleValue
        }
        if let distBelow = message?["distBelow"] as? NSNumber {
            payload["distBelow"] = distBelow.doubleValue
        }

        let jsonString: String?
        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let str = String(data: data, encoding: .utf8) {
            jsonString = str
        } else {
            jsonString = nil
        }

        // For non-lookup actions (cmdCtrlD), complete immediately without waiting.
        if action != "lookupText" {
            DistributedNotificationCenter.default().postNotificationName(
                Self.messageNotificationName,
                object: jsonString,
                userInfo: nil,
                deliverImmediately: true
            )
            let response = NSExtensionItem()
            response.userInfo = [SFExtensionMessageKey: ["ok": true, "matchedLength": 0]]
            context.completeRequest(returningItems: [response], completionHandler: nil)
            return
        }

        // Wait briefly for SpaceLookUp.app to reply with the matched character length
        // so content.js can highlight the exact matched word via CSS.highlights.
        let lock = NSLock()
        var completed = false
        var observer: NSObjectProtocol?

        func finish(matchedLength: Int) {
            lock.lock()
            if completed {
                lock.unlock()
                return
            }
            completed = true
            let obs = observer
            observer = nil
            lock.unlock()

            if let obs {
                DistributedNotificationCenter.default().removeObserver(obs)
            }

            let response = NSExtensionItem()
            response.userInfo = [SFExtensionMessageKey: ["ok": true, "matchedLength": matchedLength]]
            context.completeRequest(returningItems: [response], completionHandler: nil)
        }

        observer = DistributedNotificationCenter.default().addObserver(
            forName: Self.replyNotificationName,
            object: nil,
            queue: nil
        ) { notification in
            guard let replyJSON = notification.object as? String,
                  let data = replyJSON.data(using: .utf8),
                  let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let replyId = dict["requestId"] as? String,
                  replyId == requestId else {
                return
            }
            let matchedLength = dict["matchedLength"] as? Int ?? 0
            finish(matchedLength: matchedLength)
        }

        DistributedNotificationCenter.default().postNotificationName(
            Self.messageNotificationName,
            object: jsonString,
            userInfo: nil,
            deliverImmediately: true
        )

        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + 0.35) {
            finish(matchedLength: 0)
        }
    }
}
