# Why dictation works this way

We began with two ideas for writing a post by voice. One was to ask AI to revise what we had written. The other was to pick up a sentence halfway through and speak the rest. We chose the second because we could observe a simple outcome: did the words land at the cursor, and could the author keep editing?

## 1. Start inside the post editor

We placed a microphone immediately to the left of Send. This gave us an existing document, a real insertion point and the editor’s native theme. Someone could stop, correct a word and carry on typing. Voice commands such as “shorten the second paragraph” could wait.

The first native implementation was development revision `ad6926e`. We did not measure adoption of iOS system dictation or compare recognizer accuracy.

## 2. Give the chat field its width back

An always-visible microphone between emoji and Send made dictation easy to find. It also took space from every typed message. A few characters could push a short message onto a second line.

We moved **Dictate** to the edit menu at the cursor. The gesture identifies the insertion point and returns that horizontal space to typing. It costs an extra tap and depends on people discovering the menu. Discoverability with first-time users remains an open question.

The persistent microphone and field glow appeared in `b6a7269`; the caret menu followed in `d16ceb6`. [Placement and width studies](../archive/README.md)

## 3. Give Stop and Send distinct outcomes

Stop ends voice input and leaves the draft available for review. Send commits the whole visible draft and ends the session. Expanding the draft into a post keeps the recognizer running.

We used the glowing field edge and progressive word appearance from Telegram’s voice transcription as feedback. A running timer competed with the sentence being written. We also dropped a nearby control that would discard the entire take: an accidental tap could erase a paragraph. Removing a large passage now takes a conventional text edit. The handoff and preserved send action landed in `9823039`.

## 4. Try speaking and editing at the same time

In one version, the author could type, move the cursor and insert emoji while speaking. In the simulator we inserted a potted-plant emoji between two phrases. It survived the recognizer’s revisions, and the next words appeared after it. Opening the attachment picker stopped listening and retained the draft. The destination for speech was no longer visible on that screen.

That experiment exposed a harder interaction. Recognition can revise a phrase at the same instant someone moves the cursor or changes the document structure. We established that mixed input was possible, but did not measure how frequently people need every tool during a take. The earlier implementation is preserved as a standalone patch at revision `1261541`. [Parallel-input variant](../archive/parallel-input.patch)

## 5. Reduce the number of simultaneous controls

**In chat**, a small stop square takes the place of the emoji button. Typing remains available. Opening Telegram’s emoji or sticker panel now takes an extra step during a recording, while the field keeps its width and the floating stop button can go away.

**In the editor**, the recording bar temporarily occupies the formatting row. Send remains on the right. To add a list, table or attachment, stop and use the toolbar. Existing document structure stays editable. You can place the cursor in a table cell before speaking.

On the iPhone 17 Pro simulator we typed during a take, stopped and recovered the emoji button. The expanded editor received the active take. Return created a second item in a numbered list. In a table, the first phrase remained in the left cell and speech after a tap appeared in the right cell.

The questions for a walkthrough are whether people find the small square, understand how to recover the formatting controls and consider the quieter toolbar worth the extra step. This branch of the experiment began in `f231eba`.

## 6. Put the motion in the listening bar

The first bar used accent-coloured strokes and a button labelled **Stop**. In the next version, loudness controlled the stroke height and field light. A square echoed the chat’s stop control. A larger touch target made it easier to hit.

The editor’s send arrow stays still. The bar already shows that speech is arriving. A second pulse on Send might suggest that tapping it controls the microphone. That is a design hypothesis; ask someone watching what they expect the arrow to do. [Early toolbar study](media/dictation-post-toolbar.png)

## 7. Keep the accent near the newest speech

A full row of coloured strokes and a bright background under the square drew attention away from the words. We kept the square’s touch target and removed its backing. Only the newest voiced strokes carried accent colour in this iteration. As the wave moved left the colour fell away, and pauses read as grey dots. The edge retained its light. Development revision `fa36b96` records this stage.

## 8. Open the bar from the microphone

The microphone and stop square share a centre point. The right edge of the glass stays under the finger while the left edge opens across the tools. The strokes reveal behind the moving edge and keep their width. Send stays in place. Stop reverses the movement.

We first tried the spring used by Telegram voice input, with about 460 ms to open and 420 ms to return. Reduce Motion switched the controls immediately.

## 9. Let light pass through the wave

Opaque grey strokes became dark notches when the blue highlight passed beneath them. We switched to translucent white ink in Dark Mode and translucent black in Light Mode. In the dark version, opacity rises from 34% to 62% toward the newest edge. The light behind the ink carries the theme colour, and loudness controls height.

On the dark simulator capture the highlight travels beneath the strokes, pauses produce dots and Stop returns to the same microphone. The middle of the pause was shortened in this study. Both transitions play at device speed. [Recorded transition](media/dictation-post-transition.gif)

## 10. Let the instruments reappear in sequence

When all the tools returned at once, the bar appeared to slide away. We anchored the right edge at the microphone and used the actual visible toolbar icons at their current positions. During the return, AI appears first, followed by add, list, table, attachment and emoji. The square becomes the microphone last. Send sits outside the transition.

An intermediate version shortened opening from 460 ms to 220 ms and closing from 480 ms to 240 ms. The chat voice card’s Bézier curve, with control points (0.25, 0.20) and (0.15, 1.00), covers about 52% of the distance in the first quarter and 86% by halfway. That let the icons yield just before the glass reached them. The story-opening transition in the chat list offered a similar reference. [Glass merge capture](media/dictation-post-glass-merge.gif)

## 11. Soften the opening and settle each word on its baseline

At 220 ms, the opening felt abrupt over the width of the editor. The current snapshot opens in **310 ms** with control points (0.30, 0.08) and (0.30, 1.00). Closing keeps the **240 ms** chat voice-card curve. Both are shown below on the same normalized time axis.

![Distance travelled over normalized time for the opening and closing edges](media/open-and-close-curves.svg)

New words start 1.5 pt below the line and rise over 400 ms in both editors. In the first recording the temporary glyphs could finish about 2.7 pt below the committed text. We aligned them to the font baseline. Across three matched words in the next recording, the endpoint difference was below 0.05 pt. This is a measurement of those frames.

The session now transfers in both directions. We tried starting from the chat menu and from the editor microphone on an iPhone 17 Pro simulator using test speech. In both paths, words continued after returning to chat. After an explicit Stop, reopening the editor kept the microphone idle. [Softened opening and return](media/dictation-post-soft-open.gif)

## 12. Carry the waveform into the post editor

The first frames of the expanded toolbar used to show a flat line while someone was already speaking. The session now keeps recent microphone levels during the transition. When the editor opens, it draws that history immediately and appends the next sound at the right edge. Starting a fresh dictation from the editor begins a new waveform.

In the iPhone 17 Pro simulator recording, 26 of 49 visible strokes already showed a peak on the first measured frame after the handoff. The next frames show those strokes moving left as speech continues. [Waveform handoff study](media/dictation-wave-handoff.gif)
