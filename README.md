# Claude Bar

Claude on your Mac's Touch Bar. Claude Bar adds a **Claude** button to the Touch Bar's
Control Strip, next to volume and brightness, so it's one tap away in every app.

Tap it and the Touch Bar shows four actions:

| Action | What it does |
|---|---|
| **Ask** | Opens a floating panel where you type a question. |
| **Explain** | Explains the text on your clipboard. |
| **Summarize** | Summarizes the text on your clipboard in a few bullet points. |
| **Improve** | Fixes the grammar, spelling and clarity of the text on your clipboard. |

Answers stream into the floating panel, where **Copy Answer** puts them back on your
clipboard. For Explain, Summarize and Improve, copy some text first (⌘C), then tap the action.

## Other ways in

Claude Bar works without a Touch Bar too:

- **Menu bar:** click the ✦ icon for the same actions, plus settings.
- **Keyboard:** press **Control-Option-Space** from any app to open the panel.
- **In the panel:** ⌘Return asks, Escape stops an answer, ⇧⌘C copies the answer.

## Accessibility

- Every Touch Bar button, menu item and control has a VoiceOver label.
- VoiceOver announces when Claude starts and finishes answering, and reads any error.
- Everything in the panel can be reached and used from the keyboard.
- Text follows the system font size, and the panel can be resized.

## Install

Requires macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`).

```bash
./scripts/build-app.sh --install
open ~/Applications/"Claude Bar.app"
```

On first use, choose **Set API Key…** from the menu bar icon and paste an Anthropic API key
from [console.anthropic.com](https://console.anthropic.com). It's stored in your login
Keychain. If the app is started from a shell, `ANTHROPIC_API_KEY` also works.

To start Claude Bar automatically, choose **Open at Login** from the menu.

## How it works

- Calls the Claude Messages API with streaming, using `claude-opus-5-5` at `medium` effort.
  There's no official Swift SDK, so `ClaudeClient.swift` talks to the HTTP API directly.
- Server-side fallbacks are on (`fallbacks: "default"`): if a safety classifier declines a
  request, the API retries it on a fallback model in the same stream. If every model
  declines, the panel says so and discards the partial answer.
- Each request is a single question; Claude Bar doesn't keep a conversation history.

### About the Touch Bar button

macOS has no public API for adding a button to the Control Strip. Like other Touch Bar
tools such as MTMR and Pock, Claude Bar uses private AppKit and DFRFoundation calls,
looked up at runtime (`SystemTouchBar.swift`). A macOS update could remove them. If that
happens the app keeps running, and the menu bar icon and keyboard shortcut still work.

## Project layout

```
Sources/ClaudeBar/
  main.swift            App entry point
  AppDelegate.swift     Menu bar item, keyboard shortcut, Open at Login
  SystemTouchBar.swift  Control Strip button and its expanded Touch Bar
  AskPanel.swift        Floating panel and its own Touch Bar
  AskView.swift         Panel UI and API key sheet (SwiftUI)
  AskModel.swift        Runs requests and tracks status
  ClaudeClient.swift    Streaming Claude API client
  QuickAction.swift     The four actions and their prompts
  KeychainStore.swift   API key storage
  HotKey.swift          Global keyboard shortcut
Resources/Info.plist    App bundle metadata
scripts/build-app.sh    Builds and installs the .app
```
