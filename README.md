# Draft Dictation for Telegram iOS

Start a message with the keyboard. Hold at the cursor and choose **Dictate** to finish the thought aloud. If the message grows into a post, expand the editor and keep talking. The next words land in the same draft.

[Watch the Lighthouse Walk demo · 20 seconds](media/lighthouse-native-demo.mp4) · [Watch the continuous simulator capture](media/lighthouse-native-screen.mp4)

![The editor microphone opening into a listening bar and returning to the toolbar](docs/media/dictation-post-soft-open.gif)

## Try the interaction

1. Type a few words in a chat. Place the cursor where speech should go, press and hold, then choose **Dictate**. Words appear at the insertion point. The edge of the field responds to your voice.
2. As the field grows, tap the expand control in its upper-right corner. Keep speaking in the post editor. The same session can also follow you back into the chat.
3. Tap the **stop square** to review or edit the draft. Tap **Send** during dictation to send the visible draft and end the session.

In the chat, Stop occupies the emoji button’s slot while the microphone is listening. In the post editor, the microphone opens into a glass waveform across the formatting tools. Send stays within reach on the right.

## Explore the project

| | |
| --- | --- |
| [Native iOS implementation](ios/README.md) | Swift feature files, integration patch, exact upstream revision and build instructions. |
| [Design decisions](docs/decisions.md) | Eleven iterations, the alternatives we tried, observations from the simulator and questions still open. |
| [Browser prototype](prototype/README.md) | An earlier experiment in inserting speech at the cursor. Includes an English voice sample and local recognition. |
| [Design archive](archive/README.md) | Early concepts, native references, motion studies and the parallel-editing variant. |
| [Submission notes](docs/submission.md) | Channel requirements, example repositories and the English caption for the final recording. |

This independent prototype extends the open-source Telegram iOS client. The walkthrough was recorded on an iPhone 17 Pro simulator in Dark Mode. It predates the latest toolbar and word-arrival refinements. The close-up above shows the newer transition.

[Upstream Telegram iOS](https://github.com/TelegramMessenger/Telegram-iOS)
