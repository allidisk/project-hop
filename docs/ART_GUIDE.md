# Art guide: paper cut-out assets

Characters are flat PNG pieces in 3D (Sprite3D), hinged at pivots like a paper puppet.

## Per character (the format Hop uses)
Put everything in `assets/sprites/characters/<name>/`. Every file is the same canvas size (Hop's are 1000×1000) with the character in the same spot:

| file | what |
|---|---|
| `base.png` | full body, front view, **T-pose** (arms straight out, legs apart), blank face |
| `back.png` | the same pose seen from behind (shown when the paper doll spins) |
| `neutral.png`, `frown.png` | the full image with that face drawn in |
| `a.png` `e.png` `i.png` `o.png` `u.png` | mouth shapes for lip-sync |
| `<face>blink.png` | the same face with eyes closed, for each face above |

Only the face area should differ between the face files. I cut the drawing into puppet pieces (head, torso, arms, legs) with `tools/slice_character.gd`, which seals each cut with ink and a paper border. You don't need to cut anything yourself.

Tips:
- Keep a little gap between the arms and the head/torso, and between the legs, so the cuts are clean.
- The white paper border and dark outline come from your art, so keep drawing them in.
- More face files are welcome (angry, smug, a shout mouth…). They'll become expressions.

## Cutscene portraits
Bust portraits (head + shoulders), transparent PNG, roughly 640×780 or the same aspect ratio, facing **right** (the right-side speaker is mirrored automatically).
Save as `assets/portraits/<character>_<emotion>.png`: `neutral`, `happy`, `surprised`, `sad` to start. Add any other emotions you want and list them in `data/characters.json`.
Any emotion you haven't drawn yet falls back to a placeholder.

## Backgrounds
Separate PNG "flats" per depth layer (far hills, mid bushes, near props) so they can be staggered like a pop-up book.

## Audio
Songs as `.ogg`, plus the BPM and (if known) where beat 1 lands. Call/response voice clips per note are optional.
