# Hop Studio

The level editor. Double-click **`Hop Studio.bat`** in the project folder to open it.
Save your work as a `.hopstudio` project and reopen it any time. When a level is ready, use **Export .zip…** and send that one file.

## Song tab
- **Title, Level id, BPM, Beat 1 starts at** (seconds into the audio where beat 1 lands), **Count-in**.
- **Cast:** which character is the teacher and which is the player.
- **Music stems:** instrumental, teacher vocals, and the player's whole take. Bounce them all from the same start point. Use WAV if you want to see waveforms on the Chart tab.
- **Bad / Terrible instrumentals (optional):** worse-sounding versions of the instrumental for those modes. The modes are Dope (needs freestyle), Good, Bad and Terrible; Good and Dope use the main instrumental. They run in lockstep and crossfade when the mode changes, so bounce them from the same start point at the same length. On the Chart tab, the Good / Bad / Terrible picker next to "Hear" chooses which one you hear.
- **No chopping needed:** each player note sings its own slice of the whole take, from that note up to the next player note (or the end of the player's half). Back-to-back on-time hits play as one unbroken take.
- **Extra vocal clips (optional):** only for sounds that aren't in the take, like freestyle ad-libs. A note can swap one in on the Chart tab.
- **Freestyle pools:** extra clip names each button cycles through when pressed between chart notes. Leave a button empty to reuse the take slices charted on that button.

## Characters tab
Name, name-plate color, typing speed, five vowel sounds (or **Fill vowels from folder…**), voice tuning, and a **Test voice** button. Add a portrait per emotion, and add custom emotions (angry, smug…) as needed.

## Dialogue tab
Pick or add a cutscene (`intro` plays before the stage, `outro` after a clear). Add steps:
**Line** (speaker, expression, side, typing speed, text), **Enter**, **Exit**, **Wait**, **Background**.
Select text and use the effect buttons (Wave, Shake, Rainbow, Color, Bold). Double-click a step, or use **Preview**, to watch it in the real dialogue box.

## Chart tab
1. Make sure the bar lines line up with the waveform. If they drift, fix the BPM; if they're shifted, fix "Beat 1 starts at".
2. Click the **Phrases** row to add a phrase. The orange half is the teacher's call, the blue half is the player's response. Drag a phrase to move it; set its length in the inspector.
3. Pick a button (1–6 or the N E S W L R buttons) and click in a lane to place notes, only where you want presses. Drag notes to move them, right-click to delete, Alt+←/→ to nudge.
4. Put each player note right where its word starts. The blue bar under a note shows the slice it sings; set **Slice length** in the inspector to cut one short.
   - **Pickups:** a player line can start up to one beat early (like "I'll" in "I'll wax those back floors"). Click in the Player lane over the last beat of the teacher's half, or set "Beat in half" below 0. In game it shows on the end of the teacher's bar with a blue "YOU!" ring.
5. **Play** (Space) with "Whole take" off and "Player notes" on to hear a perfect run. **Record taps** lets you tap notes in live with the game controls.

**Ctrl+Z** undoes, **Ctrl+S** saves. **Check Level** lists anything missing before you export.
