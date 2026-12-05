# Browser prototype

This first experiment asks whether a spoken phrase feels like part of an existing paragraph. Put the cursor in a paragraph, click the microphone and speak. **Try a voice sample** runs an English recording through the same recognition path. Stop leaves the result in the draft. Undo removes one dictation session, and the paper plane opens a local preview.

## Run locally

From the repository root, install Python 3 and the whisper.cpp command-line tools. On macOS with Homebrew:

```sh
brew install whisper-cpp
mkdir -p prototype/models
curl -fL https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base-q5_1.bin -o prototype/models/ggml-base-q5_1.bin
python3 prototype/server.py
```

Open [the local editor](http://127.0.0.1:8769). To reuse an existing model, set `WHISPER_MODEL` to its path. Audio travels to a loopback-only server as mono PCM. The server runs whisper.cpp locally and updates provisional text as each phrase develops. The browser keeps the draft in local storage.

The toolbar layout and raster icons come from Telegram iOS 13.5. The three-bar microphone response uses the native spring parameters. Formatting and AI icons show the original design context. The working controls cover text entry, dictation, undo, redo and preview. The bundled sample speaks the first part of the Lighthouse Walk script.
