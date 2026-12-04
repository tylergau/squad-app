import Messages
import SwiftUI
import SquadKit

/// The iMessage extension. "Anyone free?" works fully inside the chat: the bubble carries
/// the question and everyone's In / Maybe / Out, and each answer updates the same bubble.
/// Find a date and Pick a place open the iSquad app. The extension never reads the chat.
final class MessagesViewController: MSMessagesAppViewController {
    private var host: UIHostingController<AnyView>?

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        show(for: conversation)
    }

    override func didSelect(_ message: MSMessage, conversation: MSConversation) {
        super.didSelect(message, conversation: conversation)
        show(for: conversation)
    }

    override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.didTransition(to: presentationStyle)
        if let conversation = activeConversation { show(for: conversation) }
    }

    private func show(for conversation: MSConversation) {
        let me = conversation.localParticipantIdentifier.uuidString
        let root: AnyView
        if presentationStyle == .expanded, let url = conversation.selectedMessage?.url, let payload = MessagePayload(url: url) {
            root = AnyView(AnswerView(payload: payload, myID: me) { [weak self] answer in
                var updated = payload
                updated.answers[me] = answer
                self?.post(updated, in: conversation, replacing: conversation.selectedMessage)
                self?.dismiss()
            })
        } else {
            root = AnyView(ComposeView(
                onAsk: { [weak self] payload in
                    // Whoever asks is in.
                    var asked = payload
                    if asked.type == .now { asked.answers[me] = .yes }
                    self?.post(asked, in: conversation, replacing: nil)
                },
                onOpenApp: { [weak self] path in self?.openApp(path) }
            ))
        }
        host?.willMove(toParent: nil)
        host?.view.removeFromSuperview()
        host?.removeFromParent()

        let controller = UIHostingController(rootView: root)
        addChild(controller)
        controller.view.frame = view.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(controller.view)
        controller.didMove(toParent: self)
        host = controller
    }

    private func post(_ payload: MessagePayload, in conversation: MSConversation, replacing old: MSMessage?) {
        // Reusing the session makes the update replace the original bubble.
        let message = MSMessage(session: old?.session ?? MSSession())
        let layout = MSMessageTemplateLayout()
        layout.imageTitle = "iSquad · \(payload.type.title.uppercased())"
        layout.caption = payload.title
        layout.subcaption = payload.subtitle.isEmpty ? nil : payload.subtitle
        layout.trailingSubcaption = payload.tally
        message.layout = layout
        message.url = payload.url
        message.summaryText = "\(payload.title) \(payload.tally)"
        conversation.insert(message) { _ in }
        requestPresentationStyle(.compact)
    }

    private func openApp(_ path: String) {
        guard let url = URL(string: "isquad://\(path)") else { return }
        extensionContext?.open(url, completionHandler: nil)
    }
}

/// Compact drawer view.
struct ComposeView: View {
    let onAsk: (MessagePayload) -> Void
    let onOpenApp: (String) -> Void
    @State private var activity = "Anything"
    private let activities = ["Anything", "Drinks", "Dinner", "Walk", "Games"]
    private let orange = Color(red: 1.0, green: 0.353, blue: 0.212)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Anyone free?").font(.headline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(activities, id: \.self) { a in
                            Button(a) { activity = a }
                                .buttonStyle(.bordered)
                                .tint(a == activity ? orange : .secondary)
                        }
                    }
                }
                HStack {
                    ask("Right now", title: "Anyone free right now?")
                    ask("Tonight", title: "Anyone free tonight?")
                    ask("Tomorrow", title: "Anyone free tomorrow night?")
                }
                HStack {
                    Button { onOpenApp("new/date") } label: { Label("Find a date", systemImage: "calendar") }
                        .buttonStyle(.bordered).tint(.blue)
                    Button { onOpenApp("new/place") } label: { Label("Pick a place", systemImage: "mappin.and.ellipse") }
                        .buttonStyle(.bordered).tint(.purple)
                }
            }
            .padding()
        }
    }

    private func ask(_ label: String, title: String) -> some View {
        Button(label) {
            onAsk(MessagePayload(type: .now, title: title, subtitle: activity == "Anything" ? "" : activity))
        }
        .buttonStyle(.borderedProminent)
        .tint(orange)
    }
}

/// Shown when someone taps an "Anyone free?" bubble.
struct AnswerView: View {
    let payload: MessagePayload
    let myID: String
    let onAnswer: (NowAnswer) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(payload.title).font(.title2.bold())
            if !payload.subtitle.isEmpty { Text(payload.subtitle).foregroundStyle(.secondary) }
            HStack {
                ForEach(NowAnswer.allCases, id: \.self) { answer in
                    Button {
                        onAnswer(answer)
                    } label: {
                        Text(answer.label).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(answer == .yes ? Color.green : (answer == .maybe ? Color.orange : Color.gray))
                    .opacity(payload.answers[myID] == nil || payload.answers[myID] == answer ? 1 : 0.5)
                }
            }
            Text(payload.tally).foregroundStyle(.secondary)
            Spacer()
        }
        .padding()
    }
}
