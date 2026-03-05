import SwiftUI
import MessageUI

struct SMSComposerView: UIViewControllerRepresentable {
    @Environment(\.presentationMode) var presentationMode

    let recipients: [String]
    let body: String
    let onFinish: (MessageComposeResult) -> Void

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let vc = MFMessageComposeViewController()
        vc.messageComposeDelegate = context.coordinator
        vc.recipients = recipients
        vc.body = body
        return vc
    }

    func updateUIViewController(_ uiViewController: MFMessageComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let parent: SMSComposerView

        init(parent: SMSComposerView) {
            self.parent = parent
        }

        func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                          didFinishWith result: MessageComposeResult) {
            parent.onFinish(result)
            parent.presentationMode.wrappedValue.dismiss()
        }
    }
}


