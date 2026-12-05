# Dictation for Telegram iOS

Start a message with the keyboard. Hold the cursor and choose **Dictate** to finish the thought aloud. If the message grows into a post, expand the editor and keep talking.

[![Keep Talking — dictation in chat and in the post editor on iPhone](media/keep-talking.gif)](submission/dictation-for-telegram-ios.mp4?raw=true)

[Watch the full-resolution demo · 23 seconds](submission/dictation-for-telegram-ios.mp4?raw=true) · [Download the iOS source](submission/dictation-for-telegram-ios-source.zip?raw=true)

## Try the interaction

1. Type a few words in a chat. Place the cursor where speech should go, press and hold, then choose **Dictate**. Words appear at the insertion point. The edge of the field responds to your voice.
2. As the field grows, tap the expand control in its upper-right corner. Keep speaking in the post editor. The same session can also follow you back into the chat.
3. Tap the **stop square** to review or edit the draft. Tap **Send** during dictation to send the visible draft and end the session.

In the chat, Stop occupies the emoji button’s slot while the microphone is listening. In the post editor, the microphone opens into a glass waveform across the formatting tools. Send stays within reach on the right.

## Explore the project

| | |
| --- | --- |
| [Native iOS implementation](ios/README.md) | Swift feature files, integration patch, exact upstream revision and build instructions. |
| [Design decisions](docs/decisions.md) | Twelve iterations, the alternatives we tried, observations from the simulator and questions still open. |
| [Browser prototype](prototype/README.md) | An earlier experiment in inserting speech at the cursor. Includes an English voice sample and local recognition. |
| [Design archive](archive/README.md) | Early concepts, native references, motion studies and the parallel-editing variant. |
| [Submission notes](docs/submission.md) | Channel requirements, example repositories and the English caption for the final recording. |

This independent prototype extends the open-source Telegram iOS client. The demo was recorded on an iPhone 17 Pro simulator in Dark Mode. After inserting a photo, the author taps below it and dictates a new paragraph. The session stops with the finished post ready to send.

[Upstream Telegram iOS](https://github.com/TelegramMessenger/Telegram-iOS)
