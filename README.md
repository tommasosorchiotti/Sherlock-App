Sherlock sits in a small panel next to your call. It transcribes what you and the other people say, and as soon as someone asks a question it suggests an answer you can say out loud. During the session it also coaches you: it flags a question you left unanswered, a monologue that runs too long or a pace that is too fast. When the session ends you have the commitments, a report and a follow-up email ready.
It was built by a trainer and coach for trainers, coaches, consultants and anyone who spends their day in meetings and workshops.
Features
Before the session
Eight modes: Training, Workshop, Sales call, Coaching (ICF ethics), Meeting, Keynote or panel, Interview, Public speaking coach. Each one changes the tone of the suggestions and the coach's rules, and takes your own instructions.
Briefing: write the context and drop in the client's materials (proposals, slides, notes). Claude turns them into a one-page briefing that feeds every suggestion.
Your library: point Sherlock at a folder of your documents (txt, md, csv, pdf, docx, rtf). The ideas cite your own cases and models.
Module catalogue: link a file or a shared Google Sheet with your training modules.
During the session
Live transcription of two separate sources: your microphone ("You") and the Mac's audio ("Them") from Zoom, Meet, Teams or any call app. On-device when the language is downloaded.
Automatic answers to questions, even before the speaker has finished, plus three angles for each one: an idea, an opportunity and a challenge.
Quick requests: Answer, Insight or Quip with one tap or ⌃⌥Space from any app. A bar to ask free questions about the conversation.
Three work areas: Answer questions (the others' questions with ready answers), Conversation openers (three ways to restart the discussion) and Check sources (figures and quotes checked on the web, with the source).
Live coach: rule-based tips (no AI calls) on unanswered questions, monologues, talk share, too few questions, pace and next steps. At most one every two minutes. In classroom modes it only flags questions and pace.
Training tools: room energy, a change-of-pace suggestion when energy drops, recurring topics with deep dives, connections to your catalogue, a quick thermometer poll and content ideas for posts and newsletters.
Coach tab: talk share, words per minute, filler words, questions asked, longest monologue, and a full public speaking assessment of you or of the person in front of you.
Expressions tab: a guide to reading the seven basic facial expressions (with FACS codes), a Mirror that measures your own smile, eyebrows, gaze and movement from the camera, and hands-free gestures (touch your ear, scratch your forehead, pen to your mouth) mapped to actions.
After the session
Commitments captured while you talk: who does what by when.
Quoted figures checked on the web.
Client card built from your saved sessions and, if connected, from Granola, Otter or Read.ai.
Follow-up email ready to open in Mail. Nothing is ever sent automatically.
End-of-session report: summary, follow-up, opportunities, new modules, newsletter ideas.
Sessions saved as text in Documents/Sherlock, exportable as Markdown or saved to Granola.
Always
Panel always on top (even over full-screen calls) or as a normal window.
One-line mode under the webcam (⌃⌥C), hide and show (⌃⌥H), start and stop listening (⌃⌥L).
Asks macOS to keep the panel out of screen recordings and shares, and detects when you start sharing your screen in Zoom, Meet, Teams or Slack so it can warn you, shrink or hide.
Suggests a line to tell participants you are using a transcription assistant.
Learns from your thumbs up and down.
Health check: one click to verify permissions, Claude Code, web search, connections and folders.
A 13-step tour, "Discover Sherlock", that opens on first launch.
Requirements
macOS 14 Sonoma or later, on Apple silicon or Intel.
Claude Code installed and signed in with a Claude plan. Sherlock runs claude -p in the background, so every suggestion counts towards your plan's usage limits.
Xcode Command Line Tools, to compile: xcode-select --install.
Install
git clone https://github.com/YOUR-USERNAME/sherlock.git
cd sherlock
./build_app.sh
The script compiles the app with swiftc, signs it locally, copies it to /Applications and opens it. Look for the magnifying glass with the deerstalker hat in the menu bar.
To build without installing: ./build_app.sh --no-install, then open build/Sherlock.app.
Permissions
The first time you start listening, macOS asks for:
Permission	Why
Microphone	Your voice
Speech Recognition	The transcription
Screen & System Audio Recording	The other people's audio in calls. Sherlock does not record your screen
Camera (optional)	Only for the Mirror and gestures, after you accept the terms in the Expressions tab
macOS drops the Screen & System Audio Recording permission every time you rebuild an unsigned app. If the others' audio stops coming in after an update, open System Settings > Privacy & Security > Screen & System Audio Recording, remove Sherlock with the minus button, add it again and restart the app.
Run Health check from the menu bar icon to verify everything at once.
First steps
Tell Sherlock who you are. Settings > After the session > My profile > Edit. Describe your role, your areas, the projects and clients you can mention. This text goes into every prompt: it is the single biggest factor in the quality of the suggestions.
Add your name in Settings > General.
Pick a mode at the bottom of the Stage tab, and write the session context in the Briefing tab.
Start listening with the big button in the profile card or ⌃⌥L.
Optional: meeting notes
To save transcripts to Granola, or to read Otter and Read.ai notes for the client card, connect them to Claude Code once:
claude mcp add --transport http --scope user granola https://mcp.granola.ai/mcp
claude mcp add --transport http --scope user otter https://mcp.otter.ai/mcp
claude mcp add --transport http --scope user readai https://api.read.ai/mcp
Then run claude, type /mcp, choose the service and authenticate. Use Test in the Notes tab to check the connection.
Privacy and responsible use
Transcripts and sessions stay on your Mac. Sherlock sends Claude, through your subscription, only the text each request needs.
It does not record video and does not save audio.
The camera frames only you, and images are processed on the Mac and never saved.
Sherlock does not analyse other people's faces or infer anyone's emotions. The EU AI Act prohibits emotion recognition in workplaces and educational settings (Art. 5(1)(f)), and the app is designed around that.
Laws on recording and transcribing conversations differ by country and state. Some require the consent of everyone involved. Tell participants you are using a transcription assistant: Sherlock suggests a line for the chat every time you start listening. If you use it with clients or at work, check consent rules and your privacy notice with whoever handles privacy.
Hiding the panel from screen sharing is a convenience so your notes do not clutter what you present. It is not guaranteed with every app since macOS 15: always test with the app you actually use.
Known limitations
The app is signed ad hoc, not notarized: build it yourself with build_app.sh.
Hiding from screen sharing depends on macOS and on the call app.
Speech recognition comes from macOS. Quality depends on the language, the microphone and the room. It does not tell speakers apart within the call audio.
Live coach timings are estimates based on when the recogniser starts hearing a sentence.
Many code comments are still in Italian, the language the app was first written in.
Roadmap
Ideas for future versions:
Speaker recognition: tell the voices in the call apart and name them in the transcript.
Translated captions when the call is in another language.
The right slide: suggest the slide from your deck that answers the question just asked.
Suggestions read quietly into an earbud.
Ready before the call: read the calendar and prepare the briefing ten minutes before each meeting.
A QR code poll for the room, with results in the panel.
Your progress: coach measurements session after session.
Commitments sent to Calendar and Reminders.
Save sessions straight to Notion and Google Docs.
Automatic clean-up of old sessions after a period you choose.
The latest line readable in the menu bar while the panel is hidden.
Contributions are welcome: open an issue to discuss an idea before sending a pull request.
Project structure
Sources/Sherlock/     Swift sources (SwiftUI + AppKit, no Xcode project)
Support/Info.plist    App bundle settings and permission texts
Support/Assets/       App icon and menu bar icon
Support/Fonts/        The "Not Today, AI" typeface used by the interface
build_app.sh          Build, sign and install script
Data locations on your Mac:
Sessions, reports and your library: ~/Documents/Sherlock
Profile, learned rules and ratings: ~/Library/Application Support/Sherlock
Diagnostic log: ~/Library/Logs/Sherlock/sherlock.log
Credits
Created by Tommaso Sorchiotti, coach, trainer and AI consultant: sorchiotti.com.
The live coach rules, screen-share detection, call detection, silence auto-stop and participant notice adapt logic from Call.md by VideoDB, MIT License. See THIRD_PARTY_NOTICES.md.
Interface typeface: Not Today, AI by Tommaso Sorchiotti. See Support/Fonts/LICENSE.txt.
Sherlock is an independent project and is not affiliated with or endorsed by Anthropic. Claude and Claude Code are products of Anthropic.
License
The source code is released under the MIT License. The font has its own terms, described in Support/Fonts/LICENSE.txt.
