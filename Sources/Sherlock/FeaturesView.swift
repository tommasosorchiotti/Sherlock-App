import SwiftUI

/// Una funzione nell'elenco "Tutte le funzioni".
struct FeatureItem: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let text: String
}

/// Un'area dell'app con le sue funzioni.
struct FeatureArea: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    let pale: Color
    let items: [FeatureItem]
}

/// L'elenco completo di quello che Sherlock fa e di quello che puoi fare.
/// Only features that exist go here. Planned features are listed in the README roadmap.
enum FeatureCatalog {
    static let areas: [FeatureArea] = [
        FeatureArea(
            title: "Listening and transcription", subtitle: "What Sherlock hears and how it writes it down",
            icon: "ear", tint: Theme.blue, pale: Theme.paleBlue,
            items: [
                FeatureItem(icon: "mic", title: "Two separate sources",
                            text: "Your voice from the microphone, the others from the Mac's audio: Zoom, Meet, Teams or any call app."),
                FeatureItem(icon: "text.bubble", title: "Live transcription",
                            text: "Sentence by sentence, on the Mac when the language is downloaded. English, Italian and Spanish."),
                FeatureItem(icon: "waveform.badge.exclamationmark", title: "Audio check",
                            text: "After 6 seconds it checks that both sources are coming in and tells you what to fix."),
                FeatureItem(icon: "person.3", title: "In-person room",
                            text: "Also suggests on what the microphone hears, when the audience is in the room with you."),
                FeatureItem(icon: "phone.bubble", title: "Notices calls",
                            text: "If another app uses the microphone and Sherlock is not listening, it asks whether to start."),
                FeatureItem(icon: "moon.zzz", title: "Stops on silence",
                            text: "After 5 minutes without voices it asks whether the meeting is over, then stops and saves. Also when the Mac sleeps for a long time.")
            ]),
        FeatureArea(
            title: "Stage", subtitle: "During the session, what to say now",
            icon: "theatermasks", tint: Theme.accent, pale: Theme.accentSoft,
            items: [
                FeatureItem(icon: "sparkles", title: "Automatic line",
                            text: "As soon as someone asks a question it prepares the answer, even while they are still talking."),
                FeatureItem(icon: "lightbulb", title: "Idea, opportunity, challenge",
                            text: "Three considered angles for every line, connected to the materials in your library."),
                FeatureItem(icon: "bolt", title: "Quick requests",
                            text: "Answer, Insight or Quip with one tap, on the last thing said."),
                FeatureItem(icon: "questionmark.bubble", title: "Answer questions",
                            text: "The others' questions in a queue, each with its ready answer."),
                FeatureItem(icon: "bubble.left.and.bubble.right", title: "Conversation openers",
                            text: "Three openers to restart the discussion when it slows down."),
                FeatureItem(icon: "checkmark.seal", title: "Check sources",
                            text: "Figures, names and quotes checked on the web, with result and link."),
                FeatureItem(icon: "text.magnifyingglass", title: "Ask",
                            text: "A free question about the conversation, typed in the bottom bar."),
                FeatureItem(icon: "hand.thumbsup", title: "Learns from your ratings",
                            text: "You mark lines as useful or not: Sherlock turns that into rules for future sessions."),
                FeatureItem(icon: "person.crop.circle.badge.exclamationmark", title: "Insight alerts",
                            text: "The profile photo animates for 5 seconds when there is an opening for your contribution.")
            ]),
        FeatureArea(
            title: "Before the session", subtitle: "Context, modes and materials",
            icon: "list.clipboard", tint: Theme.teal, pale: Theme.paleTeal,
            items: [
                FeatureItem(icon: "rectangle.grid.2x2", title: "Eight modes",
                            text: "Training, Workshop, Sales call, Coaching, Meeting, Keynote or panel, Interview, Public speaking coach. Each with your own instructions."),
                FeatureItem(icon: "doc.text", title: "Briefing",
                            text: "The client's context and materials feed every line."),
                FeatureItem(icon: "books.vertical", title: "Your library",
                            text: "Your documents, indexed: the ideas cite your cases and your models."),
                FeatureItem(icon: "tablecells", title: "Module catalogue",
                            text: "Linked from a URL or a file, to suggest the right modules during the session."),
                FeatureItem(icon: "point.3.connected.trianglepath.dotted", title: "Briefing from connected services",
                            text: "Pulls client information from the tools connected to Claude Code.")
            ]),
        FeatureArea(
            title: "Training", subtitle: "When you are in a classroom or a webinar",
            icon: "graduationcap", tint: Theme.orange, pale: Theme.paleOrange,
            items: [
                FeatureItem(icon: "bolt.heart", title: "Room energy",
                            text: "An attention index based on questions, contributions and silences."),
                FeatureItem(icon: "arrow.triangle.2.circlepath", title: "Change of pace",
                            text: "When energy drops below 40 it suggests an activity to bring it back up."),
                FeatureItem(icon: "magnifyingglass", title: "Deep dives",
                            text: "The topics the room keeps coming back to, with materials to bring in."),
                FeatureItem(icon: "link", title: "Connections",
                            text: "Catalogue modules and past sessions linked to what is emerging."),
                FeatureItem(icon: "square.and.pencil", title: "Content ideas",
                            text: "Ideas for posts and newsletters born from the room's questions."),
                FeatureItem(icon: "thermometer.medium", title: "Thermometer",
                            text: "Ask the room for a score from 1 to 5 and a word: Sherlock collects and compares.")
            ]),
        FeatureArea(
            title: "Coach and expressions", subtitle: "How you are speaking",
            icon: "figure.wave", tint: Theme.pink, pale: Theme.palePink,
            items: [
                FeatureItem(icon: "figure.mind.and.body", title: "Live coach",
                            text: "Unanswered questions, monologues, too much talk time for you, pace, next steps. At most one every two minutes."),
                FeatureItem(icon: "chart.bar", title: "Last 10 minutes' measurements",
                            text: "How much you talk, at what pace, filler words, questions asked, longest monologue."),
                FeatureItem(icon: "person.wave.2", title: "Coach assessment",
                            text: "A public speaking coach's assessment of you or of the person in front of you."),
                FeatureItem(icon: "face.smiling", title: "Reading a face",
                            text: "A drawn face goes through the seven basic emotions, with what to look for in the eyebrows, eyes and mouth."),
                FeatureItem(icon: "camera", title: "Mirror",
                            text: "The camera shows how you come across: smile, gaze, position in the frame."),
                FeatureItem(icon: "hand.raised", title: "Gestures",
                            text: "You touch your ear, scratch your forehead or bring a pen to your mouth: Sherlock runs the action you chose.")
            ]),
        FeatureArea(
            title: "After the session", subtitle: "What stays with you",
            icon: "checklist", tint: Theme.purple, pale: Theme.palePurple,
            items: [
                FeatureItem(icon: "checkmark.circle", title: "Commitments",
                            text: "Who does what by when, captured while you talk."),
                FeatureItem(icon: "number", title: "Quoted figures",
                            text: "Percentages and studies mentioned in the session, checked on the web."),
                FeatureItem(icon: "person.text.rectangle", title: "Client card",
                            text: "What you know about the client, including notes from Granola, Otter and Read.ai."),
                FeatureItem(icon: "envelope", title: "Follow-up email",
                            text: "Ready to review, it opens in Mail with subject and signature."),
                FeatureItem(icon: "doc.text.magnifyingglass", title: "End-of-session report",
                            text: "What went well, what did not, what to follow up. For long sessions it reads the beginning and the end."),
                FeatureItem(icon: "brain", title: "Profile and rules",
                            text: "Sherlock updates the rules learned from your ratings.")
            ]),
        FeatureArea(
            title: "Notes and saved sessions", subtitle: "Where the transcript goes",
            icon: "tray.and.arrow.up", tint: Theme.teal, pale: Theme.paleTeal,
            items: [
                FeatureItem(icon: "folder", title: "Every session saved",
                            text: "Transcript, lines and commitments in Documents/Sherlock."),
                FeatureItem(icon: "square.and.arrow.up", title: "Save to Granola",
                            text: "The transcript becomes a Granola note, with title and date."),
                FeatureItem(icon: "doc.on.doc", title: "Otter and Read.ai",
                            text: "Reads your notes from those services for the client card."),
                FeatureItem(icon: "arrow.down.doc", title: "Markdown and copy",
                            text: "Export the transcript to a file or copy it with one tap.")
            ]),
        FeatureArea(
            title: "Privacy and safety", subtitle: "What stays yours",
            icon: "checkmark.shield", tint: Theme.success, pale: Theme.paleTeal,
            items: [
                FeatureItem(icon: "eye.slash", title: "Hidden from screen sharing",
                            text: "Asks macOS to exclude the panel from recordings and screen shares."),
                FeatureItem(icon: "rectangle.on.rectangle", title: "Share shield",
                            text: "When you share your screen it warns you, shrinks to one line or hides."),
                FeatureItem(icon: "hand.raised", title: "Notice for participants",
                            text: "When it starts it suggests a line to copy into the call chat."),
                FeatureItem(icon: "checkmark.shield", title: "Ethics & privacy",
                            text: "What the app does and does not do. No analysis of other people's emotions, in line with the EU AI Act."),
                FeatureItem(icon: "key", title: "Your subscription",
                            text: "Uses Claude Code with your account: no keys in the app and no requests in your history.")
            ]),
        FeatureArea(
            title: "Panel and controls", subtitle: "How you use it",
            icon: "macwindow", tint: Theme.muted, pale: Theme.chip,
            items: [
                FeatureItem(icon: "pin", title: "Always on top or normal window",
                            text: "Above the call, even in full screen, without stealing focus. Or a window like any other, with an icon in the Dock."),
                FeatureItem(icon: "rectangle.compress.vertical", title: "One line",
                            text: "It shrinks to a strip under the webcam: you read while looking at the camera."),
                FeatureItem(icon: "command", title: "Global shortcuts",
                            text: "⌃⌥L listen, ⌃⌥Space line, ⌃⌥C one line, ⌃⌥H show or hide."),
                FeatureItem(icon: "magnifyingglass.circle", title: "Menu bar menu",
                            text: "Open, hide, listen, report, sessions folder, health check."),
                FeatureItem(icon: "person.crop.square", title: "Profile card",
                            text: "Your usage stats and the big microphone button."),
                FeatureItem(icon: "stethoscope", title: "Health check",
                            text: "Checks permissions, Claude Code, web search, connections and folders with one click.")
            ])
    ]

    static var count: Int { areas.reduce(0) { $0 + $1.items.count } }
}

/// La pagina "Tutte le funzioni".
struct FeaturesView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: Space.sm) {
                Text("\(FeatureCatalog.count) features in \(FeatureCatalog.areas.count) areas")
                    .font(Theme.mono(11)).tracking(0.4).foregroundStyle(Theme.muted)
                Spacer()
            }
            ForEach(FeatureCatalog.areas) { area in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: Space.sm) {
                        IconTile(icon: area.icon, tint: area.tint, fill: area.pale, size: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(area.title).font(Theme.display(16)).tracking(Theme.tight(16)).foregroundStyle(Theme.ink)
                            Text(area.subtitle).font(Theme.font(12)).foregroundStyle(Theme.muted)
                        }
                    }
                    .padding(.leading, 2)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(area.items) { item in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: item.icon)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(area.tint)
                                    .frame(width: 20)
                                    .padding(.top, 1)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title).font(Theme.font(13, .medium)).foregroundStyle(Theme.ink)
                                    Text(item.text).font(Theme.font(12)).foregroundStyle(Theme.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, Space.md)
                            .padding(.vertical, 10)
                            .overlay(alignment: .bottom) {
                                if item.id != area.items.last?.id {
                                    Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 44)
                                }
                            }
                        }
                    }
                    .panel()
                }
            }
        }
    }
}
