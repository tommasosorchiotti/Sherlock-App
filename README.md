![Sherlock: a live prompter for calls, classrooms and stages, as a native Mac app](Artwork/hero.png)

# Sherlock: a live prompter for calls, classrooms and stages, on your Mac

Sherlock listens to your call, workshop or talk, transcribes it live and suggests what to say next. It runs on your own Claude plan through Claude Code. Free and open source. Built with SwiftUI and AppKit, with no third-party dependencies.

Sherlock was built by a trainer and coach for trainers, coaches, consultants and anyone who spends the day in meetings and workshops.

Sherlock is an independent project. It is not affiliated with or endorsed by Anthropic.

- [What it does](#what-it-does)
- [How it works](#how-it-works)
- [Requirements](#requirements)
- [Install](#install)
- [Set it up](#set-it-up)
- [Using Sherlock](#using-sherlock)
- [Meeting notes](#meeting-notes)
- [Privacy and responsible use](#privacy-and-responsible-use)
- [Troubleshooting](#troubleshooting)
- [Development](#development)
- [Roadmap](#roadmap)
- [Changelog](CHANGELOG.md)
- [Credits](#credits)
- [License](#license)

## What it does

- **Live transcript:** your microphone and the call audio from Zoom, Meet, Teams or any other app, as two separate sources.
- **Answers to questions:** as soon as someone asks one, often before they finish, with three angles: an idea, an opportunity and a challenge.
- **Three work areas:** Answer questions, Conversation openers when the discussion slows down, and Check sources for figures and quotes, with the source.
- **Quick requests:** Answer, Insight or Quip with one tap, or Ctrl Option Space from any app. A bar for free questions about the conversation.
- **Eight modes:** Training, Workshop, Sales call, Coaching (ICF ethics), Meeting, Keynote or panel, Interview, Public speaking coach. Each one changes the tone of the suggestions and the coach's rules.
- **Briefing and library:** the session context, the client's files and a folder of your own documents feed every suggestion, so the ideas cite your cases and models.
- **Live coach:** rule-based tips, with no AI calls, on unanswered questions, monologues, talk share, pace and next steps. At most one every two minutes.
- **Training tools:** room energy, a change of pace when energy drops, recurring topics, a quick thermometer poll and content ideas for posts.
- **Coach tab:** talk share, words per minute, filler words, questions asked and longest monologue.
- **Expressions tab:** a guide to reading the seven basic facial expressions, a Mirror that measures your own face from the camera, and hands-free gestures mapped to actions.
- **After the session:** commitments (who does what by when), checked figures, a client card, a follow-up email ready in Mail and a full report. Nothing is sent automatically.
- **Out of the way:** always on top, even over full-screen calls, or a normal window. One-line mode under the webcam. Kept out of screen shares where macOS allows it, with a warning when you start sharing.
- **Discover Sherlock:** a 13-step tour on first launch, and a Health check that verifies everything with one click.

## How it works

![Listen, transcribe, think with claude -p, prompt in a panel](Artwork/how-it-works.png)

Sherlock captures your microphone and the Mac's audio. macOS turns speech into text, on-device when the language is downloaded. Each time a suggestion is needed, Sherlock runs `claude -p` with your profile, your briefing and the relevant part of the transcript. Claude answers through your own plan and the line appears in the panel.

<!-- SCREENSHOTS
## Screenshots

All of them show a role play with invented names.

![The Stage tab during a session](Previews/Stage.png)

| Answer questions | Check sources |
| --- | --- |
| ![Questions with ready answers](Previews/Answers.png) | ![A figure checked on the web](Previews/Sources.png) |
| **Briefing** | **Coach** |
| ![The session briefing](Previews/Briefing.png) | ![Talk share and pace](Previews/Coach.png) |
| **Training** | **Expressions** |
| ![Room energy and recurring topics](Previews/Training.png) | ![The guide to facial expressions](Previews/Expressions.png) |
| **Report** | **One-line mode** |
| ![The end-of-session report](Previews/Report.png) | ![One line under the webcam](Previews/OneLine.png) |
SCREENSHOTS -->

## Requirements

| | |
| --- | --- |
| Mac | macOS 14 Sonoma or later. Apple silicon or Intel. |
| Claude | [Claude Code](https://docs.claude.com/en/docs/claude-code/overview) installed and signed in with a Claude plan. Every suggestion counts toward your plan's usage limits. |
| To build it yourself | Xcode Command Line Tools: `xcode-select --install` |

## Install

### Download

1. Download the zip from the [latest release](https://github.com/tommasosorchiotti/Sherlock-App/releases/latest).
2. Open it and drag **Sherlock** to **Applications**.
3. Allow it once, as described next.

**The first time you open it,** macOS blocks Sherlock, because the download is not notarized by Apple:

1. Open Sherlock from Applications. macOS says it could not be opened. Click **Done**, not Move to Trash.
2. Open **System Settings > Privacy & Security** and scroll down to **Security**.
3. Next to the message about Sherlock, click **Open Anyway** and confirm with your password.

After that it opens normally. Only do this with a download from this repository. Each release lists the SHA-256 checksum of its zip, so you can check yours with `shasum -a 256 Sherlock-1.0.0.zip`. If you would rather not allow it, [build it yourself](#build-it-yourself).

Look for the magnifying glass with the deerstalker hat in the menu bar.

**To update:** quit Sherlock, download the new version and drag it to Applications again. Your profile and sessions are kept. macOS may ask you to allow the new version and to grant Screen & System Audio Recording again. See [Troubleshooting](#troubleshooting).

**To uninstall:** quit Sherlock and delete it from Applications. To remove your data too, delete `~/Documents/Sherlock`, `~/Library/Application Support/Sherlock` and `~/Library/Logs/Sherlock`. To reset the permissions: `tccutil reset All com.sorchiotti.sherlock`.

### Build it yourself

```sh
git clone https://github.com/tommasosorchiotti/Sherlock-App.git
cd Sherlock-App
./build_app.sh
```

The script compiles the app with `swiftc`, signs it locally, copies it to Applications and opens it. To build without installing: `./build_app.sh --no-install`, then `open build/Sherlock.app`.

**To update:** run `git pull` in the same folder and `./build_app.sh` again.

## Set it up

### 1. Allow the permissions

The first time you start listening, macOS asks for:

| Permission | Why |
| --- | --- |
| Microphone | Your voice |
| Speech Recognition | The transcription |
| Screen & System Audio Recording | The other people's audio in calls. Sherlock does not record your screen. |
| Camera (optional) | Only for the Mirror and gestures, after you accept the terms in the Expressions tab |

### 2. Check Claude Code

Sherlock looks for `claude` in the usual places, such as `~/.local/bin`, `/opt/homebrew/bin` and `/usr/local/bin`. Run **Health check** from the menu bar icon: it checks Claude Code, web search, the permissions and your folders.

### 3. Tell Sherlock who you are

Open **Settings > After the session > My profile** and describe your role, your areas, and the projects and clients you can mention. This text goes into every prompt. It is the single biggest factor in the quality of the suggestions.

Add your name in **Settings > General**.

### 4. Prepare the session

Pick a mode at the bottom of the **Stage** tab. Write the context in the **Briefing** tab and drop in the client's files. Then start listening with the big button in the profile card, or Ctrl Option L.

## Using Sherlock

### The tabs

The tabs follow the session:

| Phase | Tab | What it is for |
| --- | --- | --- |
| Before | Briefing | Context, client files, a one-page briefing made by Claude |
| During | Stage | Live transcript, lines and the three work areas |
| During | Listening | Audio sources and how the room is going |
| During | Training | Room energy, pace, recurring topics, thermometer poll |
| During | Coach | How you speak: talk share, pace, filler words, monologues |
| During | Expressions | The guide to the seven expressions, the Mirror, gestures |
| After | Log | Commitments, checked figures, client card, follow-up email |
| After | Notes | Export as Markdown, or save to Granola |

### Modes

| Mode | For |
| --- | --- |
| Training | Classroom or webinar: answer participants and keep them engaged |
| Workshop | Facilitation: questions, group dynamics, next steps |
| Sales call | Client or partner: objections, needs, proposal |
| Coaching | ICF ethics: reflections and powerful questions |
| Meeting | Work meeting: decisions and connections |
| Keynote or panel | Audience questions and anecdotes |
| Interview | Job interview: credible questions and answers |
| Public speaking coach | An assessment of how the other person speaks: clarity, pace, impact |

Write your own instructions for each mode in **Settings > Modes**.

### Window

In **Settings > General** choose **Always on top**, which stays above the call even in full screen and has no Dock icon, or **Normal window**, which behaves like any other app.

### Keyboard shortcuts

They work from any app.

| | |
| --- | --- |
| **Ctrl Option L** | Start or stop listening |
| **Ctrl Option Space** | Ask for a line now |
| **Ctrl Option H** | Hide or show the panel |
| **Ctrl Option C** | One-line mode under the webcam |

## Meeting notes

To save transcripts to Granola, or to read Otter and Read.ai notes for the client card, connect them to Claude Code once:

```sh
claude mcp add --transport http --scope user granola https://mcp.granola.ai/mcp
claude mcp add --transport http --scope user otter https://mcp.otter.ai/mcp
claude mcp add --transport http --scope user readai https://api.read.ai/mcp
```

Then run `claude`, type `/mcp`, choose the service and sign in. Use **Test** in the Notes tab to check the connection.

## Privacy and responsible use

- Transcripts and sessions stay on your Mac, as plain text in `~/Documents/Sherlock`.
- Sherlock sends Claude, through your plan, only the text each request needs. It has no accounts, analytics or servers of its own.
- Speech recognition is done by macOS. It runs on-device when the language is downloaded. Otherwise macOS sends the audio to Apple to transcribe it.
- Sherlock does not save audio and does not record video. The camera frames only you, and its images are processed on the Mac and never saved.
- Sherlock does **not** analyse other people's faces or infer anyone's emotions. The EU AI Act prohibits emotion recognition in workplaces and educational settings (Art. 5(1)(f)), and the app is designed around that.
- Laws on recording and transcribing conversations differ by country and state, and some require everyone's consent. **Tell participants you are using a transcription assistant.** Sherlock suggests a line for the chat each time you start listening. At work or with clients, check consent and your privacy notice with whoever handles privacy.
- Hiding the panel from screen shares is a convenience, not a guarantee. Since macOS 15 some apps can still capture it. Always test with the app you actually use.
- Never put transcripts, session files or your profile in a GitHub issue.

## Troubleshooting

| Problem | What to do |
| --- | --- |
| macOS says Sherlock can't be opened | Allow it once under **System Settings > Privacy & Security**. See [Install](#install). |
| The others' audio stopped after an update | macOS drops the permission when the app changes. Open **System Settings > Privacy & Security > Screen & System Audio Recording**, remove Sherlock with the minus button, add it again and restart the app. |
| No suggestions appear | Run **Health check**. If Claude Code is missing or signed out, run `claude` in Terminal and sign in. |
| Claude Code is installed in an unusual place | Set **Path to claude** in **Settings > Claude**. |
| The transcript is in the wrong language | Change **Transcription language** in **Settings > General**. For on-device recognition, download the language in **System Settings > Keyboard > Dictation**. |
| The panel shows in my screen share | Press Ctrl Option H before sharing, or choose what happens in **Settings > Listening > When you share your screen**. |
| Something else | The log is in `~/Library/Logs/Sherlock/sherlock.log`. Open an issue with the lines that matter, without personal data. |

## Development

### Build options

You need the Xcode Command Line Tools. There is no Xcode project: `build_app.sh` compiles the sources with `swiftc`.

```sh
./build_app.sh --no-install    # build/Sherlock.app for this Mac
./build_app.sh --universal     # one app for Apple silicon and Intel
```

### Make a release

```sh
./make_release.sh
```

It builds the universal app and writes `release/Sherlock-<version>.zip` with its SHA-256 checksum. The version comes from `Support/Info.plist`.

### Project structure

| Folder | Contents |
| --- | --- |
| `Sources/Sherlock` | The app: SwiftUI and AppKit |
| `Support` | `Info.plist`, the app and menu bar icons, the interface typeface |
| `Artwork` | The README images, their HTML sources and `render.sh` to redraw them |
| `Previews` | Screenshots for the README, and how to take them |
| `.github` | Issue forms |

Many code comments are still in Italian, the language the app was first written in.

Data on your Mac:

- Sessions, reports and your library: `~/Documents/Sherlock`
- Profile, learned rules and ratings: `~/Library/Application Support/Sherlock`
- Diagnostic log: `~/Library/Logs/Sherlock/sherlock.log`

### Known limitations

- The app is signed ad hoc, not notarized.
- Speech recognition comes from macOS: quality depends on the language, the microphone and the room. It does not tell speakers apart within the call audio.
- Live coach timings are estimates based on when the recogniser starts hearing a sentence.

## Roadmap

- Speaker recognition: tell the voices in the call apart and name them in the transcript.
- Translated captions when the call is in another language.
- The right slide: suggest the slide from your deck that answers the question just asked.
- Suggestions read quietly into an earbud.
- Ready before the call: read the calendar and prepare the briefing ten minutes before each meeting.
- A QR code poll for the room, with results in the panel.
- Your progress: coach measurements session after session.
- Commitments sent to Calendar and Reminders.
- Save sessions straight to Notion and Google Docs.
- Automatic clean-up of old sessions after a period you choose.
- The latest line readable in the menu bar while the panel is hidden.

Ideas are welcome: open an issue before sending a pull request.

## Credits

- Created by **Tommaso Sorchiotti**, coach, trainer and AI consultant: [sorchiotti.com](https://www.sorchiotti.com).
- The live coach rules, screen-share detection, call detection, silence auto-stop and participant notice adapt logic from [Call.md](https://github.com/video-db/call.md) by VideoDB, MIT License. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- Interface typeface: **Not Today, AI** by Tommaso Sorchiotti. See [Support/Fonts/LICENSE.txt](Support/Fonts/LICENSE.txt).

Claude and Claude Code are products of Anthropic.

## License

The source code is released under the [MIT License](LICENSE). The typeface has its own terms, in [Support/Fonts/LICENSE.txt](Support/Fonts/LICENSE.txt).
