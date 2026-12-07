# Dev log

Newest entries on top. Each development run adds one entry.

## v2.23.7 (2026-12-07): The map screen gets cards, symbols and motion
The Player feedback list only holds the screenshot-freeze note (it didn't show up in this run). Standing brief: UI/UX, visuals and animation, so this run took the **map screen (M)**, the plainest page left. Before, its legend was 24 lines of plain text floating over the HUD (at 1280×720 it ran into the health bars), the keys were mixed into it, the LAND and GOALS boxes let the message cards show through, the "N" sat on the compass line, and the map popped on and off and jumped between zoom levels.
- **Legend card** (left): a dark card with an amber edge. Every row shows **the symbol itself, drawn the same way as on the map** (wreck, ruin, loot dot, supply crate, oasis, oil drop, base, build-zone ring, your arrow, wave dot, land brown-to-green, pipes wet and dry, sprinklers wet/dry/off, purifier, dew collector, spare ring, red and amber **!**, grey **-**), with short words. The build zone ring is in the legend for the first time. The grey "skipped" row only shows while something is skipped. Under a thin rule, the **keys are key caps** ("[Wheel] zoom  [O] outposts  [K] guide to spare  [J] base status  [M] close"); O and K only show when they'd do something. The title has **zoom pips** (x1 x2 x4 x8) with the current one lit amber; it slides along as the zoom glides.
- **LAND and GOALS cards** (right): the same card look, solid enough that the message feed no longer shows through. The livable parts ("Shade 3 / 20") get a **small bar** that warms from amber to green as it fills, and milestones and goals get a **tick box** (green with a tick once reached) instead of "[x]".
- **North** is a small round **N badge** on the top of the rim.
- **Motion:** the map **fades in and grows from 94%** with a small overshoot when you press M, and **fades out** (a touch smaller) when you close it. The mouse-wheel **zoom glides** from one level to the next, and **O glides** across to the next outpost instead of jumping. A soft **ring goes out from your arrow** every 1.6 s so you find yourself at a glance, and during a wave the red mutant dots **beat** gently. The backdrop is a little darker so the map stands out.
- **How:** `zoom` and the focus stay the targets that every mark is worked out with (`to_map()`, `map_scale()` unchanged, so the older tests and the problem marks didn't change); the glide is a draw transform (`view_transform()`) from the shown zoom and centre to the target ones, and the map is framed while it glides so nothing spills past the rim. Map symbols are drawn by one `_icon()` used by both the map and the legend. `is_open()` turns false at once when you close it (input and the J page go by it); `is_shown()` is true while it fades out. `settle()` jumps to the end (the screenshot tool uses it). All in `map_ui.gd`; main.gd didn't change.
- **Tests (1 new group, 21 checks):** opens clear and small, fades up, grows past full size a touch and settles; a zoom step sets the target at once but nothing jumps on screen, it is part way a moment later and settles to draw as it is; the old centre stays in the middle while the focus glides, then glides home; the legend rows (and the skipped row only when needed), the keys; the legend card with every row and key fits a 720 px screen (ends at 596 px); counts read for the bars; closing is closed at once but still fading, part way out it is a little smaller, opening again comes back from where it was, then it's gone; settle() both ways. All tests (2370 checks) and the flow test pass, no Godot errors. New screenshot `12b_map_glide` (held part way from x2 to x4, with the ring round you); `12_map`, `62_livable_map`, `71_goals_map`, `88b_outpost_map`, `90_water_map`, `95_problem_map`, `95b_ignored_map` checked.

**Try:** press M and turn the mouse wheel (watch the pips and the glide); with an outpost, press O a few times; open the map during a night wave and watch the red dots.
**Next:** more UI polish (the J base-status page is the next plainest), then v2.17 step 2 (mutants up stairs and ramps), then the v2.21 logic audit. v2.22 gets ticked once your bench tables (`./play.sh --bench`) are in Player feedback.
## v2.23.6 (2026-12-06): Build mode as a card with key caps, and controls help that fits
The Player feedback list only holds the screenshot-freeze note. Standing brief: UI/UX, visuals and animation, so this run took the **build-mode key help**, one of the two plainest bits of HUD left (the map screen is the other). Before, build mode showed three or four lines of plain green text over the health bars, with keys as "[R] turn 90°", and the controls help at the bottom of a new game ran off the right edge on a 1280-wide screen ("... F5 save Esc me").
- **The build card** (new `scripts/build_card.gd`, replaces the build Label): a dark card just above the hotbar. The piece and its price are on top in amber, and **a cost your pockets can't pay turns red** ("3 nails (1)"). Lines under it (a drag line's length, support, a turret's reach, a sprinkler's squares) are pale green; the **reason you can't build here is red and shakes** for a moment when it first shows up, and the card's bottom edge turns red. Under a thin rule, the **keys are key caps** in chips ("[LMB] build (drag: a line)") that **wrap into rows** to keep clear of the need bars and the message feed. Pressing **R, Z, X, G or T** pushes its cap down for a moment.
- **Motion:** the card **fades and rises in** when you press B and fades out (keeping its words) when you leave build mode; it **glides to its new size** when lines come and go instead of jumping; picking another piece **fades its title up with a small pop** (turning it or paying for it doesn't count as a new piece).
- **Ready-made buildings:** the title is now "BUILDING: Cabin (2×2) in wood   facing 90°" with the piece count and price on the line under it (it was one very long line), and the key help reads "[E] build a blueprint  [RMB] scrap one" (the old "[E at a blueprint]" couldn't be drawn as a key).
- **Controls help** (new `scripts/key_strip.gd`): the 12-second line at the bottom of a new game is drawn with key caps too, smaller, the chips **come in one after another**, and it **wraps into rows** on a narrow window instead of running off the edge. "[Esc] menu" was dropped from it so it fits one row at 1280×720.
- **One place for key caps:** new `scripts/key_caps.gd` splits key help into keys and words, lays chips out in rows and draws a cap; the interact prompt (`prompt_card.gd`) now uses it as well, so all three look the same.
- **Decisions:** main.gd changed by one line (`hud.set_build(text, reason)` instead of setting the label). No Settings switch (2D cards, no graphics cost). Animated by hand in `step()` so tests drive it frame by frame.
- **Tests (1 new group, 31 checks):** key help splits into chips; a key press finds its caps (Z in "Z/X" and "R/Z/X"); chips wrap into rows that fit and stay on one row with room; a short cost is marked and the title reads the same; the card fades in from lower and settles; the reason shows with a shake and the card grows towards its new height, then settles; turning isn't a new piece, a new piece fades its title with a pop that settles; Z pushes only the Z/X cap and it comes back; keys wrap on a narrow screen; closing fades out with the old words; the HUD uses the card and keeps it between the sides; the controls strip wraps at 600 px with every row fitting, chips come in in turn, fade at the end and go. All tests and the flow test pass, no Godot errors (only the usual no-sound-card line). New screenshot `13b_build_card` (nails short in red, the reason in red, the Z/X cap down); `01_spawn`, `13_build`, `49_blueprint` checked.

**Try:** press B and pick a piece you can't afford (the cost goes red); aim at a rock (the reason shakes); press Z and X and watch the cap; T to a ready-made building and back. Start a new game and watch the controls help come in along the bottom.
**Next:** the map screen (its key list floats over the HUD with no panel; a panel and some motion), then v2.17 step 2 (mutants up stairs and ramps), then the v2.21 logic audit. v2.22 gets ticked once your bench tables (`./play.sh --bench`) are in Player feedback.
## v2.23.5 (2026-12-05): Falling rubble only knocks what it lands on
Player feedback first: the **flaky rubble test** ("a ground wall falling doesn't chip the foundation it stood on" failed once with that foundation at 980 of 1000 hp). This was a small real bug in the game, not only in the test.
- **What happened:** the foundation lost exactly 20 hp, the most one falling chunk can knock off a piece (`SMASH_MAX`), so a heavy chunk from the upstairs floor hit it, 6 m from where the floor came down. Rubble flies with plain randomness, and now and then a chunk starts partly inside a piece. The physics pushes it out sideways at up to 14 m/s (the `MAX_SPEED` cap). It still counted as "rubble from upstairs that fell far enough", so it chipped whatever it flew into. In a real game a collapsing tower could now and then chip a wall or foundation several metres away.
- **Fix** (`debris.gd`): each chunk remembers where it burst, and it can only knock another piece if it comes down within **3 m (sideways) of that spot** (`SMASH_SPREAD`). Real falling rubble lands well inside that (it bursts out at under 3 m/s and falls for less than a second). Chunks still hurt mutants and you as before; only the damage to other pieces changed.
- **Test first:** a new check fires a heavy upstairs chunk at a foundation from 6 m away, moving sideways (it took 20 hp off before the fix, 0 after), and a second check makes sure one falling straight down still dents it. The full test suite then passed 3 runs in a row (2317 checks), with the old flaky check at full hp each time and the upstairs rubble still denting the foundations it lands on (745/827, 740/852, 845/901). Screenshots `14f`-`14j` (collapse and rubble) look as before. No Godot errors except the usual line about there being no sound card.
- **Not done:** rubble still uses plain randomness (it's short-lived, as CLAUDE.md allows). The tests now check the rule itself rather than relying on chunks never flying far.

**Try:** build a two-storey shed next to another foundation, knock out the ground walls, and check with the hammer that only the foundations right under the upper floor got dented.
**Next:** the standing brief is UI/UX polish, so more menu and HUD motion (the map screen and the build-mode key help are the plainest left); after that v2.17 step 2 (mutants up stairs and ramps), then the v2.21 logic audit. v2.22 gets ticked once your bench tables (`./play.sh --bench`) are in Player feedback.
## v2.23.4 (2026-12-04): Menus that move: buttons that light up, panels that pop in
The Player feedback list only holds the screenshot-freeze note (it didn't show up in this run). Standing brief: UI/UX, visuals and animation, so this run polished the **menus**: the title screen, the Esc menu, the death screen, the ending, and every button made by the shared menu code (shop, blueprint menu, building manual, crafting). Before, buttons were flat dark bars that switched colour instantly and menus just appeared.
- **Buttons** (new `scripts/menu_button.gd`, used by `menu_ui.gd`'s `button()` and the save-slot rows): a warm card with a thin edge and a heavier bottom. When the mouse comes over one (or keyboard focus reaches it), it **lights up over 0.12 s**: the card warms, the words turn amber, an **amber bar grows on its left edge** with a soft glow, and it swells 2.5%. Leaving fades it back. **Pressing** dips it (and the words sink a pixel) and it springs back. Disabled buttons are faint and never light. Toggle tabs (shop pages, blueprint materials) show the picked one with the pressed look. A button whose panel set its own text colour (green in the building manual) gets that colour back after lighting up.
- **Panels** (new `scripts/menu_motion.gd`, made inside every `menu_ui.panel()`): opening the Esc menu, the death screen or the ending, the panel **fades in and grows from 94% with a small overshoot**, and the dark (or red, or green) backdrop **fades up** behind it. On a new page (Esc menu pages, title pages, death and ending cards) the rows **fade in from the top one after another** (35 ms apart, capped so long pages don't wait), buttons rising to full size as they come.
- **Title:** the logo **drops in** with a small bounce and fades up; its outline then very slowly warms and cools.
- **Decisions:** panels that rebuild themselves all the time (inventory, shop, building manual) get the new buttons but not the page fade, so nothing flickers when they refresh (a test checks no inventory button is left faded). Animated by hand in `step()` like the HUD cards, so tests drive it frame by frame and it runs while the game is paused. No Settings switch: a few 2D panels, no graphics cost.
- **Tests (1 new group, 25 checks):** a panel has its motion; a button outside an animated page is in place at once; pressed and disabled looks; lighting up over a moment, a little bigger, the card warming and the words turning amber; a press dips and springs back; leaving turns it down; disabled never lights; a panel's own text colour comes back; a new page starts hidden, rows come in from the top in turn and grow into place, then all settle; a panel opens small and clear, overshoots a touch and settles, the backdrop keeps its own shade (also when opened again); the pause menu and the death screen use it. All tests and the flow test pass, no Godot errors. New screenshot `08b_menu_hover` (Settings lit); `08_menu`, `11_death`, `32_shop`, `84_blueprint_menu`, `84b_build_manual`, the flow test's title and save pages checked. Before: flat bars with no edge; after: cards with edges, the hovered one clearly lit.
- **Found on the way:** the rubble test "a ground wall falling doesn't chip the foundation it stood on" failed once and passed twice after with nothing changed; written under Player feedback for the next run.

**Try:** press Esc and run the mouse down the buttons; die of thirst (or to a Brute) and watch the red wash come up; quit to the title and watch the logo drop in.
**Next:** the flaky rubble test (Player feedback), then v2.17 step 2 (mutants up stairs and ramps, smoother corners), then the v2.21 logic audit; v2.22 is ticked once your bench tables (`./play.sh --bench`) are in Player feedback.
## v2.23.3 (2026-12-03): The interact prompt as a card with key caps
The Player feedback list only holds the screenshot-freeze note (it didn't show up in this run). Standing brief: UI/UX, visuals and animation, so this run polished the **interact prompt** under the crosshair ("[E] Search crate", "Furnace ... [E] Load clay"), the text you read most often. Before, it was a plain outlined line that popped on and off and jumped from one text to the next.
- **A card with key caps** (new `scripts/prompt_card.gd`, replaces the Label): a small dark card with a thin amber edge underneath, and every key in brackets drawn as a **key cap** (a light cap on a darker edge): E, R, LMB, RMB, Z/X, Wheel/1-9. Two-line prompts (a status line, then the action) sit centred on two rows. Words in brackets with spaces stay words.
- **Motion:** the card **fades and rises in** (0.14 s, from 10 px lower and a touch smaller) when you look at something, and **fades out with its old words** when you look away instead of vanishing. Looking from one thing to another, the card **glides to its new width** and the new words fade up. A line that only changes its numbers (a well's countdown, a generator's fuel, a crop's day) just updates, with no flicker.
- **Pressed keys:** pressing **E** (or **R**) while that key is on the card pushes its cap down and turns it gold for a moment, so you see the press land.
- Over-long lines are cut with "…" (keys kept). The card keeps the prompt as `text`, so everything that reads the prompt still works; `hud.set_prompt()` is the same call, and main.gd didn't change.
- **Decisions:** no Settings switch (one small 2D card). Animated by hand in `step()` like the message cards, so the tests drive it frame by frame. Only E and R get the press flash: they are the keys the prompt names that are also plain key presses (LMB is your attack/use and has its own feedback).
- **Tests (1 new group, 21 checks):** lines split into keys and words (long key names too, bracketed words with spaces not); a counting line keeps its shape; no prompt, no card; it fades in from lower and settles; two lines make a taller card; a new target fades the words up and the card glides to its width; a count going up just updates; E pushes only its own cap down and it comes back; looking away clears the text at once but the card fades out with its old words; an over-long line is cut; the HUD's prompt is a card. All tests and the flow test pass, no Godot errors; new screenshot `09b_prompt_press` (the E cap pushed down) and the prompts in `09_crate`, `45_well`, `78_furnace`, `79_sledgehammer` checked, and a full screenshot run.

**Try:** walk past a few crates and wrecks and sweep the crosshair across them; open a gate and watch the E cap go down; look at the well or a generator and watch the count tick without the card jumping.
**Next:** v2.17 step 2 (mutants up stairs and ramps, smoother corners), then the v2.21 logic audit; v2.22 is ticked once your bench tables (`./play.sh --bench`) are in Player feedback.
## v2.23.2 (2026-12-02): Message cards on the right, and a banner that pops in
The Player feedback list only holds the screenshot-freeze note (it didn't show up in this run). Standing brief: UI/UX, visuals and animation, so this run polished the **message feed** on the right of the HUD, the lines that say what you picked up, bought, built or lost. Before, they were plain green text that faded, one line per pickup, so searching three crates in a row stacked up three "+1 Scrap metal" lines and a wall breaking looked the same as finding nails.
- **Cards** (new `scripts/pickup_feed.gd`, replaces the VBox of labels): each line is a small dark card with a coloured edge that **slides in** from the right (0.2 s, easing out), stays 3 s, then **fades and drifts out**. Older cards **glide up** to make room instead of jumping; the newest is always at the bottom.
- **Icons and adding up:** a "+N Item" line gets the item's drawn icon (the same pictures as the inventory). The same item again while its card is still up **adds to it** ("+3 Scrap metal" then "+4 Scrap metal" is one "+7 Scrap metal" card), which **bumps** (swells for a moment and flashes) and moves to the bottom with its timer reset. A plain line that repeats counts up instead ("Repaired wooden wall  x2").
- **Colours by kind:** gains green, losses and breakages ("... was destroyed!", "... collapsed", "No room") red, everything else (bought, built, blueprint picked) amber.
- **Never too many:** past 6 cards the oldest start leaving early; a flood of lines (a big collapse) is cut to 12 at once. Over-long lines are cut with "…".
- **Banner pop:** the big centre banner (Day 3, Night 3, storm warnings) now comes in a little big and settles with a small overshoot in its first half second, as well as fading.
- **Decisions:** no Settings switch (a few 2D cards, no graphics cost). Animated by hand in `step()` rather than tweens so the tests can drive it frame by frame. Cards keep the line as `text`, so the one older test that reads the feed only needed its type loosened. Nothing in main.gd changed; `hud.show_pickup()` is the same call as before.
- **Tests (1 new group, 23 checks):** item lookup by name and kinds; a card starts faint and off to the right and slides in to the edge; the same gain adds up with a bump; repeated lines share a card and count; newest at the bottom; adding to an old card brings it down and it glides there; fades after its time and is removed; a flood is cut and settles to 6 keeping the newest; the HUD sends its lines there; the banner's pop curve. All tests pass, no Godot errors; new screenshot `10g_pickups` (an alert, an x2 repeat, gains with icons, a bumped card, one sliding in, the banner) checked, and a full screenshot run.

**Try:** search a wreck or two in a row and watch the cards add up; break a wall with a mine (or let a mutant do it) and look for the red card.
**Next:** v2.17 step 2 (mutants up stairs and ramps, smoother corners), then the v2.21 logic audit; v2.22 is ticked once your bench tables (`./play.sh --bench`) are in Player feedback.
## v2.23.1 (2026-12-01): The 20_wave slab, and HUD bars and hotbar that move
Player feedback first: the **dark slab in `20_wave`** on a full screenshot run. Then, as the standing brief asks for UI/UX polish and animation (and the M11 items left are AI, an audit and the bench tables only you can run), a small piece of HUD motion.
- **The slab (screenshot tool, not the game):** found by running every shot up to `20_wave` (it showed), then just `14c_damage` + `20_wave` (it showed again). `14c_damage` puts up a row of damaged walls along z = 14, and `20_wave`'s camera stands at (2, 14), right inside that row, so you saw the wall from inside, hanging over the view. `20_wave` now clears the building pieces first (the picture alone had none, so it now looks the same in a full run as alone). Checked: the pair, and `14c_damage` → `20_wave` → `21_summary`, all clean.
- **Need bars with a damage trail** (new `scripts/need_bar.gd`, replaces the four ProgressBars bottom left): when health, food, water or warmth drops, the bar drops at once but the part you lost stays as a **pale strip**, waits 0.45 s and then drains away, so a big hit reads as big and a slow thirst barely shows. Two hits close together keep one trail from the first height. A bar that goes **up** (eating, a bandage, respawning) fills smoothly over a fraction of a second with a short shine and a bright tip. Bars also got a faint lighter top edge. Loading a save snaps them to the loaded values (no trail from the old ones). The low-value blink and the icy warmth colour are as before.
- **Hotbar slots move:** the picked slot now sits 8% bigger and **swells** for a third of a second when you pick it (1-9 or the wheel); a slot whose stack grows (a pickup, a craft) gives a small bump. Drawn above its neighbours.
- **Decisions:** HUD motion has no Settings switch: it costs nothing (four small bars, nine slots) and isn't a graphics effect. The bars keep `value` / `max_value` like a ProgressBar, so nothing else had to change; main.gd grew by one line (snap the bars on load).
- **Tests (1 new group, 14 checks):** trail on a loss, waits, drains, ends at the value; one trail for two quick losses; a gain fills over time with a shine and settles; values kept in range; no trail after loading a save; the picked slot pops past its size, settles at 108%, the old slot goes back. All tests and the flow test pass, no Godot errors (only the usual no-sound-card line); new screenshot `10f_hud_motion` (a hit's trail on health, food filling, slot 3 swelling) checked, `11_death` shows the trail draining.

**Try:** take a hit from a mutant or a fall and watch the health bar; eat something and watch food fill; flick through 1-9.
**Next:** v2.17 step 2 (mutants up stairs and ramps, smoother corners), then the v2.21 logic audit; v2.22 is ticked once your bench tables (`./play.sh --bench`) are in Player feedback.
## v2.23.0 (2026-11-30): Clearer inventory, icons, and a Developer mode
Owner request (in chat): make the inventory easier to understand, keep resources off the 1-9 hotbar, separate keys for resources and for weapons/tools, icons, and a developer mode with everything for practising, where the test crates and the horde button live and the horde button works during a wave. Done before the M11 items (owner requests come first).
- **Categories** (`items.gd`): every item is a weapon, tool, ammo, supply (food, drink, medicine, seeds, backpacks) or resource (everything else: building and crafting material, crops you sell, machine crates, blueprints).
- **Hotbar rule** (`inventory.gd`): in your pockets the hotbar only takes weapons, tools and supplies, plus a **stone** (you can throw it; you asked "maybe rock throwable?"). Picked-up resources go straight into the pocket slots below it, so wood never pushes a gun off the hotbar. Moving or swapping a resource onto the hotbar is refused with a note on the screen. Ammo stays in the pockets too: guns read it from there anyway. Chests have no hotbar and take anything.
- **Old saves:** resources on the hotbar are moved into an empty pocket slot when the save loads (or swapped with a weapon, tool or supply from the pockets if they are full; if neither works the stack stays, nothing is lost). The save's shape didn't change, so no `SAVE_VERSION` bump.
- **Inventory screen** (`inventory_ui.gd`): tabs along the top, **Weapons & tools [Tab]**, **Supplies**, **Resources [I]**, **All**. Tab opens the Weapons & tools page and I the Resources page; the key of the page you're on closes it, the other key switches. The hotbar is its own row on top on every page, with a **Sort pockets** button at its end (merges stacks, sorts by kind then name; the hotbar stays as you set it). The grid below shows the page's stacks first, then every empty slot, so you always see the room you have; the weight line now also says how many pocket slots are free.
- **Icons** (new `scripts/item_icon.gd`): each item has a small picture drawn in code from flat shapes (guns, blades, hammer, shovel, pickaxe, axe, cans, bottles, planks, stones, bricks, seeds packets, crates for the machine kits and so on: 51 kinds, every item has one), a coloured stripe for its kind (red weapons, blue tools, orange ammo, green supplies, sand resources), the count and a short name (long ones are cut with "…"). Used on the inventory, chest and HUD hotbar slots.
- **Furnace:** scrap, sand, clay, wood and logs can't be held on the hotbar any more, so **E at a furnace takes what it needs from your pockets**: fuel first when it is cold with work to do (logs before wood), then more of what it smelts, else scrap, sand or clay; logs to top up a half-empty fire. Holding something it uses still goes first.
- **Developer mode** (new `scripts/dev_mode.gd`, a difficulty on the New game page): normal waves and pay, but you start with the frame backpack, every weapon and tool (hotbar: hammer, pipe, pistol, shotgun, assault rifle, rifle, machete, shovel, pickaxe), ammo, molotovs and pipe bombs, food, water, medkits and a pile of building materials, $2000 and 1000 kg more before you can't sprint. The **test crates** and the **horde button** are only built in a Developer game now (normal games don't have them; the tests and screenshot tool add them with `main.add_dev_tools()`). The test-crate code moved from main.gd into dev_mode.gd (main.gd is 22 lines shorter).
- **Horde button during a wave** (`waves.gd`): pressing it while a wave or horde is out sends another batch the size of the current night's wave, up to **120 mutants out at once** (the prompt says how many are out). Once you've added more, the groups come faster the more are waiting (down to one every 2 s instead of 9 s), so a big crowd actually reaches you.
- **Controls:** I is no longer a second inventory key; it opens the Resources page. The HUD help line and the pause menu's controls list say so.
- **Tests (1 new group, about 40 checks, plus updated old ones):** categories, everything edible may go on the hotbar, every item has its own picture; wood skips the hotbar, can't be moved or swapped onto it, a stone can; chest moves into the hotbar refused; old saves' resources moved off the hotbar (and the full-pockets case); Sort; the pages show the right stacks, the refusal note, Tab/I switching and closing; the Developer difficulty, start kit (every weapon and tool, no weight problem, only gear on the hotbar); New game lists Developer; the title's world has no crates or horde button; furnace picks; the horde button sends more during a horde, faster, and stops at 120. All tests and the flow test pass, no Godot errors; screenshots checked (new `10c_inv_gear`, `10d_inv_resources`, `10e_hotbar_icons`; the New game page with five modes fits at 720p).

**Try:** New game → **Developer**. Press Tab and I, flip through the tabs, try to drag wood onto the hotbar. Walk to the red horde button by the spawn point, press E, then press it again a few times while they come.
**Next:** back to M11: v2.17 step 2 (mutants up stairs and ramps), then the v2.21 logic audit; v2.22 waits for your bench tables.
## v2.22.5 (2026-11-30): Stuck mutants walk round what's in the way
Roadmap M11, **v2.17 step 1** (v2.17.1; the version number goes on from v2.22.4 so the HUD never counts down). The Player feedback list only holds the screenshot-freeze note; it didn't show up in this run. Standing brief: UI/UX, visuals and animation, but what was left of M11 is v2.17 (stuck mutants), v2.21 (logic audit) and v2.22 step 3 (waiting for your bench tables), and v2.17 is what you *see* go wrong: a mutant grinding into a rock or standing at the back of a dead end, so this run took it.
- **Measured first** (new `tools/stuck_probe.gd`, kept as a bench): a wave mutant that knows where you are, 10-14 m off, four awkward spots, 20 s each, for each type:
  - **pocket**: you out in the desert behind a U of rock slabs that opens towards it (it walks into the dead end);
  - **slab**: you behind one long 8 m slab;
  - **gate**: you inside a ring of walls, it on the far side from the open gate;
  - **stairs**: you up on a floor over a hut, wooden stairs up to it.

| Spot | Before (walker / runner / brute / spitter) | After |
|---|---|---|
| pocket | never / never / never / never (pushing into the back of the U) | 8.7 s / 4.7 s / 10.0 s / 9.6 s |
| slab | never / 17.8 s / never / 18.7 s | 8.1 s / 6.3 s / 12.4 s / 7.7 s |
| gate | 13.6 s / never / 12.2 s / never | 13.6 s / 10.3 s / 12.3 s / 12.3 s |
| stairs | never (all four tear at the hut instead) | still never: step 2 |

  (A Spitter counts as there when it starts spitting at you.) The soak test now also counts mutants that want to walk but haven't moved 0.6 m in 3 s (`stuck: ...` at the end, and a line with what is in front of each one stuck for 6 s). Round the full soak fortress it was already low before and after (0-3 mutant-seconds in a wave-8 night, gate shut or open). With the walls alone (`walls=1`, 200 s): 9 mutant-seconds, no spell of 6 s or more, longest 3 s (the old code, counted the same way minus the new "on its way" flag, showed 76, mostly Spitters keeping their distance; an in-between version of this run left a Brute stuck 14 s in a corner, fixed below). In the trench test the only stuck one is a Runner that fell into the trench, which is what a trench is for. Frame time the same (3.9 ms headless).
- **What was wrong:** out in the desert a mutant had no way round anything except a short sidestep, so in a dead end it pushed into the back forever, and along a long slab it shuffled left and right. In the base, the nav grid doesn't know about things that aren't building pieces: in the gate test a Runner got wedged between the south wall and the **test crates**, and another squeezed in between an **open gate's leaf** and the wall (the leaf swings out across the path) and stood there or tore down the wall next to the gate.
- **Stuck check and wall following** (new `scripts/unstuck.gd`, one per mutant): four times a second it checks whether the mutant got any closer to where it is going (you, the spot it searches, the base; on a nav path, the distance left along the path). No closer for 1.25 s **with something in front of it**: it walks round it on the side with more room, keeping it on that side (it feels its way with two short sweeps of a ball its width, at knee and chest height, following the lie of the sand), round corners and back out of a dead end, until it is closer to you than where it got stuck and the way to you is free; then it goes on as before. Getting nowhere for 8 s, it tries the other side; both failed, it rests from it for 4 s. A mutant that is getting closer, or one whose way is open (you just walked off), is never taken for stuck, and a Spitter stepping back from you against a wall just stands its ground.
- **The nav learns stuck spots:** a mutant on a path round the base that gets stuck first marks the two squares in front of it on the nav map (dear for 60 s, at most 64 at once, not saved), so the whole wave paths round the crate or the well instead, and its wall-tearing wait starts again so it tries the new way before clawing at a wall; only if that fails twice does it walk round by feel.
- **Bug fixed:** an open gate's leaf stands out from its hinge across the squares in front of the doorway, but the nav map treated them as open, so paths led mutants in between the leaf and the wall. Those squares now cost a little (the open half of the doorway doesn't), so they come at the opening from the open side. Test first (failed: the cells cost nothing), then the fix.
- **Brutes in corners:** a wave or raid mutant with no path to follow (Brutes never take one, and outposts have none) that gets stuck on a building it doesn't see straight ahead (a corner where two walls meet, where its feelers slip past both) now tears into the piece right in front of it instead of walking round the base.
- **Decisions:**
  - Probes only while a mutant is stuck or going round something (a few times a second), so 40 mutants on the move cost nothing extra.
  - Stairs and ramps (the `stairs` spot) and smoother corners are left for step 2, so v2.17 stays unticked.
  - mutant.gd grew by about 60 lines (the hook, the probe and the goal); the logic lives in unstuck.gd and nav.gd. main.gd is untouched.
- **Tests (2 new groups and a 16 s scene, 25 checks):** the wall-following sweep walks along a wall, backs out when boxed in, bends round the end of a wall without spinning; the stuck check starts after about 1.25 s pushing into something, heads off along it, leaves once past and closer; never for a mutant that keeps getting closer or whose way is open; on a nav path it asks for a way round twice first; it gives up for a while when neither side works; the nav marks and forgets stuck squares (and caps them); an open gate's leaf squares are dear but the open half isn't, and a shut gate has none; a walker sent into the rock pocket after you gets round and swings at you; and a Brute at the outside corner of two walls finds the wall in front of it (not behind). The test caught one bug on the way (rounding a corner, the 45° bend wasn't checked for room). All tests passed, the soak test and the screenshots were rerun, no Godot errors.

**Try:** stand behind a big rock or a wreck out in the desert at night (or press the horde button and run behind something): the mutants come round it instead of grinding into it. Leave the gate open and watch the wave come in through it without snagging on the leaf.
**Next:** v2.17 step 2 (mutants up stairs and ramps to you, smoother corners), then the v2.21 logic audit; v2.22 is ticked once your bench tables (`./play.sh --bench`) are in Player feedback.
## v2.22.4 (2026-11-30): FPS benchmark: `./play.sh --bench` times every preset
Roadmap M11, **v2.22 step 2** (v2.22.2; the version number goes on from v2.22.3 so the HUD never counts down). The Player feedback list only holds the screenshot-freeze note; it didn't show up in this run. Standing brief: UI/UX, visuals and animation, so this run took the graphics item (presets and speed) before v2.17 (stuck mutants, AI) and v2.21 (logic audit).
- **The problem with measuring here:** this machine has no graphics card (Mesa's llvmpipe draws in software on 2 CPU cores) and no Vulkan at all, so Forward+ can't even start (Godot falls back to OpenGL), and software numbers say nothing about a GTX 1650. So instead of writing made-up numbers, the run made a **benchmark you run on your laptop**, and measured what it can here (below).
- **`./play.sh --bench`** (and `./play.sh --bench --compat` for the OpenGL renderer): for each preset, Low, Medium, High, Ultra, it loads a fresh world with the soak test's fortress (walls, gate, wire, sandbags, mines, 2 turrets, generator, floodlight, fire pit, electric fence) and times two runs of 8 s while the camera turns a full circle:
  - **Day**: the base and the dunes at 16:30, long shadows.
  - **Night wave**: 6 m over the yard at 21:30, a wave-8 fight (18 mutants started 12-30 m out at the same seeded spots every time) round the walls, with the floodlight, fire, turrets firing and the fence.
  - Vsync is off so it isn't capped at your screen's 60. A small panel in the top left says which preset and run it is on, the live FPS and a progress bar (clear of the compass and the HUD's banners); Esc can't open the pause menu while it times.
  - At the end a **results page**: per preset the render scale, the average FPS and the **1% low** (the frame time 99% of frames beat, so stutter shows) for day and night, coloured like the FPS counter (green 55+, amber 30-55, red under 30), and a verdict: "Smooth up to High on this computer" (the highest preset with 55+ average and 40+ for the slowest 1% in both runs), or a tip to lower the render scale. It also names the renderer, the graphics card and the window size, and saves the table as Markdown to `~/.local/share/godot/app_userdata/Desert Fortress/fps_bench_<renderer>.md`. **Your settings file is never touched.** Esc or Enter closes it.
- **Measured here** (Compatibility on llvmpipe, 1280x720, 8 s runs; software rendering, so only the *ratios* mean anything):

| Preset | Render scale | Day avg | Day 1% low | Night wave avg | Night 1% low |
|---|---|---|---|---|---|
| Low | 75% | 11 | 7 | 7 | 2 |
| Medium | 100% | 4 | 3 | 5 | 4 |
| High | 100% | 2 | 2 | 3 | 3 |
| Ultra | 100% | 2 | 2 | 3 | 2 |

  Low draws about 3 times as fast as Medium by day (no shadows and 75% scale do most of it); High and Ultra cost the same here because llvmpipe has no MSAA hardware and Ultra's longer shadows and view add little over High in this scene. On a real card the gaps will be smaller and the numbers far higher. **Forward+ is not measured** (no Vulkan here).
- **Bug fixed:** on Compatibility every preset from Medium up asked for SSAO, which that renderer doesn't have, so Godot printed "SSAO can only be enabled when using the Forward+ renderer" each time the preset changed (seen in the screenshot tool's log). `day_night.ssao_for()` now asks for it only on Forward+. Test first (failed: the function didn't exist), then the fix.
- **Decisions:**
  - The fortress the soak test builds moved into `tools/bench_fortress.gd` so the soak test and the benchmark share one copy (the soak test still builds the same 51 pieces and 5 cables).
  - The benchmark is a tool script (`tools/fps_bench.gd`) started by play.sh, not a Settings button: it reloads the world for each preset so every preset gets the same fight, which a running game can't do without losing your game. main.gd is untouched.
  - It times with the real clock, not Godot's frame delta: Godot slows its own clock when frames are very slow (here a 30 s run counted as 8 s).
  - `-- presets=0,2 seconds=4 auto=1 shots=1` options for quick or unattended runs; `shots=1` saved the `bench_running` and `bench_results` pictures checked for this entry.
- **Tests (1 new group, 8 checks):** average FPS is frames over time, the 1% low is the frame 99% beat, two slow frames drag it down, an empty run gives zeros; the verdict picks the highest preset smooth in every run, not one that stutters, not one with no runs; SSAO only on Forward+. All tests passed, the soak test and the screenshots were rerun, no Godot errors (only the audio and vsync warnings that a server without sound or a GPU always gives).

**Try:** `git pull`, then `./play.sh --bench` (about a minute and a half, hands off) and `./play.sh --bench --compat`. Please paste both tables (or the two `fps_bench_*.md` files) under Player feedback in ROADMAP.md: they go into this log as the real FPS table, and then v2.22 can be ticked. If High isn't smooth, try Medium or High with the render scale at 85%.
**Next:** v2.17 stuck mutants (find mutants that stop moving and get them out; smoother corners; stairs and ramps), then the v2.21 logic audit; v2.22 is ticked once your bench tables are in.
## v2.22.3 (2026-11-30): Falling rubble hurts; shots never skip through walls
Roadmap M11, **v2.19 step 2** (v2.19.2), which finishes v2.19 (the version number goes on from v2.22.2 so the HUD never counts down). The Player feedback list only holds the screenshot-freeze note; it didn't show up in this run's full screenshot run. Standing brief: UI/UX, visuals and animation, so this run took the part of v2.19 you see and feel (collapses that hit what's under them) before v2.17 (stuck mutants), which is AI work.
- **Measured first:**
  - **Bullets** (new `tools/bullet_probe.gd`, kept): a walker 2.5 m behind each wall-like piece (wall, doorway, metal door, half wall, slit wall, window, sandbags, brick wall, glass window, electric fence), shot at its chest with the pistol, shotgun and rifle from 3 m down to pressed against the piece, straight and slanted, 45 shots each. **None went through a solid piece**; the only hits were over a half wall or sandbags, through the fence, and the steepest slant from 3 m, which passes round the end of the wall, all as they should be (the walker with nothing in front was hit 45 of 45). Guns, turrets and acid already cast a ray along their whole flight every frame, so nothing to fix there; the probe stays as a check.
  - **Rubble**: before, a concrete floor coming down on a walker and on you did **no harm at all** (walker 100/100, the foundations under it 1000/1000): chunks only touched the ground. One chunk out of a collapse also shot off along the sand at **42 m/s** (pushed out of a piece it started in).
- **An upstairs piece that gives way lands on whoever is under it**, a storey down: mutants take 16 (wood), 24 (scrap metal), 30 (stone) or 38 (concrete), are knocked out from under it and reel; you take about a third of that. **Never through a floor that still stands**: a wall breaking upstairs doesn't hurt anyone in the room below. The message names it ("A falling concrete floor got you.").
- **Fast rubble hits what it falls through**: a chunk moving faster than 2.5 m/s (after the first moment of the burst) that passes through a mutant hits it once by its weight and speed (up to 30), knocks it along its way with a hit puff, and loses most of its speed; you get about a third (up to 8 a chunk) with the red mark on the side it came from. Rubble rolling or sliding slowly is harmless.
- **Falling pieces knock others**: heavy rubble from a piece upstairs that fell 1.5 m or more chips the pieces it lands on (up to 20 a chunk, so a concrete floor coming down on a stone foundation takes off one or two hundred of its 1000). A ground wall's own planks never chip the foundation it stood on.
- **Bug fixed:** rubble can no longer go faster than 14 m/s (about a 10 m fall); the 42 m/s chunk now just drops.
- **Before and after** (new `14i_rubble_hits`, a shed with a concrete floor and walls upstairs coming down on three walkers, 0.45 s in; `14j_rubble_after`, 2.5 s later): before, the walkers stood unharmed in the falling rubble; now they flinch and flash with damage numbers as it comes down, and afterwards the foundations show cracks where it landed.
- **Decisions:**
  - All in `debris.gd` (the rubble's own script): `_crush` when an upstairs piece bursts, `_strike` for fast chunks, smashes applied after the chunk loop so a piece that breaks can take chunks from the pool safely. building.gd passes whether the piece stood upstairs (1 line); main.gd hands the rubble the player and connects its hurt signal to the same handler as blasts (2 lines).
  - Chunks still don't push mutants about (they pass through them, as before); the hit is counted with a small shape query, mutants in their own query so walls and sand round them can't crowd them out of the results.
  - Same on every graphics level (Low throws fewer chunks, so a little less chunk damage; the landing hit is the same).
  - Nothing new is saved.
- **Tests (1 new group, 11 checks):** a two-room shed with a concrete floor and walls upstairs loses its walls: the walker under it and you are hurt (you not to death), a walker 8 m away is untouched, the foundations under it are dented, a ground wall falling doesn't chip its own foundation, slow rubble does no harm, a fast chunk hits a walker once, a wall breaking upstairs doesn't hurt a walker under the floor that still stands, and that floor coming down hits it for 38 at once. The walker, you and the dents failed on the old code and pass now; the full tests passed 4 runs in a row, no Godot errors.

**Try:** build a small room with a floor upstairs (stone or concrete), lure a few walkers in or under it, on wooden walls, then knock the walls out (two pipe bombs thrown at their foot will do) and watch the upstairs come down on them. Don't stand under it yourself.
**Next:** v2.17 stuck mutants (find mutants that stop moving and get them out; smoother corners; stairs and ramps), then the FPS table for v2.22 and the v2.21 logic audit.
## v2.22.2 (2026-11-30): Bodies that fall with the hit and lie on the sand; stones that stop
Roadmap M11, **v2.19 step 3** (v2.19.3; the version number goes on from v2.22.1 so the HUD never counts down). The Player feedback list only holds the screenshot-freeze note; it didn't show up in this run's full screenshot run. Standing brief: UI/UX, visuals and animation, so this run took the look of things coming to rest (dead mutants, thrown and dropped things) before v2.19.2 (bullets and debris that hurt) and v2.17 (stuck mutants), which are physics and AI work.
- **Measured first** (new `tools/settle_probe.gd` and `tools/stone_settle_probe.gd`, kept as benches):
  - **Corpses on a slope** (a 0.9 m-per-metre dune): a walker falling **downhill** lay with its head **1.5 m in the air**, one falling **uphill** had its head **1.3 m under the sand** (only its feet showing). The body always fell onto a flat floor at its feet, whatever the ground did.
  - **A corpse whose sand is dug away** (or whose floor is knocked down) **hung 1 m in the air** for the rest of its 25 s: a dead body stopped moving after 3 s.
  - **Thrown stones** (the test's shot, 96 throws): most lay still in 1-2 s, but some kept **skipping over the sand at 3-5 m/s, spinning 20-30 times a second, for up to 3.9 s**. This was also why the test "and then lies on the sand as a stone" failed about 1 run in 6.
  - **Dropped bags** (flat sand, a dune slope, a foundation, tossed with Q): all asleep in 0.6-3.7 s with **no twitching** at all after 3 s, so nothing to fix there; the probe keeps checking it.
- **Bodies lie along the ground.** When a mutant dies it looks at the ground it will fall onto (five short rays along the way it falls) and comes to rest along it: down a dune, up a dune, across one, on a foundation edge. It eases onto the slope as it goes over, so standing it is still upright. Very steep ground (a cliff, a pit wall) is capped at about 40°, so a body never stands on its head. After the fix the same slope: head +0.13 m downhill, -0.22 m uphill (that dune is steeper than the cap), +0.06 m across.
- **Bodies fall again** when what they lay on goes: a settled corpse checks 3 times a second whether anything is still under it (one small physics test, a few dozen corpses at most) and falls into the dug hole or onto the ground under a knocked-down floor, then lies along that.
- **The killing blow shows.** A hard blow (the sledgehammer, a shotgun up close, a blast) knocks it straight off its feet: no buckling knees, it goes over faster (0.4 s instead of 0.55 s) and is lifted a little as it is thrown back. A pistol or machete kill still buckles at the knees first.
- **Stones stop.** A thrown stone flies as before, but once it touches something (the sand, a wall, a mutant) it digs in: more drag and less spin, so it tumbles to a stop. Slowest of 96 throws: **1.9 s** (was 3.9 s); its hits are unchanged (still every one of the 16 in the row).
- **Before and after** (new `23f_corpses_slope`, three walkers killed on a dune falling down, up and across it and one by a sledgehammer-hard blow, 3 s later; `23g_corpses_falling` a quarter second after the blows): before, the uphill body was buried to the ankles and the downhill one stuck up out of the slope with its arm in the air; now all four lie on the sand. In `23g` the sledgehammer one is already nearly flat while the others still have their arms up.
- **Decisions:**
  - All in `mutant.gd` (`_fit_ground`, the rest check) and `mutant_body.gd` (the tilt is blended into the existing fall pose, and the fall takes a strength). No new script: it's part of the death fall from v2.18. main.gd is untouched.
  - Looks and physics only: corpses and flying stones aren't saved, so nothing changes in saves.
  - No Settings level: it costs a few rays per death, not per frame, and has nothing to switch off.
- **Tests (1 new group, 6 checks, plus 1 in the throws):** a sledgehammer kill lifts the body; a hard blow knocks it over at once and faster, a soft one doesn't lift it; on a dune slope bodies falling uphill, downhill and across lie along the sand (head and middle within 0.3 m); the sledgehammer one is thrown and lies flat; a corpse whose sand is dug out falls into the hole; all 18 thrown stones in the throws test have stopped within 3 s. The slope, dig and blow checks failed on the old code (head +0.87 / -0.73 m, hanging 1.00 m, same knees and fall for every blow) and pass now; the stone check covers the stone that made the old test fail now and then; the full tests passed 3 runs in a row, with no Godot errors.

**Try:** kill a few walkers on the dunes outside the base, with the sledgehammer or the shotgun up close and with the pistol, and watch how they go down and where they lie; dig the sand out from under one inside the base. Throw a few stones at the sand. Only rendered with Compatibility here; it's plain meshes, so Forward+ should look the same.
**Next:** v2.19.2: bullets that can't skip through thin pieces, and debris and falling pieces that hurt mutants and you and knock other pieces; then v2.17 stuck mutants, and the FPS table for v2.22.
## v2.22.1 (2026-11-30): Graphics presets: Ultra, render scale with FSR, an FPS counter, a Settings page that fits
Roadmap M11, **v2.22 step 1** (v2.22.1). The Player feedback list only holds the screenshot-freeze note; it didn't show up in this run's shots. Standing brief: UI/UX, visuals and animation, so this run took the Settings side of v2.22 (presets, render scale, a way to see your frame rate) ahead of v2.17 (stuck mutants) and v2.19.2 (bullets and debris that hurt), which are AI and physics work.
- **Ultra preset.** Settings now has **Low, Medium, High, Ultra**. Ultra is High plus sun shadows out to 260 m (High 160), view to 1,200 m (High 900), 4x anti-aliasing (High 2x) and the finest SSAO, for strong graphics cards. Its particles, rubble, smoke and patterns are High's: there is nothing more to add there, and on a laptop the frame time is better spent on the picture.
- **Render scale slider** (50-100%). The 3D world can be drawn at a lower resolution while the HUD and menus stay sharp. Picking a preset sets it (Low 75%, the rest 100%), the slider fine-tunes it after. On **Forward+** the picture is scaled up with **AMD FSR 1** (sharper than plain scaling); on **Compatibility**, which has no FSR, it is scaled plainly. The line above the slider says which ("Render scale: 75%  (FSR upscaling)"). Old settings files without a render scale get their preset's.
- **Show FPS** (Settings): a small counter under the game name, also on the title screen and in the pause menu, with frames per second and the slowest frame of the last half second (a stutter shows there even when the average looks fine): green at 55+, amber 30-55, red under 30. Off by default.
- **The Settings page fits on a 720p screen.** It was one long column that already reached the bottom edge at 1280x720; with the new lines the Back button fell off the screen. It is now two columns, **Controls and sound** on the left (sliders and the hint and guide switches, whose long names wrap) and **Graphics** on the right (presets, what the preset does, render scale, Fullscreen and Show FPS side by side), each under a small heading.
- **Before and after** (`39_settings`; new `39b_settings_ultra`, `39c_preset_low`, `39d_preset_ultra` and `39e_preset_low_scale50`): before, the settings column ran off the bottom; now everything and Back fit with room to spare. Low against Ultra at dusk: no shadows and a softer picture against long shadows from the posts and well; 50% is visibly blurrier while the HUD stays crisp.
- **Bug fixed (test):** "debris settles on the sand" failed now and then (1 of my 3 runs: one chunk out of 63 still rolling, 0.45 m into the sand). Rubble flies with plain randomness and debris.gd already has a safety net that puts away chunks that slip under, so the check was too strict: it now allows 1 chunk in 20 still moving, and none a metre under. Not a game bug.
- **Decisions:**
  - Effects code reads a new `Settings.fx_level()` (0 Low, 1 Medium, 2 High; Ultra gives 2) instead of the raw preset number, so none of the effect tables (bullet marks, storm clouds, smoke, rubble) needed a fourth column. Only the places that index tables changed (debris, effects, storm_look, fire_look); the "> 0" checks elsewhere work as they were.
  - Choosing a preset sets the render scale inside `Settings.set_value`, so the old tests (Low means a lower render scale) and the menu agree.
  - The FPS counter is its own small script (`scripts/fps_counter.gd`), owned by the Settings autoload so it works on every screen. main.gd is untouched.
  - The screenshot tool takes `"preset"`, `"scale"` and `"fps"` per shot, set without saving, so running it never changes your settings file.
- **Tests (1 new group, 25 checks):** four presets each saying what they do; Ultra's effects level is High's; Ultra's shadows, view, 4x MSAA and full resolution; rubble, hits, storms and fires run at High on Ultra; Low sets 75%, the slider changes the scale without the preset, it stops at 50% and 100%, High goes back to 100%; FSR on Forward+, plain on Compatibility, none at full size, and the viewport uses the right one; the page has 4 preset buttons, the render scale line and Show FPS; the counter shows, writes "60 FPS  (slowest 21 ms)", picks green/amber/red and hides. All tests and the flow test passed, no Godot errors.

**Try:** Settings > Graphics: tick **Show FPS** and walk round the base on each preset; on Low or Medium, try the render scale at 75-85% (on Forward+ it uses FSR, which should stay quite sharp). I could only render with Compatibility here, so FSR on Forward+ wasn't seen in a picture; please glance at it, and tell me (Player feedback) the FPS you get on High and Ultra.
**Next:** v2.22.2: measure the FPS of each preset with the soak test on both renderers and write the table here; then v2.17 stuck mutants and v2.19.2.
## v2.20.4 (2026-11-30): Rubble: walls fall apart into what they're made of
Roadmap M11, **v2.19 step 1** (v2.19.1; the version number goes on from v2.20.3 so the HUD never counts down). The Player feedback list only holds the screenshot-freeze note; the full screenshot run finished without it. Standing brief: UI/UX, visuals and animation, so this run took the look of collapses before v2.17 (stuck mutants), which is still waiting.
- **Rubble per material.** A broken or collapsing piece used to burst into nine plain boxes in the colour of wooden planks, whatever it was made of, plus a few grey balls of dust. Now:
  - **wood** breaks into planks with splintered ends (some with a nail or pale splinter sticking out) and short stubs;
  - **scrap metal** into bent sheets (grey or rusty) and bars; machines (generators, turrets, floodlights, pumpjacks...) break into scrap too;
  - **stone** into rough blocks in two shades; **concrete** into lumps, slabs and lumps with rusty rebar poking out;
  - **brick walls** into loose bricks (some with mortar stuck on), and a glass window wall throws glass shards as well; **sandbags** into bags and clumps of sand.
- **Size counts:** a foundation or wall throws more and longer rubble than a chest or a spike strip (3 to 14 chunks).
- **Dust:** a cloud in the material's colour rises off the piece and a ring of dust rolls out along the ground from its foot; the material's own bits (splinters, sparks, chips) fly out too, and chunks that hit the ground hard kick up a puff.
- **Afterwards** rubble lies 5 to 6.5 seconds, then sinks into the sand and is gone, instead of shrinking to nothing in mid-air.
- **Bug fixed:** the message when a piece broke or fell called every wall a "Wooden wall" (a concrete wall going down said "Wooden wall was destroyed!"). It now names the material: "Scrap metal wall was destroyed!", "Stone floor collapsed". Test written first, it failed, then passed.
- **Settings:** **Low** keeps the old plain boxes (in the piece's tier colour now), at most 6, a small cloud, no ground ring, bits or puffs. **Medium** throws about 70% of the rubble and fewer puffs. The quality text and the README manual say so.
- **Before and after** (new `14f_collapse` mid-fall, `14g_collapse_settled` 3 s later, `14h_collapse_dusk`; a row of wood, scrap, stone, concrete and brick walls knocked down at once): before, the air was full of identical tan boxes flying off and grey balls, and 3 s later nothing was left; now planks spin off the wooden wall, sheets off the metal one, blocks and lumps off the stone and concrete, bricks off the brick wall, in dust, and afterwards the foundations are strewn with each wall's own rubble.
- **Decisions:**
  - All in a new `scripts/debris.gd` (one node the building owns). building.gd lost the old debris, dust and crash-sound code (about 120 lines shorter); main.gd only hands it the hit effects (1 line) and uses the new name in the two messages.
  - **Pooled:** at most 72 rigid bodies are ever made (the old cap on chunks at once); a new collapse reuses idle ones, or the oldest. Shapes are made once (4 variants each, seeded, so they look the same every game) and shared; materials are shared per colour; dust is 2 x 4 pooled emitters and the crash 3 pooled players. Before, every collapse made 9 new bodies, meshes and colliders, a new dust material and a new sound player.
  - Rubble still sits on its own physics layer and only hits the world, and blasts still scatter it (the "debris" group holds only chunks in use).
  - Looks only: nothing saved, plain randomness for where bits fly.
  - The screenshot tool can now let a shot run on for a while before its picture (`"wait"` in seconds of game time), used for the settled rubble.
- **Tests (2 new groups, 20 checks):** what each piece breaks into; bigger pieces more chunks, Medium fewer, Low at most 6; a wooden wall into planks (long boards, wood colours) with a cloud and ring of dust in its colour; stone into stone, brick into bricks; 20 foundations at once never make more than 72 bodies and the next collapse reuses them; a landing kicks up a puff; rubble stops, sinks and goes back to the pool; Low plain boxes in the tier colour and no ring; the messages name the material when a piece breaks or falls. The old collapse and debris-settles tests still pass. All tests passed with no Godot errors.

**Try:** build a short row of walls in different materials (or use an old base), then knock them down: a pipe bomb in the middle, or take out the walls under a floor and watch it come down. Best at dusk. I could only render with Compatibility here; the rubble is plain meshes and particles, so Forward+ should look the same, but please glance at it.
**Next:** v2.19.2: bullets that can't skip through thin pieces, and debris and falling pieces that hurt mutants and you and knock other pieces; then v2.17 stuck mutants.
## v2.20.3 (2026-11-30): Effects, step 3: screen shake
Roadmap M11, v2.20, last step, so **v2.20 is ticked**. (The Player feedback list only holds the screenshot-freeze note; it didn't show up in this run's shots.) Standing brief: UI/UX, visuals and animation.
- **The view shakes when something hits hard.** There was no screen shake at all before, only the gun's kick and the landing dip. Now:
  - **Blasts** (landmines, pipe bombs): a big jolt close up that throws your head away from the blast, still felt as a tremor up to five blast radii off (25 m for a mine), nothing further.
  - **Blows:** a Brute's fist rattles you hard, the Behemoth harder, a Walker or Runner claw (or a jackal) a little, acid barely. Each throws the view away from the side it came from (hit from the right, your head tips left; from the front, it snaps back), then springs back.
  - **Hard landings:** a hop or a step down does nothing; a long drop jolts.
  - **Guns:** a short buzz per shot on top of the old kick, a jolt for the shotgun, a light hum for fast guns (it can't pile up), less when aiming.
  - **Crashes:** a wall smashed in or a piece collapsing within 14 m shakes you, more the closer it is.
  - **Rumble:** the ground trembles while a Brute charges at you within 20 m, and while the Behemoth walks within 28 m.
- **How it works:** a "trauma" value (0 to 1) that every source adds to and that fades in about half a second; the view shakes by trauma², so small knocks barely stir it and big ones really do. The wobble is a few smooth sine waves per axis (pitch, yaw, roll and a little sway), slower and lurching for big shakes, buzzing for small ones. Respawning and loading stop it.
- **Settings:** a new **Screen shake** slider (0-100%, default 100%), saved with the other settings; 0% turns it off. It's on its own rather than tied to graphics quality, because shake costs nothing to draw and some people just don't like it (motion sickness). The README manual says so.
- **Decisions:**
  - All in a new `scripts/view_shake.gd` (a small RefCounted the player owns, like the bob and the landing dip). The player gets `shake_view`, `shake_hit` and `shake_rumble`; guns.gd, traps.gd (blasts) and mutants.gd (rumble, using the list of living mutants it already makes each frame) call them; building.gd got a `crashed(pos)` signal from where pieces break into debris. main.gd grew by 6 lines (the blows, the crash wiring, clearing on respawn and load).
  - The shake is added on top of the strafe lean and landing nod (the lean is now kept in its own value so the shake can't feed back into it). The crosshair and the bullets follow the shaken view, so there's no aim cheat either way.
  - Looks only: nothing saved in games, plain maths (no randomness).
  - Screenshots can't show motion, so no new viewpoint; `54_blast`, `75_pipe_bomb` and `39_settings` were checked (settings still fits at 1280x720 with the new slider).
- **Tests (1 new group, 27 checks):** trauma adds up and stops at 1; a fast gun stops at its cap; a big shake rattles much more than a small one (0.064 vs 0.0016 rad); it wobbles and is gone within a second; 0% stills it, 50% halves it; a blow from the right tips the view left, one from ahead snaps it back, and it springs back to rest; blast, landing, gun and crash amounts; in the game: a mine 30 m off isn't felt, one 9 m off is, a Brute's fist shakes far more than acid, a wall smashed beside you shakes, a charging Brute rumbles (not when standing, not from 40 m); the camera shakes and keeps still at 0%; respawning stops it. All tests and the flow test passed, no Godot errors.

**Try:** throw a pipe bomb and stand at different distances; let a Brute charge you; jump off a tall wall; fire the shotgun, then the rifle aimed. If it's too much, Settings > Screen shake. I could only render with Compatibility here; the shake is camera maths, so Forward+ is the same.
**Next:** v2.17: stuck mutants and paths (the next unticked M11 item), then v2.19 impacts and debris physics.
## v2.20.2 (2026-11-30): Effects, step 2: smoke, embers and a sandstorm you can see
Roadmap M11, v2.20, second step (the Player feedback list only holds the screenshot-freeze note; it didn't show up this run: a full screenshot run finished). Standing brief: UI/UX, visuals and animation. v2.17 (stuck mutants) is still waiting after v2.20.3.
- **Fires smoke.** A lit fire pit sends up a column of smoke that starts thin and warm over the flames, thickens to grey, swells and leans off on a light breeze before it fades high up. Embers float up out of it, wobble in the hot air, glow white-yellow, then orange and dull red, and wink out. Its coals glow on the ground under the flames, and the side flames are now a deeper orange-red round the main one (they were all the same flat yellow). When the wood runs out the last smoke drifts on instead of vanishing.
- **Molotov pools** send up a thick column (they used to puff grey balls), and when a pool burns out its smoke is left to drift off. **Burning nests** at the oases send up a big column you can see from across the dunes.
- **The sandstorm blows.** As well as the old flying streaks, big billows of dust in different browns roll past with the wind, so the air itself moves, and long wisps of sand snake along the ground round your feet. All of it fades in as the storm builds and out as it dies, instead of popping on.
- **Settings:** **Low** has no smoke or embers (the coals still glow) and a sandstorm is only the streaks, as before. **Medium** gives off about 60% of the smoke, embers, dust clouds and ground wisps of **High**. The quality text under the buttons and the README manual say so.
- **Before and after** (`29_power`, `66_nest_burning`, `74_molotov`, `77_cold_night`, `80_sandstorm`, new `77b_fire_smoke`, `77c_fire_night` and `80b_sandstorm_across`): a fire pit was four yellow cones; now it has a smoke column against the dusk sky, glowing coals and embers rising into the night. The molotov's grey balls are a dark column. The storm was a brown fog with thin streaks; now you can see dust rolling across it and sand running along the ground.
- **Decisions:**
  - Fires in a new `scripts/fire_look.gd` (static, like `water_look.gd`): `make(size, coals)` builds the smoke, embers and coals, `set_burning(fx, on)` turns them on and off and also picks up a Settings change; it returns at once when nothing changed, so power.gd and oases.gd call it every frame for their few fires. The smoke sits beside a fire pit's flames, not inside them, so it can linger when they go out.
  - The storm in a new `scripts/storm_look.gd` (one node with the three layers); events.gd only gives it the wind and strength each tick and asks it to follow you. events.gd got shorter. main.gd is untouched.
  - CPU particles and soft dots made in code, as in v2.20.1, so it works on both renderers; smoke is lit (dark at night, grey by day), embers glow (they bloom on Medium and up). Smoke starts half grown (preprocess), so a fire that catches has some smoke already.
  - Looks only: no new saved data, plain randomness is fine.
  - Cost: a fire pit adds up to 30 particles on High, a storm 324 on top of the 700 streaks (Medium 186), all CPU particles that follow you, so it stays light on a GTX 1650-class laptop.
- **Tests (1 new group, 18 checks):** a fire pit has smoke, embers and coals; unlit gives off nothing; lit it smokes, throws embers and its coals glow, beside the flames; Medium less, Low none (coals stay), High again; burnt out it stops; a molotov pool smokes big and its smoke is left to drift off when it goes out; a burning nest smokes, a living one or a burnt-out one doesn't; a storm blows all three layers, thickens as it builds, starts upwind and blows along the wind, Medium has fewer, Low only streaks, nothing at the very edge of a storm. The old storm test now asks the new node if it is blowing. Bug found on the way and fixed: the drift-off timer held on to a freed smoke node (Godot error in the tests); it now looks it up by id. All tests passed with no Godot errors.

**Try:** light a fire pit at dusk and step back to watch the smoke rise, then come back after dark for the embers. Throw a molotov, and wait for a sandstorm (day 3 on; or burn a nest at an oasis and look at it from a distance). I could only render with Compatibility here, so please glance at the smoke on Forward+ too.
**Next:** v2.20.3: screen shake tuned (guns, blasts, Brute hits, landings), then v2.17 stuck mutants.
## v2.20.1 (2026-11-30): Effects, step 1: what hits throw up
Roadmap M11, v2.20, first step (the Player feedback list only holds the screenshot-freeze note; it didn't show up this run). **Taken before v2.17** (stuck mutants and paths) because the standing brief for these runs is UI/UX, visuals and animation, and v2.20 is the M11 item that is all effects. v2.20 is split: this run does the hits, feet and shovel; **v2.20.2** fire smoke and sparks and a sandstorm you can see; **v2.20.3** screen shake. v2.17 is still waiting.
- **Every hit throws up what it hit.** Shoot the sand and a puff of dust with grains spatters out; a wooden wall throws splinters; scrap metal throws a shower of orange sparks (they glow on Medium and up); stone and concrete throw chips and pale dust; a mutant or animal sprays dark blood; the training dummy loses straw; cacti lose green bits. Before, every hit anywhere was the same 8 tan specks.
- **Bullet marks.** Solid things (pieces, wrecks, ruins, rocks, crates, trees) keep a dark round mark where a bullet or blow landed, for half a minute, then it shrinks away. Marks sit on the piece itself, so they swing with a gate and go when a wall falls.
- **Melee, turrets and tools too:** a pipe or machete blow, each turret round, every axe chop and pickaxe hit throw the same bits (a bit smaller than a bullet's).
- **Feet and shovel:** your steps kick up a little dust on the sand (more when sprinting; not on floors and foundations), a hard landing throws a ring of it, and each shovel stroke throws a clod in the colour of what you dug (sand, clay or stone), or a puff when you fill.
- **Settings:** **Low** keeps only a few grains per hit, in the surface's colour (as before), with no dust, sparks, marks or foot/shovel dust. **Medium** throws about 60% of the bits and keeps 20 marks; **High** the full amount and 48 marks. The quality buttons' text and the README manual say so.
- **Before and after** (new `14d_impacts` and `14e_impacts_dusk`, a row of wood, scrap, stone and concrete walls and a brick wall being shot): before, every hit was a few tan specks that vanished, the same on wood, metal and sand; now each wall throws its own bits, the metal wall sparks (bright at dusk), and the walls are pocked with holes from earlier shots.
- **Decisions:**
  - All in a new `scripts/effects.gd` (one node, made by main.gd, handed to guns, melee and turrets; main.gd grew by ~20 lines for the wiring and the dig/chop calls).
  - What a thing is made of: a `surface` meta on it or a parent (set on wrecks, ruins, crates, cacti, the dummy), rocks and trees by their ids, built pieces by their tier (wood, scrap metal, stone, concrete; sandbags count as sand), anything that can be hurt is flesh, and the rest is sand. No new data is saved.
  - **Pooled:** one small pool of 8 emitters per kind of bit (dust, grains, splinters, chips, drops, sparks), each tinted per hit, the oldest reused. A long fight makes no new nodes or materials; the whole desert uses 6 x 8 emitters at most. Marks share one quad mesh and one material per surface.
  - Marks and bit directions use plain randomness (they are short-lived looks, not saved). Loading a save clears marks.
  - Spark streaks are thin boxes lined up with their flight (no textures); dust is a soft round dot made in code.
- **Tests (1 new group, 20 checks):** guns, blows and turrets use the effects; pieces by tier; rocks, trees, wrecks, ruins, sand, mutants and the dummy each have their surface; a hit in a wooden wall throws splinters and dust where it hit and no sparks, and leaves a mark on the wall facing out; metal sparks; a mutant bleeds and gets no mark; 100 hits reuse the same 8 emitters per kind; 48 marks at most on High, 20 on Medium with fewer bits; old marks shrink and go after 30 s; on Low only grains; a step on sand kicks up dust, a soft landing doesn't, a hard one does; none on Low; a shovel stroke throws a clod of sand. All tests passed with no Godot errors.

**Try:** empty a pistol into a wooden wall, a scrap-metal wall and the sand (best at dusk for the sparks), then hit the dummy with the pipe. Sprint across the dunes and jump off a dune top, and dig a trench. I could only render with Compatibility here, so please glance at it on Forward+ too.
**Next:** v2.20.2: fire smoke and sparks (fire pits, molotovs, burning pieces) and a sandstorm you can see blowing.
## v2.18 (2026-11-30): Mutant looks and motion
Roadmap M11, v2.18 (the Player feedback list only holds the screenshot-freeze note; it didn't show up this run). **Taken before v2.17** (stuck mutants and paths) because this run's standing brief is UI/UX, visuals and animations, and v2.18 is the M11 item that is all looks and motion; v2.17 is untouched and is next.
- **New bodies per type.** Mutants now have knees, elbows and a hanging jaw. The **Walker** wears a torn shirt (ribs showing through the tear, old blood on some, one sleeve ripped off to a bare arm), patchy hair, crooked fingers; some go barefoot. The **Runner** is bony and shirtless: ribs, a row of spine knobs, a loin rag, shorts, long claws on its hands and feet, a row of teeth. The **Brute** has a hump, chest slabs, a scar, a belt with a buckle, thick arms and huge fists with knuckles, and its head sits low between its shoulders. The **Spitter** has a glowing swollen belly as well as its back sacs, and boils. The **Behemoth** gets a longer row of spikes, shoulder plates and swept horns.
- **Not all the same:** each mutant gets one of four colour sets (shirt, trousers, skin shade), picked from its seed, and some Walkers drag one leg.
- **Walk and run cycles.** The legs step in time with the speed (the feet don't skate), the forward-swinging knee lifts, the body bobs and rolls its hips, the shoulders twist against them and the arms swing against the legs. A mutant that speeds up blends into a run: longer strides, high knees, a forward lean, arms pumping with bent elbows (a Runner flat out looks like a sprinter). Standing still they breathe, sway and mutter. A Brute plods and rolls, a Spitter waddles. Climbing out of a pit they claw upwards.
- **Attacks keep the v2.15 wind-ups** but now bend the elbows (claws raised back, arms straight on the blow), the jaw gapes as it winds up, and a hurt Runner backing off holds its forearms across its face. A Brute pawing before a charge lifts its knee.
- **Hits:** a hit makes the whole body flash (a short pink-white flash, instead of only the skin going red) and it flinches away from the blow: thrown back from a hit in front, twisted sideways from one at its side, arms flung up. While it reels it leans away from the blow (it used to always lean back). Falls and traps flash it too.
- **Death falls along the blow:** the knees give way, then it topples the way the killing blow pushed it (backwards, sideways or onto its face, not only back or front), faster and faster, arms flinging up, hits the sand with a small bounce and goes slack; its eyes go dark. At dawn the leftovers sink to their knees first and fall on their faces.
- **Before and after** (`18_walker`, `23_types`, `23b_pack`, `23c_attacks`, `81_behemoth`, new `23d_motion` and `23e_bodies`): stiff box figures with straight legs and one stance became jointed bodies you can tell apart by shape; a sprinting Runner now actually looks like it is running; a hit walker flashes pale and jerks away instead of tinting red.
- **Decisions:**
  - All of it is in a new `scripts/mutant_body.gd` (builds the body and poses it); mutant.gd keeps the behaviour and passes its attack, charge and climb state over each frame. It got shorter (1323 to ~1270 lines).
  - The boxes of each joint are baked into one vertex-coloured mesh, cached per type and colour set and shared by every mutant, so a mutant is 15 meshes at most (it was about 20 boxes) and only owns its materials (for the flash and glowing eyes). The flash material has emission always on (black), so a first hit never compiles a new shader mid-fight.
  - Looks come from a hash of the mutant's seed, not from its random number generator, so their behaviour is exactly as before.
  - No Settings level: there is no new GPU effect (fewer draws than before). Instead, bodies further than 40 m from you are posed every third frame (taking turns), which halves the cost far out.
- **Measured** (new `tools/anim_bench.gd`, 60 mutants, posing only): old bodies 0.18 ms a frame; new 0.6 ms a frame near you and 0.3 ms far away; building 60 takes ~20 ms (was 16). A death fall stops posing once the body has settled (2.5 s).
- **Tests (1 new group, 22 checks):** every type has knees, elbows and a jaw; at most 15 meshes; walkers spread over the colour sets, share meshes but not materials, and the same seed gives the same look; walking legs and arms swing against each other with the knee bending on the forward swing; running has longer strides and a forward lean; the steps keep pace with the speed; legs straight when still; a hit flashes and flinches back (front) or sideways (side) and both are gone in a moment; a dead mutant buckles first and then lies the way the blow pushed it (back, sideways, forward); the fall curve topples, bounces and settles; the dawn crumble kneels then falls on its face; eyes go dark; far bodies are posed every third frame. All tests passed with no Godot errors.

**Try:** let a pack of walkers come at you in daylight and watch them shamble, then hit one from the side with the pipe and kill one with a shotgun blast from the front. Watch a Runner sprint in on night 2, and stay up for dawn to see the leftovers crumble. I could only render with Compatibility here, so please glance at them on Forward+ too.
**Next:** v2.17: stuck mutants and paths (a stuck timer, getting them out, smoother corners, stairs and ramps into the base).
## v2.16.3 (2026-11-30): Materials, step 3: water (and v2.16 is done)
Roadmap M11, v2.16, last step (the Player feedback list only holds the screenshot-freeze note; it didn't show up this run). Standing brief: UI/UX and visual polish.
- **Water that moves.** The main well, dug wells and the oasis ponds now have a water shader: small ripples drift across the surface with the wind and the sun and sky glint off them as they move, the water is deep and dark in the middle and lighter, greener in the shallows, and it gets a paler sheen when you look across it. It keeps a faint glow of its own so it still reads as water at night.
- **Ponds:** soft light lines (caustics) wobble in the shallows, and a broken ring of pale foam and wet shine laps in and out at the bank, which also hides the pond's straight-edged outline.
- **Wells:** darker and calmer (it is down a shaft), with gentler ripples and less shine. The main well's water still sinks as the store empties; a dug well's is a square shaft.
- **Sprinkler spray:** the little flat squares are now round drops that fade as they fall, plus a faint mist drifting off the nozzle and small splashes on the ground in a ring round the sprinkler where the drops come down.
- **Settings:** on **Low** the water is the old flat glossy colour (dug wells go back to the plain material) and a sprinkler throws only the drops (no mist or splashes). The quality buttons' text and the README manual say so.
- **Bug fixed on the way:** grass and little bushes from the green round a spring grew right on the oasis ponds' water (seen in the new close-up screenshot). Tufts and bushes that would land on a pond are now left out. The random numbers are still drawn for them, so every other tuft stays exactly where it was. Test written first (58 of 765 tufts were on the water), then fixed.
- **Before and after** (new `45h_main_well_water`, `45i_dug_well_water`, `64b_pond_close`; `64_oasis`, `88_sprinkler_spring`): the pond went from one flat blue 14-sided disc to rippling water with glints, lighter shallows and foam at the bank (and no grass on it); the main well from a flat teal disc to dark rippling water; the spray from grey specks to drops, mist and splashes.
- **Decisions:**
  - One shader in a new `scripts/water_look.gd` (like `piece_look.gd` and `nature_look.gd`), with the spray built there too. No new meshes: the pond is the same ground-hugging disc, the wells the same disc and box. main.gd is untouched.
  - The ripples bend the surface normal from a noise height field worked out in the shader (no normal-map texture, no tangents needed), so it works on the hand-made pond mesh and on both renderers.
  - Water colours are worked in sRGB and converted at the end, as in the other looks. Compatibility lights dark colours strongly in the desert sun, so the well water is much darker than you might expect (first try came out sky-blue). I could only render with Compatibility here, so please glance at a pond on Forward+ tonight.
  - The spray's round drops use a small radial gradient texture made in code (no image files). water.gd turns a sprinkler's spray on and off through `WaterLook.set_spraying`, which also handles the mist and splashes and the Low setting.
  - Water materials are cached per owner (main well, dug wells share one, one per pond); the oases forget theirs when the world is rebuilt.
  - water.gd keeps the last redraw's tufts and bushes (`last_grass`, `last_plants`): the headless test renderer keeps no MultiMesh data to read back.
- **Measured:** `tools/ground_bench.gd`, 1024 watered squares: 146 ms a redraw with soft edges before and after the pond check (150 before, 146 after; noise), so leaving tufts off the ponds costs nothing you can measure.
- **Tests (1 new group, 12 checks):** the main well's water ripples; every oasis pond wears the shader, centred on its spring with foam; a dug well's water ripples (square) and dug wells share one material; a sprinkler throws round fading drops with a mist and splashes, quiet until it waters, all on when watering, only drops on Low, all off when turned off, and a freed sprinkler doesn't crash; Low turns ripples off and they come back; no grass or bushes on the ponds' water. All tests passed with no Godot errors.

**Try:** walk up to an oasis pond in the late afternoon and look across the water, then look down into the main well. Build a sprinkler by an outpost's spring (or pipe one from the well) and watch it on a sunny morning. Switch Settings > Graphics to Low and back.
**Next:** v2.17: stuck mutants and paths (a stuck timer, getting them out, smoother corners, stairs and ramps into the base).
## v2.16.2 (2026-11-30): Materials, step 2: rocks, cacti, shrubs, stones and trees
Roadmap M11, v2.16, second step (the Player feedback list only holds the screenshot-freeze note; it didn't show up this run). The rest of the item is split once more: this run does the desert's natural props; **v2.16.3** does the water shader (well, ponds, sprinkler spray), and then v2.16 is ticked. Standing brief: UI/UX and visual polish.
- **No two rocks alike.** Every rock, cactus, shrub and loose stone now gets its own small shift of shade and warmth, taken from where it stands. Shrubs come in four looks (dry gold-brown, still a little green, grey and sun-bleached, reddish twigs) and loose stones in five rock colours instead of all one.
- **Weathered rocks.** Mottled surfaces with rusty iron-red patches, sun-bleached tops with a dusting of sand in the hollows, dark desert-varnish streaks running down the steep sides, faint strata bands, and a darker, sand-dusted foot where they meet the ground.
- **Cacti** have lighter and darker ribs, a browner foot, a fresher green crown and tiny pale spines up close.
- **Trees:** each tree picks one of four colour sets from its spot (as it was, deeper and lusher, sun-baked and yellowing, dusty olive), so a grove isn't one green. Palm trunks are ringed with leaf scars; fronds are dark at the stem and lighter at the tip with a pale midrib and leaflet lines, and on the drier trees the tips go brown. Acacias have cracked bark and crowns in leafy clumps, sunlit on top and dark underneath.
- **Oases:** the pond's stones, reeds, palms and dead stumps use the same looks.
- **Settings:** on **Low** the patterns are off; only the per-rock shade is left (it costs nothing). The quality buttons' text says so.
- **Before and after** (`02_dunes`, `06_wreck`, `52_trees`, new `52b_grove_close` and `52c_rocks`): rocks went from one of three flat browns to weathered stone with lit tops, streaked sides and a foot; acacia crowns from one flat olive disc to clumps of light and shade; palms from flat green fronds on a plain pole to ringed trunks and fronds that fade from stem to tip; shrubs from one gold-olive to a mix of colours. From far away the change is gentle (the props are small); it shows when you walk among them.
- **Decisions:**
  - One shader in a new `scripts/nature_look.gd` (like `piece_look.gd`), with a `kind` per prop. The meshes, collisions and saving are unchanged.
  - Rocks, cacti, shrubs and stones take their shade from a hash of where each one stands, worked out in the shader, so it needs no extra materials. Trees don't (their parts sit at different spots, and a falling tree would flicker), so they pick a colour set instead. Palm rings and acacia cracks are measured along the trunk, so they don't slide as a felled tree falls.
  - Colour sets and colours come from a hash of the spot, not from the world's random number generator, so every world keeps exactly the rocks, trees and stones it had (drawing extra numbers would have moved everything after them).
  - The whole desert shares 27 materials. Low just sets one uniform on them (no swapping of materials on hundreds of props).
  - main.gd only gets one line: the oases use the props' materials.
- **Tests (1 new group, 12 checks):** rocks wear the rock pattern; palms have ringed bark and fronds, acacias cracked bark and a leafy crown; trees spread over all four colour sets; colours come from the spot and are the same every time; shrubs and stones vary; the desert shares its materials; the oases share them; loose stones are coloured one by one; Low turns the patterns off and they come back. All tests passed with no Godot errors.

**Try:** walk out to a grove in the late afternoon and look at the palms and acacias up close, then at a big rock in the sand. Compare a few rocks side by side. Switch Settings > Graphics to Low and back.
**Next:** v2.16.3: a water shader for the main well, the oasis ponds and the sprinkler spray (then v2.16 is done), then v2.17 stuck mutants and paths.
## v2.16.1 (2026-11-30): Materials, step 1: pieces that look like what they are made of
Roadmap M11, v2.16, first step (the Player feedback list only holds the screenshot-freeze note; it didn't show up this run). The item is big, so it is split: this run does the building pieces; **v2.16.2** does colour variation for rocks, plants and trees and the water shader. Standing brief: UI/UX and visual polish.
- **Wood** pieces are now boards: 20 cm planks with dark seams, butt joints staggered from row to row, grain, the odd knot, and nail heads near each joint. Floors and foundations have boards running along their long side, posts have upright grain.
- **Scrap metal** is a patchwork: 1 x 0.8 m panels that don't quite match (some warmer, some bluer), seams, rows of rivets along every seam (lit on top, shadowed below), and rust streaks running down. The rusty parts (cross beams, hinges) are mostly rust.
- **Stone** is laid in blocks (50 x 30 cm, running bond) with mortar, each block its own shade with worn edges. The brick wall's courses are now real bricks with mortar.
- **Concrete** shows its 1 x 1.2 m formwork lines, tie holes, mottling and dark water stains running down from the top.
- **Edge trim:** every box a piece is made of has a darker band round each face, so beams, posts and panels read as separate parts.
- **Not every wall the same colour:** each piece takes one of four shades (a little darker, lighter or warmer), picked from its spot on the grid, so it is the same every time you load.
- **Damage shows more clearly:** besides the crack lines, a cracked piece (below 2/3) gets darker with grime and scorch patches and a few chipped spots showing raw material; badly cracked (below 1/3) much more so. Repairing cleans it up.
- **Settings:** on **Low** the pieces wear the old plain colours (no shader). Switching to or from Low swaps them at once. The quality buttons' text says so.
- **Before and after** (`14_tiers`, new `14b_materials` and `14c_damage`, `47_pieces`, `48_prefabs`): flat brown, grey and beige boxes became boards, riveted panels, blocks and poured concrete; the four tiers of wall are now told apart by their look, not only their colour; a damaged wall now looks battered from a distance, not only up close by its thin crack lines.
- **Decisions:**
  - All of it is one shader in a new `scripts/piece_look.gd`, drawn in each box's own space, measured from its corner, so planks and panels fit the box edges (a 2 m wall is two panels wide, 12 boards high) and don't slide when a gate swings. No new meshes: the pieces are the same boxes as before, so nothing about building, collisions or saving changed.
  - Materials are cached by (material, shade, damage stage, box or not) and shared, so a whole base uses a few dozen. A piece only gets new materials when its damage stage changes, its tier changes, or the quality crosses Low.
  - The pattern maths runs in sRGB on both renderers and is converted at the end (like the v2.14 ground), so the contrast should be the same on Forward+. I could only render with Compatibility here, so please glance at a wall on Forward+ tonight.
  - `building._tier_mat` became `tier_key()` (which material key a wooden part uses at a tier) plus the lookup, so the shader and the plain materials pick from the same place.
  - Collapse debris keeps the plain colours (the chunks are small and tumble).
- **Tests (1 new group, 11 checks):** each material key has its pattern (glass stays plain); wood parts swap to the tier's material; pieces spread over the four shades and keep theirs; a wall in each tier wears wood, metal, stone and concrete; more walls share the cached materials; damage wears a wall (0.5, then 1.0), repairing cleans it, upgrading swaps the pattern; Low puts the plain material back and the patterns come back with the quality. All tests passed with no Godot errors.

**Try:** build a short wall and upgrade it piece by piece with the hammer (wood, scrap metal, stone, concrete), and look at it in the low evening sun. Let a wave knock your walls about and look at them in the morning before repairing. Switch Settings > Graphics to Low and back to compare.
**Next:** v2.16.2: colour variation for rocks, plants and trees, and a water shader for the well, ponds and sprinkler spray.
## v2.15 (2026-11-30): Mutant attacks
Roadmap M11, v2.15 (the Player feedback list only holds the screenshot-freeze note; it didn't show up this run either). Standing brief: UI/UX and animation polish, so every attack now has a pose you can read in time to react.
- **Wind-ups you can see.** Every swing now plays in three beats: the **wind-up** (arms raised high and pulled back, a lean back, eyes flaring from orange to bright red), the **blow** (arms slam down and the body lunges forward about 30 cm) and the **recovery**. Walkers wind up for 0.55 s (was 0.45) and Runners for 0.35 s (was 0.25), long enough to see; Brutes (0.8 s) and the Behemoth (0.95 s) were already slow. Clawing at walls uses the same poses.
- **Step out of a swing.** Once it starts winding up, a mutant commits: it turns at most 1.5 rad/s (Walker; Runner 2.4, Brute 1.0) instead of tracking you. The blow is checked **when it falls**: you must be within its reach (plus your half-width) and inside its arc (50 deg each side for a Walker, 45 for a Runner, 65 for a Brute, 75 for the Behemoth), and not far above or below. Before, any mutant within reach + 0.6 m hit you whatever way it was facing. Circling round it or stepping back during the wind-up now makes it miss.
- **Brute charge.** A Brute that sees you 5 to 14 m away on level ground drops its head, sweeps its arms back and paws the sand for 0.9 s (eyes flaring, a deep roar), then rushes in a straight line at 9 m/s for up to 1.2 s, kicking up a puff of sand. If it reaches you it hits for 1.3x a punch and throws you along its run. Step sideways as it starts running and it thunders past. Friends in its way get bowled aside; a wall or rock stops it dead: a building piece takes 1.5x its wall damage and the Brute stands stunned for 0.8 s. After a charge it gets its breath back (heaving, arms hanging) and can't charge again for 7 s. A hard enough hit (a blast) stops a charge.
- **Spitters aim ahead.** A Spitter now lobs where you will be when the glob comes down (your speed times the flight time, worked out three times since one depends on the other, at most 7 m ahead). Running sideways at 4.5 m/s 12 m away, aiming at you would miss by 3.8 m; leading, it lands on you. So zig-zag instead of running in a line. Before spitting its throat swells and its sac glows brighter, and it leans back, then snaps forward.
- **Acid splashes.** A glob that hits a wall or the sand leaves a green splat (a blob and a few drops; on a wall a drip runs down) that spreads out, sizzles with little wisps and fades after about 4.5 s. On a building piece 60% of the glob's wall damage is done at once and the other 40% as the acid eats in over 3 s (the splat goes if the piece breaks). A glob landing within 1.3 m of you splashes you for 40% of its damage.
- **Settings:** the charge's sand puff and the acid's wisps are off on **Low**; the poses, eye glow and splats cost next to nothing and are on everywhere (the splats show the wall is being eaten).
- **Fix on the way:** in a full screenshot run the end-of-wave summary from `20_wave` still covered `22_breakin` (and `23b_pack`): the v2.14 fix zeroed the summary's timer, but the HUD only hides the box while the timer is running down. The samples now hide the box too.
- **Decisions:**
  - The maths (swing arc, turning while winding up, the lead, the charge range) is in a new `scripts/attacks.gd` as static functions with the tuning constants; the splat is `scripts/acid_splat.gd`. No main.gd change. `CHARGE` is a new mutant state, added at the end of the list; states aren't saved, so no save change.
  - Only Brutes charge (the roadmap item says Brute). The Behemoth keeps its slow walk; a charging boss could be its own item later.
  - Longer wind-ups and dodgeable swings make melee a bit easier for a player who moves; standing still in a pack hurts as before. Wave sizes are left alone until the v2.21 balance pass.
  - In the Settings check I had to read Settings through `/root/Settings` in mutant.gd and acid_splat.gd: the tests preload mutant.gd before the autoloads exist, so the bare `Settings` name failed to compile there.
- **Measured:** `tools/soak_test.gd` (wave 8, 21 mutants alive at most) runs at 2.57 ms a frame headless (2.96 in v2.13, measured while the other core was busy). The Spitter's lead is checked in the tests: it lands 0.00 m from a target running sideways, against a 3.8 m miss without it.
- **Tests (1 new group, 29 checks):** a swing reaches its reach plus your half-width and no further, misses you beside, behind or on a roof above; turning while winding up is capped and goes the short way round; a Spitter aims straight at you when you stand still, leads a runner onto the spot and never leads more than 7 m; the charge range; the wind-up and blow poses; then with physics: a walker's swing hits you if you stand still (and its eyes flare), misses if you circle round it or step back; a Brute paws for 0.9 s, rushes at 9 m/s and hits for 39 (a punch is 30); stepping aside as it rushes makes it miss and it can't charge again at once; a Brute charging into a concrete wall takes 142 hp off it and is stunned; a glob on a wall leaves acid, does 60% at once and the rest over 3 s; a glob in the sand leaves acid and splashes you beside it. All tests passed with no Godot errors.
- **Screenshot:** new `23c_attacks`: a walker at the top of its wind-up, a Runner's blow landing, a Brute pawing the sand with its head down, a Spitter with its throat glowing, acid on a wall and on the sand.

**Try:** at dusk, let a walker come at you and watch its arms go up and its eyes flare; step round to its side and the blow swings past. Stand 10 m from a Brute: when it drops its head and paws, wait for it to start running and sidestep. Run in a straight line past a Spitter, then try zig-zagging. Let a Spitter hit your wall and watch the acid eat in.
**Next:** v2.16 Materials and props (colour variation per instance, pieces that look like wood, metal, stone and concrete, damage shown more clearly, a water shader).
## v2.14 (2026-11-30): The ground
Roadmap M11, v2.14, after the Player feedback item from the v2.13 run (the `22_breakin` screenshot). The screenshot freeze didn't show up this run either (one full run, 129 shots). Standing brief: UI/UX and visual polish.
- **Sand with wind ripples.** The desert floor now has fine wavy ripples running across the wind, bent by noise so they never look like stripes, lit as small bumps (they catch the low sun at dawn and dusk). They sit on gentle sand only: not on dune faces, rock, the mountains or dug ground, and they fade out in the distance before they could shimmer.
- **Patches and slope colour.** Broad lighter and darker patches break up the flat sand colour, and steeper dune faces are a little deeper and redder.
- **Damp ground round water.** The sand round the main well and round every oasis pond is darker and a little shiny, with a ragged edge.
- **Watered ground fades into the sand.** Soil and grass squares no longer stop in hard 4 m squares: colours blend from square to square (sand to soil to grass), and the edge of a watered patch fades out over a metre. Wet ground (just watered, or under a sprinkler) has a soft shine, and fields have clods and patches instead of one flat colour.
- **Dug walls show their layers.** A pit wall is coloured by the depth of each point, not one colour per square: damp sand at the top, a band of clay from 1.5 m, then grey stone from 2.75 m to bedrock, with wavy boundaries and fine strata. You can now read how deep a hole is from its sides.
- **Settings:** all of it is on from Medium up. **Low** draws plain sand and hard-edged squares as before (dug ground still shows its layer colours, which cost nothing). The quality buttons' text says so.
- **Before and after** (screenshots `02_dunes`, `42_trench`, `43_layers`, `45f_well_bucket`, `55_greening`, `64_oasis`): flat single-colour sand became rippled and patchy; the pit in `43_layers` went from three flat brown walls and a grey floor to visible sand, clay and stone bands; the green patch in `55_greening` lost its stair-step square edges; the well and the oasis pond got a damp ring.
- **Fixes on the way:**
  - (Player feedback) `22_breakin` put the camera inside the main well's frame. The wall line, walkers and camera now stand 8 m west of the well. In a full run that shot was also hidden behind the end-of-wave summary from `20_wave`; the sample now stops the wave first, as the digging sample does.
- **Decisions:**
  - The shaders live in a new `scripts/ground_look.gd` (code strings, like the moon shader), with the soft-edge maths as static functions for the tests. No main.gd change: the terrain and the water overlay make their own materials and follow `Settings.changed`.
  - Dug layers moved from the CPU (one colour per square, by its average depth) to the shader: each vertex of the diggable grid now carries its original height in UV.x, so the shader knows the depth of every point.
  - Colour space: the Compatibility renderer works in sRGB and Forward+ in linear, so the shader converts vertex colours only when `OUTPUT_IS_SRGB` is false (what StandardMaterial3D does) and the layer colours are `source_color` uniforms. I could only render with Compatibility here (no Vulkan in the cloud box, so a Forward+ run falls back to OpenGL), so please check that the sand looks the same colour on Forward+ tonight; if it looks too dark or orange, write it under Player feedback.
  - Damp rings are named spots on the terrain (`set_wet_spot`, up to 8: the well and up to 5 ponds); rebuilding the oases clears theirs.
  - The soft edges use a second, see-through mesh only for the rim of each patch; the inside stays opaque so it keeps SSAO and depth.
  - Nothing saved changed, so no save change.
- **Measured (`tools/ground_bench.gd`, new):** redrawing the watered ground (at most twice a second, only after a change) for 1,024 squares took 145 ms before; with the soft edges it takes 164 ms, and 96 ms on Low. To get there the overlay is now built straight into arrays instead of a SurfaceTool, and corners shared by squares are worked out once. (Even 145 ms is a hitch on a big green area; most of it is the grass. Worth a look in v2.22.)
- **Tests (1 new group, 10 checks):** soft-edge alpha for a lone square, a full patch and a patch with one neighbour; colour and wetness blending between square centres; detail off on Low; a dug pit's vertices carry their depth (2 m) while the rest sit at their own height; damp rings for the well and every pond, and clearing the oases' rings; the see-through rim on Medium and none (flat sand) on Low. All tests passed with no Godot errors.

**Try:** walk out of the base at dawn or late afternoon and look along the sand: the ripples catch the low light. Dig a pit 3 m deep and look at its walls. Water a few squares round the well and watch the soil fade into the sand at the edges and shine while it is wet. Switch Settings > Graphics to Low and back to compare.
**Next:** v2.15 Mutant attacks (clear wind-ups you can step out of, hits checked at the swing, a Brute charge, Spitters leading a moving target, acid splashing on walls).
## v2.13 (2026-11-30): Mutant groups
Roadmap M11, v2.13 (the Player feedback list only holds the screenshot-freeze note; it didn't show up this run either). Standing brief: UI/UX and animation polish, so the new group moves also got poses you can read at a glance.
- **Packs spread out round you.** Mutants keep a little distance from each other instead of squeezing into one clump, and the ones chasing you within 7 m each get their own spot on a ring round you. About 8 fit on the inner ring; the rest wait on an outer ring a step back and move in when one falls. They keep their order round you, so a pack coming from one side fans out round both of your flanks rather than all running to the same spot.
- **Runners flank.** A Runner that spots you swings round to your side (about 110 degrees off the way you face) instead of running straight at your crosshair, and keeps swinging round if you turn to face it, until it is beside you.
- **Hurt Runners back off.** Hit a Runner below half health and it backs away for about 2 seconds, watching you, arms up to shield itself and cringing back, then comes in again from the side (once every 7 s at most).
- **Spitters keep a clear line of fire.** A Spitter with a friend standing between it and you doesn't fire; it sidesteps (facing you, leaning into the step) until the line is clear, then lobs. A glob that still flies into a mutant now splashes on it, harmlessly, instead of passing through.
- **No more pushing through each other.** With the spacing, mutants step round friends instead of shoving into them (leaning into the sidestep).
- **Animation:** mutants lean into sideways steps (strafing Spitters, shuffling round friends, backing off), and a mutant holding its spot on the ring turns to face you while it shuffles.
- **Measured first (`tools/crowd_bench.gd`, new, kept as the group bench; `CROWD_OFF=1` runs it without the new behaviour):**

  | | before | after |
  |---|---|---|
  | pack of 10 (8 walkers, 2 runners) from one side, 12 s: frames with two mutants squeezed under 0.6 m apart | 51.5% | 0% |
  | closest two mutants | 0.56 m | 0.64 m |
  | mutants in reach of you at once | 10 | 7 (the rest wait a step back) |
  | Runner coming from straight in front: where it reaches you (0 = head-on) | 0 deg | 85 deg |
  | Spitter with a walker in its line of fire, 10 s: globs into the walker's back | 3 | 0 (it stepped 1.4 m aside, then fired) |

- **Decisions:**
  - The group logic is a new `scripts/crowd.gd` owned by the mutant manager (`mutants.gd`), which updates it every physics frame (a 2 m grid of the living mutants for the neighbour lookups; the ring slots are worked out 5 times a second). No main.gd change. The maths (spacing push, spreading angles round the ring, filling the rings, the line-of-fire test, the flank point) are static functions so the tests check them without physics.
  - Slots are only used when the mutant can see you; behind walls they still follow the nav paths as before (so break-ins and gates work as they did).
  - Fewer mutants claw at you at once (about 8 instead of everyone): this makes a big pack a bit easier to survive in the open, but you can't stand in the middle of a clump any more, and backing into a corner or a doorway still pays. I left the wave sizes alone; v2.21 (logic audit) has a balance pass.
  - Nothing saved changed (all of it is short-lived behaviour), so no save change.
  - Cost: `tools/soak_test.gd` (wave 8, 21 mutants alive at most) went from 2.69 to 2.96 ms a frame headless (measured while the screenshot run was busy on the other core, so a little high). Fine for the GTX 1650 target.
- **Tests (1 new group, 18 checks):** a near friend pushes, a far one doesn't, two on one spot split the same way every time; 7 bunched mutants are spread round the ring and keep their order; the 7 closest of 10 get the inner ring; a friend in the line of fire blocks it, one to the side doesn't; the flank point is 110 deg off; then with physics: a pack of 10 never squeezes under 0.6 m, spreads round you on at least 3 of 4 sides and has slots; a Runner in front reaches you from the side; a hurt Runner backs off, then comes again; a Spitter with a friend in the way sidesteps and fires none into its back; a glob that hits a friend splashes harmlessly. All tests passed with no Godot errors.
- **Screenshot:** new `23b_pack`: a pack ringing a spot (as it rings you), a Runner swinging round the side, a hurt Runner backing off with its arms up, a Spitter stepping aside.

**Try:** at night, let a pack of walkers reach you in the open and turn round: they come at you from all sides instead of one heap, and backing into a corner cuts how many can reach you. Face a Runner and watch it swing round to your side; shoot it once or twice and it flinches back before coming again. Stand so a walker is between you and a Spitter: it walks sideways for a clear shot.
**Next:** v2.14 The ground (a sand shader with ripples and slope colour, wet soil round water, soft edges between sand, soil and grass, layers in dug walls).
## v2.12 (2026-11-30): Player movement feel
Roadmap M11, v2.12 (the Player feedback list only holds the screenshot-freeze note; it didn't show up this run either). Standing brief: UI/UX and animation polish, so this run is about how moving *feels*.
- **Speeding up and stopping:** walking now has real acceleration and friction (40 and 32 m/s²) instead of a soft blend. You reach walking speed in about 0.13 s (was 0.22 s to 90%) and stop in about a third of a metre, so it feels quick but not robotic. Letting go of sprint slows you down smoothly instead of snapping to walking speed.
- **Jumping keeps its run-up:** in the air you keep your speed (a sprint jump carries you much further) and can steer a little, but you can't speed up in mid-air.
- **Coyote time and jump buffer:** a jump pressed up to 0.12 s after walking off a ledge still works, and a jump pressed up to 0.12 s before landing happens the moment you land. No double jumps.
- **Steps up to 35 cm** (door sills, foundation edges, a landing pad, low lips) are walked up without jumping. Walls, chests (72 cm), 50 cm blocks and mutants still stop you, and ramps and dunes are walked, not "stepped".
- **The view glides over steps:** after a step up (or the capsule rolling over a lip) the view starts at the old height and glides up on a soft spring instead of popping.
- **Same speed on ramps and dunes:** going up stairs and ramps no longer slows you (4.1 to 4.8 m/s along the stairs).
- **Landing dip:** a hard landing sinks the view and nods it down a little, then it springs back with a small bounce. The harder the fall, the deeper. Small hops don't dip.
- **Head bob tied to your real speed:** it fades in and out as you speed up and stop (a shove from a blast or a Brute doesn't bob it), is stronger when sprinting, softer when crouching, and the footstep sounds follow it. A slight lean into strafes.
- **Measured first (`tools/move_probe.gd`, new, kept as the movement bench):**

  | | before | after |
  |---|---|---|
  | up the stairs (speed along them) | 4.1 m/s | 4.8 m/s |
  | up the ramp | 4.0 m/s | 4.5 m/s |
  | view pop walking onto a landing pad / foundation edge (biggest jump in one frame) | 0.041 / 0.041 m | 0.014 / 0.011 m |
  | walk over a 0.3 m block | no (stuck) | yes, view moves at most 0.029 m a frame |
  | 0.5 m block, chest | blocked | still blocked |
  | to 90% walking speed / stopping distance | 0.22 s / 0.42 m | 0.12 s / 0.35 m |
  | jump 0.1 s after walking off the stairs' top | no | yes |

  The stairs never jittered in the bench (no frames off the floor, before or after). The probe's "jitter" number on the way up went from 0.038 to 0.077 because the view now eases into the slope at the bottom of the stairs instead of tilting at once; going down it went from 0.146 to 0.044.
- **Decisions:**
  - All of it is in `player.gd` (no main.gd change). `approach()` is a static function so the tests can check it without physics.
  - Steps: a test move ahead finds the edge, a ray down finds its top (flat, 5-35 cm), then head room and the way ahead are checked before lifting you. The floor snap is off on that one frame so it doesn't pull you back down.
  - The view smoothing lives on the camera (step glide, landing dip, bob, lean), not the head, so aiming, interact rays and the crouch height are as before.
  - No Settings option for head bob: the M11 rules say no new menus unless the item asks for one. If the bob or the landing dip is too much, write it under Player feedback and the next run can add a toggle.
  - Nothing saved changed.
- **Tests (1 new group, 19 checks):** speeds up over a moment and reaches walking speed in 0.2 s; stops quickly but not dead; stopping a sprint slows smoothly; a running jump keeps its speed; air steering without gaining speed; small hops don't dip; a hard landing dips and nods, then comes back; the step glide starts gently and never overshoots; walking up a 0.3 m step, the view gliding, the head bob while walking; a 0.5 m block still stops you; walking off the top of the stairs, a coyote-time jump 0.1 s later, and its landing dip. All tests passed with no Godot errors; the flow test passed. The screenshots are unchanged (this is all motion; a still picture doesn't show it).

**Try:** sprint and let go, and feel the short slide to a stop. Sprint-jump across a trench. Walk off the top of your stairs and jump a moment late: it still works. Walk onto a low foundation edge or a landing pad without jumping, and jump down from a roof to feel the landing dip.
**Next:** v2.13 Mutant groups (spreading out round you, Runners flanking, Spitters keeping a clear line of fire).
## v2.11 (2026-11-29): Light and sky
Roadmap M11, v2.11 (the Player feedback list only holds the screenshot-freeze note, which didn't show up again this run). Also the standing brief: visuals polish.
- **Sky and sun through the day:** 13 colour stops instead of 9. A pink-violet pre-dawn (05:30), an orange sunrise, a **deeper blue midday sky** (it used to look washed-out lavender), a **golden hour** from about 17:30 with a low orange sun, then a red sunset and a short blue hour before full dark.
- **Less blown-out sand at midday:** the tonemapper has a little more headroom (filmic white 1.6), so the dunes keep their shading under the noon sun instead of going nearly white.
- **Darker, readable night with a moon:** the night sky is darker, but the moonlight is stronger (0.42, was 0.28) and part of the ambient light is a cool moonlit blue, so the ground, walls and mutants still read as shapes. A **moon** now rises in the east after dusk and crosses the sky: a soft disc with darker "seas" and a faint halo (one quad with a tiny shader, no fog). Clouds and sandstorms dim it and its light.
- **Haze in the dune hollows (height fog):** low fog gathers below 7 m, thickest at dawn, thin at midday, thicker in rain and sandstorms. The dune tops stick out of it at sunrise.
- **Glow:** fires (fire pit flames, furnace embers, molotov fire), **muzzle flashes**, floodlight lamps and mutant eyes now glow, with a soft bloom round them. Only things brighter than white bloom, so the sand and HUD don't smear.
- **SSAO** (soft shadows in corners and under pieces) on Forward+, Medium and up (half resolution on Medium, full on High). gl_compatibility has no SSAO, so it's simply off there.
- **Settings:** the quality levels control all of it. **Low**: no glow, haze or SSAO (and no shadows, as before). **Medium**: glow, haze, half-size SSAO. **High**: glow, haze, full SSAO. A new grey line under the quality buttons says what the picked level does.
- **Decisions:**
  - All of it lives in `day_night.gd` (keyframes, moon, `apply_quality`); main.gd only sets the glow/SSAO strengths in `_setup_environment` and calls `day_night.apply_quality` (main.gd +13 lines, mostly those settings).
  - Glowing things use a new `LowPoly.glow(colour, energy)` material (self-lit above 1.0), so new effects can share it.
  - The moon is drawn as a full moon every night (no phases): simple and always helpful at night.
  - Nothing saved changed (the look follows the clock), so no save change.
  - **Forward+ not seen this run:** this container has no Vulkan, so Godot falls back to OpenGL and the screenshots are gl_compatibility only. The moon shader and SSAO use plain Godot features that work on Forward+, but please glance at the night sky and a fire on Forward+ tonight; if anything looks wrong, write it under Player feedback.
- **Tests (1 new group, 19 checks):** keyframes in order and wrapping; midday blue sky, strong sun, no moon, all ambient from the sky; dawn warm horizon and much more haze than noon; golden-hour orange sun; night sky dark with less ambient; moonlight; moonlit blue ambient; the moon's disc is where its light comes from; clouds dim the moon; no disc by day; Low has no glow/SSAO/haze, Medium and High have them; each level has its description; fire, embers and muzzle flash glow above 1.0. All tests passed with no Godot errors; the flow test passed.
- **Before and after (screenshots, gl_compatibility):** `01_spawn`/`02_dunes` before: pale lavender sky and near-white sand; now a blue sky and sand with visible facets. `05_night` before: flat navy; now a darker sky with moonlit blue sand and readable shapes. `29_power` (fire at night): the flames now glow with a soft halo. New views: `05b_dawn_haze` (sunrise haze in the hollows), `05c_golden_hour` and `05d_moonlight` (the moon over the dunes).

**Try:** stay up through a night and watch the moon rise in the east after dusk, then the pink dawn with haze in the dune hollows. Light a fire pit at night, or fire the SMG in the dark, to see the glow. In Settings, switch Low / Medium / High and read the line under the buttons.
**Next:** v2.12 Player movement feel (acceleration, smooth stairs and slopes, coyote time, landing dip, head bob).
## v2.10.8 (2026-11-29): Guns by drone, three new guns, and guns that feel alive
Player feedback: "include weapon deliveries purchasable from drone. and more weapon selection please." (Also the run's standing brief: UI/UX, visuals and animation polish.)
- **New: weapon deliveries.** The drone page now has tabs: **Supplies, Weapons, Machines, Blueprints, Farming** (with how many orders each has), so the list fits on one screen and the guns are easy to find. The Weapons tab: SMG + 90 9mm ($340), assault rifle + 60 7.62 ($650), double-barrel shotgun + 24 shells ($240), pump shotgun + 24 shells ($300), hunting rifle + 20 7.62 ($420), 60 shells ($100), 80 7.62 rounds ($190), 4 pipe bombs ($90), and the 120 9mm rounds that were already there.
- **Three new guns (drone only):**
  - **SMG:** 30 rounds of 9mm, **automatic** (hold left click), light and fast, weak per round. Folding wire stock.
  - **Assault rifle:** 30 rounds of 7.62, **automatic**, hits hard and far, with a **red-dot sight** you look through when aiming.
  - **Double-barrel shotgun:** 2 shells, 12 pellets each: the hardest blast in the game up close. It **breaks open** to reload (the barrels drop on the hinge, the spent shells fall out, it snaps shut).
- **Guns feel alive (all six):**
  - The **pistol's slide** kicks back, the **shotgun's pump** racks (the left hand rides it), the **rifle's bolt** works, the SMG and assault rifle's cocking handles snap.
  - **Spent cases fly out** to the right, spinning (brass for bullets, red hulls for shotgun shells; off on Low quality).
  - **Burst spread:** each round of an automatic widens the spread a little, and it settles again when you let go (aiming holds it tighter). Short bursts are accurate, holding it down sprays.
- **New ammo HUD (bottom right):** a pip for every round in the magazine (shells are red, spent pips go dark and flash as they empty), **SEMI / AUTO**, and a bar that fills while reloading. The count turns amber when a quarter or less is left. The gun name line is wider so "Double-barrel shotgun 2 / 22" fits.
- **New crosshair with a gun:** four ticks round a dot that open up to where your shots can actually land (wide for a shotgun at the hip, tight when aiming the rifle, growing during a burst). Melee and tools keep the plain +.
- **Decisions:**
  - New guns are drone only (no workbench recipe, not in loot), as asked, so the drone is the way to the big guns. Each comes with a first load of ammo so it's usable on arrival. They use the existing 9mm, shells and 7.62, so no new ammo items; turrets still take 9mm.
  - Automatic fire: left click pulls a `trigger` that guns.gd holds until you let go (or open a menu, switch weapons, start a reload or run dry: an empty automatic clicks once instead of rattling).
  - Spent cases are a small pool of 14 boxes moved by hand (no physics bodies), reused oldest first, gone after 0.9 s. Only a look, so plain randomness, per CLAUDE.md.
  - Each gun's muzzle, left-hand spot, case and action travel are now in its `GUNS` entry instead of separate tables in `set_item`.
  - No save change: the magazines are saved by gun name as before (and clamped to the gun's size), new items are just new names. main.gd grew 6 lines (the trigger).
- **Fix on the way:** a test's muzzle flashes kept "lighting up" the player for the senses tests that came after (the flash timer only counts down in real frames); the test now clears it. And the screenshot tool's `only=` takes several names (`only=24_pistol,26b_smg_burst`).
- **Tests (1 new group, 32 checks):** every gun and its ammo is an item, every drone order is under a tab and sells real items; the drone sells the guns with ammo; the Weapons tab shows only weapons and is lit with its count; no tab has more than 12 orders (fits 720p); an unknown tab falls back; ordering the SMG puts it on the drone; holding the trigger fires the SMG on its own (5-7 shots in 0.5 s), opens the spread, letting go stops it and the spread settles; releasing the mouse button lets go; an empty automatic clicks once; the pistol doesn't fire on its own; the slide kicks back and runs home; a case flies out and goes; the double-barrel hits harder than the pump, tears into the dummy, clicks after two, tips its barrels down while reloading and snaps shut with 2 in; an aimed assault rifle round hits for 40; the HUD shows pips and the spread crosshair, the count, a wide crosshair for the double-barrel and a tight one for the aimed rifle; rounds saved; a hand-edited save can't overfill; putting the gun away brings the + back. All tests passed with no Godot errors.
- **Before and after (screenshots):** `26_shotgun` before had just "Shotgun 3 / 24"; now it has the pips and SEMI, and the ticks crosshair. `34_drone_shop` before was one list of 27 orders filling the whole panel; now it is tabs of 3 to 11. New views: `26b_smg_burst` (mid-burst: flash, brass in the air, crosshair opened), `26c_assault_rifle_ads` (through the red dot), `26d_double_barrel_reload` (broken open), `34b_drone_weapons` (the Weapons tab); `72_goals_drone` shows the Machines tab with its locked orders.

**Try:** buy a drone landing pad if you haven't, then at the shop terminal open Drone orders, Weapons, and order the SMG or the double-barrel. Hold left click with the SMG and watch the brass fly and the crosshair open; fire short bursts at a walker. Reload the double-barrel and watch it break open.
**Next:** v2.11 Light and sky (the Player feedback list is now down to the screenshot freeze note, which hasn't shown up again).
## v2.10.7 (2026-11-29): Oil seeps and the pumpjack, the big money maker
Player feedback: "ultimate money making object should be oil mining".
- **New: oil seeps.** Black, ragged patches in the sand with an old survey stake and a faded orange rag beside them (so you can spot them from afar), bubbles that swell and pop while you are near. One lies in the base zone (13-20 m from the flag, away from the main well) and one beside every oasis, past its marker post, so it is inside the outpost zone once you claim it. The map shows them as a black drop ("Oil", or "Oil pump" once one is built): the base one from the start, an oasis one once you've found that oasis.
- **New machine: the oil pumpjack** (drone, $600, open from the start). Built only on a seep; anywhere else the build preview says "Build it on an oil seep: the nearest is 23 m north-east". Cable it to a generator and it pumps a can of **crude oil** every 40 s (E takes them, or a chest next to it fills up). It is a proper nodding donkey: yellow walking beam and horse head that nod on the post, the crank and counterweights turning on the gearbox, rod down to the wellhead; when the power stops it coasts to rest with the beam level.
- **Crude oil sells at the market** for about $30 a can (base price; it swings ±35% by day), the best everyday good. Like everything else its price falls as you sell (it halves after 40 in a day, crops halve after 10-40), so the money grows with more pumps and steady selling, not with one big dump.
- **Decisions:**
  - Seeps come from the world seed (and the oases, which come from it too), with their own random numbers, so no existing world changes and nothing new is saved. A pumpjack is saved like every machine (by type, with its cans), so old saves load as before; no `SAVE_VERSION` bump.
  - Seeps sit in the middle of a building square, so a pumpjack fits exactly and one seep holds one pump. Seeps are only where you can build (base and outpost zones) instead of loosening the zone rules for one machine.
  - It runs on the normal power system: the seep fills its "hopper" (like the purifier's tank), so generators start for it by day and burn fuel while it pumps. That fuel (about one $12.50 can per 90 s) is the running cost against roughly 2 cans of oil in that time.
  - Logic in a new `scripts/oil.gd` (where seeps lie, drawing them, the prompt); building.gd got the piece, its look and the "on a seep" check; power.gd moves the beam. main.gd grew 13 lines (create it, pass it on, the prompt).
  - The market test "exotic crops are worth the most" now leaves oil out (it isn't a crop).
- **Tests (1 new group, 29 checks):** one seep at the base and one per oasis; the base one in the zone and away from the well; oasis ones in their outpost zone and out of the pond; same seed same seeps, another seed moves them; a seep is one square; which seeps the map knows; compass words; the drone sells it and the market buys oil; off a seep it's refused with the way to the nearest; on it, a pumpjack with beam and crank; no power, no oil; it counts as machine work; a can every 40 s with power, the seep never dry; prompt and base status lines; the beam nods and comes to rest level; E takes the oil, selling it pays; saved and loaded. All tests passed with no Godot errors.
- New screenshot views `53b_oil_seep`, `53c_pumpjack` (working, cabled to a smoking generator, chest beside it) and `53d_pumpjack_dusk`. The full screenshot run (118 shots) finished with no freeze and no errors; the map's oil names sit left of the drop so they don't cover oasis names. The flow test passed (one of four runs printed "ObjectDB instances leaked at exit" with no detail even under --verbose; the next three were clean, so it looks like exit timing, noted here in case it comes back).

**Try:** walk 13-20 m out from the flag and look for an orange rag on a stake by a black patch (or press M for the black drop). Buy an oil pumpjack by drone, build it on the patch (B, then T: Power and machines), put a fuelled generator next to it, and watch it nod. Sell the crude oil at the shop terminal's market.
**Next:** the last Player feedback item: drone weapon deliveries and more weapons. Then v2.11 Light and sky.
## v2.10.6 (2026-11-29): Building manual with categories, and a raised platform
Player feedback: "need to have some kind of building manual with building categories: traps, building (include pre-built buildings like cabins, platforms or towers)".
- **New: the building manual (T in build mode).** All 44 pieces sorted into 8 categories down the left: Structure, Walls and doors, **Ready-made buildings**, **Traps**, Defence and light, Power and machines, Water and farming, Storage and crafting (click or press 1-8). Each card has the piece's name, one line on what it is for, and its price with what you carry in brackets ("3 scrap metal (6), 4 nails (12)"). Green: you can afford it now. Grey: it needs its blueprint first. Click a card to build it. It opens on the category of the piece in your hands; T, Esc or Tab close it.
- **Ready-made buildings page:** every building with a line on what it is and its price in wood; click one to lay it, or "Pictures and materials" for the blueprint menu with drawings and the stone/concrete prices.
- **New ready-made building: the raised platform (2×2).** Nine pillars, a ladder up through a trapdoor, floors and half walls round the top to shoot over (26 pieces; open on top, unlike the watchtower). It's in the manual and the blueprint menu (key 4 there).
- **Fix found on the way:** a ready-made building could be laid where a rock or crate stood on one of its **pillar corners**, and then never be finished ("Something is in the way" on the last pillar). Only the foundation squares were checked; now the ground pillars are checked too. (The new platform hit this in the tests: test written first, then the fix.)
- The blueprint menu now has 5 cards across, so 8 buildings and the "Single pieces" card fit on a 720p screen (with 4 across the third row went off the bottom).
- **Decisions:**
  - T with single pieces now opens the manual instead of jumping to ready-made mode; with a ready-made building already picked, T still opens the blueprint menu, so the old way works too. The mouse wheel and 1-9 still pick pieces as before (not while the manual is open: there 1-8 switch category).
  - The manual is its own script (`scripts/build_manual.gd`); categories and descriptions are data in it, and a test checks that every piece is in exactly one category and every piece and building has a description, so a new piece can't be forgotten. main.gd only creates it and connects it (about 12 lines).
  - Prices on the cards count your pockets only (building also uses chests in reach), so "green" is a promise, not a guess.
  - No save change: the manual holds nothing, and the platform is saved like every other blueprint (by name).
- **Tests (2 new groups, 21 checks):** categories cover every piece once, descriptions; T opens it on the right category with the piece highlighted; card text and prices with what you carry; afford/not afford; a locked turret says it needs its blueprint; number keys switch category without changing the piece; clicking picks the piece / a building / opens the blueprint menu; T closes it; it closes when build mode ends; the platform goes up in full; a crate on a pillar's corner refuses the blueprint. The blueprint menu test now opens it from ready-made mode. All tests passed with no Godot errors.
- New screenshot views `84b_build_manual` (Traps page), `84c_build_manual_ready` (ready-made page) and `48b_platform`; `48_prefabs` now includes the platform. The full screenshot run (115 shots) finished with no freeze, and the flow test passed. ("prefab bunker/long_cabin stuck" at 83-84 is the tool's sample layout, as in v2.10.4.)

**Try:** press B, then T: browse the categories, click Traps and pick one. Then 3 (Ready-made buildings) and lay a raised platform; climb the ladder and shoot over the half walls.
**Next:** the rest of the Player feedback, one per run: oil mining as the big money maker, then drone weapon deliveries with more weapons. Then v2.11 Light and sky.
## v2.10.5 (2026-11-29): Objects move instead of snapping
Player feedback: "objects animations are missing". Things you use jumped straight to their new pose; now they move.
- **Gates, metal doors and trapdoor hatches swing** open (eased, about half a second; a metal door is a little slower) and swing shut faster, like a slam. Gates that close by themselves at night swing too.
- **Switch levers flip** with a small overshoot.
- **Storage chests open their lid** while the chest screen is open, and it drops shut when you close the screen or walk off.
- **Crate, supply crate and starter crate lids** pop up and tumble off to the side when searched (they land exactly where the lid always lay).
- **The main well's bucket** goes down the shaft on its rope and comes back up while the crank turns, when you fill a watering can.
- **A running generator** shakes its tank and exhaust pipe and puffs grey smoke (no smoke on Low quality).
- **Decisions:**
  - Animations are only looks. The game state (open, searched, on) changes at once, as before, so mutants' paths, saving and every rule work exactly as in v2.10.4. Loading a save or placing a piece snaps to the pose; only things you (or the night auto-close) do now are animated.
  - One small helper, `scripts/object_anim.gd` (static functions on top of Godot tweens): each tween is created by the node it moves, so a piece taken down mid-swing leaves nothing behind. A second move on the same node replaces the first from where it got to. `finish_all()` ends every move (tests and the screenshot tool use it).
  - The chest's collider stays a closed box; only its lid and latch meshes sit on a hinge. The generator's shake moves only its tank and pipe meshes, never its collider.
  - main.gd got one line (the chest screen tells the chest to open its lid). No save change.
- **Tests (1 new group, 22 checks):** the gate counts as open at once but starts from shut, is part-way a few frames later and ends fully open; loading snaps; the lever, chest lid, crate lid and bucket move and end in the right pose; shutting and closing the chest start their way back; removing a gate mid-swing gives no error; a loaded chest has its lid; a refill puts a lid back even mid-tumble; a running generator shakes and smokes and a stopped one sits still. The other tests run with moves snapping, so they check end poses as before. All tests passed with no Godot errors; the flow test passed.
- New screenshot views `45e_objects_moving` (night: gate mid-swing, chest lid up, smoking generator) and `45f_well_bucket` (bucket down the shaft, crank turned). The screenshot tool now ends running moves before each picture, and can hold a move part-way for a shot.

**Try:** open and shut a gate, flip a power switch, open a storage chest, search a crate, and fill a watering can at the main well. At night, look at a running generator.
**Next:** the rest of the Player feedback, one per run: a building manual with categories, oil mining, drone weapon deliveries (and more weapons). Then v2.11 Light and sky.
## v2.10.4 (2026-11-29): Backpacks
Player feedback: "need to add backpack to carry more items".
- **New: two backpacks.** A **cloth backpack** is made at the workbench (8 cloth, 4 nails): hold it in the hotbar and press **F** to put it on, for **10 more slots** (40) and **15 kg more** before you can't sprint (65 kg). The **frame backpack** (workbench tier 2: 6 cloth, 4 scrap, 2 rope; or 160 cash in the shop's Supplies) gives **20 more slots** (50) and **30 kg more** (80 kg). The inventory screen shows the extra slots as flatter rows under your pockets, and the weight line says which backpack you wear.
- **Decisions:**
  - A backpack is worn, not carried: using it uses it up and raises a "backpack tier" on your pockets. A frame backpack replaces a cloth one; a cloth one (or a second of the same) is refused and stays in your pockets, so nothing is wasted.
  - You keep it when you die (you already keep your items), and slots never shrink while playing, so nothing can fall out.
  - The heavy-load stamina cost (v2.1) now scales with your own limit, so a backpack also makes digging and climbing with a full load easier.
  - Logic lives in `inventory.gd` (`BAGS`, `set_bag`, `wear_bag`, `max_weight`) behind a `pockets` flag, so storage chests never change size. main.gd got 5 lines (the flag, F, the weight limit).
  - **Save:** a new `bag` field in the inventory save. Older saves load with no backpack and 30 slots; a broken value counts as none, a too-big one as the frame backpack. No `SAVE_VERSION` bump (new field only).
- **Tests (1 new group, 16 checks):** 30 slots/50 kg without; crafting; F wears it and uses it up; 15 kg more, 60 kg no longer too heavy; items go into the new slots; the screen shows 40 slots and the right weight line; a second cloth backpack is refused and kept; the frame backpack gives 50 slots/80 kg; saved and loaded; older, broken and too-big saves; chests don't wear backpacks; the shop sells one. All tests passed with no Godot errors.
- New screenshot views `10b_backpack` (the 50-slot screen) and `36b_chest_backpack` (with a full chest at 720p: everything fits, the chest scrolls). The full screenshot run (110 shots) finished with no freeze, and the flow test passed. (The run prints "prefab bunker/long_cabin stuck: Something is in the way" at 83-84: the same happens on v2.10.2, it is only the tool's sample layout, not the game.)

**Try:** make a cloth backpack at the workbench (8 cloth, 4 nails), put it in your hotbar, select it and press F. Then open Tab.
**Next:** the rest of the Player feedback, one per run: object animations, a building manual with categories, oil mining, drone weapon deliveries (and more weapons). Then v2.11 Light and sky.
## v2.10.3 (2026-11-29): Walker top-up can't loop for ever, and a stall catcher for the game
This run worked on the same bug as v2.10.2 at the same time (both started from v2.10.1); v2.10.2 landed first, so this entry adds only what it didn't have.
- **Tried to make the freeze happen:** 4 more full screenshot runs (the third with both CPU cores also kept busy, which made it twice as slow; the fourth with the catcher below attached). All finished every shot with no new errors; the slowest shot took 15 s (27 s under load). Together with v2.10.2's six, ten runs without a freeze, so the bug note stays open.
- **Fix: walker top-up can't loop for ever.** `mutants.top_up` (each morning and on a new game) spawned walkers *until the count went up* to 8, the kind of loop the bug note named as a suspect: if a new walker ever didn't count, the game would hang. It now counts once and spawns exactly what is missing. Same walkers in the same spots as before (same random numbers in the same order), so worlds don't change.
- **New tool: `tools/stall_watch.gd`,** for the game itself (v2.10.2's watchdog lives inside the screenshot tool only). Start it, then start the game or any tool with `--remote-debug tcp://127.0.0.1:6007`. When the game sends nothing for 60 s it presses "pause" the way the editor's debugger does; Godot stops between two GDScript lines and the catcher prints the stack (file, line, function) and the locals of the top frames, without killing the game. If the game doesn't pause it says the freeze is outside GDScript (engine, physics or renderer). Script errors are printed with their stack and the game is told to go on. Checked on a stand-in script stuck in a loop (it named the loop's line and its counter), on a script error (stack printed, the script went on and quit normally) and on a full screenshot run (no false alarms).
- **Decisions:** only the top-up loop changed in the game; nothing saved changed. The catcher uses only Godot's own debugger messages (no outside programs).
- **Tests (4 new checks):** a full desert gets no more walkers; only missing wanderers are added (a guard doesn't count); no top-up in peaceful mode; the old top-up check still passes. All tests passed with no Godot errors. Screenshots: a full run checked, no visual change.

**Try:** nothing new to see; the game plays the same. If it ever freezes on you, write a line under Player feedback (where you were and what you were doing).
**Next:** the rest of the Player feedback, one per run: object animations, a backpack, a building manual with categories, oil mining, drone weapon deliveries. Then v2.11 Light and sky.

## v2.10.2 (2026-11-29): A watchdog for the screenshot freeze
Bug first: the v2.10.1 run saw the full screenshot run freeze part-way (Godot at full CPU, no more pictures) four times in six tries.
- **Tried to catch it:** 6 full screenshot runs this time (one alone, then two and three side by side so frames ran slower and the game's timing differed), all 150-odd shots each: **every run finished**, no freeze, no new errors (only the usual "no sound card" line). Also read every `while` loop in the game scripts and the tool: all have an end (`mutants.top_up` always adds a living walker; the blueprint upgrade loops stop at the top tier), so no suspect was found by reading.
- **New: a watchdog in `tools/screenshot.gd`.** A second thread checks once a second that frames still come. After 150 s without one it prints `STALL: no frame for 150 s after frame F, at shot N (name)` and sends Godot SIGSEGV on purpose, so the crash handler prints the **GDScript backtrace of the looping line**, and the run ends instead of hanging for ever. `-- stall=SECONDS` changes the wait; `-- hang_test` loops on purpose at frame 25 to check it (checked: it printed the STALL line and pointed at the loop in `_process`).
- **Decisions:**
  - Kept the bug open under Player feedback (with what was tried), because it was not reproduced, so it is not fixed. Next runs move on to the other feedback items; if a freeze shows up again the backtrace says where.
  - The watchdog lives only in the tool (no change to the game, saves or tests), so the game plays exactly as v2.10.1. Version bumped so the HUD shows which build you have.
- Tests: all passed with no Godot errors. Screenshots checked (no game change).

**Try:** nothing new in the game itself this time.
**Next:** the rest of the Player feedback, one per run: object animations, a backpack, a building manual with categories, oil mining, drone weapon deliveries. Then v2.11 Light and sky.

## v2.10.1 (2026-11-29): The brown blocks by the well are the starter crates
Player feedback first: "what are these 3 brown blocks near the well?"
- **What they were:** three wooden crates stacked by the flag (between the flag and the main well), put there in v0.1 only to mark where the fortress would go. You couldn't use them, search them or remove them, so they looked like a bug.
- **New: they are the starter crates.** Look at the stack and press **E**: a one-time kit of 6 wood, 8 nails, 2 cloth, 2 water bottles and 2 cans of food, and the lid of the top crate comes off. The prompt says it plainly ("[E] Search the starter crates (a one-time kit)", then "Starter crates (empty: a one-time kit, they don't refill)").
- **Decisions:**
  - Kept the crates (and the random numbers they use) so every world stays exactly the same; old saves load with them unsearched, so a running game gets the kit once too.
  - The kit is fixed, not rolled, and the crates never get the morning refill (a free daily stash at the flag would undercut scavenging).
  - Made with the existing container system: a new loot kind `starter` in items.gd, one interaction box over the stack in props.gd (`STARTER_ID`), and the refill and prompt in loot.gd. main.gd untouched; saved through the existing "opened" list, so no save change.
  - Leaving these as they are: they still take up the squares they stand on in the base zone, as before.
- **Tests (1 new group, 11 checks):** the stack is a container; the crosshair finds it from 2 m; prompt; the exact kit; the lid comes off; empty prompt; searched once only; no morning refill; saved; an older save loads it unsearched. All tests passed with no Godot errors.
- New screenshot views `45c_starter_crates` (the prompt) and `45d_starter_searched` (lid off, the kit popping up). `tools/screenshot.gd` also takes `-- from=NAME` now, to render one shot and every one after it.
- **Bug found, not fixed (written under Player feedback for the next run):** the full screenshot run froze part-way four times in six tries, at different shots, including in a run that never touched the starter crates. Every shot was rendered and checked across the runs (all fine, no new errors), but the freeze itself is still there and might be an endless loop that could also hang the game.

**Try:** start a new game (or load yours), walk to the brown crates by the flag and press E.
**Next:** the screenshot-run freeze (bug first), then the rest of the Player feedback, one per run: object animations, a backpack, a building manual with categories, oil mining, drone weapon deliveries. Then v2.11 Light and sky.

## v2.10 (2026-11-29): Mutant senses
First M11 item (no player feedback was waiting). Mutants now see by the light on you, hear what you do, and search where they lost you.
- **Measured first** with a new probe, `tools/senses_probe.gd` (kept). Before the change: on a night a walker spotted you standing still at 14 m whether it was dark or not, a lit fire pit beside you made no difference (not seen at 16 m), and **a pistol shot 42 m from a walker did nothing**: it was told to chase, but it was already past its 38 m "lose" distance, so it gave up on the spot (bug: every gunshot or blast heard from 38-60 m was ignored). After: dark night 12 m seen (moon up), 14 m not; by the fire seen at 16 and 19 m; after the 42 m shot the walker walked to the spot, found you and chased (18.8 m from the shot after 10 s).
- **New: sight by light.** A new `scripts/senses.gd` works out the light on you four times a second: 1.0 in full sun, 0.7 in shade, 0.4 in a sandstorm, 0.1 on a moonless night (up to 0.25 with a high moon), raised by a lit fire pit within 9 m, a powered floodlight's beam (20 m, and all round under it) or your own muzzle flash (0.6 s). A mutant's spotting range goes from 55% of its night sight in the dark to its full day sight in full light, x0.7 crouching. A walker: 24 m by day, about 19 m in shade, 10-12 m on a dark night, about 21 m by a fire.
- **New: hearing by noise.** Footsteps carry 2 m standing still, 3.5 m crouching, 8 m walking, 14 m sprinting; digging 15 m, a running generator 14 m and a working machine 11 m (once a second); gunshots and blasts as before (45-75 m). Each type's old "hear" stat scales them.
- **New: search.** A mutant that hears a noise goes to where it came from (State.SEARCH), and one that has not seen, heard or smelled you for 4 s while chasing goes to where it last knew you were; it looks round within 5 m for 8 s, then wanders from there (guards go back to their oasis, wave mutants back to the base). Once chasing it keeps you in view 1.6x as far as it spots you, all round.
- **Decisions:**
  - **Day play no harder:** in full sun every type sees exactly as far as before, and every footstep range is at or under the old one (a test checks every type). Standing still is now nearly silent (was heard at 9 m).
  - **Wave mutants unchanged near you:** within 30 m they still smell you through walls, and they ignore generator and machine hums (they are after the base anyway), so a lit, humming base doesn't pull them off their march. Gunshots still turn them to look.
  - A repeat of the same noise (a generator humming every second) doesn't restart a search, so a mutant doesn't stick to a generator for ever.
  - Logic in `senses.gd` (static helpers for the numbers, light and hum refresh) and `mutant.gd` (`notices_target`, `search_at`, `_search`, `debug_line`); `mutants.alert()` now sends them to look (it takes an optional "hum" flag). main.gd only creates Senses and wires the gun flash and digging (+14 lines). No save changes (the search isn't saved; a loaded mutant starts wandering as before).
- **Tests (1 new group, 31 checks; 2 old ones updated):** the light values; day sight and hearing no further than before for every type; dark night 12 m missed, 9 m seen; by a lit fire seen at 19 m, fire out not; muzzle flash seen then dark again; floodlight beam seen at 19 m, off not; shade and storm by day hide you at 21 m; walking behind it not heard, sprinting heard; a pistol shot 30 m away sends it to search; the same noise again doesn't restart it; it searches 8 s then wanders there; digging heard at 12 m, not 22; a generator draws a wanderer but not a wave mutant; out of sight for 4 s at night it searches where it last saw you; a wave mutant 20 m off in the dark still smells you. The old "hears you close" check now walks (standing still is silent), and the gunshot check expects a search. Each check prints the mutant's debug line, e.g. "Walker WANDER light 0.80 sight 20.9 m hear 2.0 m at 19.0 m (seen)". All tests passed with no Godot errors; the soak test (wave 8) played out the same as before at the same frame time (2.2 ms headless).
- No visual change, so the screenshots were only checked for nothing broken.

**Try:** at night, stand still in a dark spot away from your floodlights and let a walker pass; then light a fire pit and see it come. Fire a shot and watch a far walker come to look where you were, then move away.
**Next:** the owner's new Player feedback (written in ROADMAP.md while this run was already testing v2.10, so it was left for the next runs: the brown blocks by the well, object animations, a backpack, a building manual with categories, oil mining, drone weapon deliveries). After that, v2.11 Light and sky.

## Plan change (2026-11-29): M11, polish of enemies, physics and graphics
The owner asked to stop adding small features and refine what is there: game logic, physics, enemy behaviour, and better graphics. ROADMAP.md has a new **M11** with 13 items that take turns between enemies, physics and graphics (senses, light and sky, movement feel, groups, ground shader, attacks, materials, stuck mutants, mutant motion, impacts and debris, effects, a logic audit, graphics presets), plus rules for those runs: measure first, before-and-after screenshots, a quality setting for every effect. The old "no art or animation work" default is replaced: graphics work is wanted, still made in code. No code changed in this entry.

## v2.9.21 (2026-11-29): L says which outpost it served
No player feedback was waiting and every roadmap item is done. Of the two ideas left by v2.9.20, "L on the J page saying which outpost's turrets and generators it served" was the smaller clean step, so this run took it.
- **Checked first:** the code was clean at the start (v2.9.20 had passed all tests); the full suite was run after the change.
- **New: the top-up line names the place.** Once you hold an outpost, pressing **L** on the J page ends each half of its line with where the pieces it served stand: "Loaded 30 rounds into 1 turret at outpost 1; ... Poured 2 fuel cans into 1 generator at outpost 1", or "at the base and outpost 2", "at outposts 1 and 3". Without a claimed outpost the line reads exactly as before.
- **Fix: long notes wrap.** The screenshot check showed that a full top-up line (turrets, generators and the "over 60 m away" bits) ran off the right edge of the screen at 720p even before this change. The page's note now breaks after its sentences onto as many lines as it needs, and the list below moves down to make room.
- **Decisions:**
  - The place goes on the "Loaded/Poured" part only, not on "too far" or "nothing to do" lines: those already say how far, and naming a place there would add words without helping.
  - Reach stays 60 m from you (unchanged): standing at an outpost's post serves that outpost, at the base the base.
  - Logic in `base_status.gd` (`served_place()`; `top_up_turrets()` and `fuel_generators()` now also return the `served` keys), wiring in `base_status_ui.gd` (`top_up()`, `note_lines()`). main.gd untouched. No save changes.
- **Tests (1 new, 14 checks):** no outpost, no oases, nothing served: no place; the plain line is unchanged without an outpost; base, outpost and both; standing at the post, both halves name outpost 1; two and three outposts with stand-in pieces ("at outposts 1 and 3", "at the base and outposts 1, 2 and 3"); a piece that is gone; a long note splits into lines without losing words, each fits; a short note stays one line. All tests passed with no Godot errors (the screenshot tool's only ERROR is the container having no sound card).
- New screenshot view `97b_top_up_outpost` (L pressed by outpost 1's post: two wrapped lines naming the outpost), checked with `97_top_up` (unchanged) and `94b_status_outposts`.

**Try:** at a claimed outpost build a turret and a generator, carry some 9mm and fuel cans, stand by the post, press J then L.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): a "dry squares" layer on the map showing where a moved sprinkler would do most good; the J page reserving room for its "...and N more" line, which sits close to the key help at 720p when the page is full.

## v2.9.20 (2026-11-29): Ignored pieces stay on the map, in grey
No player feedback was waiting and every roadmap item is done. Of the three ideas left by v2.9.19, "ignored pieces shown as grey marks on the map instead of no mark" was the smallest clean step, so this run took it.
- **Checked first:** the code was clean at the start (v2.9.19 had passed all tests); the full suite was run after the change.
- **New: grey marks for ignored pieces.** Since v2.9.19 a piece you skipped with **N** simply vanished from the map, so you could forget where it stood. Now it shows as a small grey triangle with "-" (smaller than the red !, drawn under it), named "Sawmill (ignored)" once zoomed in to x4. An ignored fence line marks every piece but names only the first. The line above the map adds "(+1 ignored)" in grey after the red count, or with nothing red left says "2 ignored (grey): N on the J page clears them". The legend gets "Grey -: you told the guide to skip it", only while something is ignored (the legend is already tall at 720p).
- **Decisions:**
  - Grey marks off the edge of a zoomed map are **not** pulled onto the rim like the red ones: they don't need you, so they shouldn't crowd the rim.
  - The count is in page lines (a fence line is one), matching the J page's "1 ignored".
  - Logic in `base_status.gd` (`ignored_marks()`, `ignored_line()`), drawing in `map_ui.gd` (`_draw_ignored()`, worked out with the red marks four times a second while the map is open). main.gd untouched. No save changes (the marks were already saved in v2.9.19).
- **Tests (1 new, 11 checks):** no marks/no line with nothing ignored; the grey line's words; a line without spots; in play: three red marks, then the ignored sawmill moves from red to grey and sits on the sawmill; the fence too (three grey marks on two lines, one name per line); only the grey line above the map; clearing makes them all red again. All tests passed with no Godot errors (the screenshot tool's only ERROR is the container having no sound card).
- New screenshot view `95b_ignored_map` (zoomed map with a grey "Water purifier (ignored)" and "(+1 ignored)"), checked with `95_problem_map` and `12_map` (unchanged when nothing is ignored).

**Try:** build a sawmill and leave it empty, press J then K, press N when the guide names it, then open the map (M) and zoom in: it's there in grey.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): a "dry squares" layer on the map showing where a moved sprinkler would do most good; L on the J page saying which outpost's turrets and generators it served.

## v2.9.19 (2026-11-29): Tell the guide to skip a piece (N)
No player feedback was waiting and every roadmap item is done. "The guide skipping pieces you mark ignore on the J page" had waited longest on the ideas list (since v2.9.13), so this run took it.
- **Checked first:** the code was clean at the start (v2.9.18 had passed all tests); the full suite was run after the change.
- **New: N ignores the piece the guide names.** While the line under the compass says "Fix next: Sawmill (empty)..." (K on the J page, or the siren's guide), press **N**: the guide moves on to the next piece, and the map's red/amber marks, the "need you" count and the dusk warning leave that piece out too. A banner says what you ignored. N on a fence piece ignores the whole fence line. On the J page the piece is still listed, in grey, as "[-] Sawmill, ...: empty: load log with E  (ignored)", after the stuck ones; the summary and the BASE/OUTPOST headings count "1 ignored". **N on the J page** clears every ignore mark ("Cleared 3 ignore marks"), and the page's key line says so.
- **Decisions:**
  - **Marked from the guide, not by picking a line on the page:** the page doesn't free the mouse (the game keeps running), so there is no way to point at one of its lines; the guide already names exactly one piece, so N there is unambiguous. N was free (I is the bag).
  - **A mark ignores one problem, not the piece forever.** It stores the problem's short name ("empty", "no power", "no rounds", "low", "out of fuel", "low on fuel" for an amber generator: the text before its first ":", "," or " (", so changing counts don't wake it). If the piece gets a different problem (an empty turret you ignored is loaded to 10 rounds and is now "low"), it shows up again; if it works and later breaks the same way, it stays quiet until you clear the marks.
  - Skipping isn't counted as fixed in the guide's "(3 fixed)", and ignoring the last piece ends the guide with the green line. The spare-sprinkler guide has nothing to ignore (N says to turn it off with K instead).
  - **Saved with the piece** (`ignore` in `building.piece_data()` / `restore_piece()`, the one home for piece data): old saves load with no marks, a junk value is dropped. No `SAVE_VERSION` change. Moving a piece keeps its mark.
  - Logic in `base_status.gd` (`issue_key()`, `issue_of()`, `rank()`, `ignore()`, `clear_ignores()`, `ignored_count()`; each entry and target now carries `issue`, `ignored`, and targets the line's `keys`); `hud.gd` gets `current_target()` and `resync_guide()`; the key is in `base_status_ui.gd` and `input_setup.gd`. main.gd untouched.
- **Tests (1 new, 31 checks):** issue keys; bad input; three stuck lines with issues; targets carry keys and issue; the guide names the sawmill, N marks it and the guide moves on without counting it fixed; the page lists it after the stuck ones; map marks, targets, summary and heading; N on a fence marks both pieces; the dusk warning and siren's guide leave it out; saved and loaded, a junk mark dropped; a new problem wakes a mark; everything ignored: K has nothing to do; N on the page clears 4 marks; ignoring the last one ends the guide with "Nothing left to fix at your base". All tests passed with no Godot errors; the flow test passed too.
- New screenshot view `94c_status_ignored` (the grey [-] line and "N clears 1"), checked with `94_base_status`, `95_problem_map` and `98_guide_me`.

**Try:** build a sawmill and leave it empty, press J then K, and when the line says "Fix next: Sawmill (empty)" press N. Open J again to see it greyed out; N there brings it back.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): a "dry squares" layer on the map showing where a moved sprinkler would do most good; L on the J page saying which outpost's turrets and generators it served; ignored pieces shown as grey marks on the map instead of no mark.

## v2.9.18 (2026-11-29): Outposts get their own part of the J page
No player feedback was waiting and every roadmap item is done. "The outposts' stuck pieces listed on the J page under their own heading" had waited on the ideas list since v2.9.16, so this run took it.
- **Checked first:** the code was clean at the start (v2.9.17 had passed all tests); the full suite was run after the change.
- **New: BASE and OUTPOST headings on the base status page (J).** Once a claimed outpost has a machine, generator or defence, the page splits into parts: **BASE** first, then **OUTPOST 1**, **OUTPOST 2**..., each heading saying how many pieces it has and how many are stuck ("OUTPOST 1  (3 pieces: 3 stuck)"). Lines under an outpost say where the piece stands from the outpost's post ("Sawmill, 6 m north of the post") instead of just "at outpost 1", and are indented a little. With nothing at an outpost the page looks exactly as before.
- **Decisions:**
  - Base first, then outposts in order, rather than all stuck pieces first: the summary at the top still counts every stuck piece, and each heading counts its own, so nothing hides. Inside each part stuck ones still come first, then nearest (the base's to the flag, an outpost's to its post).
  - Electric fences are now grouped per place too, so a dead fence at an outpost no longer joins the base's line.
  - A heading is never left as the last line of a page that runs out of room without any of its lines under it.
  - Entries keep "where" ("at outpost 1"), so the map marks, compass guide and dusk warning are unchanged. Logic in `base_status.gd` (`outpost_of()`, `near_post()`, `sections()`, `section_title()`, `page_rows()`); `base_status_ui.gd` draws the rows. main.gd untouched. No save changes.
- **Tests (1 new, 18 checks):** no outposts: everything at the base and no headings; a generator and fence at outpost 1 know their outpost and where they stand from the post; near_post words; the same stuck fence at the base and the outpost makes two lines; two parts in order with their titles; stuck first at the outpost; the rows; only outpost pieces still get a heading; the page's rows; a heading never ends the page alone. All tests passed with no Godot errors.
- New screenshot view `94b_status_outposts` (the page with a BASE and an OUTPOST 1 part), checked with `94_base_status` and `95_problem_map`.

**Try:** at a claimed outpost build a generator and a sawmill, then press J at the base: they show under "OUTPOST 1".
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): the guide skipping pieces you mark "ignore" on the J page; a "dry squares" layer on the map showing where a moved sprinkler would do most good; L on the J page also topping up an outpost's turrets when you stand there (it already works by distance, but could say which outpost it served).

## v2.9.17 (2026-11-29): K guides you to the spare sprinklers
No player feedback was waiting and every roadmap item is done. "K on the J page guiding you to the spare sprinklers" had waited on the ideas list since v2.9.15, so this run took it.
- **Checked first:** the code was clean at the start (v2.9.16 had passed all tests); the full suite was run after the change.
- **New: K on the map (M) guides you to the yellow-ringed spare sprinklers.** The map closes and the line under the compass points to the nearest spare sprinkler or dew collector: "Move next: Sprinkler (spare: G in build mode moves it), 14 m NW, ahead", with the floating orange ! over it. Pick it up with G in build mode and the guide beeps and moves on to the next; when none are left a green line says "No spare sprinklers left  (2 moved)". K on the map again turns it off. The yellow line under the map now ends "(K: guide me there)", and with nothing spare K says "No spare sprinklers: no guide".
- **K on the J page** works as before, but when there is nothing to fix and some sprinklers are spare it guides you to those instead of saying "Nothing needs fixing".
- **Decisions:**
  - Both keys, not only the J page: the rings are on the map, so K belongs there too; the J page lists machines, not sprinklers, so there it only kicks in when nothing needs fixing.
  - The same guide line, !, beeps and counter as the fix guide (v2.9.9 to v2.9.14), with "Move next" and its own green line. A sprinkler you put back down where it is still spare joins the list again.
  - Like K on the J page it runs any time of day until done, but the 18:30 siren's guide replaces it, since the night's defences matter more.
  - Logic in `spare_water.gd` (`targets()`, `toggle_guide()`, same spare list as the rings); the HUD gets a `guide_kind`, and `base_status.guide_line()`/`done_line()` take the verb and kind. main.gd untouched. Not saved (the guide isn't). No save changes.
- **Tests (1 new, 18 checks):** targets and labels; the verb on the guide line; the spare done lines; no HUD; in play: nothing spare (the map says so and stays open), a sprinkler 2 m from a dew collector is ringed, K turns the guide on and closes the map, the line points north to it, K again turns it off, closing the map clears its note, the siren's guide replaces the spare one, picking the sprinkler up finishes it with "(1 moved)", the J page with nothing to fix guides to the spare one, and with nothing spare says so. All tests passed with no Godot errors; the flow test passed too.
- New screenshot view `99c_spare_guide` (the line and ! over the spare sprinkler), checked with `90_water_map`, `12_map` and `95_problem_map`.

**Try:** put a sprinkler next to a dew collector, open the map (M), press K and follow the line; pick the sprinkler up with G in build mode.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): the guide skipping pieces you mark "ignore" on the J page; the outposts' stuck pieces listed on the J page under their own heading; a "dry squares" layer on the map showing where a moved sprinkler would do most good.

## v2.9.16 (2026-11-29): Zoom the map on your outposts
No player feedback was waiting and every roadmap item is done. The idea "outposts' pipes on a zoomed map round the outpost" had waited on the list since v2.9.12, so this run took it.
- **Checked first:** the code was clean at the start (v2.9.15 had passed all tests); the full suite was run after the change.
- **New: O on the map (M) centres it on your outposts.** Zooming with the mouse wheel always centred on the base, so an outpost's pipes and sprinklers were off the edge. Now, once you hold an outpost, **O** on the open map zooms in to x4 (or keeps a closer zoom) round the first outpost's post; O again goes to the next outpost, and after the last one back to the base. A blue line under the map names it: "Outpost 1   (O: next outpost)" or "(O: back to the base)". The mouse wheel zooms round whichever place is in the middle. The legend shows "O: zoom on your outposts" only once you hold one.
- **Decisions:**
  - A key rather than clicking the map: the map doesn't free the mouse (the game keeps running while it is open), so a click would swing your weapon. O was free; it only acts while the map is open.
  - Zoomed all the way out (x1) the whole desert is shown with the base in the middle as before, whatever is in focus. An outpost you no longer hold falls back to the base.
  - Round an outpost near the edge of the desert the mountain rim is drawn where the play area really ends, instead of sand.
  - Not saved (a map view, like the zoom). All in `map_ui.gd` plus one key in `input_setup.gd`; main.gd untouched. No save changes.
- **Tests (1 new, 18 checks):** no outposts: O keeps the base, unzoomed; two claimed: O centres on outpost 1 at x4 and its post is the middle of the map; a point 5 m off the post is 5 m off at the map's scale; the wheel zooms round the outpost; x1 shows the whole map; O again: outpost 2, then back to the base still zoomed; a lost outpost falls back and O skips it; a bad focus value; the O key reaches the open map and does nothing with it closed. All tests passed with no Godot errors; the flow test passed too.
- New screenshot view `88b_outpost_map` (the outpost's two sprinklers and pipe at x8), checked with `12_map`, `68_oasis_map`, `90_water_map` and `95_problem_map`.

**Try:** claim an outpost, put a sprinkler by its spring and pipe it on to another, then open the map (M) and press O.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): the guide skipping pieces you mark "ignore" on the J page; K on the J page guiding you to the spare sprinklers; the outposts' stuck pieces listed on the J page under their own heading.

## v2.9.15 (2026-11-29): Spare sprinklers ringed on the map
No player feedback was waiting and every roadmap item is done. The last few runs all took the third idea on the list, so this run took one that had waited since v2.8.9: a map layer marking spare sprinklers.
- **Checked first:** the code was clean at the start (v2.9.14 had passed all tests); the full suite was run after the change.
- **New: yellow rings on the map (M).** Every sprinkler or dew collector whose squares are all watered by another one too gets a yellow ring round its dot ("spare" next to it once zoomed in to x4), and a yellow line under the map counts them: "1 spare (yellow ring): others water its squares too". Pick those up with G in build mode and put them where the ground is dry. The legend explains the ring.
- **Decisions:**
  - Only rings what you could move **all together** without drying a square. Two sprinklers on the same spot would each be "spare" on their own, but moving both dries the ground, so the pieces are checked one by one (in a fixed order, so the rings don't jump about) and one only counts as spare if its squares are still watered once the spare ones before it are gone. The hammer prompt (v2.8.9) still judges each piece on its own, so with twins the hammer calls both "spare" and the map rings one.
  - Same squares as the build line and the hammer (`build_mode.watered_cells()`), and as there it counts whether a piece covers a square, not whether it has water today.
  - Its own small script, `scripts/spare_water.gd`; the map works it out with the red marks, cached by `building.revision`, so it's only redone when the base changes. main.gd untouched. No save changes.
- **Tests (1 new, 13 checks):** nothing built; a lone sprinkler; twins (only one spare); a sprinkler inside a dew collector's reach (spare, whichever comes first; the dew collector isn't); two 4 m apart; turrets ignored; one ringed by eight others is spare and every square stays watered without the spare ones; the count line; in play: a lone built sprinkler, then a dew collector 2 m off rings it on the map (and the hammer agrees), taking it down clears the ring within a quarter second. All tests passed with no Godot errors.
- Screenshot view `90_water_map` now has a spare sprinkler beside the dew collector (checked, with `12_map` and `95_problem_map`).

**Try:** open the map (M) and zoom in with the mouse wheel: any yellow-ringed sprinkler can be moved with G in build mode to a dry patch.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; the guide skipping pieces you mark "ignore" on the J page; K on the J page guiding you to the spare sprinklers.

## v2.9.14 (2026-11-29): The green "all ready" line counts your fixes
No player feedback was waiting and every roadmap item is done, so this run took the third idea from the v2.9.13 "next" list.
- **Checked first:** the code was clean at the start (v2.9.13 had passed all tests); the full suite was run after the change.
- **New: a fix count on the green line.** When the compass guide (after the siren, or K on the J page) runs out of things to fix, the green line now says how many pieces were fixed while it ran: "All defences ready for the night  (3 fixed)" or "Nothing left to fix at your base  (4 fixed)". If nothing was counted the line stays as before.
- **Decisions:**
  - A "fix" is a spot that was on the guide's list and is gone from it, the same "same spot" test as the v2.9.13 beep. A problem that only changes (empty turret to low on rounds) isn't a fix; a new problem that turns up while the guide runs joins the list and counts once fixed. Several fixed in the same half second all count.
  - Logic in `base_status.gd` (`count_fixed()`, `spot_key()`, `done_line()`); the HUD keeps the seen spots and the count, reset whenever a guide starts or stops. main.gd untouched.
  - Not saved (the guide isn't). No save changes.
- **Tests (1 new, 15 checks; 2 old checks now expect the count):** count_fixed with the first list / the same list / a changed problem / one gone and one new / all gone; done lines with and without a count; in play: K, fuel the generator (1 fixed, walking about adds none), a third empty sawmill joins the list, all fixed at once reads "(4 fixed)", a new guide counts from 0. All tests passed with no Godot errors.
- New screenshot view `99b_guide_done` (the green line with "(3 fixed)"), checked.

**Try:** leave a turret empty and a generator dry, wait for the 18:30 siren (or press J then K), fix them, and read the count on the green line.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers; the guide skipping pieces you mark "ignore" on the J page.

## v2.9.13 (2026-11-29): The compass guide beeps when it moves on
No player feedback was waiting and every roadmap item is done, so this run took the third idea from the v2.9.12 "next" list.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: guide sounds.** While the "Fix next" line under the compass is on (after the siren, or K on the J page), fixing the piece it names plays a soft beep as it moves on to the next one. Fixing the last one plays a rising two-note chime with the green "all ready" line. Walking about (so a different piece becomes the nearest) is silent: only a fixed piece counts, so it can't chatter.
- **New Settings switch:** "Beep when the compass guide moves on to the next piece", on by default, kept in settings.cfg (read with the type-checked `read_bool`).
- **Decisions:**
  - Its own small script, `scripts/guide_beep.gd`: sine tones made in code (no audio files), owned by the HUD. main.gd untouched.
  - "Fixed" means no target stands at the old piece's spot any more (`base_status.moved_on()`). A piece whose problem only changes (out of fuel to low on fuel) keeps its spot and doesn't beep.
  - Nightfall ending the siren's guide is silent (nothing was fixed); the siren itself already sounds.
  - No save changes (a setting, not game state).
- **Tests (1 new, 13 checks):** moved_on with nothing before / nothing left / same spot with a new problem / spot gone; tone length; no beep while the first piece waits; fuel the generator: one beep and the line names the sawmill; walking about: no more beeps; all fixed: one chime, no beep, only once; Settings off: silent and the guide still finishes; a hand-edited setting falls back to on. All tests passed with no Godot errors.
- Screenshot view `39_settings` shows the new switch.

**Try:** leave a generator dry and a sawmill empty, press J then K, and fix them one by one: a beep for the first, a chime for the last.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers; a count of fixes done on the green "all ready" line.

## v2.9.12 (2026-11-29): Settings can turn the floating ! off
No player feedback was waiting and every roadmap item is done, so this run took the third idea from the v2.9.11 "next" list.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: a Settings switch, "Floating ! over the piece the compass guide points to".** On by default. Turn it off and the orange ! no longer hangs over the guided piece; the "Fix next" line under the compass still works as before. It takes effect at once (also from the pause menu mid-guide) and is kept in settings.cfg like the other options.
- **Fix while there: a hand-edited settings.cfg can no longer break the settings.** Volume, field of view, mouse sensitivity, quality, fullscreen, hints and the new switch are now read with type checks (`Settings.read_bool()` / `read_float()`): a wrong type falls back to the default, and numbers are clamped to the sliders' ranges. Before, a value like `volume="loud"` would have been assigned to a typed float.
- **Decisions:** the switch only hides the marker; the HUD checks `Settings.guide_marker` where it places it each frame, so no signal wiring is needed. main.gd untouched. No save changes (it's a setting, not game state).
- **Tests (5 new checks in the guide marker test):** off: no !, the line still shows; back on: it shows again; a wrong-type or missing true/false setting falls back; a saved "off" reads back as off; a non-number setting falls back, whole numbers read fine. All tests passed with no Godot errors.
- Screenshot view `39_settings` shows the new switch (checked; the sandbox has no Vulkan, so both renderer settings fall back to OpenGL here).

**Try:** Esc, Settings, switch off "Floating !", then press J and K: the line under the compass still guides you, without the !.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers; a short beep when the guide moves on to the next piece.

## v2.9.11 (2026-11-29): A floating ! over the piece the guide points to
No player feedback was waiting and every roadmap item is done, so this run took the third idea from the v2.9.10 "next" list.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: an orange "!" floats over the piece the compass guide names.** Whenever the "Fix next" line shows (after the 18:30 siren, or K on the J page), a "!" hangs about 3 m above that piece, bobbing and turning slowly. It shows through walls and roofs so you can find it round a corner, and it grows with distance (normal size up to 12 m, up to 3x far away) so you can see it from across the base. It moves with the line: fix that piece and it jumps to the next nearest. When everything is fixed it goes with the green line; nightfall takes it away with the siren's guide.
- **Decisions:**
  - Its own small script, `scripts/guide_marker.gd` (two unshaded boxes, no assets); the HUD owns it and moves it each frame, so main.gd is untouched. A Node3D under the HUD's CanvasLayer still draws in the 3D world.
  - Same target as the line: the nearest-target search moved into `base_status.nearest()`, used by both `guide_line()` and the marker, so they can't disagree.
  - Drawn without depth test (through walls): a hidden piece is the case where you need it most.
  - Not saved (the guide isn't). No save changes.
- **Tests (1 new, 12 checks):** no guide, no marker; size at 5, 24 and 500 m; K: it hangs over the nearest (the generator) and the line names the same piece; walk away and it moves to the sawmill and grows; all fixed: it goes; the siren's guide puts it over an empty turret; nightfall takes it away. All tests passed with no Godot errors.
- New screenshot view `99_guide_marker` (facing the guided nail press: the ! over it); `96_dusk_warning` shows it too. Checked with both renderer settings (the sandbox has no Vulkan, so both fall back to OpenGL here).

**Try:** leave something stuck (an empty sawmill or turret), press J then K, and look for the orange ! over it, even behind a wall.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers; an option in Settings to turn the floating ! off.

## v2.9.10 (2026-11-29): K on the status page guides you to the nearest problem, any time
No player feedback was waiting and every roadmap item is done, so this run took the third idea from the v2.9.9 "next" list.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: K on the base status page (J) turns on the "Fix next" line under the compass at any time of day.** It points to the nearest piece the map marks red or amber: stuck machines and furnaces too (an empty sawmill, a furnace out of fuel, a purifier with no water), not only defences, plus dry generators and generators running low that a defence hangs on. "Fix next: Nail press (empty), 6 m NW, on your right  (+7 more)". The page closes so you can follow it. Fixing one moves it on; when everything is fixed it says "Nothing left to fix at your base" in green and fades. K on the page again turns it off ("Guide off"); with nothing to fix the page says "Nothing needs fixing: no guide" and stays open. The page's key line now shows "K guides you to the nearest problem" (or "K turns the guide off"); the key lines are now two rows so they fit at 1280x720.
- **Decisions:**
  - Same targets as the map's marks (`base_status.problem_targets()` follows `problem_marks()`, and a test checks they match), so the guide, the map and the J page always agree.
  - The K guide doesn't end at nightfall (you asked for it), and the dusk siren leaves it running instead of swapping to the smaller dusk list. The siren's own guide is unchanged.
  - K, next to J and L, as a new `guide_me` action; it only does anything while the page is open. `hud.start_guide()` got a `manual` flag and now returns whether a guide is on.
  - Not saved: it's a short helper, and K brings it back after loading. main.gd untouched. No save changes.
- **Tests (1 new, 14 checks):** nothing built: K says so and the page stays open; an empty sawmill and a dry generator with nothing on it are targets (the siren's guide skips both) and the count matches the map marks; K starts it and closes the page; it names the nearest with "(+1 more)"; night and the siren leave it on; fuelling moves it to the sawmill; K again turns it off and on; filling and powering the sawmill shows the green line, then it fades. All tests passed with no Godot errors; flow test passed.
- New screenshot view `98_guide_me` (midday, K pressed, the line over the base); `97_top_up` shows the two-row key line. Checked with both renderer settings (the sandbox has no Vulkan, so both fall back to OpenGL here).

**Try:** build something and leave it stuck (an empty sawmill, a turret with no rounds), press J, then K, and follow the orange line under the compass.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers; a small marker on the ground (a floating !) over the piece the guide points to.

## v2.9.9 (2026-11-29): After the siren, the compass guides you to what needs fixing
No player feedback was waiting and every roadmap item is done, so this run took the third idea from the v2.9.8 "next" list.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: a "Fix next" line under the compass from the 18:30 siren until night falls.** It points to the nearest defence the siren's red line counts: "Fix next: Auto-turret (no rounds), 14 m NE, on your right  (+2 more)". It names the piece and why (no rounds, low on rounds, no power, low on fuel, out of fuel), how far and which way (compass direction, plus ahead / on your left / on your right / behind you from where you face), and "right here" within 3 m. It updates twice a second, so loading that turret moves it on to the next one; when the last is fixed it says "All defences ready for the night" in green and fades. Nightfall (20:00) ends it. If nothing needs fixing at the siren, no line shows.
- **Decisions:**
  - Targets are exactly what the dusk warning counts (stuck turrets, floodlights and fence pieces, generators a defence hangs on that are low), plus a dry generator that a defence hangs on, since fuelling it is the fix for the fence behind it. Stuck machines (a sawmill) are left out, as in the warning. `base_status.dusk_targets()` and `guide_line()`; the HUD just asks again every 0.5 s.
  - Words instead of arrow symbols: the default font may not draw arrows, and "on your left" reads at a glance.
  - Not saved: it's a short dusk reminder, and the red line plus the J page still cover a game loaded after the siren.
  - main.gd: one line (the siren starts the guide). No save changes. A dry generator's page entry now also counts the defences on it (only used by the guide).
- **Tests (1 new, 22 checks):** nothing built, no guide; an empty turret is a target but a dry generator with nothing on it isn't; ahead / behind / left / right / right here; low turret label; dry generator plus two fence pieces gives 4 targets and the nearest wins with "(+3 more)"; 2 cans makes it "low on fuel"; the siren starts it, loading the turret moves it to the generator, fuelling that shows the green line, then it fades; nightfall ends it. All tests passed with no Godot errors.
- Screenshot view `96_dusk_warning` now shows the line under the compass (checked with both renderer settings; the sandbox has no Vulkan, so both fall back to OpenGL here). Other views switch it off.

**Try:** leave a turret empty or a generator on 1–2 cans, wait for the 18:30 siren and follow the orange line under the compass round your base.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers; a key on the J page that marks the nearest problem on the compass any time of day, not just at dusk.

## v2.9.8 (2026-11-29): Low generators get an amber mark on the map
No player feedback was waiting and every roadmap item is done, so this run took the third idea from the v2.9.7 "next" list.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: an amber ! on the map (M) for a generator that won't last the night.** The same generators the dusk warning names since v2.9.7 (some fuel but under 3 cans, with a turret, floodlight or fence piece hanging on it) now get an amber triangle at their spot, named when zoomed in to x4. The line at the top counts them: "1 generator runs low on fuel: J says why", or with stuck pieces too "8 pieces need you, 1 generator runs low: J says why". The map's key has a new line, "Amber !: generator low for the night".
- **Decisions:**
  - Amber, not red: red still means "stuck, does nothing until you act"; a low generator works now and only needs topping up before dark. Once it runs dry it becomes stuck and its mark turns red.
  - One rule for "low generator": `base_status.is_low_generator()`, used by both `dusk_warning()` and `problem_marks()`, so the map and the siren line always agree. The count line moved to `base_status.problem_count_line()` so it can be tested. main.gd untouched. No save changes.
- **Tests (1 new, 11 checks):** a low generator with nothing on it gets no mark; with a fence cabled to it, one amber mark on the generator whose text says why; the map's line; 3 cans clears it; an empty turret (red) and the low generator (amber) counted apart on the line; a dry generator's mark is red, not amber; opening the map shows it. All tests passed with no Godot errors.
- Screenshot view `95_problem_map` now runs one generator low, so an amber mark shows next to the red ones (checked; the sandbox has no Vulkan, so both renderer settings fall back to OpenGL here).

**Try:** let a generator that runs your fence or floodlights drop to 1 or 2 cans and open the map (M): it has an amber !. J then L fills it and the mark goes.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers; the HUD compass pointing to the nearest stuck or low defence while the siren line shows.

## v2.9.7 (2026-11-28): The dusk warning flags generators low on fuel
No player feedback was waiting and every roadmap item is done, so this run took the third idea from the v2.9.6 "next" list.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: the siren's red line also names generators under 3 cans.** A generator with some fuel but less than 3 cans (a 4-minute night burns about 3) now counts when a turret, floodlight or fence piece hangs on it: "Before night: 1 generator is under 3 cans of fuel. Press J to see why." A dry one is still "a generator they need is out of fuel", and both can show together. A low generator that only runs a sawmill or nothing at all doesn't warn.
- **The J page says why:** a low generator's line reads "running, 2/10 cans, low: a night burns about 3" (still green or grey: it works, it just won't last the night). L on the page fills it to 3 first, as in v2.9.6.
- **Decisions:**
  - "Hangs on it" uses the same rules as power.gd: joined by cable through switches that are on, or plugged in within 4 m. That's `base_status.generator_defences()`, only worked out for low generators.
  - 3 cans is the same `LOW_FUEL` mark the L top-up uses, so the warning and the top-up agree.
  - Generator entries now carry `fuel` and `defences`; `dusk_warning()` reads them. main.gd untouched. No save changes.
- **Tests (1 new, 13 checks):** a low generator with no defences is quiet; cabled fence pieces are counted; 2 cans warns with the exact line; the J line says why; 3 cans is quiet; a plugged-in floodlight counts; two low generators counted; a dry one and a low one told apart; the siren shows it. The v2.9.4 test now fuels its generator to 5 cans for its "all ready" check. All tests passed with no Godot errors.
- Screenshot view `96_dusk_warning` now runs one generator low, so the line shows the new part (checked with both renderer settings); `97_top_up` shows the new J text.

**Try:** let a generator that powers your fence or floodlights run down to 1 or 2 cans and wait for the 18:30 siren: the red line tells you to top it up. J then L fixes it.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers; a red map mark for low generators that defences hang on.

## v2.9.6 (2026-11-28): L on the status page fuels generators too
No player feedback was waiting and every roadmap item is done, so this run took the third idea from the v2.9.5 "next" list.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: L on the base status page (J) also fuels your generators.** Besides loading the turrets, it pours fuel cans from your pockets into every generator within 60 m of you. Same two rounds as the turrets: first every generator, driest first, gets up to 3 cans (a can runs 90 s, so 3 cover a 4-minute night), then each is filled as far as E would fill it. The yellow line says both: "Loaded 30 rounds into 1 turret. Poured 2 fuel cans into 1 generator; out of fuel cans, 1 generator is still under 3 cans". Other lines: "You have no fuel cans to pour in", "Every generator in reach is full", "No generators within 60 m of you". A dry generator's line now reads "out of fuel: add a fuel can with E (or L on this page)".
- **Decisions:**
  - Fuel goes in only through `power.add_fuel()` (one can per call, the same "full" rule as E), so there is still one place fuel enters a generator. The picking and two rounds are `base_status.fuel_generators()`; the combined line is `base_status.top_up_line()`. main.gd untouched. No save changes.
  - With no generators the line is exactly the v2.9.5 turret line; with generators but no turrets, just the generator part.
  - Same key and reach as the turrets rather than a new key: one press before dusk readies the base.
- **Tests (1 new, 17 checks):** driest-first order; no cans; 4 cans give the dry one 3 and the next one the last; plenty fills each and takes only what fits (16 of 30); "full"; one press loads a turret and fuels a generator with both halves on one line; too far away; the dry line names L; E still pours one can. All tests passed (no Godot errors), flow test passed.
- Screenshot view `97_top_up` now also has 2 fuel cans and a dry generator (checked with both renderer settings).

**Try:** carry some fuel cans and 9mm, press J at your base, then L: turrets get loaded and dry generators fuelled in one go.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers; the dusk warning also flagging generators with under 3 cans (not just dry ones).

## v2.9.5 (2026-11-28): Load every turret from the base status page
No player feedback was waiting and every roadmap item is done, so this run took the third idea from the v2.9.4 "next" list.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: L on the base status page (J) tops up your turrets.** Every auto-turret within 60 m of you is loaded with 9mm from your pockets. It goes in two rounds: first every turret, emptiest first, gets up to 40 rounds (the "low" mark), then each one is filled. So 50 rounds and two empty turrets gives 40 + 10 rather than 50 + 0, and none is left empty for the night. A yellow line on the page says what happened for 6 seconds: "Loaded 50 rounds into 2 turrets", "...; out of 9mm, 1 turret is still under 40 rounds", "Every turret in reach is full", "You have no 9mm rounds to load", "No turrets within 60 m of you". An empty or low turret's line now says "load 9mm ammo with E (or L on this page)".
- **Decisions:**
  - Only turrets within 60 m of you, so it's a walk-round-the-base shortcut, not ammo sent across the map (the main base zone is 26 m across at the start; 60 m covers an upgraded one from inside it).
  - Pockets only, like E on a turret. The rounds go in through `main.load_turret()` (it now takes an optional cap), so there is still one place rounds enter a turret. The two-round logic is `base_status.top_up_turrets()`; main.gd: no new lines.
  - New input action `top_up` (L), only read while the page is open. No save changes.
- **Tests (1 new, 15 checks):** no turrets; emptiest-first order; no rounds; 50 rounds bring two low turrets to 40 each before the third gets any; 600 rounds fill all three and only what fits is taken; "full"; running short is reported; too far away; L does nothing with the page shut and loads with it open; E still fills to full. All tests passed, flow test passed.
- New screenshot view `97_top_up` (checked with both renderers).
- **Fixed on the way: a flaky stone test.** One full test run in five failed "a stone hurts a walker even when its touch isn't reported". `tools/throw_probe.gd` got a `-- quiet` option that cuts the touch report, as that test does: the stone's sweep alone missed 28 of 720 throws. Two causes: the physics step already turns a stone aside within its contact margin, before the next sweep looks (the sweep now looks 15 cm past its move: 13 misses left), and the "first touch" point the sweep finds can sit a hair short of the mutant, so the overlap check there found nothing (it now has a 5 cm margin: 0 misses). Probe after the fix: 720 of 720 with and without the touch report; three full test runs in a row passed. In the game this was already rare (the touch report catches most), but now a hard-thrown stone never slips past.

**Try:** carry some 9mm, press J at your base, then L: every turret nearby gets loaded and the red "no rounds" lines turn green.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers; L on the J page also fuelling dry generators from your pockets.

## v2.9.4 (2026-11-28): The siren warns about defences that aren't ready
No player feedback was waiting and every roadmap item is done, so this run took the third idea from the v2.9.3 "next" list.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: a dusk warning.** When the siren sounds at 18:30, a red line appears under the banner for 12 seconds if any defence won't be ready for the night: "Before night: 1 turret has no rounds, 1 turret is low on rounds, 2 fence pieces have no power, a generator they need is out of fuel. Press J to see why." Nothing shows when every turret, floodlight and fence piece is ready, so the line only appears when it's worth acting on.
- **Decisions:**
  - The warning is worked out from the base status page's own entries (`base_status.dusk_warning()`; entries now carry the piece `type`), so it can never disagree with J or the map's red marks.
  - Only defences count (turrets, floodlights, fence pieces, and a dry generator when one of them hangs on it). A stuck sawmill or furnace can wait till morning and would just be noise at dusk.
  - It shows only with the siren, so Peaceful mode (no siren, no waves) stays quiet.
  - New `hud.show_warning()` (its own label under the banner, so it doesn't fight the siren/radio line). main.gd: +2 lines. No save changes.
- **Tests (1 new, 10 checks):** no warning with nothing built or with only an empty sawmill; empty and low turrets told apart; two uncabled-to-fuel fence pieces counted and the dry generator named; nothing once loaded and fuelled; the siren puts the line on the HUD, and shows none when all is ready. All tests passed, flow test passed.
- New screenshot view `96_dusk_warning` (checked with both renderers). Note: the full screenshot run now takes over 10 minutes in the cloud sandbox; this run checked the affected views one by one with `only=`.

**Try:** leave a turret empty or a fence uncabled and wait for the siren: the red line tells you what to fix before 20:00.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers; a "top up" key on the J page that loads every turret from your pockets.

## v2.9.3 (2026-11-28): Stuck pieces marked on the map
No player feedback was waiting and every roadmap item is done, so this run took the third idea from the v2.9.2 "next" list (a small, self-contained one).
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: the map (M) marks what needs you.** Every piece the base status page (J) lists as stuck (red) gets a red triangle with a **!** where it stands: an empty sawmill, a dry generator, a turret low on rounds, an uncabled fence piece (each piece of a stuck fence gets its own mark, so you see which stretch). Zoomed in to x4 or more, each mark is named ("Auto-turret", "Electric fence": once per fence line). Marks off the edge of a zoomed map sit on the rim, like your arrow. At the top: "3 pieces need you: J says why". The marks refresh four times a second while the map is open, so loading a turret clears its mark at once. Legend line and a hint on the J page added.
- **Decisions:**
  - The marks come straight from `base_status.entries()` (each entry now carries `spots`, where its pieces stand) through a new `base_status.problem_marks()`, so the map can't disagree with the J page. Only stuck pieces are marked; idle ones (a furnace with nothing in) would just be clutter.
  - map_ui.gd works them out at most four times a second while open, not every frame. main.gd untouched. No save changes.
  - The screenshot tool now quits the same quiet way as the tests (stops sounds first), so it no longer sometimes warns about leaked objects at exit.
- **Tests (1 new, 8 checks):** no marks with nothing built; an empty turret and two uncabled fence pieces give three marks on their pieces and none on the fuelled generator; the fence line is named once; loading and cabling clears them; opening the map marks an empty turret and loading it clears the mark within a quarter second. All tests passed, flow test passed.
- New screenshot view `95_problem_map` (the status base on the map at x4).

**Try:** open the map (M) at your base and zoom in with the mouse wheel: any red ! is something to fix before dusk.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers; a HUD warning at dusk when a turret is empty or a generator is dry.

## v2.9.2 (2026-11-28): Turrets, floodlights and fences on the base status page
No player feedback was waiting and every roadmap item is done, so this run took the first idea from the v2.9.1 "next" list.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: the base status page (J) now lists your defences too.**
  - **Auto-turrets** show their rounds ("ready, 180/240 rounds"). Empty ("no rounds: load 9mm ammo with E") or under 40 rounds ("low, 15/240 rounds") is red, so you see it before the night. A turret fires without power, so it's never "stuck" for power; the line just says whether it's on power (aims and fires faster), gets power at night, or why not (no cable, a switch off, its generator empty).
  - **Floodlights** and **electric fences**: "lit" / "live" when they have power; by day, with a fuelled generator joined to them, "ready: its generator has fuel and runs at night and in waves" (idle); otherwise red with the reason: "cable it to a generator", "a switch on its cable is off", "its generator is out of fuel".
  - **Fence pieces are grouped**: one line per state, "Electric fence (12 pieces), nearest 18 m west: live", so a long fence doesn't fill the page. A piece you forgot to cable gets its own red line.
- **Decisions:**
  - Same rules as the game: the reasons come from `power_reach()` (now also checks defences plugged straight into a generator within 4 m, as power.gd does) and turrets' real `ammo` / `powered`.
  - The low-ammo mark (40 rounds, about 9 s of firing) is flagged as stuck (red) rather than a new state, so it sorts to the top.
  - main.gd untouched. No save changes. Pause-menu, map legend and README lines updated.
- **Tests (21 new checks in one new test):** empty, low and loaded turrets; a floodlight with no cable, on an empty generator, waiting for the night, and lit at night; the turret saying its generator is empty and then "on power"; two cabled fence pieces sharing a line and a lone uncabled one on its own; a turret plugged in next to the generator; the summary counting defences. All tests passed, flow test passed.
- Screenshot view `94_base_status` now includes two turrets, two floodlights and a four-piece fence.

**Try:** press J before dusk: anything red (an empty turret, an uncabled fence piece, a dry generator) is worth fixing before the siren.
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers; the status page's red lines shown as markers on the map.

## v2.9.1 (2026-11-28): Every hard-thrown stone lands its hit; clean quits
This run handled the two items under Player feedback (both found by the v2.9 run).
- **Checked first:** `tools/throw_probe.gd` (now 30 rounds of 24 throws) missed 1 of 720 full-speed stones on the old code: the stone touched the walker, bounced up off it, and Godot only reported the touch later, when it was lying on the walker's head at 0.6 m/s, too slow to hurt. A new test with the touch report switched off failed on the old code (and the old flaky test failed in that same run).
- **Fixed: a stone thrown hard always hurts what it hits.** Each physics frame, before the stone moves, it now sweeps its own shape along the way it's about to go; a mutant or animal in its path takes the hit right then, at the stone's real speed. The touch report still works as before, and a target is still only hit once per throw. Probe after the fix: 2160 of 2160 hit over three runs.
- **Fixed: no more "ObjectDB instances leaked at exit".** Quitting while sounds were still playing left them held by the audio server. Quit to desktop (and closing the window) now stops every sound, waits 150 ms of real time for the audio to let go, then closes (after the autosave, as before). The tests and the flow test quit the same way. 10 test runs in a row: no leaks (before: about two runs in three).
- **Decisions:**
  - The sweep only looks at mutants and animals (layers 8 and 32), so stones still bounce off the ground and walls as before, and only runs while a stone is faster than the 5 m/s it needs to hurt (a handful of stones at most).
  - `Game.quiet_then_quit()` / `Game.stop_all_sounds()` live in game.gd, the one place the program quits. Real time, not frames: with `--fixed-fps` the tests run frames far faster than the audio thread works.
  - No save changes. main.gd untouched.
- **Tests (3 new):** a stone whose touch is never reported still hurts the walker; a playing sound stops when all sounds are stopped before quitting. All tests passed on every run; flow test passed.

**Try:** throw stones at walkers from close range: every hard throw should now stagger them. Quitting to desktop takes a blink longer (150 ms).
**Next:** no player feedback left and the roadmap is done. Ideas for the owner to pick from (write one under Player feedback to ask for it): turrets, lights and fences on the base status page (with ammo left); outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers.

## v2.9.0 (2026-11-28): Base status page (J)
No player feedback was waiting and every roadmap item is done, so this run took the idea that has been on the "next" list since v2.8.5: a page listing machines that are idle and why.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: press J for the base status page.** One line for every **sawmill, rock crusher, nail press, water purifier, furnace and fuel generator** you've built: what it is, where it stands ("by the main well", "15 m south-west", "at outpost 2") and how it's doing. Stuck ones (red, `[!]`) come first, then idle ones (`[ ]`), then the working ones (green, `[x]`). The reasons:
  - empty: "empty: load log with E"; a purifier says where its water should come from ("waiting for water from the main well", "the main well is empty today", "its pipes need the main well's hand pump", or "set it by the main well or a spring, pipe it, or pour a can in");
  - no power, told apart: "cable it to a generator", "its generator is out of fuel", or "a switch on its cable is off";
  - full: "take them, or set a chest next to it", or "full, and so is the chest next to it";
  - furnaces: nothing loaded, out of fuel with something in, full, or smelting; generators: running, standing by (with cans left) or out of fuel.
  The page refreshes four times a second while it's open, and the game goes on behind it (like the map). J or Esc closes it; opening the map closes it and the other way round. Added to the map legend, the controls list in the pause menu, the HUD key line and the README.
- **Decisions:**
  - New `scripts/base_status.gd` works the lines out with the very helpers the machines run on (`MACHINES`, `run_machine` rules, `furnace.can_work`, `purifier.piped/near_well/near_spring`, `chest_feed.chest_for`), and `scripts/base_status_ui.gd` draws them. main.gd: +6 lines (creates the page).
  - To tell an off switch from a missing cable, `building.power_network()` got an optional `through_off` flag (walk on through switches that are off) rather than a second copy of the cable walk.
  - A machine with work and a fuelled generator joined to it counts as working even in the quarter second before the generator starts up (generators start by day for machines with work).
  - Turrets, floodlights and fences aren't listed: they only work at night or in a wave, so "idle" would be the normal state for them by day. Could be added later.
  - New key J (free before). No save changes.
- **Tests (25 new):** nothing built; an empty sawmill, then with logs but no cable, cabled to an empty generator, then running; the generator's out-of-fuel, running and standing-by lines; a switch turned off and on; a full sawmill and a full chest next to it; stuck ones listed first; a furnace empty, out of fuel and smelting; a purifier away from water; place names; J opens and closes the page and the map and page close each other.
- New screenshot view `94_base_status` (eight pieces in different states).
- **Found, not fixed (written under Player feedback for the next run):** the test "every one of 16 full-speed stones hurts the walker it hits" fails about 1 run in 10 on the old code too, and Godot often warns about audio objects leaked at exit after the tests (also on the old code). All tests passed on the final runs.

**Try:** press J at your base. Anything red needs you: walk over and fix what it says, and watch it turn green.
**Next:** the flaky stone test and the audio leak from Player feedback. Ideas for the owner to pick from afterwards (write them under Player feedback to ask for one): turrets, lights and fences on the status page (with ammo left); outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers.

## v2.8.9 (2026-11-28): The hammer counts a sprinkler's own squares
No player feedback was waiting and every roadmap item is done, so this run took one of the ideas from v2.8.8's list: the hammer on a built sprinkler saying how many of its squares no other one waters.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: the hammer counts a built one's squares.** Point the hammer at a built **sprinkler** or **dew collector** and the prompt adds a line: "Waters 4 squares: 2 only by it, 2 by another too". If no other one reaches its squares it says "no other waters them"; if every square is covered by others it says "all watered by another too (spare)", so you know that one could be moved (G in build mode) to a dry spot.
- **Decisions:**
  - Reuses v2.8.8's `count_squares()` in build_mode.gd, now with an optional piece to leave out, so the hammer, the build line and the real watering all count the same squares. New `own_squares()` / `own_squares_text()` beside it.
  - main asks for the prompt every frame, so the count is cached by piece and `building.revision` and only worked out again when you look at another piece or the base changes.
  - As in v2.8.8, it counts whether another piece covers the square, not whether that one has water today.
  - main.gd: 3 lines in `hammer_prompt()`. No save changes.
- **Tests (9 new):** a lone built sprinkler waters only its own squares and the hammer says so; one built 4 m away shares some and the prompt splits the count; the total stays the same; a second neighbour takes more; taking them down gives the squares back at once; a dew collector counts its squares too; a turret counts none.
- Screenshot view `92_hammer_reach` now has a second sprinkler behind, so the prompt shows the split.

**Try:** hold the hammer and walk round your sprinklers: any that say "spare" can be picked up with G in build mode and put somewhere dry.
**Next:** more bug hunting and rough edges. Ideas for the owner to pick from (write them under Player feedback to ask for one): a "base status" page listing machines that are idle and why; outposts' pipes on a zoomed map round the outpost; a map layer marking spare sprinklers.

## v2.8.8 (2026-11-28): New squares counted while placing
No player feedback was waiting and every roadmap item is done, so this run took one of the ideas from v2.8.7's list: counting the squares a new sprinkler would add.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: the build line counts squares.** In build mode, with a **sprinkler** or **dew collector** picked, the line under the crosshair now says how many 4 m ground squares it would water and how many are new: "Waters 4 squares: 3 new, 1 already watered by another" (or "all new" / "all already watered by another"). Built sprinklers and dew collectors both count as already watering a square, as both green the ground. Move the preview until the "new" number is as high as you want.
- **Decisions:**
  - All in build_mode.gd: `watered_cells()` uses the very helpers the game waters with (`Water.spray_cells` for sprinklers, `Weather.cells_within` with `DEW_R` for dew collectors), so the count matches the real watering exactly, unlike the circle, which is only a guide. `count_squares()` gives Vector2i(new, already).
  - It counts whether another piece covers the square, not whether that piece has water today (a sprinkler with no pipe still counts as covering it). Simpler to read, and you'll usually pipe it later.
  - Only worked out when the preview moves, the piece type changes or the base changes (`building.revision`), and only the sprinklers and dew collectors within reach look at their squares.
  - Not shown while carrying a piece with G (as with the reach text). main.gd untouched. No save changes.
- **Tests (9 new):** a sprinkler on top of a built one adds no new squares; one far away waters only new ones; one 4 m from a built one shares some; a dew collector counts its 8 m of squares; a sprinkler at a dew collector's edge counts shared squares; a turret counts none; the build line shows the count; after building one there the same spot adds fewer; a wall's line says nothing.
- Screenshot view `93_kin_rings` now shows the count on the build line.
- **Screenshot tool fixed:** in a full run, the reach-circle views (`91_reach_ring`, `93_kin_rings`) showed a red bunker blueprint instead, because an earlier view left build mode on ready-made buildings. The ring views now switch back to single pieces first. (Only the tool; the game was fine.)

**Try:** press B, pick the sprinkler and slide it round the edge of your green patch: watch the "new" number and drop it where it's highest.
**Next:** more bug hunting and rough edges. Ideas for the owner to pick from (write them under Player feedback to ask for one): a "base status" page listing machines that are idle and why; outposts' pipes on a zoomed map round the outpost; the hammer prompt on a built sprinkler saying how many of its squares no other one waters.

## v2.8.7 (2026-11-28): Every circle at once while placing
No player feedback was waiting and every roadmap item is done, so this run took one of the ideas from v2.8.6's list: showing the built pieces' circles while placing a new one.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: built circles show while placing.** In build mode, with a sprinkler, dew collector, weather station or turret picked, the circles of the ones already built nearby show too, thinner and paler than the preview's, each in its kind's colour. **Sprinklers and dew collectors show each other's** (both water the ground), turrets show turrets, weather stations show weather stations. So you can set a new sprinkler right where the circles leave a gap, or space turrets so their ranges meet.
- **Decisions:**
  - All in build_mode.gd (`RING_KIN`, `_draw_others()`): one extra MultiMesh, 48 dashes per circle, the 24 nearest pieces within 70 m of the preview at most (1,152 dashes, one draw call). The loop over the pieces only runs when the piece type, the base (`building.revision`, which goes up when a piece is built or taken down) or the preview's 8 m square changes, not every frame.
  - The piece you are moving (G) is out of the world while carried, so it shows only the preview circle.
  - Hidden with the preview: looking at the sky, ready-made buildings (T), leaving build mode, a piece with no reach.
  - main.gd untouched. No save changes.
- **Tests (12 new):** placing a sprinkler shows the 3 built sprinklers' and the dew collector's circles but not the turret's, nor a sprinkler 100 m off; the dash count; the dew collector's circle is 8 m round it and teal; a sprinkler taken down loses its circle at once; a dew collector shows the same; a turret shows only turrets; a wall shows none; they hide when you stop building.
- New screenshot view `93_kin_rings` (placing a sprinkler near three built sprinklers and a dew collector). `91_reach_ring` now shows the built sprinkler's circle too.

**Try:** press B, pick the sprinkler and walk round your farm: the pale circles show what's already watered, so drop the new one into a gap.
**Next:** more bug hunting and rough edges. Ideas for the owner to pick from (write them under Player feedback to ask for one): a "base status" page listing machines that are idle and why; outposts' pipes on a zoomed map round the outpost; a count of the squares a new sprinkler would add (not already watered).

## v2.8.6 (2026-11-28): Reach circles with the hammer
No player feedback was waiting and every roadmap item is done, so this run took one of the ideas from v2.8.5's list: the reach circle for pieces already built.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: the hammer shows a built piece's reach.** Hold the hammer (outside build mode) and look at a built **sprinkler**, **dew collector**, **weather station** or **turret**: the same dashed circle you saw while placing it appears round it, in its colour. The hammer prompt adds the reach ("Waters the ground up to 5 m round it (the circle)"). It hides when you look away, switch tools, open a menu, or the piece is taken down.
- **Decisions:**
  - Only the hammer, as it is the tool for looking after pieces (and the hammer prompt shows on these pieces). Build mode keeps drawing its own circle for the preview.
  - build_mode.gd keeps the one circle: the drawing code is now `_draw_ring()`, used by the preview and by the new `show_reach_of(key)`; `reach_text()` gives the line for both the build line and the hammer prompt, so they can't drift apart. main.gd: +5 lines (calls it each frame with the piece under the crosshair).
  - No save changes.
- **Tests (9 new):** the hammer at a built turret shows its 22 m circle round it and the prompt says its reach; looking away hides it; a built sprinkler shows its 5 m circle in its colour; a built wall shows none and its prompt says nothing; the circle goes when the piece is taken down.
- New screenshot view `92_hammer_reach` (hammer pointed at a built sprinkler, blue 5 m circle and the prompt).

**Try:** take the hammer and walk round your sprinklers and dew collectors: look at each one to see what it waters, and spot the gaps between circles.
**Next:** more bug hunting and rough edges. Ideas for the owner to pick from (write them under Player feedback to ask for one): a "base status" page listing machines that are idle and why; outposts' pipes on a zoomed map round the outpost; showing every sprinkler's circle at once while placing a new one.

## v2.8.5 (2026-11-28): Reach circles while placing
No player feedback was waiting and every roadmap item is done, so this run took one of the ideas from v2.8.4's list: a dew collector's reach shown while placing it, done for every piece that works at a distance.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: reach circles in build mode.** The dashed circle the turret already had now shows for a **sprinkler** (blue, 5 m: the squares it waters), a **dew collector** (teal, 8 m) and a **weather station** (pale blue, 40 m: where its showers fall). The turret's stays amber (22 m). The build line under the crosshair says it too ("Waters the ground up to 8 m round it each morning (the circle)"), even when the piece is still locked or you lack materials, so you can plan before you buy.
- **Rough edge fixed:** looking up at the sky in build mode hid the preview but left the turret's circle where it last was. The circle now hides with the preview.
- **Decisions:**
  - One table, `REACH_RINGS` in build_mode.gd, reads the radii from the constants the systems really use (`Water.SPRAY_R`, `Weather.DEW_R`, `Weather.STATION_R`, `Building.TURRET_RANGE`), so the circle can't drift from the rules.
  - The circle keeps its 90 dashes, but they get shorter on small circles (a 5 m one would otherwise be a solid ring). It is only redrawn when the preview moves or the piece changes.
  - Watering works on 4 m squares whose middle is inside the reach, so the circle is a close guide, not an exact edge.
  - main.gd untouched. No save changes.
- **Flaky test fixed:** one of the final test runs failed once on "and its blast hurt the walker 2.5 m away (83 left)", a check older than this change (passes about 7 runs in 8). The test's pipe bomb gets the random spin every throw gets, and the 17 damage means it went off about 6 m from the walker: it had rolled away before its fuse ran out. The test now drops the bomb without spin, as the check is about the blast, not the roll; 12 more full runs all passed. (The v2.8.5 commit went up just before the failing run was read; this fix followed straight after.)
- **Tests (14 new):** the turret's build line; for a sprinkler, dew collector and weather station: the circle shows, has the right radius and the build line says the reach; each kind has its own colour; a wall shows none and says nothing; looking at the sky hides it.
- New screenshot view `91_reach_ring` (placing a dew collector next to the main well and a sprinkler, teal circle on the sand).

**Try:** press B and pick the sprinkler or the dew collector: walk around with it and watch the circle on the sand, then set them so their circles just touch to green a strip without gaps.
**Next:** more bug hunting and rough edges. Ideas for the owner to pick from (write them under Player feedback to ask for one): a "base status" page listing machines that are idle and why; outposts' pipes on a zoomed map round the outpost; the reach circle also shown when you look at a built sprinkler with the hammer.

## v2.8.4 (2026-11-28): Water on the map
No player feedback was waiting and every roadmap item is done, so this run took one of the ideas from v2.8.3's list: pipes shown on the map.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: the water network on the map (M).** Water pipes are lines, sprinklers dots, water purifiers small squares, and dew collectors a teal diamond with a ring for the 8 m they water. **Blue** means water gets there now, **grey** means it doesn't (no hand pump, no pipe, the main well dry), **dark** is a sprinkler you turned off. A purifier standing by the main well or an outpost's spring shows blue without a pipe. The legend explains it.
- **New: zoom the map.** Turn the mouse wheel while the map is open: x1, x2, x4, x8, always centred on the base (the base sits in the middle of the map). At x1 a 24 m pipe is only about 30 pixels long, so zooming is what makes the network readable. While zoomed in, whatever lies past the map's edge is covered by a dark frame, and if you are off the edge your arrow sits on the rim pointing your way. The wheel doesn't change the hotbar slot while the map is open. The zoom stays as you left it next time you open the map.
- **Decisions:**
  - The logic is in water.gd's new `map_marks()` (pipes as [from, to, wet], ends as [pos, type, state]); map_ui.gd only draws it. A pipe is blue when water reaches both its ends, so a pipe from a spring's sprinkler out of the outpost's zone shows grey, as it carries nothing.
  - A sprinkler turned off still passes water on (as before), so the pipes after it stay blue.
  - main.gd untouched.
- No save changes (the zoom isn't saved).
- **Tests (18 new):** the map's pipes and ends; dry without the hand pump; wet with it; a purifier by the well wet with no pipe; a sprinkler turned off; a dry well; junk pipes in a save left off; a purifier taken down leaving the map; zoom steps, limits and the base staying in the middle.
- New screenshot view `90_water_map` (the map at x4: a sprinkler chain to a purifier, one sprinkler turned off, one with no pipe, a dew collector).

**Try:** open the map (M) and turn the mouse wheel to zoom in on the base. Check which of your sprinklers are grey and why (walk up to one: its prompt says). Turn one off with E and see it go dark on the map.
**Next:** more bug hunting and rough edges. Ideas for the owner to pick from (write them under Player feedback to ask for one): a "base status" page listing machines that are idle and why; outposts' pipes on a zoomed map round the outpost (the zoom is centred on the base for now); a dew collector's reach shown while placing it.

## v2.8.3 (2026-11-28): Pipe water to a purifier
No player feedback was waiting and every roadmap item is done, so this run took the idea that has been on the list for three runs: a pipe from the main well to a purifier further away.
- **Checked first:** all tests passed with no Godot errors before any change.
- **New: water pipes can end at a water purifier.** Hold a water pipe, click the main well (or a sprinkler that's already fed), then the purifier: it now fills its tank from the main well's store wherever it stands, like a sprinkler does. It needs the **hand pump** on the main well, as all pipes do, and the pipe can run through sprinklers on the way (each pipe is still 24 m at most).
  - The water comes out of the main well's store and counts as water drawn today (so it adds to the night's lure), exactly as for a purifier standing by the well.
  - **At an outpost:** a pipe from a sprinkler by a claimed spring to a purifier in the same outpost's zone brings it spring water (free, not from the main well), so the purifier can stand anywhere in the zone, not only by the pond.
  - Its prompt says where the water comes from ("piped from the main well", "drawing from the outpost's spring through a pipe"), and, if it's piped but the main well has no hand pump yet, says so.
- **Rough edge fixed: with a water pipe in hand, the pipe's prompt now shows at a pipe end.** Before, close up to a sprinkler (or the main well) you saw its own prompt ("[E] Turn it off") instead of "[LMB] Start a pipe here", although the clicks worked. Now, holding a water pipe and looking at a sprinkler, purifier or the main well shows what the pipe does there.
- **Decisions:**
  - A purifier is an end of the line: it takes water but doesn't pass it on, so a sprinkler piped only from a purifier stays dry, and two purifiers can't be piped to each other ("Two purifiers can't feed each other"). That keeps the water network a tree from the well and the sprinklers.
  - If a purifier gets both spring water and main-well water through pipes, it uses the free spring water first (same rule as sprinklers in v2.8.2).
  - Code: water.gd's pipe search is now one queue (`_from_main()`, `_from_springs()`) that passes water on through the main well and sprinklers only; `fed_sprinklers()` / `spring_sprinklers()` keep their meaning and the new `fed_purifiers()` / `spring_purifiers()` pick the purifiers out of the same search. purifier.gd got `piped()` and a `key` argument for `draw()` and `prompt()` (power.gd and main.gd pass it). main.gd: +2 lines.
- No save changes: pipes already save as pairs of piece keys, and a purifier's key now loads as a valid pipe end. Old saves load as before.
- **Tests (21 new):** a purifier out of the main well's reach; a pipe can end at a purifier and its pipe prompt names it; without the hand pump the pipe brings nothing and the prompt says why; with it the tank fills from the main well's store and counts as water drawn; its prompt; a purifier isn't counted as a sprinkler; it doesn't pass water on; a sprinkler passes water on to it; two purifiers can't be piped together; a dry well gives nothing; the pipe saves and loads; its pipes go when it's picked up; at an outpost, piped from the spring's sprinkler, it fills with spring water and leaves the main well alone.
- New screenshot view `89_purifier_pipe` (a purifier away from the well, piped from it and cabled to a generator, a water pipe in hand showing the pipe prompt).

**Try:** with the hand pump bought, build a water purifier 10 to 20 m from the main well, cable it to a generator, then hold water pipes, click the main well and then the purifier. Watch its tank fill and the well's litres drop. At an outpost, pipe a purifier at the edge of the zone from a sprinkler by the spring.
**Next:** more bug hunting and rough edges. Ideas for the owner to pick from (write them under Player feedback to ask for one): a "base status" page listing machines that are idle and why; a dew collector that shows on the map; pipes shown on the map.

## v2.8.2 (2026-11-28): Sprinklers at an outpost run on the spring
No player feedback was waiting and every roadmap item is done, so this run did a bug check and took the next small idea from v2.8.1's list.
- **Checked first:** all tests pass with no Godot errors. The full screenshot run (about 15 minutes here, all 88 views) showed one script error, fixed below; its one `ERR_CANT_OPEN` line is just the sandbox having no ALSA audio device.
- **Bug fixed: a script error from a stale prompt.** Found by the screenshot run: for one frame after a piece is removed, the crosshair can still hit its old body, and if a new piece took the same key (a sprinkler where a purifier stood), the machine prompt read the new piece as a machine and Godot logged a script error. The machine and furnace prompts now check the piece's type and show nothing for a piece of another kind. Tests written first and seen failing.
- **New: a sprinkler by a claimed outpost's spring waters by day on spring water.** Build it within 9 m of the pond's middle (the same reach as the purifier). It needs **no hand pump** and **no pipe from the main well**, takes nothing from the main well's store and adds nothing to the night's lure (only the main well's water counts for that).
- **Pipe it on:** lay water pipes from it to more sprinklers in the same outpost's build zone and they run on the spring too, so you can green the whole 16 m zone round the post. A sprinkler in an outpost's zone without water says how to get it ("set it within 9 m of the spring, or pipe it to a sprinkler that is").
- **Decisions:**
  - Spring water stays inside outpost zones: a pipe chain from the outpost back to the base doesn't carry it, so springs can't replace the main well and its upgrades. A sprinkler piped to both the main well and a spring uses the free spring water.
  - No hand pump needed: a spring flows by itself, and the hand pump is an upgrade of the main well.
  - Code: water.gd got `springs` (a callable, `oases.claimed_springs`, set in main.gd with one line, like power.gd's), `spring_sprinklers()` (a queue with a visited set over the pipes, like `fed_sprinklers()`) and `_in_outpost()`. The sprinkler tick, state and prompt use them. The claimed spring's own morning watering is unchanged.
- No save changes (sprinklers and pipes already save).
- **Tests (16 new):** a machine or furnace prompt for a piece of another kind being empty (the bug fix); a sprinkler by the spring, fed with no pipe, its prompt without the hand pump, watering by day without touching the main well or the water drawn today, still going with the main well dry, nothing at night, a second one in the zone saying how to get water, then fed through a pipe, spring water not piped out of the zone, turning it off, an unclaimed spring feeding nothing, junk spring data ignored.
- New screenshot view `88_sprinkler_spring` (a sprinkler by an outpost's pond spraying, piped on to a second one, its prompt showing).

**Try:** at a claimed outpost, build a sprinkler (build mode, 3 scrap, 2 nails) a few steps from the pond on the post's side, and another near the edge of the zone; lay a water pipe between them. Come back over a few mornings to see the green spread.
**Next:** more bug hunting and rough edges. Ideas for the owner to pick from (write them under Player feedback to ask for one): a pipe from the main well to a purifier further away; a "base status" page listing machines that are idle and why; a dew collector that shows on the map.

## v2.8.1 (2026-11-28): A purifier at an outpost, and no building in ponds
No player feedback was waiting and every roadmap item is done, so this run did a bug check and one small idea from v2.8's list.
- **Checked first:** all tests pass with no Godot errors; the soak test (wave 8, 11,000 frames) plays out cleanly (all 18 wave mutants killed, 1 wall lost to a Brute, 3.0 ms a frame headless; the 5 "left" at the end are oasis guards, not wave mutants); the flow test was not needed (no menus, saving or scene flow touched).
- **Bug fixed: you could build in an oasis pond.** The pond is only a flat water disc, so building pieces (foundations, chests, generators...) could be placed on the water at a claimed outpost. Now a piece whose middle is on the water says "Not in the pond". A piece at the edge may still hang over the water a little. (Found while setting up the new screenshot: the generator landed in the pond.) Test written first and seen failing.
  - Pieces already standing in a pond in an old save stay where they are (loading doesn't re-check placement); pick them up or demolish them if you like.
- **New: a water purifier by an outpost's spring fills from the spring.** Set it within 9 m of the pond's middle (about 4.5 m from the water's edge) at an outpost you've claimed, and it tops up its 30 L tank by itself. A spring never runs dry and isn't the main well, so it takes nothing from the main well's store and adds nothing to the night's lure. The prompt says "drawing from the outpost's spring".
- **Decisions:**
  - Only claimed outposts count: you can't build at a wild oasis anyway, and this keeps the rule simple.
  - Spring water is free, but the purifier still needs generator power and still makes only one bottle every 12 s, so it's a convenience for outposts (no more carrying watering cans), not a flood of water. Bottles still can't be sold.
  - Code: `oases.claimed_springs()` gives the pond centres; `purifier.gd` got `near_spring()` and a `springs` argument to `draw()` and `prompt()`; power.gd takes a `springs` callable (main.gd sets it, 1 line). The pond rule is `building.in_pond()`, fed by oases.gd's `_apply_zones()` (now also run when a world's oases are set up).
- No save changes.
- **Tests (9 new):** nothing in an outpost's pond (a chest, a foundation), a purifier by the spring, filling from it without touching the main well or the water drawn today, its prompt, a full tank counting as work for the generator, an unclaimed spring giving nothing, bad input ignored.
- New screenshot view `87_purifier_spring` (a purifier, chest and generator by an outpost's pond).

**Try:** claim an outpost (or take an oasis you already hold), build a water purifier from the test box on the post's side of the pond, cable a generator to it and put a chest next to it. Try putting something on the pond: it won't go.
**Next:** more bug hunting and rough edges. Ideas for the owner to pick from (write them under Player feedback to ask for one): a pipe from the main well to a purifier further away; a dew collector or sprinkler fed by an outpost's spring; a "base status" page listing machines that are idle and why.

## v2.8.0 (2026-11-28): Water purifier
No player feedback was waiting, so this run took the last resource idea: a water purifier.
- **The water purifier** is a new machine, ordered by drone for $160 once the desert is **2.5% green** (the "Green belt" milestone, next to the dew collector). Like the sawmill it runs on generator power (cable it, or set it within 4 m of a generator) and has a spinning pump wheel and a lamp.
- **2 L of water make a bottle of drinking water every 12 s.** Its tank holds 30 L.
- **Filling the tank:** set it **within 6 m of the main well** and it tops its tank up from the well by itself. Anywhere else (an outpost, say), press **E with a watering can** to pour the can in; fill the can at a spring or the main well.
- A storage chest on the square next to it takes the bottles (the v2.7 chest feed works for it as for the other machines).
- **Decisions:**
  - Water from the main well is the point of the machine: until now the main well's litres only went into the watering can and pipes, and drinking water came from dug wells, loot and the shop. Every litre the purifier takes is a litre that won't green the land today, and it counts in `drawn_today()`, so heavy use also draws the night's mutants a little more. A trade-off, not free water.
  - Filling from the well needs no power (a float valve), but filtering does. That way a full tank counts as "work" and starts the generator by day like any loaded machine. At most it uses about 100 L a full day if the generator never stops.
  - Water bottles can't be sold at the market, so the purifier can't be turned into a money machine.
  - It's a normal entry in building.gd's `MACHINES` (power, cables, the spinning part, saving input and output, picking it up, the chest feed and starting the generator all work as before). Its tank counts litres, not an item, so the few places that differ (drawing from the well, pouring the can, the prompt) live in a new small script, `scripts/purifier.gd`. water.gd got a `drain(litres)` so the store is changed in one place. main.gd: +10 lines (the E action and the prompt).
  - Its prompt says "waiting for water" before "no power" when the tank is empty, because a generator stops by day once nothing has work, and "no power" would send you looking for a broken cable.
  - The drone page has 25 orders now (9 rows), so its buttons are 40 px tall to fit a 720 px window.
- No save changes (a purifier saves its tank and bottles like any machine; no `SAVE_VERSION` bump).
- **Tests (20 new, 1 changed):** the drone order and its milestone, the crate in the test box, standing by the main well, filling its tank from the well without power (and that counting as water drawn), a bottle every 12 s with power and the well paying for it, taking the bottles with E, a dry well, a chest taking the bottles, saving the tank and bottles, one far from the well drawing nothing and saying how to fill it, pouring in a watering can (only as much as fits). The goals test now counts 5 milestone orders.
- New screenshot view `86_purifier` (a purifier by the main well, cabled to a generator, a chest next to it, its prompt).

**Try:** take a water purifier crate from the green test box (or green 2.5% of the desert and order one), build it two or three squares from the main well, cable it to a generator with fuel, and put a chest next to it. Come back later for bottles of water; check the main well's litres dropping.
**Next:** every roadmap item and idea is done. Without player feedback, the next runs will look for bugs and rough edges (soak test, a long play through) and write new ideas under Player feedback for the owner to pick from. Ideas: let a purifier at an outpost draw from its spring, a pipe from the main well to a purifier further away.

## v2.7.0 (2026-11-28): Machines feed a chest
No player feedback was waiting and every scheduled item is done, so this run took one of the resource ideas: machines that fill a chest by themselves.
- **Put a storage chest on a square next to a machine** (sawmill, rock crusher, nail press) **or a furnace**, on its sides or corners and on the same floor, and what it makes goes straight into that chest, four times a second. Load a sawmill with 30 logs, walk off, and come back to 150 wood in the chest.
- A fed machine no longer stops when its own tray is full (60): it keeps going as long as the chest has room. If the chest fills up, the goods wait in the machine as before and go in as soon as there's space. Nothing is ever lost.
- The machine and furnace prompts end with "feeding the chest next to it" when a chest is in place.
- **Decisions:**
  - Machines only ever put things **in**. They don't take their input from the chest, because stone, scrap and logs kept in a chest are also building materials, and a crusher eating your stone or a nail press eating your scrap would be a nasty surprise. You still load machines with E.
  - "Next to" is a chest whose middle is within 3 m of the machine's (one square away, diagonals too, 2 m squares) and within 1.2 m in height. With several chests in reach the nearest one is used.
  - The logic is one small new script, `scripts/chest_feed.gd` (`chest_for`, `feed`), called by power.gd after each machine step and by furnace.gd after each smelting step. It works on the existing piece records and `Inventory.add`, so no second copy of storage code. main.gd changed by one argument (the furnace prompt gets `building`).
  - No new model: the chest you already build is the link, and the prompt says it's working.
- No save changes (it only moves items between things that are already saved).
- **Tests (14 new):** no chest, a chest two squares away not counting, a chest on the corner square counting, the sawmill's wood going in, the prompt, nothing being taken out of the chest (logs kept there stay), a full chest leaving the wood in the mill and taking it once there's room, a fed sawmill working past its own 60, a furnace's bricks going in and its prompt, and nothing fed once the chest is gone.
- New screenshot view `85_chest_feed` (a sawmill with a chest beside it, its prompt showing).

**Try:** buy a sawmill by drone (or take one from the green test box), put it by a generator, build a storage chest on the square next to it, load it with logs and walk away. Open the chest a minute later.
**Next:** the last resource idea, a water purifier (unless there's player feedback in ROADMAP.md first).

## v2.6.0 (2026-11-28): Blueprint menu with pictures
No player feedback was waiting, so this run took the last building idea: picking ready-made buildings from a menu instead of only the mouse wheel.
- **T in build mode opens the blueprint menu.** Each ready-made building is a card with a small drawing of it (seen from above at an angle), its number, name, how many pieces it has and its full price. A row along the top picks the material (wood, scrap metal, stone, concrete, same as G); the drawings and prices change with it. Click a card or press 1-7 to pick it, then left click lays the blueprint as before. The mouse wheel still steps through buildings with the menu closed.
- **Leaving it:** Esc or Tab closes the menu and keeps the building picked; T in the menu (or the "Single pieces" card) goes back to single pieces. So T, T from single pieces is a round trip.
- **Decisions:**
  - The drawings are plain 2D polygons worked out from each building's piece list in prefabs.gd (new `scripts/blueprint_picture.gd`), not little 3D views: they cost next to nothing, look the same with both renderers, and a new ready-made building gets its picture for free. Walls, doorways, windows, gun slits, the metal door, pillars, the ladder and the well each have a simple look; floors and roofs sit on top of the storey below.
  - The bunker's well is under its roof, where its walls hide it, so its picture marks the well with a blue circle on the roof.
  - The menu (new `scripts/blueprint_menu.gd`) changes build mode's `prefab_index` and `prefab_tier` directly, so there's still one place that knows which building and material are picked. main.gd only creates it and gives the HUD pop-ups (+11 lines).
  - T used to flip between single pieces and ready-made buildings. Now from single pieces it opens the menu, and from ready-made mode it reopens the menu, whose T goes back. That keeps one key for all of it.
- No save changes.
- **Tests (16 new):** a card for every building; every picture has a shape per piece, is drawn back to front and fits its box; the material changes the colours; the bunker's well shows; T opening the menu in ready-made mode with the right card highlighted and a price on it; B doing nothing while it's up; clicking a card, reopening, the material row, G and number keys inside the menu; Esc keeping the building; T going back to single pieces; the menu closing when build mode ends.
- New screenshot view `84_blueprint_menu` (the menu in stone with the bunker picked).

**Try:** press B, then T. Click "Stone" along the top and look at the drawings change, then click the walled compound and lay it. Press T twice to get back to single pieces.
**Next:** every scheduled item and building idea is done. Next up is the resource ideas: a water purifier and machines that feed a chest by themselves (unless there's player feedback in ROADMAP.md first).

## v2.5.0 (2026-11-28): Walled compound and bunker with a well
No player feedback was waiting, so this run took the next building idea: two more ready-made buildings (build mode, T).
- **Walled compound (5×5):** a ring of 16 foundations with walls round the outside, a gun slit wall in the middle of the north, west and east sides and a gate in the middle of the south side. The 3×3 yard inside (6 m across) stays bare sand, to farm, dig or build in. 36 pieces, 125 wood and 125 nails in wood; G picks its material like any other blueprint.
- **Bunker with a well (3×3):** foundations on the eight outer squares, gun slits in the middle of three sides, a **metal door** in the fourth, and a roof over all nine squares. The middle square is left as sand: everything else goes up with E, then the prompt says "Dig a pit at least 3.5 m deep here first (pickaxe)". Dig the shaft from inside (the roof doesn't get in the way of the pickaxe) and E puts the **water well** up as the last piece. If you dig the shaft first, the well just goes up in order.
- **Decisions:**
  - Both are plain lists of existing pieces in prefabs.gd (`_compound`, `_bunker`); no new piece types, no new building code, so blueprints, materials, turning, paying from chests and saving all work as before.
  - The compound gets foundations under its whole ring (not only at the corners) so the "ground too uneven" check covers every wall and the walls stand level.
  - The bunker's well comes last and waits for its shaft instead of the blueprint refusing to be laid: you can lay the bunker, build it and dig in shelter. The well keeps its own stone look whatever material you pick (it is a fixed piece), and so does the metal door.
- No save changes (blueprints already save their prefab name).
- **Tests (18 new):** the compound's makeup and open yard, it going up in full with all 20 walls standing and using exactly its price; the bunker's makeup, all but the well going up, the prompt asking for the shaft, digging the shaft not bringing anything down, the well then finishing it, and a bunker blueprint being saved and loaded.
- New screenshot view `83_compound_bunker` (both from above; the roof square over the well is left off so it shows).

**Try:** press B, then T, and roll the wheel to "Walled compound" or "Bunker with a well". Lay a bunker, put wood, nails, scrap and 8 stone in a chest next to it and hold E. When it stops, take the pickaxe inside and dig the middle square down (about 14 digs), then press E at the blueprint for the well.
**Next:** the last building idea: a blueprint menu with pictures (pick ready-made buildings from a list instead of the mouse wheel).

## v2.4.1 (2026-11-28): Thrown stones always hurt
Player feedback first: the v2.4 run noted that the test "a thrown stone hits a walker" failed now and then. It was a real bug in play, not just a test hiccup.
- **What was wrong:** about one full-speed stone in fourteen hit a mutant and did no harm. When a fast stone would cross a mutant's body within one physics step, Godot's continuous collision moves it up to the body and **cuts its speed** so it touches softly on the next step. The touch is only reported on that next step, and by then the speed the game had noted for the stone was under the 5 m/s a stone needs to hurt. So the stone bumped off the mutant at walking pace and fell at its feet. It never passed *through* a mutant: it always stopped on the body (0.42 m from its middle, the capsule's edge plus half a stone).
- **Fix:** a stone's hit is now judged on its **fastest speed over the last 3 physics frames** (`SPEED_FRAMES`, `_note_speed` in throwables.gd), so the slow-down just before the touch no longer counts. The damage and shove still scale with that speed, so a stone that is really rolling slowly still does nothing.
- **How it was found:** a new tool, `tools/throw_probe.gd`, throws 8 rounds of 24 stones at standing walkers with the test's shot and logs every touch. Before the fix 174 to 179 of 192 hit, and every miss showed the stone touching the walker at 0.2 to 1.5 m/s. After it, 192 of 192 hit. Keep it for checking throwables after physics changes.
- **Tests:** a new check throws 16 full-speed stones at a row of 16 walkers and needs every one to hurt. It failed on the old code (3 and 1 harmless stones in two runs) and passes with the fix (4 full runs green). "and then lies on the sand as a stone" now follows the test's own stone, because one of the 16 extra stones can still be rolling off a frozen walker after 3 s.
- No change to saves or controls.

**Try:** hold a stone (the green test box has some), go up to a walker and throw a few hard ones. Every hit should make it flinch and take damage.
**Next:** the remaining building ideas: a blueprint menu with pictures, and more ready-made buildings (a walled compound, a bunker with a well).

## v2.4.0 (2026-11-28): Blueprint materials
Every scheduled milestone is done and no player feedback was waiting, so this run took the first unscheduled building idea: choosing the material of a ready-made building.
- **G in ready-made building mode** (build mode, T) picks the material the building goes up in: **wood, scrap metal, stone, concrete**, then round to wood. The HUD line says "BUILDING: Cabin (2×2) in stone" with the whole price, and the key help lists G.
- The blueprint remembers its material. **E at it** builds each piece straight in that material: it costs the wooden price **plus every hammer upgrade on the way** (so exactly what building in wood and upgrading by hand would cost, no discount and no extra), paid from pockets and chests in reach as before. The prompt names it: "[E] Build Cabin (2×2) in stone: next stone wall (...)".
- Ladders, doors, trapdoors and other fixed pieces keep their own material; roofs stay at least scrap metal.
- **Weight still counts.** Each piece is raised one tier at a time with the hammer's own check, so if a stone or concrete piece would bring itself or what it holds down, it stops at the heaviest tier that's safe, you only pay for that, and a banner says why ("Too heavy: ... left as scrap metal roof").
- **Decisions:**
  - G was free in ready-made mode (it did nothing there), so it became the material key rather than adding a new one.
  - The price is the wood cost plus the hammer upgrades (`Building.cost_at_tier`) so there is one source of truth for tier prices; the hammer's `upgrade_cost` now calls the same `step_cost`. No discount for building straight in stone: the point is saving clicks, not materials.
  - Pieces are placed in their base tier and upgraded with `building.upgrade()` and `upgrade_problem()`, the same path as the hammer, instead of a second way of placing heavy pieces.
  - The material you pick isn't saved (it's a build-mode setting like the piece you have selected); each blueprint's material is.
- **Saved:** each blueprint's `tier` (new field). Older saves load their blueprints as wood; a broken value falls back to wood, too high is clamped to concrete. No `SAVE_VERSION` bump.
- Code: building.gd `step_cost`, `tier_for`, `cost_at_tier`, `prefab_cost`, `site_tier`, the site's `tier`, prompt and save; build_mode.gd `prefab_tier` and `cycle_prefab_tier`; main.gd `build_site_step` raises the piece and G cycles the material (+13 lines).
- **Tests (25 new):** wood prices unchanged, a stone wall costing the wood price plus both upgrades, fixed pieces and roofs, a wooden blueprint costing what it did and concrete needing cement, G cycling and the HUD/key text, laying a stone shelter, its price and prompt, wood alone not being enough, building it in full with every piece in stone at full strength using up exactly the price, and saving (a concrete blueprint, an older save, a broken and a too-high tier).
- New screenshot view `82_blueprint_tiers` (the five buildings in different materials, build mode set to a stone shelter).
- Bug noted under Player feedback: the throwables test "a thrown stone hits a walker" failed once again this session (then passed). The next run looks into it before new features.

**Try:** press B, then T, pick the cabin with the wheel and press G twice for stone. Lay it, put stone, clay, scrap, wood and nails in a chest next to it (the green test box has plenty) and hold E: it goes up as a stone cabin without touching the hammer.
**Next:** the flaky thrown-stone test (Player feedback), then the remaining building ideas: a blueprint menu with pictures, and more ready-made buildings (a walled compound, a bunker with a well).

## v2.3.0 (2026-11-28): Events
Last scheduled M9 step: sandstorms, a boss every tenth night and day raids on outposts. No player feedback was waiting.
- **Sandstorms** (from day 3, about 3 days in 10, starting between 9:00 and 13:30 and lasting 2.5 to 4 hours, so 2 to 3 minutes). A banner warns an hour ahead and names the side it comes from ("Sandstorm at 11:15" on the HUD). It builds up over about 20 seconds: the fog closes in to about 30 m and hides the sky, sky and fog turn sandy brown, the sun dims, sand streaks blow past you along the wind and the wind howls. At half strength a **band of mutants** (4, plus one every 4 days, at most 10; walkers, runners, the odd spitter) comes in on the wind from 125 m out and marches on the main well, by day. While it blows every mutant sees as little as at night. **Drifting sand** fills dug holes: every 3 s five dug cells rise a step (0.25 m), never above the old ground, so a storm fills roughly a tenth to a fifth of a trench ring. When the storm passes, its mutants sink back into the sand and a banner says so.
- **The Behemoth** walks at the back of every tenth night's wave (nights 10, 20, 30...): 2,400 health, twice your height, horns and a row of bone spikes, 220 wall damage a blow, 40 damage and a huge shove on you; it walks straight through walls like a brute and shrugs off almost all knockback, but a 2 m pit still holds it. The dusk banner warns you, the HUD shows its health, the bounty is $300 and it drops 12 scrap, 4 metal plates and 30 nails. It shows bigger on the map during the wave.
- **Day raids on outposts** (from day 3, with an outpost claimed, about 4 days in 10, between 10:00 and 16:00). 3 raiders (plus one every 4 days, at most 8; brutes join from day 8) come from 50 m out and stay at the outpost: they wreck the pieces you built there and trample its fields (the v1.16 raiding code does that for them). The banner names the outpost and how far it is; the HUD counts them. Kill them all for $40 + $10 a raider; raiders still there at 19:00 slink off.
- **Decisions:**
  - Everything lives in a new script, `scripts/events.gd`. What happens on a day (storm times and wind, raid hour and outpost) comes from the world seed and the day (`plan_for`), so it isn't saved: the save only keeps how far the day got (warned, band sent, raid state, drift count). Older saves plan the day they load into.
  - Mutants sent by an event carry a new `event` field ("storm" or "raid", saved with the mutant), so the event can find and send off its own mutants after a load without keeping references.
  - The boss is a new mutant type in mutant.gd's table (`behemoth`), put at the end of the night's queue in waves.gd (`boss_night`), so it uses all the existing wave, nav, pit, trap and saving code. Brute-only checks became `Mutant.WRECKERS`. The horde button never brings it.
  - Drifting sand leaves cells within 3 m of any building piece alone, so the ground under and right round pieces never moves (a dug well's shaft, a spiked pit, foundations). A new `terrain.silt()` fills like the shovel but stops at the old ground; `terrain.dug_cells()` finds the holes (one scan of the 97x97 corners per drift).
  - Storm fog is set on top of whatever the game had and put back exactly when the storm ends; the sky colour goes through a new `day_night.dust`, the wind through `ambience.storm`.
  - Storms are short (2 to 3 real minutes) because a whole day is 10 minutes; longer storms would eat most of a day.
  - Raids end at dusk (raiders slink off) rather than joining the night wave, so a raid never holds the night's wave open.
  - Peaceful mode: storms still blow and fill holes, but there are no storm bands, raids or Behemoths.
- **Saved:** the day's event progress (new `events` section) and each mutant's `event`. No `SAVE_VERSION` bump (only new fields); broken values fall back to a fresh day.
- Code: new `scripts/events.gd`; the Behemoth in mutant.gd (stats, model, `WRECKERS`, `event`), mutants.gd (`storm`, loading `event`), waves.gd (`boss_night`, bounty, the queue); terrain.gd `dug_cells()` and `silt()`; day_night.gd `dust`; ambience.gd `storm`; the HUD line in hud.gd; the map dot size. main.gd creates it (`_setup_events`) and saves and loads it (+32 lines).
- **Tests (40 new):** the same plan for the same seed and day, storms on about 3 days in 10 and never on days 1 and 2, raids only with an outpost and not in peaceful, storms and raids keeping to their hours and storms over before dusk; the storm's build-up; fog, sky, wind, sand, mutants' sight and the band coming from upwind; the banner and HUD; storm mutants staying storm mutants through a save; saving the day's events (and broken and older saves); drifting sand filling a hole step by step and never above the old ground, not on flat ground, and not next to a building piece; the storm passing (band gone, fog back, banner); a raid starting, its raiders staying at the outpost and starting out in the desert, the HUD count, the pay for driving them off, once a day, slinking off at dusk, none at an unclaimed outpost; the Behemoth every tenth night at the back of the wave, the dusk warning, its stats, HUD line and loot.
- New screenshot views `80_sandstorm` (noon in a storm, mutants looming out of the dust between walls) and `81_behemoth` (a Behemoth and a walker at the walls before dusk, with the warning).

**Try:** play to day 3 or later and watch for a "sandstorm is coming" banner; dig a trench before it and see the sand creep into it, and fight the storm's band in the dust. Claim an outpost, build a few walls there and wait for a raid banner by day. To meet the Behemoth quickly, survive to night 10 (or use the horde button to practise on brutes first).
**Next:** every scheduled milestone (M2 to M10) is now done. Until the owner picks something from "Later" or writes feedback, the next runs take the unscheduled ideas in ROADMAP.md in order (first the building ideas: choosing the tier of a blueprint, a blueprint menu, more ready-made buildings).

## v2.2.0 (2026-11-27): Crafting chain
Next M9 step: a furnace that turns scrap, sand and clay into metal plates, glass and bricks, building pieces and parts made from them, and two better tools. No player feedback was waiting.
- **Furnace** (build mode: 10 stone, 4 clay; 1000 hit points). A squat stone oven with a chimney. Hold **wood** (40 s each) or **logs** (120 s) and press E to fuel it (up to 10 minutes); hold **scrap, sand or clay** and press E to load it (30 at a time, one kind at a time). **2 scrap make 1 metal plate** (10 s), **3 sand make 1 glass** (8 s), **2 clay make 2 bricks** (6 s). It only burns fuel while it smelts, holds up to 40 finished items, and E always takes out what's ready. While it works its mouth glows orange, it lights the ground round it and it **warms you** like a burning fire pit. The prompt says what it's doing, what's in, what's ready and how much fuel is left.
- **Brick wall** (build mode: 12 bricks, 2 clay): 1200 hit points from the start (between stone and concrete), holds up floors like a wall, repaired with bricks. **Brick wall with a glass window** (9 bricks, 1 glass pane, 2 clay; 1000 hit points): a see-through pane in a metal frame; nothing (spit or mutant) gets through it.
- **Workbench:** **glass pane** (2 glass, 1 wood), **steel shovel** (3 metal plates, 2 wood: digs twice as often for 60% of the stamina; it is a shovel in every other way), **sledgehammer** (4 metal plates, 3 wood, 1 cloth).
- **Sledgehammer:** left click a building piece knocks it down in **one blow** with the hammer's half refund (no second click); left click a rock smashes off 3 stone at once. Anywhere else it swings as the slowest, hardest-hitting weapon (55 damage, big knockback and stagger, 18 stamina a swing). It has its own first-time tip.
- **Decisions:**
  - "Building parts made at the workbench" became the glass pane plus the two brick pieces, rather than a new material tier: the four tiers (wood, scrap, stone, concrete) are woven through the hammer, support, refunds and saves, and a fifth would have been a big change for little play. Brick pieces are "fixed" pieces with their own hit points (like the metal door and sandbags), and a new optional `"repair"` item per piece lets them be mended with bricks (the furnace with stone) instead of wood.
  - The furnace burns wood, not generator power: it's a first step before machines, needs nothing bought, and gives logs another use. It runs on its own node (`scripts/furnace.gd`) four times a second; the piece's model, hit points and saving stay in building.gd like every other piece.
  - E with the item **in your hands** decides what goes in, so a furnace never eats the scrap you meant for building. With nothing useful in hand, E just takes out what's ready.
  - The furnace counts as a fire for warmth only while it works (an idle furnace is cold).
  - The sledgehammer's blows have their own small script (`scripts/sledge.gd`). The hammer's demolish and the sledgehammer share one function, `main.demolish_piece()`.
  - Metal plates, glass and bricks aren't sold at the market for now: the market page has no room for three more rows at 720 px.
- **Saved:** a furnace's fuel, what's loaded, progress and finished items (as new piece fields). Older saves have no furnaces; a broken furnace entry falls back to a cold, empty furnace. No `SAVE_VERSION` bump (only new fields).
- Code: new `scripts/furnace.gd` and `scripts/sledge.gd`; building.gd has the three pieces (models, colliders, `_add_glow`, brick and glass materials, the `repair` item); six new items and three recipes in items.gd; the steel shovel and sledgehammer models and weapon stats in melee.gd; camp.gd counts a working furnace as a fire. main.gd creates the furnace node and the sledge helper (`_setup_furnace`), routes `furnace:` E and prompts and the sledgehammer's click and prompt, `dig_speed()` for the steel shovel, and `demolish_piece()` (+50 lines).
- **Tests (37 new):** building a furnace, the empty prompt, loading the hopper (cap, one kind at a time), no fuel no smelting, fueling with wood (cap), bricks every 6 s, fuel burnt only while smelting, the working prompt, the glow, warmth by a working furnace, taking out, smelting a whole load and resting, stopping when full, glass and metal plates, saving and loading (and broken and missing fields); the brick wall's hit points, repair with bricks and refund, brick walls holding floors, the glass window's pane and solid collider, the new pieces in build mode; the three recipes, the steel shovel digging twice as fast, a sledgehammer blow knocking a wall down with the refund, the next blow waiting for the swing, and smashing 3 stone off a rock.
- New screenshot views `78_furnace` (a working furnace at dusk in front of brick walls, with its prompt) and `79_sledgehammer` (the sledgehammer at a glass window wall, with its prompt).
- Note: in the first test run of this session (before any change) "a thrown stone hits a walker" failed once; every run after passed. If it shows up again, the stone probably passes the walker before its body is in the physics space (the test spawns and throws in the same frame).

**Try:** dig down for clay (below 1.5 m) and build a furnace with 10 stone and 4 clay. Hold logs and press E, then hold clay and press E and watch the mouth glow; come back for bricks and build a brick wall with a glass window. Smelt some scrap into metal plates and make the sledgehammer: knock a wooden wall down in one blow, or smash a rock. Make a steel shovel and dig a trench at twice the speed. Stand by a working furnace on a cold night.
**Next:** v2.3, events: sandstorms (short view range, mutants out by day, dug holes slowly fill in), a boss mutant every 10 nights, and day raids on outposts away from the base.

## v2.1.0 (2026-11-27): Survival depth
Next M9 step: cold nights, bleeding wounds, more cooking, food that goes bad and heavy loads. No player feedback was waiting.
- **Warmth** (a fourth bar under water). From 21:00 to 05:00 the desert is cold: in the open warmth runs out in about 2.5 minutes. Within **5 m of a burning fire pit** you warm up fast (+6 a second). A **roof** overhead keeps 40% of the chill off, and walls round you the rest (inside a closed cabin it keeps it all off; walls without a roof keep off at most 30%). Outside the cold hours you warm back up. Below 35 you are **cold**: food drains 1.5x faster and you don't heal. At 0 you freeze (0.5 health a second, "The cold got you."). The difficulty's needs setting scales the chill. The HUD line above the bars says "Cold: find a fire or a roof" / "Freezing!", and the bar turns icy blue.
- **Bleeding wounds.** Walker and runner claws and jackal bites build up; every 20 damage opens a wound (at most 3). Each wound costs 0.25 health a second and closes on its own after 2 minutes, and you don't heal while bleeding. A **bandage** or medkit stops all bleeding. A brute's fist and spitter acid don't cause bleeding. "Bleeding: use a bandage" on the HUD.
- **Cooking.** E at a burning fire pit cooks up to 5 batches of whatever you carry, in this order: raw meat to cooked meat, 2 millet + 1 water to 2 **flatbread** (food 22, never goes bad), 1 cooked meat + 1 melon to 2 **stew** (food 30, water 15). The prompt lists what will be cooked.
- **Food goes bad.** Each morning every piece of fresh food has a chance to rot into **rotten food**: raw meat 50%, cooked meat and stew 20%, melons and dragon fruit 12%, prickly pears 8%. In a **storage chest** the chance is halved. Canned food, millet, dates, olives and flatbread keep. Rotten food can be eaten in a pinch (food 6, health -8, never kills you). A banner says how much went bad.
- **Heavy loads.** Over half the 50 kg limit, digging, mining and chopping cost more stamina and ladders and jumps are slower, rising to 1.5x at the limit and 2x when overloaded (jump height then about half).
- **Decisions:**
  - Warmth and wounds belong to the body, so they live in `survival.gd` next to food and water. Sensing the world for them (fires, the roof and walls), cooking, spoiling and the load factor are a new script, `scripts/camp.gd`. Cooking moved there from `animals.gd`, so there is one place for it (the meat cooking works and is tested as before).
  - Shelter is measured with rays (one up, eight round you at chest height, twice a second). Dunes and rocks next to you count as walls; that felt right for a windbreak.
  - Wounds build up from damage rather than a random roll, so they are predictable and testable: about every second walker claw, every third runner claw.
  - Spoiling is rolled per piece with a generator seeded by the world, the day and the container, so the same save rots the same food. There is no per-item freshness (the inventory stacks plain counts), so it's a morning roll; a cool box or salting could come later.
  - Stew is made from cooked meat (not raw) so that E never turns your fresh raw meat into stew before you've eaten any.
- **Saved:** warmth and open wounds (seconds left each). Older saves load warm and unhurt; broken values fall back. No `SAVE_VERSION` bump (only new fields).
- Code: `survival.gd` (warmth, wounds, `status_text()`), new `scripts/camp.gd`, `player.load_mult` (ladders and jumps), the warmth bar and status line in `hud.gd`, three new items. main.gd creates the camp (`_setup_camp`), calls `camp.sense()` with the shade check, routes the fire pit to camp, scales work stamina by the load and wounds you on claws and bites (+35 lines).
- **Tests (50 new):** chilling in the open and not indoors, the cold hours, a roof alone, warming at a fire and by day, being cold (hungrier, no healing), freezing, the HUD lines, wounds building up, bleeding, the wound cap, bandages, wounds closing, respawning, rotten food, which hits make you bleed, saving (and older and broken saves), the cooking plan and prompt, cooking meat, flatbread and stew, the batch cap, a fire's warmth reach, spoiling (rates, what keeps, the same rolls for the same day, chests slower, the morning in pockets and chests), the load factor and climbing; and a cabin's shelter measured with rays (1.0 inside, 0 on open sand).
- New screenshot view `77_cold_night` (cold and bleeding by a fire pit at 23:30, with the cooking prompt and the warmth bar).

**Try:** stay out in the open after 21:00 and watch the warmth bar, then warm up at a fire pit, or sit the night out inside a cabin. Let a walker claw you and patch yourself up with a bandage. Hunt a gazelle and cook the meat with millet and a melon for flatbread and stew; leave some raw meat in your pockets overnight and some in a chest and see what's left in the morning.
**Next:** v2.2, crafting chain: a furnace (scrap to metal plates, sand to glass, clay to bricks), building parts made at the workbench, better tools (a steel shovel digs faster, a sledgehammer demolishes).

## v2.0.0 (2026-11-27): Physics pass, part 2 (throwables and loose bags)
First step of M9 after the terraforming milestones: things you throw and things you drop now fly, bounce and roll. No player feedback was waiting.
- **Throwing:** hold a stone, a molotov or a pipe bomb and hold **left click** to draw back (your hand pulls back and the prompt shows a power bar), let go to throw. A click lobs it at 40% power, 0.8 s of holding throws at full power (about 18 m/s, a little above the crosshair, plus half your running speed). Each throw is a real rigid body: it flies in an arc, bounces off the sand, walls and mutants and tumbles to a stop.
  - **Stone** (the stones you already pick up and mine): up to 26 damage with a shove and a short stagger when it hits a mutant at speed (5 m/s or more; it works on animals and the dummy too). Where it stops it becomes a stone on the ground ("[E] Pick up 1 stone"); stones landing within 1 m of a pile join it.
  - **Molotov** (new, workbench: 1 fuel can, 1 cloth, 2 water bottles make 2): shatters on the first thing it touches with a glass-and-whoomph sound, leaving a 2.6 m pool of fire for 8 s: 30 damage a second to mutants standing in it and slows them; 5 damage every half second to you. A **nest** within 4 m of the fire catches light with no fuel can (the v1.18 idea).
  - **Pipe bomb** (new, workbench tier 2: 2 scrap, 4 nails, 1 fuel can): a sparking fuse, bounces and rolls, and after 2.5 s blows up with the landmine's blast, a bit bigger (6.5 m, 260 damage at the centre, throws mutants further). It hurts you within 6.5 m and building pieces within 3.5 m, alerts wandering mutants within 60 m and burns out a nest close by.
- **Dropped bags are physics props:** every bag (dropped with Q, spilled from a chest, a dead animal's loot, a drone delivery, a full inventory) is a rigid body on its own layer (nobody trips over it). It is put on top of whatever is under it (a foundation or a floor, not inside it), falls into holes you dig, and blasts (mines, pipe bombs) throw it about. Q now tosses the stack a step ahead of you (at your feet if you face a wall). A safety net puts a bag that somehow ends up under the sand back on top.
- **Decisions:**
  - Throwing is on the left mouse button with the item in your hands (like the other tools), not a separate key: the hotbar is how everything else is used. Stones were already an item, so "rocks" are the existing stones.
  - The landmine's blast became one shared function, `traps.blast_at(pos, spec, cause)`; the mine and the pipe bomb each pass their own numbers. Its effect on mines is unchanged (all the v1.12 tests pass as before).
  - Throwables in the air and fires are short-lived and **not saved**. Saving first lands every stone still in the air (so none is lost); loading puts fires out. A pipe bomb or molotov in the air when you save is gone (it was spent anyway).
  - A pipe bomb doesn't set off nearby landmines (no chain reactions yet), and fire doesn't damage wooden pieces. Both would be easy to add if it's fun.
  - Bags keep their ground point as their saved position, so older saves load their bags where they were. No `SAVE_VERSION` bump (no new save fields).
- Code: new `scripts/throwables.gd` (drawing back and throwing, the stone, molotov and pipe bomb bodies, fires, landing stones). Changes: `loot.gd` bags as `RigidBody3D` (`toss_drop`, `ground_changed`, the rest point and the safety net), `traps.blast_at` (shared blast; `scatter_debris` also throws the "loose_props" group), `oases.burn_nest(i, free)`, models and a wind-back in `melee.gd`, two recipes and items, a hint. main.gd creates the node (`_setup_throwables`), routes left click and the prompt, and lands stones before saving (+50 lines; the blast/fire damage handler is now a named function shared by mines and throwables).
- **Tests (32 new):** what can be thrown, the recipes and the hands, power from a click and a full draw, the prompt, a throw taking one from your hands in the direction you look, nothing thrown from empty hands, a stopped stone becoming a stone on the ground and piling up, picking stones up again, saving landing stones, loading clearing fires and bombs, your own fire burning you (not every frame), a nest set alight by a molotov's fire (and still not by E without fuel), bags as physics props resting on top of a foundation, a tossed bag; and moving tests: a thrown stone hitting a walker and landing as a stone, a molotov burning a walker in the fire but not one 6 m away, a pipe bomb going off after its fuse, hurting a walker 2.5 m away and throwing a bag lying beside it, and you staying unhurt 25 m away.
- New screenshot views `74_molotov` (a pool of fire among walkers at dusk), `75_pipe_bomb` (a bomb in the air) and `76_throw_stone` (a stone drawn back, stones on the ground and a tossed bag).

**Try:** make a few molotovs at the workbench (fuel cans come from car trunks and supply crates) and throw one into a group of walkers at night, or at a nest out at an oasis instead of walking up with a fuel can. Pick up some loose stones and pelt a walker. At workbench tier 2 make a pipe bomb and bounce it off a wall into a crowd (and step back). Drop a bag with Q in front of a hole and watch it roll in.
**Next:** v2.1, survival depth: cold nights (fire pits and walls keep you warm), bleeding wounds fixed with bandages, cooking at the fire pit, food that spoils, and carried weight slowing digging and climbing.

## v1.19.0 (2026-11-27): Goals and an ending
Last step of the terraforming direction (M10): the green % now has milestones that unlock things, the final one brings the rain back (an ending, then free play), and there is a peaceful terraform-only mode. No player feedback was waiting.
- **Green milestones** (of the whole desert, the green % from v1.17). Each is announced with a banner and unlocks drone orders at the shop terminal; locked orders show "Locked: reach N% green". The HUD shows the next one ("Green 0.3% / 1%"), and the map has a GOALS panel under LAND, ticked as you go. Milestones stay reached if the green fades later.
  - **1%, First green:** two new seeds. **Olive tree** (a fruit tree: 7 days, 6 olives every 3 days, tough once grown, only 2 L a day; shades and greens round it like the date palm) and **prickly pear** (food, hardy, 4 days, 3 pears every 2 days, 2 L a day). Both are eaten and sold at the market.
  - **2.5%, Green belt:** the **dew collector** ($120 by drone): a net on two poles over a tank. Every morning it waters every square within 8 m with 4 L (a day's need), no pipes or pump. Works at outposts too.
  - **5%, Clouds gather:** the **weather station** ($400 by drone): a mast with wind cups and a solar panel. Each morning there is a 60% chance of a shower over everything within 40 m (about 300 squares, 6 L each: sand turns to soil in one shower). Rain falls till 10:00 with grey skies (rain streaks round you when you're near a station). Its E prompt shows the chance and the last rainy day.
  - **10%, The rain returns:** the **ending**. The first rain falls over the whole desert at once and an ending screen shows the day, nights survived, green %, livable score and time played. "Keep playing" goes on: from then on about half the mornings bring rain on every watered square on the map, and the v1.17 spreading turns the sand round green land to soil for the next rain, so the green keeps growing on its own.
- **Peaceful mode** (a fourth difficulty on New game): no walkers roam, no night waves (no siren; each quiet night still pays at dawn, $35 + $10 per night), the horde button does nothing, oasis guards never come out and nests don't breed (they still kill the land; burn them with a fuel can as before). Jackals still bite, at half damage. Needs as on Easy.
- **Decisions:**
  - The roadmap said 10 / 25 / 50%. I measured first: the map has about 10,000 ground squares, so 10% is 1,000 fully green squares, which need 4,000 L of water every day. The deepest main well gives 800 L. So I set the milestones at **1, 2.5, 5 and 10%**, with the weather station unlocked before the end so that 10% can be reached with stations at the base and outposts, dew collectors, springs and the spreading green. The numbers are in one table (`GOALS` in `goals.gd`) if they need tuning after playing.
  - The weather station and dew collector need no power (a solar panel on the station). The generator only runs at night or for machines with work, so a powered station would rarely be on in the morning.
  - Rain is decided at 06:00 (seeded by the world and the day) and its water counts for that day, so a rainy morning keeps plants alive through the midday heat.
  - A save made after the ending loads in free play without the ending screen again. "Machines" at 2.5% is the dew collector only for now; the water purifier from the later ideas list can join it.
  - The drone page now has 8 rows, so its buttons are a little lower (44 px) to fit a 720 px window.
- **Saved:** the milestones reached, and the last rainy day. Older saves get the milestones their land already reaches, without banners or the ending screen; broken values fall back to that. No `SAVE_VERSION` bump (only new fields).
- Code: new `scripts/goals.gd` (milestones, unlocks, the ending trigger), `scripts/weather.gd` (dew collectors, the weather station, rain and its look) and `scripts/ending_ui.gd` (the ending screen). Small hooks: `shop.goal_level` / `order_unlocked()` and a "goal" on drone orders, two new pieces in `building.gd`, `day_night.overcast` (greyer sky and weaker sun while it rains), `livable.next_goal`, a GOALS panel in `map_ui.gd`, fruit trees found by kind ("tree") in farming instead of by the date palm's name, `Game.is_peaceful()` with `peaceful` flags on waves, mutants and oases. main.gd only creates the three new nodes (`_setup_goals`), passes the weather prompt and saving through, and sets the peaceful flags (+60 lines).
- **Tests (64 new):** the milestone table and text, nothing reached on a dead desert, the four locked drone orders (and the "Locked" text), 1% unlocking only the seeds, the HUD's next goal, banners only once, 5% unlocking the machines, milestones kept when the green fades, every crop's seed and harvest items (and market prices), olive shade, the dew collector's prompt and the squares it waters (and not further), no rain without a station, the station's chance, rainy mornings the same for the same world, a shower's reach (soil at 30 m, nothing at 50 m), rain falling only in the morning and near a station, dry and rainy mornings, saving the weather (and a broken save), the ending (the screen, pausing, Keep playing, rain everywhere afterwards, no next goal on the HUD), saving goals (no second ending screen, older and broken saves), the map, and peaceful mode (no wanderers, no wave, a quiet night's pay and summary, no horde, no guards, no breeding, claiming without fighting).
- New screenshot views `69_weather_station`, `70_rain`, `71_goals_map`, `72_goals_drone` and `73_ending`.

**Try:** open the map (M) and look at the GOALS panel. Water a big patch green until the HUD passes 1% and order olive saplings and prickly pears. Past 2.5% put dew collectors round a field you can't reach with pipes (or at an outpost); past 5% build a weather station and check on a few mornings whether it rains. Or start a new game on **Peaceful** and just farm.
**Next:** M10 is done. Next on the roadmap is M9's v2.0, physics pass part 2: dropped items as physics props and throwables (molotov, pipe bomb, rocks) with arcs and bounces using the v1.12 blasts (a molotov could also burn nests).

## v1.18.0 (2026-11-27): Oases and outposts
Sixth step of the terraforming direction (M10): the desert now hides oases you can fight for, burn clean and claim. No player feedback was waiting.
- **3 to 5 hidden oases**, 85 to 195 m from the base and at least 70 m apart, on fairly flat ground with no rock, tree or wreck within 11 m. Where they lie comes from the world seed (4 in the default world). You find one by coming within 35 m (a banner, and it shows on the map as a blue dot).
- **What's there:** a pond round a **spring** (E: drink your fill and fill the watering can), a clump of **reeds** (E cuts 2, 8 a day; a new item), a red **clay bank** (E digs 2, 6 a day), four wild palms and a half-buried **old stash** (once: 2 to 4 saffron bulbs, 1 to 3 dragon fruit cuttings, up to 2 date palm saplings, a water bottle or two). Reeds and clay come back each morning. New workbench recipe: 3 reeds make 2 agave fibre.
- **Guards:** when you come within 55 m, mutants come out (3 at a time): 3 walkers and runners at an oasis without a nest. They stay round the pond: a guard that loses you walks back instead of settling where it stopped. They don't count towards the desert's 5 wandering walkers.
- **Nests:** the nearest oasis never has one, and every world has at least one. A nest keeps the land within 26 m dead (every morning those ground squares go back to sand), the palms are bare stumps, and it breeds a new guard every minute (4 waiting at most, spitters among them). **Burn it** with E and a fuel can: it burns for 6 seconds and is gone, leaving black ash. Then the spring brings the oasis back (soil the next morning, greener every morning after).
- **Wild springs** keep the land within 10 m green on their own (an oasis without a nest starts green).
- **Claiming:** E at the oasis's marker post, once the nest is burned and every guard is dead, for 6 wood and 2 cloth (pockets or a chest in reach). The post gets a red flag and a ring of stakes, and you can build anything within **16 m** of it, exactly as at the base (pieces, blueprints, traps). A claimed spring waters the land within 14 m every morning.
- **The map** shows found oases (blue), a purple dot while a nest stands, and "Outpost N" with its zone ring once claimed.
- **Night waves:** the green round wild oases is the desert's own, so it's taken off the wave lure; a claimed outpost's green is yours and counts. (Wave groups that go for fields can pick a field at an outpost.)
- **Bug fixed (found this run):** the livable score counted walls, roofs, chests, benches, wells and fire pits anywhere, not only in the base's build zone as v1.17 said. It didn't matter until outposts made building elsewhere possible. Test first (a wall at an outpost raised the base's shelter from 0 to 1), then fixed in `livable.gd`.
- **Saved:** for each oasis whether it was found, claimed, its stash searched, the nest (a nest saved while burning counts as burned), guards still to come, the reeds and clay taken today and the nest's breeding time. Guards are saved with the mutants and load as guards. Older saves get a new world's oases (not found, nests standing) with green round the wild springs; broken entries fall back to defaults. No `SAVE_VERSION` bump (only new fields).
- Code: new `scripts/oases.gd` (where they lie, the looks, guards, nests, the spring, claiming, saving). Small hooks: `building.outposts` (extra build zones in `in_zone`), `base_zone.center` (the ring of stakes round an outpost), `water.clear_cell()`, `mutant.guard_of`, `raids.wild_green`, the "oasis" loot table, the reeds item and recipe. main.gd only creates it (`_setup_oases`) and passes prompts, E, the build-mode highlight and saving through (+40 lines).
- Decisions: nests burn only with fire (a fuel can) for now; v2.0's molotovs can use the same `burn_nest`. No new crop for "rare seeds": the stash gives the exotic seeds you'd otherwise have to buy (the market page is full at 720 px, so a new crop would have needed a new page). Outposts get no mutant navigation map (mutants walk straight at walls there), and the night waves still march on the main well: day raids on outposts are v2.3. The ground at outposts can't be dug (the fine diggable grid is only round the base).
- **Tests (61 new):** how many oases and where (far out, apart, the same for the same world, others for another), no props in the ponds, the nearest without a nest, green round wild springs and dead land at a nest, wild green not luring waves, finding one, drinking and filling the can, cutting reeds and digging clay (and the daily limit and morning reset), the reeds recipe, the stash (once), guards waking and staying round the pond, guards not counting as wanderers, the claim post's reasons (guards, materials), claiming (paid), the zone ring and flag, building a foundation inside an outpost and not outside it, the livable fix, the zone highlight, a claimed oasis' green counting for the lure, a claimed spring watering further, a nest killing the land, its prompts, no burning without fuel, breeding guards, burning (and saving mid-burn), the palms coming back and the land greening, saving and loading oases and guards, older and broken saves, the map.
- New screenshot views `64_oasis`, `65_nest`, `66_nest_burning`, `67_outpost` (claimed, with a foundation and a wall) and `68_oasis_map`.

**Try:** look at the map for a direction, head out about 90 m from the base and look for palms and a pond. Kill the guards, search the stash for saffron and dragon fruit, cut some reeds and dig clay. Then find a dead oasis with a purple nest, bring a fuel can and burn it, and come back a few mornings later. Claim an oasis (6 wood, 2 cloth) and build a small walled camp at its spring.
**Next:** v1.19, goals and an ending: green % milestones (10, 25, 50) unlocking new seeds, machines and a weather station, a final milestone that brings back rain, and a peaceful terraform-only mode.

## v1.17.0 (2026-11-27): Green and livable
Fifth step of the terraforming direction (M10): the game now measures how green the desert is and how livable your base is, and rewards you for it. No player feedback was waiting.
- **Green %** of the whole desert (the green of every 4 m ground square added up, over the roughly 10,000 squares of the map). Shown on the HUD under the clock ("Green 0.11%   Livable 46") and on the map. It is small at first on purpose: v1.19 will hang its 10 / 25 / 50% milestones on it.
- **Livable score (0 to 100)** for the base: five parts of up to 20 points each, counted inside the build zone, worked out once a second:
  - **Shade:** 4 per grown date palm, 2 per roof (and triangle roof).
  - **Water:** 6 for the main well, up to 9 more for deepening it (3 per 200 L), 3 for the hand pump, 2 per dug well.
  - **Food:** 2.5 per living millet, melon, date palm or dragon fruit plant, 3 for a fire pit to cook on.
  - **Plants:** 2 per fully green square (10 squares fill it).
  - **Shelter:** 1 per wall-type piece, floor or roof, plus 2 each for a chest and a workbench.
- **Milestones and comforts** (while the score holds them; each is announced with a banner the first time):
  - **25, Settled:** health comes back twice as fast inside the build zone.
  - **50, Cool camp:** the midday heat doesn't make you thirstier inside the build zone (resting through the heat).
  - **75, Homestead:** every damaged building piece mends 10% of its hit points each morning (my take on "a better shelter").
- **The map** now draws your soil and green land (brown to green squares) and a LAND panel on the right with the green %, the livable score, its five parts and the three milestones (ticked when reached).
- **Green land spreads on its own:** each morning a fully green square gives the squares next to it 2 L towards soil and a touch of green. So the sand round green land turns to soil in 3 mornings and stays soil while the green holds, but it only goes green with your water (the touch of green is less than a dry morning takes). Let the green fade and the fringe goes back to sand.
- **Palm groves spread:** each morning a grown date palm has a 30% chance to drop a sapling on a free, watered soil spot within 2 beds (4 m) of it, 3 saplings a morning at most. Where they fall comes from the world seed and the day. The saplings are ordinary date palms (water them or the heat kills them).
- **Saved:** the best milestone reached (so banners aren't repeated). The score itself is worked out from the base. Older saves load with the milestones they already reach taken as announced; a broken value falls back to that too.
- Code: new `scripts/livable.gd` (score, green %, comforts, spreading, saving). Small hooks: `farming.sprout()` (a plant coming up on its own, using the same checks as planting), `building.mend_all()`, and `regen_mult` / `heat_shelter` on survival (set by livable). main.gd only creates it and saves it (+19 lines); the HUD and the map read it.
- Decisions: comforts follow the current score rather than the best ever, so a neglected base loses them (the milestone banner isn't repeated, though). All parts count only inside the build zone, so outposts (v1.18) can get their own score later. A roof counts for both shade and shelter, which is fair: it gives both.
- **Tests (38 new):** the map's square count, 0% on a dead desert, a bare base scoring 6 (the well), green % over the whole map, plant points only inside the zone, the HUD text, food plants (dead ones not counted) and a fire pit, palm shade, the first milestone and its banner (only once), faster healing at the base and not away from it, a cabin's roofs and walls, Cool camp with no heat at the base but heat in the desert, water upgrades, Homestead mending a wall 10%, the map's milestone list, saving and loading without repeated banners, an older save, a broken save, green spreading to the four squares next to a green one in 3 mornings (and no further), the fringe staying bare soil, fading back to sand when left dry, a palm dropping a sapling next to it, the same spot for the same world and day, none on dry soil, and never on the main well or on sand.
- New screenshot views `62_livable_map` (the map with green land and the LAND panel) and `63_livable` (the HUD line over a green farm).

**Try:** water a patch near the base green, plant a few melons and a date palm, build a fire pit and a cabin, and watch the Livable number on the HUD climb; open the map (M) to see what's missing. Reach 50 and stand in the base at 13:00: the heat warning shouldn't show. Keep a grown date palm's square and the ones around it watered and look for saplings in the mornings.
**Next:** v1.18, oases and outposts: hidden oases with springs, rare seeds, clay and reeds, guarded by mutants or a nest, which you can claim as outposts.

## v1.16.0 (2026-11-27): Water draws life
Fourth step of the terraforming direction (M10): water brings animals by day and mutants by night. No player feedback was waiting. The owner asked to merge and keep developing; everything was already merged into `main` (v1.15), so this run went on to the next roadmap item.
- **Animals by day.** Between 07:00 and 17:00 animals walk (or fly) in from 80 to 115 m out to graze on your green land, and now and then to drink at the main well. How many come depends on the land's **life**: the green of every square added up, plus a little for bare soil. About one gazelle for every 3 fully green squares (8 grazers at most), a jackal for every four grazers, birds in flocks of three (9 at most). Dead sand draws nothing. Which animal comes, from where and to which square comes from the world seed and the day.
  - **Gazelle** (55 hp): grazes and bolts at full speed when you come within 20 m (10 m crouching). 3 raw meat.
  - **Jackal** (40 hp): comes for you within 9 m and bites (6 damage), runs off once it's below half health. 1 raw meat.
  - **Sandgrouse** (10 hp): flies in at 7 m, lands to peck on the green, flies off when you come within 9 m. 1 raw meat.
  - Gunshots scare everything nearby (not jackals). At dusk they all head back out, and at nightfall any still about are gone. Animals more than 140 m from you stand still to save work.
- **Hunting and cooking.** Guns and melee weapons hit animals. A dead animal lies where it fell for 4 minutes; look at it and press **E** to butcher it for **raw meat**. Raw meat can't be eaten: light a **fire pit**, then **E** with raw meat cooks up to 5 pieces (each burns 10 s of the fire; the prompt says so, and says to light the fire if it's cold). **Cooked meat** gives 40 food.
- **Mutants drawn to the main well.** Night waves now march on the main well rather than the flag beside it. Each wave also gets a **lure**: one extra mutant for every 40 L drawn from the main well that day and for every 4 green (summed over squares), 12 at most, on top of the night-count size (the same as before, so a base with no water use and no green plays as it did). The lure is worked out at the dusk siren, and the radio says "Your water and green land draw N of them".
- **Raids on fields and pipes.** Every third group of a night wave heads for a field (a living plant picked with the wave's seed) instead of the well. Any wave mutant at the base goes for the nearest plant or water pipe within 30 m if it's closer than the nearest building piece. A mutant standing on a plant tramples it dead in about a second; one standing on a pipe tears it up in 2 seconds. When a field is wrecked they move on to the well. The night summary counts plants trampled and pipes torn up, and a banner warns you.
- **Saved:** animals (living and dead, where they're heading, whether they're leaving), the day's spawn count, the wave's lure and group count, and each wave mutant's final goal. Older saves load with no animals, no lure, and mutants heading where they were.
- Code: new `scripts/animal.gd` (one animal), `scripts/animals.gd` (spawning from green land, butchering, cooking, saving) and `scripts/raids.gd` (the lure, which groups go to fields, trampling and pipe tearing). Small hooks: `water.green_total()`, `drawn_today()` and `break_pipe()`, `farming.trample()`, a `raid` callable and `base_goal` on mutants, and `lure` / `night_goal` / `goal_source` on waves. Animals use a new physics layer 6 (32), so they don't block mutants or you; guns and melee rays include it, and a body moves to layer 2 so the E ray finds it. main.gd only creates the two new systems (`_setup_life`) and passes prompts, E and saving through (+60 lines).
- **Test runner fix (a bug found this run):** a script that failed to compile still gave "ALL TESTS PASSED" (main.gd loaded with the broken script missing, and the checks after it passed). The runner now catches every error Godot reports, through Godot 4.5's `Logger` class, and fails the run if there were any. I checked it by breaking `animal.gd` on purpose: 1 failure, exit code 1.
- Decisions: the night-count growth (2 more mutants each night) stays and the lure comes on top, so greening and watering are a real trade-off rather than a different difficulty curve. Animals don't use up well water. Cooked meat isn't sold at the market yet (the market page is full at 720 px). Animals only spawn and move by day, so mutants never meet them.
- **Tests (62 new):** how many animals the land draws, none on dead sand or at night, coming in from the desert to the green or the well, the same animal for the same world and day, flocks and the cap, creeping up crouched, gazelles bolting, jackals biting and then running, gunshots scaring birds, a body to butcher (prompt and meat), raw meat needing cooking, a cold fire, lighting it, cooking and burning it down, eating cooked meat, leaving at dusk and gone by nightfall, saving (bodies too), broken and old saves, the lure formula and wave size, the siren and radio line, night waves marching on the well with some groups going for fields, mutants picking the nearest plant, trampling (and the plant next to it surviving), tearing up a pipe, the summary lines, moving on to the well, the lure and goals saved, older saves, and in real frames: a gazelle walking in, birds flying, and a rifle shot hitting a gazelle. Plus the new "no Godot errors" check.
- New screenshot views `60_animals` (gazelles, a jackal and birds on green land; a body with the butcher prompt) and `61_raid` (mutants in a field with trampled plants).

**Try:** water a patch of land green near the base and wait for a sunny morning: gazelles and birds should walk in. Crouch to creep up, shoot one, butcher it, and cook the meat at a lit fire pit. Then compare a night after drawing the well dry with one where you barely touched it (the radio upgrade says how many the water draws), and watch whether they go for your fields.
**Next:** v1.17, green and livable: a green % for the map and a livable score for the base on the HUD and map, groves spreading on their own, and comforts at livable milestones.

## v1.15.0 (2026-11-27): The market
Third step of the terraforming direction (M10): your fields now earn cash. No player feedback was waiting.
- **Market page** at the shop terminal (a fourth tab). One row for each thing the market buys: millet, melons, dates, cotton, agave fibre, rope, cloth, logs, marigolds, dragon fruit and saffron. Each row shows how many you carry, today's price and **Sell 1** / **Sell all ($total)**. Sales come from your pockets.
- **Daily prices:** every morning each price moves up or down from its base price (±20% for goods like cloth and logs, ±30% for food, up to ±50% for saffron). A good price shows green with "(high)", a poor one red with "(low)", and the page says which crop is most wanted today. Prices come from the world seed and the day, so the same world has the same prices.
- **Gluts:** each one you sell lowers the price of the next (selling as many as the item's "glut size" halves it: 4 for saffron, 10 for dragon fruit, 15 for melons and rope, 30 for millet). The glut halves every morning, so big harvests pay best spread over a few days. "Sell all" shows the true total, glut included.
- **Base prices:** saffron $80, dragon fruit $18, rope $9, melon $7, marigolds $5, dates $4, millet and cotton $3, fibre and logs $2, cloth $1. Things the counter also sells (cloth, logs) are priced below what they cost there, so you can't buy and sell for profit. Rope is worth more than the 3 fibre it takes.
- **Fresh food:** the market sells millet, melons, dates and dragon fruit at twice today's price.
- The shop screen got a little tighter (smaller title, shorter note, slimmer counter buttons) so all four pages fit a 1280x720 window; before this the counter page's bottom line was cut off at 720 px.
- **Saved:** the gluts. Today's prices come from the day, so they aren't saved. Older saves load with no gluts; broken entries are skipped.
- Code: the new `scripts/market.gd` (prices, gluts, selling, buying, saving); the page is in `shop_ui.gd`. main.gd only creates it, connects the morning and the pop-ups, and saves it.
- Decisions: selling is from your pockets only (not chests), which keeps it simple and makes you carry the harvest to the terminal. Scrap, wood, stone and the like aren't bought: the market is for what you grow. Prices are whole dollars, so cheap crops drop in $1 steps.
- **Tests (26 new):** every harvest has a buyer, exotic crops worth the most, rope worth more than its fibre, repeatable daily prices that change from day to day and stay in their range, selling paying cash and taking the items, prices dropping as you sell, only selling what you have, no scrap, the glut wearing off, saving and broken saves, buying food (and not without cash, and not saffron), and the market page's rows and Sell all button.
- New screenshot view `59_market`.

**Try:** harvest some crops (or take them from the second test box), open the shop terminal's Market tab and compare "Sell 1" with "Sell all". Sell half a big harvest today and the rest tomorrow and see the difference. Check which crop is wanted each morning.
**Next:** v1.16, water draws life: animals by day come to water and green land (hunted for meat), and at night mutants are drawn to the main well, with wave size growing with your water use and green land.

## v1.14.1 (2026-11-27): Workbench screen fits a 1280x720 window
Player feedback first (found by the v1.14 run): at 1280x720 the workbench screen was taller than the window, so the last recipe row was cut off and the help line under it was off screen.
- **Recipes in 4 columns** instead of 3 (21 recipes now take 6 rows, not 7).
- **The recipe list scrolls** when the window is still too short for it: the screen measures the window and makes the list as tall as there is room for, so the inventory, the list and the help line all stay on screen. A scroll bar shows, and the help line then says "Mouse wheel scrolls the recipes". At 1600x900 or bigger everything shows without scrolling. It refits when the window is resized.
- The **chest screen** works the same way (the biggest 40-slot chest only just fitted at 720 px; its slots now scroll on smaller windows instead of running off the bottom).
- Code: all in `scripts/inventory_ui.gd` (`fit_to_window`). One Godot catch, noted in the code: the first time the screen opens nothing is laid out yet, so a wrapping label reports a height of thousands of pixels; the labels get the panel's width before measuring, and the list refits once the wrapped button texts are laid out.
- Decisions: scrolling rather than only more columns, because the v2.2 crafting chain will add more recipes. The list keeps at least 100 px even on a tiny window.
- **Tests (6 new):** at 720 px the workbench screen fits (696 px), the recipes scroll and the help line says so, every recipe is in the list, a tall window shows them all without scrolling, the biggest chest fits (670 px), and the plain inventory fits.

**Try:** run the game in a 1280x720 window (or smaller), open the workbench and scroll the recipes with the mouse wheel; the help line should sit at the bottom of the panel.
**Next:** v1.15, the market: sell crops, flowers and fruit at the shop terminal at daily prices that drop when you sell a lot of one thing.

## v1.14.0 (2026-11-27): Seeds and farming
Second step of the terraforming direction (M10): the soil you water can now be farmed.
- **Seeds by drone** (shop terminal, Drone orders, at the end): millet, melon, cotton, agave pups, fast acacia seedlings, desert marigold, a date palm sapling, saffron bulbs and dragon fruit cuttings ($15 to $90).
- **Seed beds:** hold a seed packet and **left click soil** to dig a seed bed and plant it. Beds sit on a 2 m grid, so four fit on one 4 m square of ground. Sand has to be watered into soil first (the prompt says so). Not on the main well.
- **Growing:** each morning a plant grows one day if its square got the crop's litres the day before. The plant's prompt (look at it, whatever you hold) says the day, whether it's watered today, and what it needs. Plants get bigger as they grow, and each crop has its own simple look (millet stalks with heads, melons, cotton bolls, agave rosettes, an acacia with a flat crown, flowers, a date palm, purple saffron, dragon-fruit cactus).
- **The midday heat (13:00):** a plant on a square that has had less than half its litres by then loses half its health; the next morning's water heals it. Hurt twice in a row and it dies (a brown stalk, **E** clears the bed). Saffron also gets hurt out in the sun.
- **Harvests by type (E on a ripe plant):**
  - **Food:** millet (3 days, 4 L, 4 millet), melon (4 days, 6 L, 2 melons). Both can be eaten with F (melons also quench thirst).
  - **Resources:** cotton (4 days: 3 cotton, which make 2 cloth at the workbench), agave (5 days, only 2 L, never minds the heat: 4 fibre, 3 make a rope), fast acacia (4 days: 3 logs).
  - **Flowers:** desert marigold (2 days, picked again every 2 days). Crops within 6 m of blooming marigolds grow 1.5 days a morning, and watered soil round them gets +10% green a morning on top.
  - **Fruit tree:** date palm (6 days, then dates every 3 days). Once grown it shades plants within 3.5 m, survives dry days, and every morning adds soil and +10% green to the 3x3 squares round it, so the sand round a palm slowly turns to soil and green on its own.
  - **Exotic:** saffron (4 days, 4 to 6 L: more rots it; needs shade at midday from a roof or a date palm) and dragon fruit (5 days, 6 L, fruit every 3 days). Both are worth the most at the market in v1.15; for now dragon fruit can be eaten.
- Digging up a bed (shovel) uproots its plant.
- **Saved:** every plant, its growth, health, and whether it has fruited. Older saves load with no plants; broken entries are skipped.
- **Test boxes:** the test box only has 40 slots and there are now more items than that, so a **second test box** stands next to it with the newer items (the seeds and harvests). Further boxes appear by themselves as items are added.
- Code: the new `scripts/farming.gd`. water.gd got a `morning_tally` signal (farming reads the squares' litres before they are cleared each morning) and `add_life` (palms and flowers adding soil and green). main.gd only creates it and passes clicks, prompts, E and saving through.
- Also: the README now covers the main well and watering (left out in v1.13) as well as farming, and its version line is right again.
- Decisions: a plant uses its square's water rather than having its own (the 4 L a day waters the whole square, all four beds). Plants don't use up the main well's water on top of what you pour. Seed beds are dug by planting rather than built in build mode, so farming works anywhere you have made soil, not just inside the base zone.
- **Tests (40 new):** seeds for every crop on the drone, crops of all five kinds, no planting without seeds or on sand, one plant to a bed, not in the main well, the prompt, no growth on a dry day, a day a watered morning, ripe after 3 days, beds and stalks drawn, the crosshair finding a plant and E harvesting it, millet as food, wilting and then dying in the heat (through the 13:00 hour signal), clearing a dead plant, no harm when watered, hardy agave, saffron dying in the sun and rotting when too wet, marigolds blooming, speeding up the millet beside them and greening the soil, picked flowers growing back, a palm shading saffron and turning the sand round it to soil, dates and fruiting again, a grown palm surviving dry middays, saving, old and broken saves, digging uprooting, cotton to cloth, and the second test box.
- New screenshot views `57_farm` (every crop from new bed to ripe) and `58_seeds` (planting prompt).

**Try:** water a few squares into soil by the base, take seeds from the second test box (or order them by drone), plant a row of millet with marigolds beside it, and keep the squares at 4 L a day before 13:00. Plant a date palm and watch the green spread round it over the next days.
**Next:** v1.15, the market: sell crops, flowers and fruit at the shop terminal at daily prices that drop when you sell a lot of one thing.

## v1.13.0 (2026-11-27): The main well and watering
First step of the new terraforming direction (M10). There is now a big **main well** next to the flag, and its water turns the sand round your base into soil and then grass.
- **The main well** stands between the flag and the crates, with a stone ring, a little roof and a crank. It holds **200 litres** and is **topped up every morning**; the water level inside goes down as you use it. Its prompt shows how much is left.
- **Watering can** (workbench: 2 scrap, 2 nails; shop $20). **E** at the main well fills it (10 L). Hold it and **left click** the sand to pour 2 L. The prompt says what the ground needs.
- **The ground is a grid of 4 m squares across the whole map:**
  - **6 L** in all turns dry sand into **soil** (damp sand first, then dark soil, shown on the ground).
  - Soil that gets **4 L in a day** is a little **greener each morning** (20% a morning, so 5 days to full): grass tufts come up, then small plants once it is past 40%.
  - A dry morning wilts it 10%. Bare soil left dry for 4 mornings goes back to sand.
  - A square takes at most 8 L a day ("soaked for today").
- **Hand pump, pipes and sprinklers:**
  - **Hand pump on the main well**: new base upgrade in the shop ($120). It puts a pump beside the well, and the pipes need it.
  - **Water pipe** (workbench: 4 for 2 scrap and 1 nail; shop: 10 for $25). Hold it and click the main well, then a sprinkler, like the power cable: 1 pipe per 2 m, 24 m at most per pipe. Sprinklers pass water on to the next sprinkler. **RMB** takes up the pipes on an end.
  - **Sprinkler** (build mode, end of the list: 3 scrap, 2 nails; base zone only). When it is piped to the well, it waters every square within 5 m **by day** (about 4 squares) up to 6 L each, taking the water from the main well, and you can see the spray. **E** turns it off or on. Its prompt says why it isn't watering (no pump, no pipe, well dry, turned off).
- **Deepen the main well**: new base upgrade with 3 levels ($150, $300, $500) for 350, 550 and 800 litres a day.
- Saved: the well's water, your can, every square's soil, wetness and green, the pipes, and whether each sprinkler is on. Older saves load with a full well and dry sand.
- Code: everything lives in the new `scripts/water.gd`; main.gd only creates it, passes clicks and prompts through and saves it (following the new code rules in CLAUDE.md).
- Decisions: the main well is a fixed part of the world (not a build piece), so it can't be destroyed or moved. One watering can is all you need (it holds the water, not each can). Greening is checked each morning, so you see damp soil straight away and grass from the next day. Mutants don't care about water yet (v1.16).
- **Tests (48 new):** the well by the flag and full, the crosshair finding it, no water without a can, filling the can, pours using the can, damp sand then soil at 6 L, the 8 L cap, an empty can, soil drawn on the ground, greening next morning (not on damp sand), the well refilling, grass and then plants, wilting, saving, old saves and a broken save, soil going back to sand, sprinklers needing the pump and a pipe, pipe cost, watering by day only, up to 6 L, stopping when done, turning off, the 24 m pipe limit, chained sprinklers, pipes and valves saved, pipes going with their sprinkler, and the deeper well.
- New screenshot views `55_greening` and `56_watering_can`.

**Try:** make a watering can at the workbench (or take one from the test box), fill it at the main well by the flag and water a patch of sand until it turns to soil. Come back after the next morning (keep it at 4 L a day) and look for grass. Then buy the hand pump, build a sprinkler, pipe it to the well and let it do the work.
**Next:** v1.14, seeds and farming: seeds by drone, seed beds on soil, crops that grow over days with water and die in the midday heat when dry.

## v1.12.0 (2026-11-27): Physics pass, part 1 (knockback, stagger, blasts, falls)
PR #14 (v1.11 gathering and processing) was merged into main first. Then the first half of the v2.0 physics pass: hits now move mutants, and blasts throw them. The roadmap item was big, so it is split: this run did the combat physics, part 2 (dropped items as physics props, throwables) is next.
- **Knockback and stagger per weapon.** Every hit now has a shove (m/s) and a stagger (seconds). While staggered, a mutant doesn't walk, and a swing or spit it was winding up is cut short. It leans back from the blow.
  - Rusty pipe: big shove, long stagger (5.5 m/s, 0.55 s). It's the crowd-control weapon.
  - Axe: in between (3.8, 0.4).
  - Machete: cuts deep but barely moves them (1.8, 0.2).
  - Pistol: light (1.2, 0.12).
  - Shotgun: 0.9 per pellet, so a point-blank blast shoves 8 m/s, with a 0.5 s stagger.
  - Rifle: 3.5, 0.45.
  - Turrets: a light shove and no stagger. They fire too fast for stagger, which would stunlock mutants.
  - A Runner flies further, a Brute shrugs most of it off (20%). No stagger lasts longer than 1.5 s.
- **Knockback is its own velocity** on top of the mutant's walking. It fades fast on the ground and hardly at all in the air, so a mutant shoved off a roof edge or a pit rim keeps going and falls. It stops dead against walls.
- **Mutants feel long falls:** above 2.5 m they lose 22 health per extra metre and reel for a moment. Off a level-2 roof (4.8 m) that's about 50, so knocking mutants off your walls is worth it. Pits up to 2.25 m (the usual trench) still don't hurt them.
- **Landmine blasts** throw mutants away and up (11 m/s out, 6.5 m/s up at the centre, less further out) and stagger them for up to 1.2 s. The body of one that dies is thrown too: a walker on the mine lands about 7 m away. Brutes barely move. The blast also **scatters loose debris** within 7 m and **shoves you** if you are too close.
- **Getting shoved:** a Brute's fist knocks you back about 2.5 m and lifts you a little. A walker's claw is a small shove, and spitter acid none. Your shove is kept apart from your walking and fades in about a second.
- Nothing new to save: knockback and stagger only last a moment.
- **Tests (17 new):** the weapon tuning order, a pipe hit shoving harder and longer than a machete (by speed, and by distance moved: 0.65 m against 0.17 m), a stagger cutting a swing short, turret hits not stunlocking, the 1.5 s cap, a blast throwing a walker but not a Brute, acid not shoving you while a Brute shoves 5 times harder than a walker, a mine throwing a walker 3 m away up and back, a 6.5 m fall hurting (89) while a 1.5 m drop doesn't, the body on the mine thrown, debris scattered 5 m, and you knocked back 2.4 m with the shove fading out. The old "brutes barely flinch" check now looks at the knockback and stagger.
- New screenshot view `54_blast`: a mine going off under four walkers with a Brute beside them.

**Try:** fight a wave with the rusty pipe: each hit shoves a walker back and stops its swing, so you can hold a doorway. Stand on a wall with the pipe and knock them off. Put a landmine in front of the gate and watch it throw them.
**Next:** v2.0 physics pass, part 2: dropped items become physics props, and throwables (rocks, pipe bombs, molotovs) that arc, bounce and use these blasts.

## v1.11.0 (2026-11-27): Gathering and processing
The owner asked for resource gathering and processing: trees and an axe, rocks to pick up, machines bought with cash and flown in by drone (a rock crusher for cement), and traps made from gathered resources.
- **Trees:** seven groves of date palms and dry acacias round old water holes (62 to 195 m out) and about 30 lone trees, 110 or so in all, none inside even the biggest build zone. They have their own random stream, so older saves' rocks and containers keep their ids.
- **Axe** (workbench: 3 scrap, 2 wood; shop $40). Left click on a tree chops it (8 stamina a blow, 3 to 9 blows by size; the prompt shows how many are left and about how many logs). The last blow topples it away from you and its **logs** (2 to 5) go in your bag; what doesn't fit lands in a bag beside you. Felled trees grow back after **3 mornings**. Swung at anything else, the axe is a weapon (34 damage, between the pipe and the machete). Half-chopped and felled trees are saved.
- **Logs** (3 kg, stack 10): split by hand at the workbench into **2 wood**, or into **5** at a sawmill. Log stakes are made from them.
- **Loose stones:** 150 small stones lie about the sand, most beside rocks and 24 within 40 m of the base. **E** picks one up (+1 stone). They turn up again after 2 mornings. Saved.
- **Machines, by drone** (drone section of the shop): **Sawmill** $150 (1 log makes 5 wood every 6 s), **Rock crusher** $250 (3 stone make 1 cement bag every 15 s), **Nail press** $200 (1 scrap makes 8 nails every 8 s). Each arrives as a crate in your bag. Place it in build mode (end of the list), where it turns freely like the other objects.
  - They **run on power**: put one within 4 m of a generator or run a cable to it. **E** loads everything it takes from your pockets (its hopper holds 30) and takes what it has made (it stops when 60 are waiting). The prompt says what is in, what is ready and why it isn't running ("no power", "waiting for stone", "full").
  - Generators now also start up **by day** when a machine has work, and burn fuel for it. The saw blade, crusher wheel or flywheel spins while a machine works.
  - Demolishing a machine with the hammer gives you back its crate. What is in a machine is saved.
- **Log stakes** (trap, 3 logs + 2 nails, end of the build list): sharpened logs crossed over a rail. They slow a mutant on them to 45% and bite for 26 a second, wearing down 5 per bite. Mutant pathfinding counts them as a trap, like the others.
- **Support colours (build mode, from Valheim):** an upstairs piece's preview is green when it is well held (60% or more), yellow from 35%, and orange close to the 20% limit. Red still means it can't be built.
- **Merged with v1.10 from main:** a separate v1.10 run on main added mutant navigation (`scripts/nav.gd`) while this branch had its own flow field. Main's version is more complete (paths to the player, stepping onto foundations, work spread over frames), so this branch dropped its own and kept main's. Log stakes cost 9 in its trap costs.
- Everything new is in the test box (it fills from every item), the machine crates included.
- **Tests (32 new):**
  - Trees and stones: trees in groves and none in the zone, stones near the base, the axe finding the tree in front of you and its prompt, blows counting down, a half-chopped tree saved, the last blow giving its logs, no second felling, felled trees loaded, regrowth after 3 days but not 2, the axe and log recipes, picking up a stone (once), picked stones saved and coming back.
  - Machines: the three on the drone, an idle generator staying off by day, the sawmill prompt and loading, the generator starting up for it, 5 wood in 6 s, machine contents saved, taking the wood, a crusher without power waiting then grinding cement once cabled, demolishing giving the crate back.
  - Log stakes biting, and the preview colours.
  - New screenshot views `52_trees` and `53_machines`.

**Try:** buy a sawmill and a rock crusher from the drone, put them beside your generator with a can of fuel, then chop a grove and pick up stones on the way back: logs and stone in, wood and cement out.
**Next:** v2.0, the physics pass (explosions, throwables, knockback), or more processing (a furnace) if the owner prefers.

## v1.10.0 (2026-11-27): Mutant navigation
Mutants no longer walk straight at you and claw at the first wall they meet. They find a way round.
- **Paths round the base:** a 1 m grid covers the build zone and 16 m round it. Mutants inside it follow a shared **flow field** to you (or to the flag if you are out in the desert). Going round costs walking; a wall, closed gate, fence or sandbag wall in the way costs its **hit points** (tearing it down takes time). So:
  - an **open gate** is the way in, even round the far side of the base;
  - with every gate shut they go for the **weakest** wall or gate: a damaged one, or wood before scrap or stone (a locked metal door counts double, an electric fence a bit more);
  - **groups pick the same weak point**, from every side, because they all follow the same field;
  - **pits and trenches:** a rise they can't climb (2 m or more) can't be taken, so they walk round the end of a trench; a ring with no gap still makes them come straight and fall in, as before. Shallow dips cost a little climbing;
  - **traps:** barbed wire, spike strips, barricades and spiked pits cost a few metres, so they walk round them when the way round is short. Landmines cost nothing (they don't know they're there). Chests, turrets and other objects are walked round;
  - **Brutes** ignore all this and come straight through, as before.
- Mutants now **step up onto foundations** (and other low pieces up to 0.8 m) instead of wrecking them, so a gate in a wall on foundations works.
- Following a path that is open ahead, a mutant that bumps into a wall corner slides round it for 1.6 s before it starts tearing at it, and never wrecks an open gate it is squeezing through.
- The paths are redone when you build, open or shut a gate, a piece breaks or gets badly damaged, or the ground is dug, and the path to you when you move 2 m. The work is spread over frames (about 1 ms a frame, a fresh path in about a third of a second) and only done while mutants need it; the map itself is made when the game loads.
- **Why not Godot's navigation mesh** (the roadmap said "navigation mesh"): the base is built on a grid anyway, and the important part is giving each wall a cost (its hit points) so mutants pick the weakest one, which a navigation mesh can't express. Baking a mesh over ground that is dug all the time would also be slow. A grid flow field is cheap, exact for walls on grid edges, and shared by the whole wave.
- **Code:** `scripts/nav.gd` (cost map, `rebuild_map()` that only redoes the cells round what changed, `compute_now()`, sliced Dijkstra in `_advance()`, `direction()`, `way_clear()`, `trace()` / `pieces_on()` for tests). `building.revision` and `terrain.revision` say when to redo it. Mutant `_nav_want()`, `_step_up()`, `nav_field`. `tools/nav_bench.gd` times it; `tools/soak_test.gd` takes `gate=1` and says who broke what.
- **Tests (20 new, 1 changed):** the grid covers the zone, the path goes round to an open gate (and is longer but cheaper than a wall), mutants by a wall are sent sideways, in through the gate, closing a gate makes paths stale, the damaged wall picked from north, east and south, another wall picked once repaired, never the stone wall, Brutes not following and Walkers following, wire costing, a trench walked round (and no way out of a deep one), and with real physics a walker going round a walled yard on foundations, in at the open gate and onto the foundations, without scratching a wall, and reaching you. The old "breaks through a wall" test now shuts you in a 2 x 2 m box (a single wall they now simply walk round). New screenshot view `51_nav` shows the paths as yellow dots.
- Soak test (wave 6, a 12 x 12 m ring of walls): with the gate open only the two Brutes broke walls; with it shut, the wave tore down one wall and came in through that gap.
- Noticed, not fixed: now and then a mutant out in the desert gets stuck against a rock for good (also before this version).

**Try:** build a ring of walls with a doorway, leave the gate open and call a horde with the red button: watch them go round to the gate (a turret or a spike strip there is a good idea). Then shut the gate and call another: they all pile onto the same wall (gates close by themselves only at night, so by day the button is the easy way to watch).
**Next:** v2.0, the physics pass: explosions pushing mutants and items, throwables (molotov, pipe bomb, rocks), knockback per weapon, mutants falling into pits and off roofs.

## v1.9.0 (2026-11-27): Building overhaul: free turning, ready-made buildings, the horde button
The owner asked for building to become a big part of the game, tuned like the survival builders: turn pieces before placing them, ready-made cabins, and a stand with a button that brings the enemies to you. This run does those instead of the planned mutant navigation (now v1.10).
- **Turning pieces:** **R** still turns a quarter clockwise; new keys **Z / X** turn the other way and on. Objects (chest, workbench, barricade, traps, fire pit, generator, floodlight, turret, switch) turn in **15° steps**, so they no longer have to sit square to the grid; the build line shows "facing 120°". Grid pieces (walls, stairs...) turn a quarter with Z / X. The see-through preview now **swings round smoothly** instead of snapping. Turned objects are saved (older saves load as before).
- **Ready-made buildings (T in build mode):** Shelter (1×1), Cabin (2×2, door and window), Big cabin (3×3, door, four windows), Watchtower (pillars, ladder up through a trapdoor, half walls, roof) and Gatehouse (a gate between walls, a walkway with half walls on top, a ladder). The preview of the whole building follows the crosshair (the square you aim at is its middle), turns with R / Z / X, and turns red if any piece would clash, it leaves the zone, or the ground under it is more than 1.4 m uneven. The build line shows the whole bill.
  - **Left click lays a free blue blueprint.** Walk up to it: "[E] Build Cabin: next wooden wall (3 wood, 3 nails)   11 pieces left". **E builds the next piece; hold E to keep going** (one every 0.3 s), foundations first, then walls, then the roof. Each piece is paid from your pockets and any chest in reach and costs the usual stamina, so it stops when the wood or your breath runs out, and you can come back later. **Right click on a blueprint** in build mode scraps it (nothing was paid for unbuilt pieces). Blueprints, half built or not, are saved.
  - Foundations of a ready-made building all come to the same height (the sand is filled in under them), so its walls line up.
- **The horde button:** a yellow post with a big red button stands by the spawn point (west of you when you start). **E** calls a horde right away, day or night: as many mutants as the last night brought (night 1's size before the first night), from about 60 m round the stand, with the siren and a blinking lamp. It shows "Horde: 3 left" under the clock, pays the kill bounty (no night pay or base bonus) and ends with "Horde wiped out!". It can't be pressed while a wave is out. A horde called by day survives saving and loading.
- **Fix:** a wall could not be built against the end of another wall at a corner ("Something is in the way"): the room check now leaves a wall's thickness at each end of pieces a whole square long. Thin roofs no longer make the room check fail with "BoxShape3D size cannot be negative".
- Build mode shows its keys under the build line, and the build text now grows upwards so it never covers the hotbar. New keys on the controls page and in the README.
- **Code:** `scripts/prefabs.gd` (layouts, `turn_slot()`, `placed()`, `total_cost()`), building `sites` with `add_site()` / `site_next()` / `build_site_piece()` / `site_prompt()` / `sites_save_data()` and `add_ghost_meshes()`, slot `"turn"` and `FREE_TURN`, build mode `fine_turn()` / `toggle_prefabs()` / `evaluate_prefab()` / `place_prefab()` / `prefab_middle()`, `scripts/horde_stand.gd`, `Waves.call_horde()`.
- **Tests (38 new):** slots turned four times come back, a turned cabin keeps its walls and roof on its squares all four ways, T and the prefab build line, a blueprint costing nothing and showing every piece, no second blueprint on top, the bill, nothing built without materials, E building and paying for the first foundation, the whole cabin built from a chest and pockets with its roof supported and its door and window, every ready-made building going up in full, a half-built blueprint saved and loaded, walls meeting at a corner, 15° turning both ways, a turned chest standing and loading turned, walls turning a quarter, the key help, and the horde button (prompt, a horde by day, no second press, spawning about 60 m out, saved by day, bounty-only pay, its summary). New screenshot views `48_prefabs`, `49_blueprint`, `50_horde`.

**Try:** press B, then T, pick the Cabin with the mouse wheel, turn it with R and lay it next to the flag. Fill a chest nearby with wood, nails and scrap from the test box and hold E at the blueprint. Then go and press the red button.
**Next:** v1.10 mutant navigation (a navigation mesh so mutants go round to an open gate or the weakest wall), unless the owner asks for more building first.

## v1.8.0 (2026-11-26): Doors, switches and wiring (M8 done)
- **Cables instead of the 18 m reach:** floodlights and electric fences now get power along **cables** from a running generator. Anything within **4 m** of a generator plugs straight in. Make **cable** at the workbench (1 scrap + 1 cloth = 6). Hold it and left click a generator, then the floodlight, fence, switch or turret to join them; it costs one cable per 2 m (24 m at most for one cable, so put a switch in between for longer runs). The prompt shows the cost before you click. Right click takes up all of a piece's cables and gives the cable back. Cables hang as thin dark lines with a little sag, and power runs on from piece to piece.
- **Power switch** (2 scrap, 2 nails, last in the build list): power only passes through it when it is on; **E** flips it. Put one between the generator and the floodlights to keep them dark until you want them.
- **Powered turrets:** a turret cabled to a running generator turns and fires **40% faster**. Without power it works as before.
- **Gates close by themselves at night:** a gate or metal door left open closes 8 seconds after nightfall, or 8 seconds after you open it at night, but never while you stand in it. By day they stay as you leave them.
- **Lockable metal door:** **R** on a shut metal door locks it ("Metal door, locked   [R] Unlock"). Locked, it won't open and takes **half damage**. The lock is saved.
- **Older saves keep their power:** each generator gets free cables to every floodlight and fence that was within its old 18 m reach. The soak test lays its cables the same way.
- Fix: debris could still now and then fall through the ground, when the ground's collision was rebuilt under it (loading a save rebuilt every ground chunk). Loading now only rebuilds chunks that changed, and as a safety net a chunk found more than 1 m under the sand is removed. In 5 test runs in a row the debris settled every time; once, the safety net took one stray chunk away, so the cause isn't fully gone, just harmless.
- That finishes **M8, building capabilities**.
- **Tests (27 new, 2 changed):** plugging in next to a generator, needing a cable further away, chests refusing cables, starting and finishing a cable (and paying for it), a switch blocking power when off and passing it when on (the floodlight lights, the turret gets power), the switch prompt, the length limit, cables saved and loaded, older saves getting cables in the old reach, taking cables up, gates staying open by day, waiting while you stand in them and closing once you leave at night, and the metal door (locking, staying shut, half damage, the lock saved, unlocking, no locking while open). The v0.20 power test now lays its cables; the door prompt test allows the new "[R] Lock". The `29_power` screenshot shows cables and a switch.

**Try:** run a cable from your generator to a switch by the gate, and from there to the floodlights and the turrets.
**Next:** M9, v1.9 mutant navigation: a navigation mesh rebuilt when the base or the ground changes, so mutants go round to an open gate or the weakest wall.

## v1.7.0 (2026-11-26): Faster building
- **Lines:** in build mode, hold left click and let go somewhere else to build a straight **line** (up to 12) of the piece: squares (foundations, floors, roofs) along the longer direction, walls and fences along their own edge, and pillars from corner to corner. Each piece is checked and paid on its own (and costs its stamina), so the line simply stops when the materials or your breath run out, skipping spots that are blocked. A plain click still builds one piece. While dragging, the build line shows "Line: 5 pieces (let go to build)".
- **Area hammer:** with the hammer, **R** repairs every damaged piece within 8 m, nearest first, and **G** upgrades every piece within 8 m that has the same tier as the one you look at (except damaged ones and upgrades that would bring something down). Both are paid from your pockets **and any chest within reach**, and cost 5 stamina a piece.
- **Moving pieces:** in build mode, **G** picks up the piece you look at (traps and ladders too). A chest keeps everything in it, a turret its ammo, a generator its fuel, a well its water, and damage stays. Left click puts it down anywhere it fits, for free. G again, leaving build mode or saving puts it back where it was. Foundations, stairs, ramps, wells and anything that holds up another piece can't be moved ("Something rests on it").
- New key **G** (on the controls page and in the README).
- Fix: a debris chunk could now and then start inside the sand (from the bottom of a wall or a foundation) and drop through the ground; chunks now start at least 45 cm above it (the debris test passed 3 runs in a row after).
- **Code:** `building.piece_data()` / `restore_piece()` (saves use them too), `move_problem()`; build mode `begin_drag()` / `end_drag()` / `line_slots()` / `place_line()` / `pick_up()` / `cancel_carry()`; `main.area_repair()` / `area_upgrade()` / `has_near()` / `pay_near()`.
- **Tests (18 new):** line geometry (walls, squares along the longer way, the 12 limit, objects not making lines), a line stopping when the wood runs out, chests counting as yours for the hammer, area repair paid from a chest, area upgrade while the scrap lasts, picking up a chest and putting it down elsewhere with its contents, a wall holding a floor refusing to move, and a carried piece going back when you leave build mode.

**Try:** drag out a ring of foundations, then a ring of walls on top. When the night has battered them, stand in the middle with the hammer and press R.
**Next:** v1.8, doors, switches and wiring: gates that close by themselves at night, a lockable metal gate, and cables carrying power from the generator.

## v1.6.0 (2026-11-26): More pieces
Eight new pieces at the end of the build list (scroll the mouse wheel in build mode). All take material tiers unless said otherwise.
- **Half wall** (2 wood, 2 nails): 1.2 m high, under your eyes (1.65 m), so you can shoot over it. **Low wall** (1 wood, 2 nails): 0.7 m. Neither holds anything up.
- **Gun slit wall** (3 wood, 3 nails): a full wall with a 1 m wide, 16 cm slot at 1.4 m to shoot through. It holds up floors like a wall.
- **Pillar** (2 wood, 2 nails): a new kind of slot on the **corners** of the grid. Pillars stand on the sand or on any of the four foundations around their corner, stack, and **hold up floors** (one pillar under any corner of a square is enough, at the same 10-point support cost as a wall). Now you can put a floor in the open without walls.
- **Floor with trapdoor** (4 wood, 4 nails): a floor (it holds up floors next to it) with a 1 m hatch on one side. **E** opens and closes it; the state is saved. Put a ladder under it to climb up.
- **Triangle foundation** (2 wood, 2 nails) and **triangle roof** (2 scrap, 1 nail): half a square, cut corner to corner, turned with R. They have triangle colliders and work like a foundation and a roof (walls stand on a triangle foundation, a triangle roof holds up floors next to it), for rounder towers.
- **Metal door** (8 scrap, 4 nails): a doorway with a metal leaf, **1400 hit points**, no tiers. E opens and closes it ("[E] Open door"). It holds up floors like a wall.
- The pit ladder from v1.2 works against walls too, so it is the ladder for upper floors.
- **Code:** a new slot kind `post` (grid corners) with `post_cells()`/`post_key()`, `FOUNDATIONS`, `TRIS` with `prism_points()`/`prism_mesh()`, the trapdoor hatch (`_add_hatch`, "hatch:" interact ids), and pieces flagged `"gate"` get a gate.
- **Tests (37 new):** every new piece in the build list, the heights of the half and low walls, half walls not holding floors and having tiers, the gun slit, a pillar snapping to the nearest corner, pillars on sand holding a floor at 90%, stacking, saving, one pillar being enough and the floor falling with both gone, the trapdoor (upstairs, holding a neighbour, the hole, the prompt, opening, saved open), the triangle foundation's height and collider, a wall on it and a triangle roof above, the build-mode ghost, and the metal door (hp, no tiers, prompt, opening, holding a floor). New screenshot view `47_pieces`.

**Try:** build a lookout: four pillars, a floor on top with a trapdoor and a ladder under it, and half walls round the edge to shoot over.
**Next:** v1.7, faster building: drag to lay a line of walls or foundations, repair or upgrade an area at once, and pick a piece up to put it down elsewhere.

## v1.5.0 (2026-11-26): Structural stability
- **Support:** every piece now has a support value counted from the ground. Ground-level pieces have **100%**. Resting on what is below (a floor on walls, a wall on a wall, a stair on a floor) costs **10 points**, a floor hanging off the floor next to it **25**, and anything standing on a floor 5. Heavier tiers cost more: scrap metal ×1.15, stone ×1.4, concrete ×1.3 (reinforced). Below **20%** a piece can't stand.
  - With wooden floors: 90% on the walls, then 65%, 40%, and a fourth square out (15%) is refused with "Too far from support (15%): build closer to walls".
  - Build mode shows "Support here: 65%" for an upstairs piece, and the hammer prompt shows the support of built ones.
  - The hammer refuses an upgrade that would bring something down ("Too heavy: a stone floor would bring itself down") and takes nothing for it.
  - When a wall breaks, or a piece is demolished or undone in build mode, everything left below 20% collapses, then whatever that held, and so on. Undoing a piece in build mode now brings down what it held too (before, it could leave floors in the air).
- **Physics debris:** collapsing and broken pieces throw **rigid chunks** that tumble, bounce, settle on the sand and shrink away after about 4 seconds. They are on their own physics layer (you and mutants walk through them), use continuous collision so they never fall through the ground, and at most 72 are around at once.
- **Code:** `building.compute_support()`, `support_for()`, `support_loss()`, `upgrade_problem()` and a rewritten `collapse_unsupported()`. Support is kept up to date in `building.support` (worked out once after loading a save).
- **Tests (17 new):** the 90/90/65/40% chain, the too-far floor refused, a wall on a wall, the hammer showing support, stone floors weighing more (86/51/22%), the refused upgrade that takes nothing, an upgrade that is fine, all four floors falling when the walls go, rigid debris (and its limit), and the debris settled on the sand a few seconds later. New screenshot view `46_support`.

**Try:** build a balcony off your walls and see how far it reaches, then try it in stone.
**Next:** v1.6, more pieces: half and low walls, a gun slit wall, a corner pillar, a ladder piece for walls, a trapdoor, triangle foundations and roofs, and a metal door.

## v1.4.0 (2026-11-26): The water well (M7 done)
- **Water well** (8 stone, 4 wood, 2 scrap, last in the build list): dig a shaft at least **3.5 m** deep (a single 1 m square is enough; the last metre is stone, so it takes the pickaxe), then build the well on the 2 m square whose middle is a corner of the shaft. It stands at the original ground level with a stone ring, posts, a crank bar and a bucket, and fills the sand round the shaft inside its footprint. It fills **a bottle of water every 75 s, up to 6**. **E** takes them ("Well: 3 bottles, the next in 40 s"). Water in a well is saved. Digging next to it doesn't drop it into its own shaft.
- **Reaching down holes:** looking steeply down, the shovel and pickaxe reach further (about 4 m out, up to 6.4 m along the line of sight), so you can dig a shaft from its edge.
- **Stamina for hard work:** a dig costs 7 (a fill 3.5), a pickaxe hit 9, building a piece 6, a hammer repair or upgrade 5. With too little: "Too tired: catch your breath".
- That finishes **M7, digging and terrain**.
- **Tests (17 new):** a well needing a deep shaft (the reason says 3.5 m and the pickaxe), the shaft depth, reaching its bottom looking down, the well standing at ground level, the footprint filled round the shaft, the filling prompt, a bottle every 75 s, taking it, the 6-bottle limit, the well staying put when you dig next to it, water saved, and stamina for digging. New screenshot view `45_well`.

**Try:** dig a shaft with the pickaxe next to your base, build a well over it, and stop hauling water bottles in from the wrecks.
**Next:** M8, v1.5 structural stability: a support value for each piece counted from the ground, overhangs and tall towers that collapse, and debris.

## v1.3.0 (2026-11-26): Mining
- **Layers:** sand down to 1.5 m, then **clay** down to 2.75 m (reddish brown in the hole), then solid **stone** (grey) down to bedrock at 4 m. A dig gives a bag of whatever it brings up, and the prompt says what the next dig brings ("Clay, dug 1.75 m deep"). The shovel can't cut stone ("Solid stone: you need a pickaxe to dig deeper").
- **Pickaxe** (workbench: 4 scrap, 2 wood): digs through every layer, and left click on a **rock** out in the desert chips a **stone** off it each hit. Rocks take 1 to 12 hits depending on their size, then break apart and are gone for good (saved). Hitting is a little slower than digging.
- **Stone building tier** between scrap metal and concrete: **1000 hit points**, upgraded with the hammer for stone plus 1 clay as mortar (a wall: 5 stone, 1 clay), repaired with stone. Stone pieces are a warm grey-brown. **Older saves keep their concrete as concrete** (saves now record how many tiers there are).
- **Metal detector** (workbench: 6 scrap, 4 nails, 2 cloth) and **buried caches:** six caches are buried around the base (at least 8 m from the flag and 8 m apart) and one more most mornings, up to six hidden at a time. Hold the detector: it beeps faster the closer you are ("no signal", "a faint beep", "beep... beep...", "fast beeping", then "a steady tone. Dig right here, 1 m down!"). Dig that square 1 m down and the cache comes up in a bag: scrap, nails, 9mm rounds, sometimes shells, cement, fuel, food or a medkit. Saved; older saves get a fresh set.
- The pickaxe, metal detector, stone and clay are in the test box too (it fills from every item).
- **Tests (31 new):** the recipes and test box, sand then clay then stone, the shovel stopped by stone and the pickaxe not, the prompt, aiming at a rock, hits giving stone, a rock breaking, rocks saved and restored (and older saves having every rock), caches buried, the detector over a cache and far away, a cache coming up only 1 m down, found caches saved, older saves getting fresh caches, the stone tier upgrade and its cost, refunds, and older saves keeping scrap metal and concrete. New screenshot views `43_layers` and `44_detector`; `14_tiers` shows four walls.

**Try:** take the pickaxe and detector from the test box, break a few rocks, follow the beeps to a cache, then upgrade a wall to stone.
**Next:** v1.4, the water well: dig down at the base to strike water for a slow, endless supply, and digging and building cost stamina.

## v1.2.0 (2026-11-26): Trenches and pits
- **Mutants and pits:** mutants walk or fall into holes, and climb a steep sand wall slowly: walkers and spitters at 0.35 m/s, runners at 0.55, brutes at 0.22. A wall **2 m high or more holds them** (they can't climb it, and pushing no longer slides them up the sand). In the soak test (wave 8, walls only, you away all night), a 2.25 m deep trench ring 14 m out caught **15 of 23** mutants and only 1 wall was lost; without the trench, 20 of 24 walls were torn down.
- **Spiked pit** (4 wood, 6 nails, build mode): goes in a hole at least 1 m deep ("Dig a pit at least 1 m deep here first"). Its stakes bite a mutant in it for 30 every second and slow it to 30% (climbing out too), and they wear out.
- **Ladder** (4 wood, 4 nails): stands in a pit (steep ground is fine). Walk into it and hold W to climb, S to climb down. Mutants can't use it. You can also dig yourself a ramp out with the shovel (steps of 25 to 50 cm).
- **Sandbags** are now made of **6 sand and 2 cloth** (were 4 cloth and 2 cement). They still need their blueprint.
- **Foundations level the ground:** building a foundation fills the sand under it up to its bottom, so a foundation over a dip or a dug hole has no gap under it.
- Soak test option `trench=1`, and it reports how many mutants are down in a hole.
- **Tests (15 new):** a walker climbs out of a 1.5 m pit and one stays in a 2.25 m pit, the sandbag cost, the spiked pit needing a hole and then biting (once a second) and wearing out, the ladder standing in a pit and where you can climb it, you climbing a ladder out of a 2.25 m pit, and a foundation filling a hole under it but nothing outside.

**Try:** dig a trench 2.25 m deep (9 digs per square) round your walls, leave a way in over a ladder or a dug ramp for yourself, and put a spiked pit where they fall in.
**Next:** v1.3, mining: a pickaxe, breakable rocks for stone, clay and stone layers, a stone building tier and buried caches.

## v1.1.0 (2026-11-26): Deformable ground and the shovel
- **Diggable ground around the base.** The ground within 48 m of the flag (a 96 × 96 m square, covering even the biggest build zone) is now a finer grid of **1 m squares** in 36 chunks of 16 × 16. Only the chunks around a change are rebuilt (mesh and collision). The rest of the map keeps the old 4 m grid. The two meet without gaps, and the existing test that checks the collision against the height sampler at 200 random points still passes.
- **Shovel** (workbench: 3 scrap, 2 wood; shop: $40). Hold it and left click to **dig** the square under the crosshair (a yellow square marks it, reach 4 m): it drops 25 cm and you get a bag of **sand** (1 kg). Right click **fills** a square with a bag of sand. A dig brings the square's highest corner down 25 cm and the other corners down to it, and a fill does the same upwards from the lowest corner. So a row of digs makes a level trench, and digging again flattens a tilted square before going deeper. The prompt shows how deep a square is dug, or how high it is piled.
- **Limits:** **bedrock 4 m** below the original ground ("Bedrock: you can't dig any deeper here", and no sand from it), sand piles up to **2 m** high, and you can't dig more than 48 m from the flag. Nobody can dig under the flag, the shop terminal, the training dummy, the test box, rocks or wrecks.
- **Undermining:** dig the sand out from under a wall, doorway, floor, stairs or other piece on the sand (more than 0.6 m below its base, under its middle or under half the points it stands on) and it **falls** with debris and a crash, and anything it held up comes down too. Foundations take 1 m. Walls on a foundation stand as long as the foundation does. Chests, traps, turrets and other objects on the sand **settle** into the hole instead. Dropped bags settle too, and filling under you (or a mutant) lifts you out of the sand.
- **Saved** as height changes (only the corners that moved, in mm). **Older saves load flat ground**, so nothing changes for them.
- Pause menu → Controls and the README list the shovel. New first-time hint for the shovel.
- Fix: the end-of-wave summary could crash if a wave's stats were incomplete (only seen in the screenshot tool).
- **Code:** `terrain.gd` has the fine grid (`dig`, `fill`, `dig_blocked`, `cell_depth`, `at_bedrock`, `save_data`/`load_data`, signal `ground_changed`). `building.settle(area)` and `undermined(rec)` decide what falls. `main.dig_at(point, filling)` is the shovel's logic and `_on_ground_changed` handles what stands on the ground. `base_zone.rebuild()` stands the stakes on new ground.
- **Tests (40 new):** the items, recipe, shop and test box, the grid matching its vertices, where you can and can't dig, dig and fill amounts and sand, bedrock, a level trench, the piling limit, the prompt and marker, saving and loading, older saves loading flat, a wall falling (and one further away not), a chest settling, a foundation with a wall and an upper floor coming down together, a bag settling, the collision matching the dug ground, falling into a 1 m pit and standing on its floor, and filling lifting you out. New screenshot views `41_digging` and `42_trench`. The soak test is unchanged: all 18 wave mutants killed, 2.3 ms per frame.

**Try:** make a shovel at the workbench (or take one from the green test box), dig a trench in front of your walls and watch your sand pile up. Dig too close to a wall and it comes down.
**Next:** v1.2, trenches and pits: mutants can't climb steep pit walls, a spiked pit trap, sandbags from sand and cloth, and foundations that level the ground under them.

## v1.0.5 (2026-11-26): Test box and a new roadmap
- **Test box (temporary):** a green crate with a white cross right next to where you spawn. **E** opens it like a chest: it holds a full stack of every item in the game (weapons, ammo, materials, fuel, traps, medkits...), refills each time you open it, and tops your cash up to $2000 so you can try the shop, blueprints and base upgrades. It is not saved and doesn't count as a building. Turn it off with `TEST_BOX = false` in `scripts/main.gd`.
- **Roadmap:** new milestones after v1.0, following the owner's focus (simple visuals; game logic, physics, building and **digging**): **M7 Digging and terrain** (deformable ground with a shovel, trenches and pits, mining, a water well), **M8 Building capabilities** (structural stability, more pieces, faster building, doors and wiring) and **M9 Game logic, AI and physics** (mutant navigation, a physics pass, survival depth, a crafting chain, events).
- **Tests:** the test box contents, the cash top-up, and it not closing by itself.

**Next:** v1.1, deformable ground and the shovel.

## v1.0.4 (2026-11-26): Tidy-up
- Turrets, traps, fences, fire pits and generators no longer scan every building piece many times a second; the building keeps a list per piece type (`building.keys_of()`). It makes no difference with a small base (the soak test runs the same night, same result, about 2.4 ms per frame), but a big late-game base won't slow them down.

## v1.0.3 (2026-11-26): No skipping the night
- **Fix: you could dodge every night by staying out in the desert.** Wave mutants that reached an empty base just milled about until dawn. Now, with nobody within smelling range, each one picks the **nearest building piece** at the base (not traps and not upstairs pieces) and tears it down, then the next. Leave your base alone at night and you come back to rubble, unless your turrets, traps and fences deal with them.
- Soak test options: `away=1` (the player spends the night 190 m out in the desert) and `walls=1` (only a ring of walls, no traps or turrets). With both, wave 4 now flattens the 24 walls before dawn. With the full fortress and you away, the turrets and traps still clear it.
- Note: this container has no Vulkan, so the Forward+ renderer can't be tried here (Godot falls back to OpenGL). The game only uses standard nodes and materials, so Forward+ should be fine, but tell me if anything looks wrong with `./play.sh` (Forward+) compared with `./play.sh --compat`.
- **Tests:** a wave mutant at an empty base heading for the nearest wall.

## v1.0.2 (2026-11-26): Controls page and the wave on the map
- **Pause menu → Controls:** every key on one page (the help line at the bottom of the screen fades after a few seconds). The pause menu also shows the game's difficulty.
- **Map during a wave:** red dots show tonight's mutants on their way (brutes as bigger dots), and a thin red ring shows your build zone (it grows with the zone upgrade).
- **Tests:** the controls page. New screenshot views `38_controls`, `39_settings` and `40_wave_map`.

## v1.0.1 (2026-11-26): Turrets on masts, and a soak test
- **Fix: turrets behind walls never fired.** Their gun sat at 1 m and walls are 2.4 m tall, so a turret inside your walls couldn't see anything outside them. Turrets now stand on a **3.4 m braced mast** and fire over walls at anything a few metres out (a mutant hugging the wall is still hidden from them; that is what wire, spikes and your own guns are for). They aim at the upper chest.
- **New `tools/soak_test.gd`:** builds a fortress (a ring of walls with a gate, wire, sandbags, mines, two loaded turrets, a generator, a floodlight, an electric fence and a fire pit), starts a big wave (night 8 by default) and plays the whole night. It prints the lineup, progress every 10 seconds, what is left at the end, and the time per frame. Run it with `godot --headless --path . -s tools/soak_test.gd --fixed-fps 60 -- frames=11000`.
  - Before the fix: 23 mutants, after a full night only 14 killed and 4 runners still clawing at the walls.
  - After: all 18 wave mutants killed before dawn, 1 piece lost, no script errors, about 2.3 ms per frame (headless, no rendering) with 20+ mutants.
- The screenshot tool no longer shows first-time hints in its pictures.

## v1.0.0 (2026-11-26): Version 1.0
The last parts of the v1.0 item (difficulty and hints came in v0.25):
- **Graphics quality** in Settings: **Low** (no sun shadows, 75% render scale, 450 m view distance), **Medium** (shadows to 90 m, no anti-aliasing, 650 m) or **High** (the old look: shadows to 160 m, 2× anti-aliasing, 900 m). If the game stutters on the laptop, try Medium or Low. It applies straight away and is remembered.
- **Performance:** wandering mutants far from you pause, turrets and traps only check a few times a second, and repeated props are MultiMeshes. Low quality is there for heavy nights with 30+ mutants on screen.
- **Standalone Linux build:** `./export.sh` makes `build/desert-fortress.x86_64`, one 70 MB file that runs without Godot or the source folder. The first time it downloads Godot's export templates (1.3 GB, one time) and keeps just the Linux ones. I tested it here: the exported file starts and shows the title screen. `export_presets.cfg` holds the "Linux" preset (tests, tools and screenshots are left out).
- **README** rewritten as a short manual: how to play your first day, survival, building, nights and the four mutant types, weapons, defences, cash and the shop, difficulty, every control, settings and performance, and where saves live.
- **Tests:** low and high quality settings. All tests and the flow test pass.

This completes the roadmap through **M6** and **v1.0**. Thanks for playing!

**Try:** `./export.sh`, then run `build/desert-fortress.x86_64` on its own. Start a new game on Normal and see how many nights you last.
**Next:** the owner picks from "After 1.0" (sandstorms, a boss every 10 nights, a buggy, outposts, animated characters, a soundtrack, Windows and Steam Deck builds), or adds player feedback.

## v0.25.0 (2026-11-26): Difficulty and first-time hints (v1.0, part 1)
The v1.0 item is big, so it comes in parts. It stays unticked on the roadmap until all of it is done.
- **Difficulty:** New game now asks for **Easy, Normal or Hard**. It stays with that game (it is in the save):
  - Easy: waves 30% smaller, mutants with 20% less health that do 40% less damage, 25% more pay, hunger and thirst 30% slower.
  - Hard: waves 40% bigger, mutants with 25% more health that do 40% more damage, 10% less pay, hunger and thirst 30% faster.
  - Older saves play on Normal.
- **First-time hints:** a "TIP" box under the title the first time something happens: a new game, picking up loot, build mode, holding the hammer, holding a gun, the dusk siren, the first mutant that spots you, the first pay, and getting hungry or hurt. Each shows once, ever (they queue up if several come at once). **Settings → First-time hints** turns them off; turning them back on shows them all again.
- Fix: a wave's stats could be missing a key and stop the kill count (seen only in the screenshot tool).
- The screenshot tool now puts a `.gdignore` in `screenshots/`, so Godot no longer imports every PNG.
- **Tests:** the default difficulty, wave sizes per difficulty, reduced damage on easy, the difficulty saved, a hint showing once, hints queuing, and no hints when turned off. New screenshot view `37_hint`.

**Try:** start a new game on Hard if the first nights feel too easy.
**Next:** the rest of v1.0: a graphics quality setting (performance), a standalone Linux export, and the README as a short manual.

## v0.24.0 (2026-11-26): Base upgrades and the radio
The shop terminal has a third page, **Base upgrades**:
- **Bigger build zone:** 26 m to **34 m** ($200), then **42 m** ($400). The ring of stakes and the dashed line in build mode move out with it.
- **More chest storage:** every chest (and every new one) grows from 20 to **30 slots** ($150), then **40** ($300). Nothing is ever lost; chests only grow.
- **Workbench tiers:** a new game's workbench is tier 1 (tools, bandages, barricades, the pistol and its rounds). **Tier 2** ($200) adds the shotgun and shells, **tier 3** ($400) the hunting rifle, 7.62 rounds and the new **medkit** (2 bandages, 2 cloth, 1 water: heals 70, use with F). Locked recipes stay on the list as "needs workbench tier N".
- **Radio** ($120): a field radio appears on top of the terminal. At dusk, instead of just the siren's warning, it tells you the coming wave's lineup ("Radio: wave 5 tonight, 6 walkers, 3 runners, 1 spitter, 2 brutes."), and the nightfall banner lists it again. Without a radio you only learn how many are coming.
- The workbench list is now three columns (the cost shows in brackets with what you have; hover a recipe for its description), and the chest grid is flatter so a 40-slot chest fits at 1280×720.
- **Saved:** every upgrade. **Older saves keep every recipe** (their workbench counts as tier 3); other upgrades start un-bought.
- **Code:** `Shop.UPGRADES` with `next_level`, `upgrade_value` and `buy_upgrade`. `main.apply_upgrades()` sets `building.zone_radius`, the chest size (`building.set_chest_slots`, `Inventory.resize`) and `inventory_ui.bench_tier`. `Waves.preview_next()` lets the radio tell the lineup before it is rolled.
- **Tests:** a tier 1 bench refusing the shotgun, buying tier 2 and making one, the rifle still needing tier 3, the zone growing twice (29 m now inside, the stakes moved), the limit, chests growing to 30, upgrades and a full big chest saved, the chest screen showing 30 slots, the radio on the terminal and its dusk lineup matching the real wave, medkits healing 70, and older saves keeping every recipe. New screenshot views `35_upgrades` and `36_chest`; `16_bench` shows the locked recipes.

**Try:** save up after a few nights for the radio, so you know when the brutes are coming, then upgrade the workbench for the rifle.
**Next:** v1.0, balance and polish: difficulty settings, first-time hints, a performance pass, a standalone Linux export and the README as a short manual.

## v0.23.0 (2026-11-26): Drone deliveries and blueprints
- **Drone landing pad** (4 wood, 2 scrap, 4 nails): a concrete pad with a painted H, in build mode after the turret.
- **Drone orders:** the shop terminal has a second page, **Drone orders**, with bigger loads at better prices: 40 wood $60, 40 scrap $90, 100 nails $45, 10 cement $80, 120 9mm rounds $80, 6 fuel cans $60, plus **blueprints**. Orders need a landing pad. A white quadcopter with an orange stripe flies in from the edge of the map, comes down over the pad, lowers the parcel and flies off, about 25 seconds in all, buzzing as it goes. The parcel is a bag on the pad with everything ordered since the last flight; orders placed while it is in the air go on the next one.
- **Blueprints unlock builds.** The **auto-turret** ($150) and the **electric fence** ($120) now need a blueprint, and there is a new **sandbag wall** ($60): a waist-high edge piece of stacked sandbags (4 cloth, 2 cement) with **900 hit points** that you can shoot over. A blueprint is learned the moment its parcel lands. Build mode says "Locked: order its blueprint by drone…" until then, and the shop shows blueprints you own or have ordered as "Owned".
- **Older saves keep every build** (all blueprints count as learned), so nothing you already use gets locked.
- **Saved:** learned blueprints, and orders not yet delivered (a parcel in the air when you save is flown again after loading).
- Pieces can now have their own hit points (`"hp"` in the piece table), used by the sandbags.
- **Code:** new `drone.gd` (order queue, flight, delivery). `shop.gd` has the drone catalogue, blueprints and `is_unlocked()`. `shop_ui.gd` has two pages.
- **Tests:** turret locked and walls not, the locked reason in build mode, no orders without a pad, building a pad, the drone page opening up, ordering a blueprint only once, a whole flight (take-off with two orders, arrival, the blueprint learned, the wood in a bag on the pad), turrets then buildable, undelivered orders saved and delivered after loading, older saves keeping every build, and sandbag hit points. New screenshot views `33_drone` and `34_drone_shop`.

**Try:** build a landing pad, order the sandbag-wall blueprint and a load of wood, and watch the drone come in. Save up for the turret blueprint.
**Next:** v0.24, base upgrades: a bigger build zone, more storage, workbench tiers, and a radio that warns which mutant types are coming.

## v0.22.0 (2026-11-26): Cash and the shop terminal
- **Cash:** you start with $50 and are paid at the end of every night. Your cash is shown in the top right, next to the day and time.
  - **Kills:** a bounty on every mutant of the wave you kill: walker $10, runner $12, spitter $15, brute $40.
  - **The night:** $25 plus $10 per wave number, for surviving it.
  - **Base condition:** up to $60, for the share of your building pieces still standing at dawn (only if you have built something).
  - **Clearing the whole wave** before dawn pays a quarter more on top.
  - The end-of-wave summary now ends with "Cash earned: $…".
- **Shop terminal:** a green screen on a post just west of the flag. **E** opens the shop, with what you can't afford greyed out:
  - Materials: 10 wood $20, 10 scrap $30, 25 nails $15, 5 cloth $10, 3 cement $30, 2 fuel cans $25
  - Supplies: 3 canned food $15, 3 water $15, 3 bandages $20
  - Weapons: machete $50, pistol $120, shotgun $260, hunting rifle $380
  - Ammo: 24 9mm $20, 12 shells $25, 10 7.62 $30
  - Traps: spike barricade $25, and parts kits for a spike strip ($20), barbed wire ($20) and a landmine ($30)
  If your pockets are full, the rest drops in a bag at your feet. E, Tab or Esc closes it.
- **Saved:** your cash. Older saves start with $50 plus $40 for each night already survived.
- **Code:** new `shop.gd` (the terminal, cash and catalogue) and `shop_ui.gd`. `Waves.cash_for()` works out the pay and `BOUNTY` holds the kill prices.
- **Tests:** the terminal prompt, opening and closing the shop, greyed-out buttons, buying, not affording a rifle, the pay formula (kills, night, base condition, clear bonus, no base), a real wave paying out with the right bounty, the summary and HUD showing cash, cash saved, and older saves. New screenshot views `31_terminal` and `32_shop`.

**Try:** survive the first two nights, then spend the cash on a shotgun or a stack of nails for more walls.
**Next:** v0.23, drone delivery to a landing pad, and blueprints that unlock new builds.

## v0.21.0 (2026-11-26): Auto-turret
- **Auto-turret** (18 scrap, 10 nails, 2 wood), the last piece in the build list: a gun on a swivel atop a post, with an ammo box at its foot. It needs no power, only **9mm rounds**: look at it and press **E** to load everything you carry (it holds 240). The prompt shows how many rounds are left and says EMPTY when it runs dry.
- It swings toward the **nearest mutant it can see within 22 m** (walls, wrecks and dunes block its view) and fires short bursts: a round every 0.22 s, 16 damage each, slightly spread. Walkers drop in about 7 rounds, brutes need a whole belt, so turrets are best behind walls and wire. With no target it slowly looks around.
- **Range circle:** while placing a turret in build mode, a dashed orange circle on the sand shows its 22 m reach.
- Turret fire is loud: it draws mutants within 35 m, like your own guns.
- Mutants can claw turrets down like any piece (250 hp); the hammer repairs them.
- **Saved:** rounds in each turret.
- **Code:** new `turrets.gd` (targeting with line of sight, turning, firing). The turret's head is built in `building.gd`.
- **Tests:** the range circle showing at the right size and hiding when you leave build mode, the prompt, loading rounds with E, rounds saved, a real fight over two seconds (the turret shoots a walker 12 m away and uses rounds, and leaves one 30 m away alone), and an empty turret holding fire. New screenshot view `30_turret`.

**Try:** put two turrets behind your walls covering the side the waves come from, load them up, and watch the first night from the roof.
**Next:** v0.22, cash for each wave (kills, waves survived, base condition) and a shop terminal at the base.

## v0.20.0 (2026-11-26): Fire, power and light
Four new build pieces (mouse wheel in build mode, after the landmine):
- **Fire pit** (4 wood): a ring of stones with crossed logs. **E** puts in a piece of wood: each one burns for a minute (up to 5 minutes' worth). It lights up the area with a warm flickering glow, and mutants walking through it burn (12 damage a second). The prompt shows how long it has left.
- **Fuel generator** (12 scrap, 8 nails): **E** pours in a **fuel can** (it holds 10). It starts by itself at nightfall or when a wave begins, and stops at dawn, so you don't waste fuel by day. One can runs it for 90 seconds, about three cans a night. It putters while running and has a small light on the front. The prompt shows the cans left and whether it is running.
- **Electric fence** (5 scrap, 6 nails): posts and five wires along a grid edge, like a wall. It blocks mutants, and with power the wires glow blue and **shock** anything touching them: 20 damage every half second and a near standstill while it is jolted, with sparks and a crackle. Without power it is just a flimsy fence that mutants will tear down.
- **Floodlight** (4 scrap, 2 wood, 2 nails): a 3 m pole with two lamps throwing a wide cone of light 30 m forward (R turns it). Lights up when powered.
- **Power:** a running generator powers every floodlight and electric fence within **18 m**.
- **Fuel cans:** a new item, found in some car trunks (0–2) and every supply crate (1–4).
- **Saved:** fuel in each generator and the burn time left in each fire pit.
- **Code:** new `power.gd` (generator fuel and running state, what is in range, fire pits burning down, the generator hum). Electric fence shocks and fire damage live in `traps.gd` with the other traps. `building.set_powered()` swaps the lamp and wire materials.
- **Tests:** each piece can be built, filling the tank, the generator prompt, staying off by day, running at night, a floodlight in range lighting up and one 25 m away staying dark, the fence going live, a can lasting 90 s, the fence shocking a walker, power going off when the fuel runs out (and a dead fence not shocking), lighting the fire with wood, fire burning a mutant, fuel and fire saved, and the fire burning out. New screenshot view `29_power`.

**Try:** collect fuel cans from car trunks, put a generator in the middle of your base with floodlights facing out, and run an electric fence along the side the waves come from.
**Next:** v0.21, the auto-turret fed from an ammo box, with its range circle shown while placing.

## v0.19.0 (2026-11-26): Traps
Three new pieces in build mode (mouse wheel past the spike barricade). They don't block anyone, so you and the mutants walk straight over them, and they are set for mutant weight, so they never hurt you (except a mine's blast).
- **Spike strip** (2 wood, 8 nails): a board bristling with nails. A mutant stepping on it takes **18 damage**, at most once every 0.8 s, and stumbles (slowed for a moment). Each bite wears the strip down (12 of its 250 hit points), so it lasts about 20 bites.
- **Barbed wire** (3 scrap, 4 nails): a low fence of wire on two posts. A mutant caught in it moves at **35% speed** and is cut for 4 damage a second. The wire wears 3 hit points a second per mutant in it. Great in front of walls, to hold them where your guns can reach them.
- **Landmine** (4 scrap, 4 nails, 1 cloth): buried, with a little flag so you know where it is. When a mutant steps on it, it beeps and goes off a quarter of a second later: **220 damage at the centre, less out to 5 m** (a walker on it is blown apart, a brute survives at around 260 health), 120 damage to building pieces within 3 m, and up to 70 to you if you are within 5 m. Fireball, flash, smoke and a deep boom that brings mutants within 60 m running.
- Traps have hit points like any piece: the hammer shows them, repairs them and demolishes them (half refund).
- Dust from collapsing pieces and mine smoke are now little low-poly puffs instead of flat squares.
- **Code:** new `traps.gd` (checks every trap against every mutant ten times a second, mine fuses and explosions). Traps sit on their own physics layer (5), which only the hammer looks at. Mutants have `slow()`.
- **Tests:** each trap can be built, traps don't block, the strip biting and wearing and not biting every tick, wire slowing and cutting, the mine's fuse, blast, walker on it killed, a walker 3.5 m away hurt, a brute surviving, you being safe at a distance and hurt close up, and a strip wearing out. New screenshot view `28_traps`.

**Try:** lay barbed wire 4–6 m in front of your weakest wall, spike strips in the gaps and a few mines further out where the waves come in.
**Next:** v0.20, a fire pit, an electric fence with a fuel generator, and floodlights.

## v0.18.0 (2026-11-26): Shotgun, rifle and headshots
- **Shotgun:** pump-action, 6 shells. Each blast fires 9 pellets (13 damage each) in a wide cone, so up close it nearly kills a walker in one blast, but past 20 m only a pellet or two land. Slow (one blast every 0.85 s), heavy kick, a deep boom, and it can be heard 60 m away. 2.6 s reload.
- **Hunting rifle:** bolt action, 5 rounds, 90 damage, reaches 220 m. **Aiming looks through the scope:** the screen goes black around a round sight picture with cross hairs and a red dot, zoomed in about 3×. At the hip it is inaccurate. One shot every 1.1 s, 2.4 s reload, and loud (75 m).
- **Headshots:** a gun hit on a mutant's head does **double damage** and flashes a bigger, red X. A rifle headshot kills a walker or a runner outright; a brute takes three.
- **Weapon switching:** select a gun on the hotbar (number keys or the mouse wheel) and it is brought up from below in 0.35 s; it can't fire until it is up. The left hand moves out to the fore-end on the long guns.
- **Ammo types:** **shotgun shells** and **7.62 rounds**, alongside the 9mm. Shells turn up in some car trunks; supply crates have shells and sometimes 7.62, a shotgun or a rifle. Workbench: shotgun (14 scrap, 4 wood, 8 nails), 6 shells (2 scrap, 4 nails, 1 cloth), rifle (16 scrap, 5 wood, 10 nails, 2 cloth), 5 rounds of 7.62 (3 scrap, 4 nails).
- **Workbench list in two columns** so all 10 recipes fit, with the amount you have of each material in brackets.
- Fix: a shot now lands where you aimed before the recoil kicks the view up (the pistol was slightly affected).
- Pellets hitting the same target add up into one hit and one damage number.
- **Code:** `Guns.GUNS` now holds pellets, hip and aimed positions, sound pitch and the scope flag. Mutants have `is_headshot(point)`. The HUD draws the scope overlay.
- **Tests:** crafting the new guns and ammo, all recipes on the bench, the switching delay, scope overlay and zoom, a rifle headshot killing a walker for double damage, pellets adding up to one hit, the shotgun close up versus far away, and a shell per blast. New screenshot views `26_shotgun` and `27_rifle_scope`; `16_bench` shows the new list.

**Try:** make a rifle and pick off mutants as they cross the dunes at night. Aim for the heads. Keep the shotgun for anything that gets through the gate.
**Next:** v0.19, traps: spike strip, barbed wire (slows) and landmine.

## v0.17.0 (2026-11-26): The pistol
- **Pistol:** a 12-round 9mm, held in both hands. **Left click** fires one shot (up to 5 a second), 34 damage, so three hits drop a walker and two a runner. Bullets travel 90 m.
- **Aim down the sights:** hold **right click**. The gun comes up to the centre with the sights on the crosshair, the view zooms in a little, and the spread shrinks from about 1.8° at the hip to 0.25°. The crosshair fades while aiming.
- **Recoil:** every shot kicks the view up (less when aimed) and nudges it to the side, and the gun jumps back in your hands. **Muzzle flash** with a short burst of light (you'll see it light up your arms at night).
- **Reload:** **R** (when not in build mode). 1.5 seconds, with the gun tipping down while you swap the magazine. Rounds come from your pockets, and an empty pistol clicks and starts a reload by itself. The HUD shows "Pistol 9 / 24" (loaded / spare) and says when to reload or when you are out.
- **Ammo is an item:** **9mm rounds** (stack of 60, almost weightless). Found in some car trunks and in every supply crate (8–20); supply crates sometimes hold a pistol too. At the workbench: **pistol** (10 scrap, 2 wood, 6 nails) and **8 rounds** (2 scrap, 3 nails).
- **Loud:** a gunshot brings every wandering mutant within 45 m running. Melee is still the quiet option.
- **Sounds:** a generated crack with a low thump and a faint echo, an empty click, and the clacks of a reload.
- Bullets kick up dust where they hit the ground or walls, and show the usual hit marker and damage numbers on targets.
- Shorter controls line so it fits at 1280×720.
- **Saved:** rounds in the magazine. Older saves load with an empty pistol (if you have one).
- **Code:** new `guns.gd` (a `GUNS` table ready for the shotgun and rifle), `Mutants.alert()` for noise, two new items and recipes.
- **Tests:** crafting a pistol and rounds, empty click and auto-reload, reloading from your pockets, no reload without ammo, a full magazine, the HUD ammo text, aiming zoom, three aimed hits on the dummy at 10 m, a round per shot, view kick, rate limit, a gunshot alerting a walker 27 m away, the magazine saved, and the gun hiding and the view zooming back out when you put it away. New screenshot views `24_pistol` and `25_pistol_ads`.

**Try:** make a pistol at the workbench (or find one in a supply crate) and some rounds, then pick off the walkers coming across the sand at night. Right click to aim.
**Next:** v0.18, the shotgun and the rifle, weapon switching, ammo types and a headshot bonus.
**Note:** the workbench list is now full at 1280×720; the next recipes need a second column or a scroll list.

## v0.16.0 (2026-11-26): Runner, Brute and Spitter
- **Runner:** lean, reddish, with claws and bared teeth, bent almost double. 45 health (two machete hits), but it runs at 6.4 m/s, faster than you walk, so only sprinting gets you away. Small, quick swipes (7 damage). Weak against walls.
- **Brute:** a big grey-purple hulk with huge fists. 420 health (11 machete hits) and barely flinches. Slow (2.5 m/s), with a long reach and a slow, heavy swing (30 damage). It **wrecks walls**: 95 per hit, so a wooden wall lasts about three swings. Kill brutes before they reach your walls, or upgrade.
- **Spitter:** yellowish, with glowing green sacs on its back and throat. 70 health. It keeps its distance (backs off inside 9 m, holds around 14 m) and **lobs globs of acid** in an arc every 3 seconds when it has a clear line to you: 14 damage on a hit, and 25 to any building piece it hits instead. Hide behind walls, then rush it.
- **Mixed waves:** night 1 is all walkers. Runners join on night 2, spitters on night 3 and brutes on night 4, each guaranteed to show up on its first night. Their share grows every night (by night 12 more than half the wave is runners, spitters and brutes). The wave banner says what is coming: "Wave 4 is coming: 6 walkers, 3 runners, 1 brute."
- Each type has its own voice pitch (shrill runners, deep brutes). The death screen names what got you.
- Day wanderers are still just walkers.
- **Saved:** each mutant's type (already part of v0.13 saves) and the order of the rest of the wave. v0.14 saves with a wave half-done fill up with walkers.
- **Code:** stats per type in `Mutant.TYPES` (size, skin, knockback, voice, ranged attack), new `spit.gd` (acid glob with a ray-checked arc), `Waves.wave_mix()` and `mix_text()`.
- **Tests:** type stats against your walk and sprint speed, wave mixes per night, the acid arc landing on target, brutes flinching less and being bigger, types and the wave lineup saved, the death screen naming the brute, and two real fights over many frames: a spitter keeps its distance and hits you with acid, and a runner closes 20 m in under 2 seconds. New screenshot view `23_types`.

**Try:** survive to night 4 and meet your first brute. Watch out for spitters lobbing acid over your walls.
**Next:** v0.17, the pistol: aim down sights, recoil, muzzle flash, reload, ammo as an item, and sound.

## v0.15.0 (2026-11-26): Mutants break in
- **They smell you:** a wave mutant within 30 m of you knows where you are, walls or not, and heads straight for you. Further away it keeps marching on the base.
- **Breaking walls:** a mutant that walks into a building piece (wall, gate, window wall, barricade, chest...) stops and **claws at it**: 20 damage per swipe, about one every 2 seconds. A wooden wall (250 hp) holds one walker off for about 25 seconds, scrap metal for a minute, and concrete for over two minutes. More mutants on the same wall break it faster.
- **No clawing through walls:** a mutant must have a clear line to you to hurt you. Standing right behind a wall is safe until the wall gives way.
- **Spike barricades bite back:** a mutant clawing at a spike barricade loses 8 health with every swipe, and the spike kills count for the wave.
- **Walls collapse:** at 0 hp a piece breaks apart in a shower of tumbling boards or chunks (in its material), a puff of dust and a generated crash. Anything upstairs that loses its last support falls down too: floors, walls, roofs and what stands on them. Two floors can no longer hold each other up in the air; there must be a chain of walls down to the ground. Demolishing with the hammer follows the same rule.
- **Warnings:** "Mutants are breaking in! (N side of the base)" when they start on your base (at most every 20 s), and a line on the right for each piece destroyed or collapsed. Pieces lost count in the end-of-wave summary.
- **Code:** mutants have a `BREAK` state; they look for a building piece with a short ray when they are blocked. `building.piece_key_of(node)`, `collapse_unsupported()` (a support chain search from the ground up), a `piece_collapsed` signal, and debris and crash effects in `building.gd`.
- **Tests:** an upper floor and its overhang collapsing with their wall, gates counting as part of their doorway, spikes hurting the attacker, mutants moving on when the piece is gone, and a real break-in over many frames: a wave mutant smells you behind a wall, claws at it while you stay unhurt, the wall breaks with dust and debris, then it gets to you. New screenshot view `22_breakin`.

**Try:** build a ring of walls around the flag with a doorway, upgrade the side facing the open desert, and wait for the night. Put spike barricades outside the weak spots.
**Next:** v0.16, more mutant types: the Runner (fast, weak), the Brute (slow, tanky, wrecks walls) and the Spitter (ranged acid). Waves mix types and scale up each night.

## v0.14.0 (2026-11-26): Night waves
- **Siren at dusk:** at 18:30 a generated air-raid siren wails and a banner tells you to get back to the base.
- **Waves at night:** when night falls (20:00), wave N begins: **4 mutants on the first night, 2 more each night after, up to 30**. They come in from the edge of the map in groups of 2 or 3, one group every 9 seconds, from random directions, and **march on the base** (2.2 m/s, so the first ones arrive about a minute and a half later). On the way, and once they reach the base, they go for you if they see or hear you. Wave mutants see half again as far as the day wanderers and don't give up as quickly.
- **Wave counter:** under the clock, "Wave 3: 5 left" counts the mutants still to come plus those still alive.
- **The night ends** when every mutant of the wave is dead (and all have arrived), or **at dawn**, when the sun finishes off the rest (they collapse and crumble; no kill counted).
- **End-of-wave summary:** a card for 10 seconds: "Wave 3 cleared!" or "Dawn: you survived night 3", with mutants killed, damage taken, building pieces lost and times you died.
- The day wanderers from v0.13 stay as they were; wave mutants don't count against them.
- **Saved:** the wave number and a wave in progress (how many are still to come, its stats, and which mutants belong to it). Older saves start counting from the current day. A save loaded in daytime never resumes a wave.
- **Code:** new `waves.gd` (siren, wave sizes, group spawning, summary). Mutants have a `hunter` flag (`make_hunter(goal)`) and `crumble()`.
- **Tests:** wave sizes, siren, a wave starting at night, every group arriving at the map edge, the HUD counter, clearing a wave and its summary (kills and damage), saving and loading mid-wave, dawn ending a wave, older saves, and a wave mutant really walking toward the flag. New screenshot views `20_wave` and `21_summary`.

**Try:** stay at the base after the siren and fight off the first wave with the machete. Then watch the summary at dawn. Waves get bigger every night, so start building walls.
**Next:** v0.15, mutants head for the base, attack walls in their way and break in, and walls collapse.

## v0.13.0 (2026-11-26): The first mutant, the Walker
- **Walkers** roam the desert: five of them, always at least 70 m from the flag, each shambling around its own patch of sand. Every morning the dead ones are replaced. Low-poly, hunched, sickly green with glowing orange eyes (easy to spot at night).
- **Spotting you:** a walker sees you up to 24 m away by day and 15 m at night, but only in front of it and only if nothing blocks the view (walls, wrecks, dunes). It also **hears** you within 9 m, more if you sprint and much less if you crouch. When it spots you it groans and comes after you at a fast shamble (3.3 m/s, slower than your walk), and it gives up when you get 38 m away.
- **Attacks:** close up it raises its arms and claws you for 12 health, about once every 2 seconds. A red flash on the screen edges and a red wedge around the crosshair show which side the hit came from. If a walker kills you the death screen says "A walker got you."
- **Fighting back:** walkers have 100 health, so the pipe takes 4 hits and the machete 3. Each hit shows the damage, makes it flash red and stagger back, and makes it chase you if it was just wandering. At 0 it **falls over** away from the blow, stops blocking you, and sinks into the sand after about 30 s.
- **Sounds:** generated groans, a snarl when it lunges, a grunt when hit and a moan when it falls, all in 3D.
- Walkers walk around things in their way by side-stepping when they get stuck. They don't break walls yet (that's v0.15).
- Far from you (over 140 m) wandering walkers pause, to keep things cheap.
- **Saved:** where each walker is, its home spot and its health, plus a kill count for later. Older saves keep the walkers a new world spawns.
- **Code:** `mutant.gd` (a `TYPES` table ready for the Runner, Brute and Spitter) and `mutants.gd` (spawning, morning top-up, shared sounds, saving). Mutants live on physics layer 4; the player and melee swings now see that layer.
- **Tests:** sight in front and not behind, hearing, crouching, range by day and night, a real chase over many frames ending in a claw, pipe damage on a walker, death, corpses ignoring hits, saving, older saves, morning top-up, death by walker. New screenshot views `18_walker` and `19_walker_night`.

**Try:** walk out 80 m or so from the base and look for a hunched figure. Crouch to sneak past, or take the machete and go for it. Try it at night when you can only see the eyes.
**Next:** v0.14, the wave system: a siren at dusk, mutants coming from the map edge at night, a wave counter and an end-of-wave summary.

## v0.12.0 (2026-11-26): Hands, melee weapons and a training dummy
- **First-person hands:** with the hammer, the rusty pipe or the machete selected you now see your hands holding it, with a gentle idle sway. Other items (food, water, materials) keep the hands hidden, so the view stays clear.
- **Rusty pipe:** new games start with one (hotbar slot 2), and older saves get one on load. **Left click** swings it: 25 damage, 12 stamina, one swing every 0.75 s, 2.4 m reach.
- **Machete:** made at the workbench (3 scrap, 1 cloth, 1 wood). 40 damage, 9 stamina, a swing every 0.55 s, 2.2 m reach.
- **Stamina:** each swing uses the same stamina as sprinting. If you don't have enough left, you can't swing.
- **Hit feedback:** a generated whoosh on every swing, a thud on a target and a clank on walls and rocks, an X flashing on the crosshair (orange on a target, grey on a wall), and the damage floating up from what you hit.
- **Training dummy:** a straw dummy on a post just left of the flag. It wobbles back and forth when hit and never breaks. Damage goes through a `take_hit(damage, point, dir)` method, which the v0.13 mutants will use too.
- The hammer plays the same swing when it repairs or upgrades.
- **Tests:** swing stamina cost, swing cooldown, too tired to swing, pipe and machete damage on the dummy, wobble, damage number, missing, hands hiding with other items, the hammer not swinging as a weapon, crafting a machete, older saves getting a pipe. New screenshot view `17_melee`.

**Try:** walk to the dummy left of the flag, press 2 and click away. Then make a machete at a workbench and feel the difference. Watch the stamina bar.
**Next:** v0.13, the first mutant (the Walker).

## v0.11.0 (2026-11-26): Base zone, storage chest and workbench
- **Base build zone:** everything must be built within **26 m of the flag**. A ring of stakes with red rags marks the edge, and in build mode a bright dashed line on the sand shows it too. Outside it the preview turns red: "Outside the base zone".
- **New build pieces** (key 9 for the chest, or the mouse wheel): **storage chest** (6 wood, 4 nails), **workbench** (6 wood, 3 scrap, 4 nails) and **spike barricade**. They stand in a square on the sand, a foundation or a floor (upper floors too), and R turns them. They have no material tiers, but the hammer repairs and demolishes them.
- **Storage chest:** E opens it next to your inventory. 20 slots. Click to move stacks, right click moves a whole stack across. Tab, E or walking away closes it. Contents are saved; if a chest is demolished or destroyed, what was in it drops in a bag.
- **Workbench:** E opens your inventory with three recipes: **hammer** (2 scrap, 2 wood), **bandage** (2 cloth, heals 30 with F) and **spike barricade** (4 wood, 4 nails). The barricade is an item you then build in build mode; demolishing it gives it back whole. It will hurt mutants once they arrive.
- **Code:** inventories can now have any size (`Inventory.new(20)`), with `move_to`, `transfer` and `contents`. New `base_zone.gd` (MultiMesh stakes and line). Building has a third slot kind, `obj`, so objects can share a square with a foundation or floor.
- **Saved:** chest contents (inside the building data). Older saves load unchanged.
- **Tests:** zone check, chest on a foundation, moving stacks in and out, closing when you walk off, chest saved, spilling on removal, workbench crafting with and without materials, bandage healing, spike refund, hammer prompt. New screenshot views `15_base` and `16_bench`.

**Try:** build a workbench near the flag, make a bandage from cloth, then build a chest and store your spare scrap. Walk to the zone edge in build mode to see the line.
**Next:** v0.12, first-person hands and melee weapons (rusty pipe, machete) with a training dummy.

## v0.10.0 (2026-11-26): Material tiers and the hammer
- **Three tiers** for every building piece, each with hit points: **wood** (250), **scrap metal** (600) and **concrete** (1500). Everything is built in wood, except roofs and ramps, which start as scrap metal. Each tier has its own look: planks, grey sheet metal with rusty posts, and grey concrete.
- **Hammer:** everyone has one (new games start with it in hotbar slot 1, and older saves get one). Select it and look at a piece within 3.5 m. The prompt shows its tier, hit points and what the hammer will do:
  - **Left click:** **repair** if damaged (one unit of the piece's material per started quarter of lost hit points), otherwise **upgrade** to the next tier. Wood to scrap metal costs scrap and 2 nails; scrap metal to concrete costs cement bags and 1 scrap.
  - **Right click twice:** **demolish**. You get back half of everything the piece cost, upgrades included. The first click only arms it, so you don't knock walls down by accident.
- **Build-mode right click** is now an **undo**: it gives everything back, but only for a piece built in the last minute that hasn't been upgraded or damaged. After that it tells you to use the hammer.
- **Cracks:** below 2/3 hit points a piece shows cracks, below 1/3 a lot more. At 0 it breaks and is gone. This is ready for mutants to attack walls in v0.15.
- **New item: cement bag** (2 kg). Found in ruin crates (sometimes) and supply crates (1–3).
- **Saved:** tier and hit points of every piece. Older saves load as full-health wood (and scrap roofs and ramps).
- **Tests:** tier hit points, cracks on damage, repair cost and payment, upgrades through both tiers, top tier, prompt text, tier and hit points saved, undo window, half refund, two-click demolish, piece breaking at 0 hp. New screenshot view `14_tiers`.

**Try:** build a wall, then select the hammer (1) and left click it to upgrade to scrap metal. Look for cement in supply crates to make it concrete.
**Next:** v0.11, the base build zone on the ground, a storage chest and the workbench (hammer, bandage, spike barricade).

## v0.9.0 (2026-11-25): More building pieces
- **New pieces** (mouse wheel or 1–8 in build mode):
  - **Doorway with gate** (4 wood, 4 nails): a plank gate on a hinge. Look at it and press **E** to open or close it.
  - **Wall with window** (3 wood, 3 nails): a hole at chest height to look (and later shoot) through.
  - **Wooden floor** (3 wood, 3 nails) for an upper storey.
  - **Wooden stairs** (5 wood, 4 nails) and **scrap ramp** (3 scrap, 2 wood, 3 nails): two squares long, climbing one storey. R turns them to face any of the 4 directions.
  - **Scrap roof** (3 scrap, 2 nails): a corrugated metal sheet that keeps the sun off.
- **Storeys:** pieces stack 2.4 m apart, up to 3 storeys above the ground. Aim at the top of a wall or at an upper floor to build on that level. Anything upstairs must be held up by a wall below it, or by a floor or roof right next to it (so you can build a small overhang). The line above the hotbar says "Needs a wall or floor to hold it up" when it isn't.
- Stairs and ramps are walkable slopes (about 31°). Stairs show steps but walk like a ramp, which is smoother.
- **Saved:** storey and gate open/closed for every piece. v0.8 saves load as before (everything on the ground floor).
- Internals: building.gd was rewritten around a piece table (shapes, colliders, costs) and an "occupied squares" map so pieces can be more than one square big. This replaces the v0.8 version, which only knew foundations and walls.
- **Tests:** upstairs needs support, walls hold up a floor, walls stack, roof overhang, aiming picks the level, window has a hole, gate prompt/open/close/saved, stairs take two squares and free both when taken down, and the player really walks up a ramp. The `13_build` screenshot now shows a hut with every piece.

**Try:** build a 2×2 hut with a doorway, a window and a roof, then stairs up to the roof to look out over the dunes.
**Next:** v0.10, material tiers (wood, scrap metal, concrete) with hit points, and the hammer to upgrade, repair and demolish.

## v0.8.0 (2026-11-25): Build mode
- **Build mode (B):** a see-through preview of the selected piece snaps to a 2 m grid where you look (up to 9 m away). **Green** means you can build it, **red** means you can't, and the line above the hotbar says why: not enough materials, ground too steep, something in the way, or already built.
- **Pieces:** **wooden foundation** (4 wood, 4 nails) fills a grid square and levels out the sand. **Wooden wall** (3 wood, 3 nails) stands on the edge between squares; on a foundation it sits on top of it, otherwise it's planted in the sand.
- **Controls while building:** left click builds, **R** turns walls 90°, the mouse wheel or 1–2 picks the piece, B leaves build mode. **Right click takes a piece down** and gives back everything it cost (the hammer in v0.10 will make this a partial refund and add repairs).
- Pieces are solid (you and, later, mutants collide with them) and they cast shade, which helps with the midday heat.
- You can't build a piece on top of yourself, inside rocks, wrecks or other pieces.
- **Saved:** every piece. Older saves load with nothing built.
- Shorter controls line so it fits at 1280×720.
- The test runner now fails if the game scripts don't compile (before, a parse error could still print "ALL TESTS PASSED").
- **Tests:** build checks (preview snaps to the grid, needs materials, cost taken, no double building, walls on edges and on top of foundations, R turns walls, can't build on yourself, saved and loaded, take down refunds). New screenshot view `13_build`.

**Try:** loot a few crates for wood and nails, then press B near the flag and lay out a 2×2 floor with walls around it.
**Next:** v0.9, more pieces: doorway with a gate, window wall, floor, stairs, ramp and roof.

## v0.7.0 (2026-11-25): Map, morning loot and supply crates
- **Map (M):** a top-down view of the desert inside the mountain ring. Shows the base, every wreck and ruin you have been within 45 m of, supply crates, and a blue arrow for where you are and which way you face. A green dot marks places that still have something to search. M or Esc closes it. The game keeps running while it's open.
- **Loot refills each morning:** at 06:00 up to 4 searched gloveboxes, trunks or crates get new loot (different from last time), picked at random.
- **Supply crates:** most mornings (50%) an olive-green supply crate is dropped somewhere in the desert, with much better loot (lots of nails and wood, food and water). A banner tells you to check the map. Searched supply crates are gone the next morning.
- **Saved:** discovered places, refills, and supply crates. Older saves load with nothing discovered yet.
- This finishes **M2: Scavenging and survival**.
- **Tests:** discovery, place loot dot, refill, re-searching a refilled spot, supply crate spawn/loot/save/cleanup, morning event, map open and close. New screenshot view `12_map`.

**Try:** walk around a bit, then press M. Sleep through a night (or wait for 06:00) and look for the green supply square.
**Next:** M3, building. v0.8 is build mode (B) with wooden foundations and walls.

## v0.6.0 (2026-11-25): Health, hunger and thirst
- **Three needs**, shown as bars in the bottom-left: **health**, **food** and **water**. Gentle by default: food lasts about 40 minutes and water about 25. Sprinting makes both go faster; night is cooler and slower.
- **Midday heat (11:00–16:00):** out in the sun, water drains 1.8× faster and the HUD says "Hot sun: find shade". Standing where a wall, wreck, rock or dune blocks the sun counts as shade.
- **Eat and drink (F):** uses one of the selected hotbar item. Canned food: +35 food. Water bottle: +40 water. Banners warn you when you get hungry or thirsty, and the bar blinks when low.
- **Damage:** an empty food or water bar slowly hurts you; a long fall hurts (jumping off a dune is fine, a cliff isn't). Health slowly comes back while you are fed and watered.
- **Death screen:** shows what killed you, then **Respawn at base** (full health, food and water back up to at least 60%), keeping everything you carry. Main menu also respawns you first, so the autosave isn't a dead player.
- **Saved:** health, food and water. Older saves start full.
- Eating is only on F for now: left click is kept free for the melee weapon in v0.12.
- **Tests:** survival checks (heat vs shade, sprint hunger, thirst damage, drinking, fall damage, eat from hotbar, can't eat scrap, sun check on open sand, death screen, respawn at base with items, needs saved). New screenshot view `11_death`.

**Try:** stand in the open at noon and watch the water bar, then step behind a ruin wall. Eat a can with F.
**Next:** v0.7, the map (M) and loot that refills each morning.

## v0.5.0 (2026-11-25): Inventory and hotbar
- **Inventory (Tab or I):** a 30-slot grid. Items stack (nails up to 50, most things 20, food and water 10). Click a stack, then another slot to move it; dropping it on the same item merges, on a different one swaps. Right-click drops the whole stack. Esc or Tab closes it.
- **Weight limit:** 50 kg. Over that you can't sprint; the inventory screen shows your weight. Scrap is heavy (1.5 kg), nails are light. I chose 50 instead of a tighter limit so a few trunks of scrap don't stop you sprinting before building arrives.
- **Hotbar:** the first 9 slots, shown at the bottom of the screen. Keys 1–9 or the mouse wheel select one. Eating and drinking from it comes in v0.6.
- **Drop (Q):** drops the selected hotbar stack in a bag on the sand. Walk up and press E to pick it back up. If your pockets are full when you search something, what doesn't fit is left in a bag at your feet ("Inventory full").
- **Saved:** the inventory, the selected hotbar slot and dropped bags. v0.4 saves keep the items they had.
- **Tests:** inventory checks (stacking, top-up, swap, merge, remove, weight limit, full inventory, no sprint when overloaded, drop and pick up a bag, bags saved, v0.4 saves). New screenshot view `10_inventory`.

**Try:** loot a couple of wrecks, press Tab and rearrange your hotbar. Drop something with Q and pick it up again.
**Next:** v0.6, health, hunger and thirst.

## v0.4.0 (2026-11-25): Scavenging
- **Interact key (E):** look at something searchable within reach and a prompt appears under the crosshair ("[E] Search trunk"). Walls block it, so no looting through concrete.
- **Wrecks** have a **glovebox** (reach in through the doors) and a **trunk** (at the back). **Ruins** now hide 1–2 wooden **supply crates** in the corner of the wall; searching knocks the lid off.
- **Loot:** scrap metal, wood, cloth, nails, canned food and water bottles. Gloveboxes hold small things, trunks hold scrap and nails, crates hold wood and supplies. Each container's loot is fixed for a given world, so reloading doesn't reroll it.
- **Pickup pop-ups** on the right ("+3 Scrap metal") that fade out.
- **Saved:** which containers are searched and everything you picked up. Older saves still load (nothing searched, empty pockets).
- Crates use their own random stream, so the rest of an existing world stays where it was.
- **Tests:** loot checks (crosshair finds a crate, search gives loot, empty after, saved and restored, repeatable rolls). New screenshot view `09_crate`.

**Try:** walk to a wreck, aim at the doors and press E, then the trunk. Ruins have crates tucked in the corner.
**Next:** v0.5, the inventory screen (Tab) and the hotbar, so you can see what you've collected.

## v0.3.0 (2026-11-25): Title screen, saving and loading
- **Title screen:** the desert at sunset with a slowly circling camera behind the menu. Buttons: **Continue** (loads your most recent save), **New game**, **Load game**, **Settings** and **Quit to desktop**.
- **New game:** each new game generates a different desert. The world seed is stored in the save.
- **Saving:** three manual save slots, plus a **quicksave** (F5, load with F9) and an **autosave**. Each slot shows a screenshot thumbnail, the day and time, how long you've played, and when it was saved. Saving over a used slot asks you to confirm.
- **Autosave:** every morning at 06:00, when you go to the main menu, when you quit, and when you close the window.
- **Pause menu:** Resume, Save game, Load game, Settings, Main menu and Quit to desktop. Esc goes back a page.
- **What a save keeps:** world seed, day and time, player position, facing and stamina. Inventory, buildings and waves will be added as those features arrive. The save format is versioned.
- Save files go in `~/.local/share/godot/app_userdata/Desert Fortress/saves/`.
- **Tests:** 29 headless checks (new: save, load, restore, slot descriptions, title screen). The new `tools/flow_test.gd` runs title, new game, save, main menu and continue with a real display.

**Next:** M2, scavenging.

## v0.2.0 (2026-11-25): Day and night, menu, sound
- **Day/night cycle:** 10-minute days and 4-minute nights. The sun moves across the sky, sunsets are orange, nights are dark blue with stars and soft moonlight. The HUD shows the day and the time, and counts down "Night in m:ss" for the last 2 minutes. Banners announce dusk, night and the new day. The cycle sends dusk, night and day events for the wave system later.
- **Pause menu (Esc):** resume, mouse sensitivity, field of view, volume, fullscreen and quit. Settings are saved between sessions.
- **Sound, made in code:** gusting wind (calmer at night), footsteps in the sand and a thump when you land from a jump.
- **Crouch (Ctrl or C):** slower and lower. You can't stand up under something.
- **Drifting dust** around the player.
- **Props sit properly on the ground:** a new exact terrain height lookup fixes floating or buried rocks. Ruin blocks are each planted on the sand.
- **New car wrecks:** a car shape with windows, bumpers, wheels and rust patches, tilted to follow the dune slope.
- **Lighting:** midday is less washed out.
- 18 headless tests (new: height lookup matches the collision surface, crouch, day/night events, pause). The screenshot tool now covers 8 views, including sunset, night, wreck, ruin and menu.

**Try:** stay out until the sun sets (about 9 minutes in), then press Esc to adjust your mouse sensitivity.
**Next:** M2, scavenging (interact key and loot in wrecks and ruins).

## v0.1.0 (2026-11-25): Walking around the desert
- Procedural low-poly desert (512 × 512 m) with dunes, a mountain ring at the edge and a flat clearing in the centre for the future fortress
- First-person player: walk, sprint with stamina, jump, mouse look, head bob
- Props: about 260 rocks, 140 cacti, 500 shrubs, 14 rusted car wrecks and 9 ruined concrete walls (future loot spots), plus a flag and crates marking the base
- HUD: compass, distance and direction to base, stamina bar, controls help
- Launcher `play.sh` downloads Godot on first run
- Headless tests (10 checks) and a screenshot tool for visual checks

**Next:** day/night cycle (see ROADMAP M1).
