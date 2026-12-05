# Design archive

These are the original working materials. English captions below describe the earlier Russian-language boards. The main README links to the native implementation and the final demo.

| Study | Question or observation |
| --- | --- |
| [Post dictation](studies/dictation.png) · [motion test](studies/dictation-motion.gif) | Can the author speak the rest of a paragraph at the cursor? The sample describes meeting by the river. |
| [AI editing sheet](studies/ai-sheet.png) | Early exploration of asking AI to change a passage after dictation. |
| [Keyboard and toolbar](studies/chat-dictation-keyboard.png) | The draft describes a meeting point. How much text remains visible above the keyboard? |
| [Microphone placement](studies/chat-dictation-placements.png) · [field width](studies/chat-text-width-options.png) | Compare a permanent microphone with locating the action at the cursor. |
| [Voice recording](studies/telegram-native-recording.gif) · [transcription](studies/telegram-native-transcription.gif) | Native Telegram references for voice feedback. |
| [Primary control](studies/telegram-primary-dictation.gif) · [caret menu](studies/telegram-caret-menu-dictation.gif) · [dark stop control](studies/telegram-dark-stop.png) | Early chat controls and the iterations that preceded the inline stop square. |
| [Words in the post editor](studies/telegram-post-dictation-words.gif) | Inspect the live transcript as recognition results change. |
| [Lighthouse motion storyboard](studies/lighthouse-motion-study.mp4) | Composited timing study used before the end-to-end native recording. |
| [Original motion comparison](../docs/media/dictation-motion-curves.png) | Historical chart. Horizontal axis is elapsed transition time. Vertical axis is distance travelled. Blue is the chat voice-card curve, orange the story-opening reference, grey the previous editor movement. |

## Try the earlier parallel-input variant

Use a separate clean checkout at the same upstream base specified in the [iOS guide](../ios/README.md). Apply [parallel-input.patch](parallel-input.patch) on its own with `git apply`. This preserves the iteration that allowed broader simultaneous editing before the focused toolbar experiment. The [decision log](../docs/decisions.md) records the observed behavior and its trade-offs.

## Earlier recordings

The [first framed walkthrough](../media/lighthouse-native-demo.mp4) and its [continuous simulator capture](../media/lighthouse-native-screen.mp4) show an earlier build. The [submission video](../submission/dictation-for-telegram-ios.mp4) shows the final waveform handoff and photo sequence.
