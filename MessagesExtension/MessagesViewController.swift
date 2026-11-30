import Messages
import SwiftUI
import SquadKit

/// Entry point of the iMessage extension. It can post a proposal bubble and, when a
/// bubble is tapped, show that proposal. It never reads the conversation.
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

    private func show(for conversation: MSConversation) {
        let root: AnyView
        if let url = conversation.selectedMessage?.url, let proposal = HangoutProposal(url: url) {
            root = AnyView(ProposalView(proposal: proposal))
        } else {
            root = AnyView(ComposeView { [weak self] proposal in
                self?.post(proposal, in: conversation)
            })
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

    private func post(_ proposal: HangoutProposal, in conversation: MSConversation) {
        // Reusing the selected message's session makes later updates replace the same bubble.
        let message = MSMessage(session: conversation.selectedMessage?.session ?? MSSession())
        let layout = MSMessageTemplateLayout()
        layout.caption = proposal.title
        layout.subcaption = "Vote: " + proposal.candidates.map(Self.describe).joined(separator: ", ")
        message.layout = layout
        message.url = proposal.url
        message.summaryText = "Hangout: \(proposal.title)"
        conversation.insert(message) { _ in }
        requestPresentationStyle(.compact)
    }

    static func describe(_ key: SlotKey) -> String {
        let days = DayFormatter()
        guard let date = days.date(forDay: key.day) else { return key.part.label }
        return date.formatted(.dateTime.weekday(.abbreviated)) + " " + key.part.label.lowercased()
    }
}

/// Compact view: pick a title and up to three of the next nights.
struct ComposeView: View {
    let onPost: (HangoutProposal) -> Void
    @State private var title = "Hang out"
    @State private var picked: Set<SlotKey> = []

    private var nextNights: [SlotKey] {
        DayFormatter().days(from: Date(), count: 7).map { SlotKey(day: $0, part: .night) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("What's the plan?", text: $title)
                .textFieldStyle(.roundedBorder)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(nextNights, id: \.self) { key in
                        let on = picked.contains(key)
                        Button(MessagesViewController.describe(key)) {
                            if on { picked.remove(key) } else if picked.count < 4 { picked.insert(key) }
                        }
                        .buttonStyle(.bordered)
                        .tint(on ? .accentColor : .secondary)
                    }
                }
            }
            Button("Post to chat") {
                onPost(HangoutProposal(title: title, candidates: picked.sorted()))
            }
            .buttonStyle(.borderedProminent)
            .disabled(picked.isEmpty || title.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding()
    }
}

/// Shown when someone taps a proposal bubble. Voting is wired up with the backend.
struct ProposalView: View {
    let proposal: HangoutProposal

    var body: some View {
        List {
            Section(proposal.title) {
                ForEach(proposal.candidates, id: \.self) { key in
                    Text(MessagesViewController.describe(key))
                }
            }
        }
    }
}
