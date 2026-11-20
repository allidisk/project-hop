# Level 1: Overnight Maintenance, art checklist

Every file below already exists as a placeholder I drew. To replace one, **save your PNG over it with the same name**. Nothing else needs changing. The game sizes each prop by its height in the world, so you can draw at any resolution. Keep roughly the same proportions (width:height) as the placeholder, or the prop will come out wider or narrower.

- Transparent background, with the same ink outline and white paper border as the characters. If you forget the border, `tools/add_paper_border.gd` can add it. Ask me to point it at a folder.
- "Pin point" is where the prop attaches in the world. For most props it's the **bottom centre** (it stands on the floor or a shelf), so leave no empty space under the feet or base.
- The placeholder generator (`tools/make_library_art.gd`) never overwrites an existing file, so your art is safe.

## Held tools: `assets/sprites/props/tools/`

These pop into a character's hand during a cleaning move. Draw each **upright**: top of the tool at the top of the image, as if it were leaning on a wall. The hand grabs the **grip** spot. If your art moves the grip, tell me where it is and I'll update `scripts/paper/actions.gd`.

| File | Placeholder size | Grip (from top-left) | Height in game | Used for |
|---|---|---|---|---|
| `broom.png` | 90 × 430 | 50% across, 30% down | 1.65 m | Sweep |
| `mop.png` | 110 × 430 | 50%, 30% | 1.65 m | Mop |
| `rag.png` | 130 × 100 | 50%, 40% | 0.34 m | Wipe |
| `towel.png` | 130 × 190 | 50%, 10% (hangs from the hand) | 0.6 m | Dry |
| `spray_bottle.png` | 140 × 230 | 43%, 52% (the handle) | 0.5 m | Spray |
| `trash_bag.png` | 210 × 240 | 50%, 9% (the knot) | 0.72 m | Bag |
| `book.png` | 150 × 190 | 50%, 84% (held from below) | 0.44 m | Sort |
| `buffer.png` | 260 × 440 | 50%, 9% (handlebar) | 1.45 m | Wax (floor buffer) |

## The library set: `assets/sprites/sets/library/`

### Back wall and windows
| File | Placeholder size | Pin point | Size in game | Notes |
|---|---|---|---|---|
| `wall.png` | 1200 × 360 | bottom centre | 24 m wide, 7.2 m tall | Wallpaper plus wood panelling along the bottom. No border; it fills the back. |
| `window.png` | 240 × 420 | bottom centre | 3 m tall | ×3. Arched, with the night sky painted in the panes. |
| `moon.png` | 160 × 160 | centre | 0.95 m | Sits in the middle window and sways on the beat. A sleepy face is fun. |
| `smudge.png` | 90 × 70 | centre | ~0.4 m | ×6, grime on the side windows. **Spray** hits clean them. No border. |
| `clock.png` | 260 × 260 | centre | 0.95 m | Wall clock face. The hands are separate files. |
| `clock_hour.png` | 30 × 80 | bottom centre = clock centre | 0.27 m | Drawn pointing **up** (12 o'clock). |
| `clock_minute.png` | 24 × 110 | bottom centre = clock centre | 0.38 m | Drawn pointing up. The clock runs from 9:14 PM to 5:00 AM over the song. |
| `sign_quiet.png` | 360 × 150 | bottom centre | 0.55 m tall | "QUIET PLEASE". Jumps every bar and droops when you rank down. |
| `poster_read.png` | 230 × 310 | bottom centre | 1 m | Wall poster, far left. |
| `poster_overdue.png` | 230 × 310 | bottom centre | 1 m | Wall poster, far right. My placeholder joke: "OVERDUE? WE KNOW." Change it to anything. |

### Furniture
| File | Placeholder size | Pin point | Height | Notes |
|---|---|---|---|---|
| `bookshelf.png` | 400 × 560 | bottom centre | 3.2 m | ×4 across the back. Slightly curled paper. |
| `owl.png` | 160 × 180 | bottom centre | 0.62 m | Perched on a shelf and head-bobs. Gets bouncier the better you're doing. |
| `lamp.png` | 150 × 360 | **top centre** (hangs from the cord) | 1.7 m | ×3 hanging lamps that swing. The glow is added by the game. |
| `table.png` | 440 × 210 | bottom centre | 1 m | Reading table, left side. |
| `desk_lamp.png` | 130 × 160 | bottom centre | 0.55 m | On the table. |
| `book_cart.png` | 360 × 300 | bottom centre | 1.2 m | Right side. |
| `cat.png` | 190 × 120 | bottom centre | 0.42 m | Sleeps on the cart. Wakes up and bops when you hit DOPE. |
| `bucket.png` | 200 × 200 | bottom centre | 0.68 m | Mop bucket next to Hop. |
| `sign_wet.png` | 180 × 270 | bottom centre | 0.75 m | "CAUTION WET FLOOR". Pops up after the first good **mop** hit. |

### Mess (cleaned up by good hits)
| File | Placeholder size | Pin point | Height | Cleaned by |
|---|---|---|---|---|
| `dust.png` | 120 × 90 | bottom centre | 0.3 m | **Sweep**. ×6 dust bunnies with little eyes. They hop on the beat. |
| `spill.png` | 220 × 90 | centre | 0.5 m | **Mop**. ×3. Lies flat on the floor, so draw it as seen **from above**. No border. |
| `table_smudge.png` | 90 × 34 | centre | 0.14 m | **Wipe / Dry**. ×4 on the tabletop. No border. |
| `book_pile.png` | 150 × 110 | bottom centre | 0.42 m | **Sort**. ×4 messy stacks. |
| `trash_pile.png` | 160 × 100 | bottom centre | 0.45 m | **Bag**. ×4 crumpled paper, cans and so on. |
| `sparkle.png` | 70 × 70 | centre | ~0.2 m | The "clean!" twinkle. Also bursts off the floor on **wax** hits. No border. |

Wax hits also make the floor shine brighter. That's a colour change on `floor.png`:

| File | Size | Notes |
|---|---|---|
| `floor.png` | 256 × 256 | **Tiling** floor texture (it repeats), each tile about 1.6 m. No border. The edges must line up seamlessly. |

### Cutscene backgrounds (full screen, no border)
| File | Placeholder size | Scene |
|---|---|---|
| `bg_hop_room.png` | 960 × 540 (draw at 1920 × 1080) | Hop's bedroom at night, alarm clock reading 9:14 |
| `bg_library_door.png` | 960 × 540 (1920 × 1080) | Outside the library at night |
| `bg_library_dawn.png` | 960 × 540 (1920 × 1080) | Inside the library at sunrise (outro) |

## Still missing (not placeholders yet)

- **Dialogue portraits for Hop and Binn.** The cutscenes use the moods `neutral`, `happy`, `surprised` and `sad`. Until real portraits exist, the game draws simple stand-in faces. Add the PNGs on Hop Studio's Characters tab (one per mood) and send me the zip, or drop them in a folder and tell me where.
- **Binn's vowel sounds** for his dialogue babble (`a`, `e`, `i`, `o`, `u`). He's synthesized for now.
- **Frown face for Binn** (optional). Hop has one; Binn just keeps his neutral face on a miss.

## Cleaning moves (for reference)

Each move swings between two poses on repeated hits, with its tool in hand:

| Move | Tool | Buttons in the chart |
|---|---|---|
| Sweep | broom | ◀ |
| Mop | mop | ▼ |
| Wipe | rag | ▶ |
| Dry | towel | ▲ |
| Spray | spray bottle | R R |
| Bag | trash bag | L L |
| Sort | book (reach up to a shelf) | ▲ ▶ |
| Wax | floor buffer | ▼ ◀ |
| Cheer | — | "Good job me" line |
| Point | — | Binn's intro and bridge raps |

If you want a character to do a move differently, I can give them their own version (`sweep_a` / `sweep_b` in their rig poses) without changing the other one.
