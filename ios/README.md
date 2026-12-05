# Native implementation

The package targets Telegram iOS 13.5 at commit `4334a025cfdfcbf10ed5d98d5f07914797e7c19f`. It includes four new Swift files in their upstream directory layout and a patch for the 23 existing Swift and Bazel files they integrate with. The packaged development snapshot is `50053de4002493867179019b485c4a538b3f3493`.

## Apply to a clean checkout

Start in the directory containing `ios/` after extracting the source ZIP or cloning the repository. The commands below put the upstream checkout next to it.

```sh
concept_dir="$PWD"
git clone https://github.com/TelegramMessenger/Telegram-iOS.git ../Telegram-iOS-dictation-build
cd ../Telegram-iOS-dictation-build
git checkout --detach 4334a025cfdfcbf10ed5d98d5f07914797e7c19f
git submodule update --init --recursive
git apply --check "$concept_dir/ios/Integration/telegram-ios.patch"
git apply "$concept_dir/ios/Integration/telegram-ios.patch"
cp -R "$concept_dir/ios/Feature/submodules/." submodules/
```

Use the toolchain pinned in Telegram’s `versions.json`. Follow its compilation guide to supply your own application settings and signing configuration, generate the project and run the Telegram target. This feature uses the client’s existing speech settings, supported-device checks, recognition models and microphone permissions. Use a regular editable chat with live text enabled. The expand control appears when the rich-text input is available and the field is tall enough.

[Pinned toolchain](https://github.com/TelegramMessenger/Telegram-iOS/blob/4334a025cfdfcbf10ed5d98d5f07914797e7c19f/versions.json) · [Upstream build and app configuration](https://github.com/TelegramMessenger/Telegram-iOS/blob/4334a025cfdfcbf10ed5d98d5f07914797e7c19f/README.md)

## Read the code

| File | Responsibility |
| --- | --- |
| [ChatInputCaretDictation.swift](Feature/submodules/TelegramUI/Components/Chat/ChatInputDictation/Sources/ChatInputCaretDictation.swift) | Tracks the insertion range, applies partial recognition results and transfers a live session between text inputs. |
| [ChatDraftDictation.swift](Feature/submodules/TelegramUI/Components/Chat/ChatTextInputPanelNode/Sources/ChatDraftDictation.swift) | Connects the session to the chat field, glow, word feedback and send control. |
| [RichTextDictationBar.swift](Feature/submodules/TelegramUI/Components/RichTextAttachmentScreen/Sources/RichTextDictationBar.swift) | Lays out the editor’s waveform and stop target, and animates the transition to and from the formatting tools. |
| [ChatCaretDictationControl.swift](Feature/submodules/TelegramUI/Components/Chat/ChatInputDictation/Sources/ChatCaretDictationControl.swift) | Compact listening control developed during the earlier editor iterations. |
| [Integration patch](Integration/telegram-ios.patch) | Caret menu, toolbar placement, editor handoff, transient text rendering, send handling and build targets. |

## Exercise the handoff

Begin with a typed draft and start dictation from the caret menu. Expand the editor while speech is arriving, then return to the chat. A new phrase should continue at the insertion point. Stop, reopen the editor and check that the microphone stays idle. In a separate test chat, sending while dictating should complete the message and end the session.

For repeatable simulator takes, debug builds accept a 16 kHz mono WAV via the launch environment variable `TG_DICTATION_REPLAY_CLIP`. Set `TG_DICTATION_CANDIDATES=en-US` for the English take. The recorded voice then drives the same recognition and UI path. Launch normally to use the microphone again.
