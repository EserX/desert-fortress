# Roadmap

## Player feedback
<!-- Write bugs, feelings and ideas here. Each run handles these BEFORE roadmap items. -->
<!-- Example: - Sprint feels too slow. - Fell through the ground near a big rock. -->

- (bug, found by the v2.10.1 run) **The screenshot tool sometimes freezes** part-way through a full run: Godot sits at full CPU and never saves the next picture. Seen four times in six runs, at different shots (after 55_greening, after 54_blast, after 88_sprinkler_spring and after 99_guide_marker; the last two in runs that started at 63_livable and 88b_outpost_map, so not caused by the starter crates). Each of those shots renders fine on its own (`-- only=NAME`), and a short run of 53-56 passed three times, so it needs the history of a long run. Could be an endless loop that also freezes the real game. Find it first (e.g. a frame-time watchdog or prints in the shot loop; suspects: loops that wait for a count to go up, such as `mutants.top_up`'s `while`), with a test, then fix it. `tools/screenshot.gd` now takes `-- from=NAME` to start part-way. **v2.10.2 run:** could not make it happen: 6 full runs in a row finished (1 alone, then 2 and 3 side by side to make frames slower), so it is rarer than it looked or came from that run's setup. `tools/screenshot.gd` now has a **watchdog thread**: if no frame comes for 150 s it prints `STALL: ... at shot N (name)` and Godot's crash handler prints the GDScript backtrace, i.e. the exact line that loops. Next time it freezes, read that backtrace (end of the output), write the test, fix it. (`-- hang_test stall=5` checks the watchdog itself.) Until it shows up again, the next runs can move on to the items below. **v2.10.3 run** (ran alongside v2.10.2): 4 more full runs, no freeze either (one with both CPU cores kept busy). `mutants.top_up` now spawns a fixed number of walkers instead of waiting for the count (so that suspect is gone), and `tools/stall_watch.gd` can catch a freeze in the real game too (see its header: it pauses the game like the editor's debugger and prints the stuck line and its locals). **v2.22.2 run:** a full run looked frozen after 52b_grove_close for about 8 minutes (Godot at full CPU, no new picture, no STALL line); a crash backtrace showed it was inside the software renderer and two more shots had in fact been saved, so it was only very slow frames (2 cores, the tests running beside it), not a stuck loop. So a 'freeze' with no STALL line may just be slow rendering: wait, or check that frames still come before killing it.



## Milestones
One version per development run, in this order. The full plan with reasons is in the "Desert Fortress: Version Plan" doc. Player feedback above always comes first.

### Done
- [x] v0.1: procedural desert, first-person movement, props, compass HUD
- [x] v0.2: day/night cycle, pause menu and settings, generated audio, crouch, dust
- [x] v0.3: title screen, New game, Continue, save slots, quicksave and autosave, quit to desktop

### M2: Scavenging and survival
- [x] v0.4: Interact key (E) with an on-screen prompt. Search wrecks (glovebox, trunk) and ruins (crates). Pickup pop-ups. Loot: scrap metal, wood, cloth, nails, canned food, water bottles. Opened containers are saved
- [x] v0.5: Inventory (Tab) with a grid, stacking and a weight limit (too heavy means no sprint). Hotbar 1–9, drop items. Saved with the game
- [x] v0.6: Health, hunger and thirst. Midday heat drains water faster, and shade helps. Eat and drink from the hotbar. Death screen, then respawn at the base flag, keeping your items
- [x] v0.7: Map (M) showing discovered places. Loot refills each morning at random spots. Rare supply crates with better loot

### M3: Building the fortress
- [x] v0.8: Build mode (B): see-through preview that snaps to a grid and turns green or red, with rotate (R). Wooden foundations and walls that cost wood and nails. Saved
- [x] v0.9: More pieces: doorway with a gate (E opens it), wall with window, floor, stairs, ramp, roof
- [x] v0.10: Material tiers (wood, then scrap metal, then concrete) with hit points. Hammer to upgrade, repair and demolish (part refund). Cracks when damaged
- [x] v0.11: Base build zone shown on the ground, storage chest, workbench crafting (hammer, bandage, spike barricade)

### M4: Combat and mutant waves
- [x] v0.12: First-person hands, melee weapon (rusty pipe, then machete), swing and hit feedback, stamina cost, training dummy
- [x] v0.13: First mutant, the Walker: wanders, spots you, chases and attacks. Health, death and a fall
- [x] v0.14: Wave system: siren at dusk, mutants come from the map edge at night, wave counter, night ends at dawn or when all are dead, end-of-wave summary
- [x] v0.15: Mutants head for the base, attack walls in their way and break in. Walls collapse
- [x] v0.16: Runner (fast, weak), Brute (slow, tanky, wrecks walls) and Spitter (ranged acid). Waves mix types and scale up each night

### M5: Defence
- [x] v0.17: Pistol: aim down sights, recoil, muzzle flash, reload, ammo as an item, sound
- [x] v0.18: Shotgun and rifle, weapon switching, ammo types, headshot bonus
- [x] v0.19: Traps: spike strip, barbed wire (slows), landmine
- [x] v0.20: Fire pit, electric fence with a fuel generator, floodlights
- [x] v0.21: Auto-turret fed from an ammo box, range circle shown while placing

### M6: Economy and v1.0
- [x] v0.22: Cash per wave (kills, waves survived, base condition). Shop terminal at the base: materials, weapons, ammo, traps
- [x] v0.23: Drone delivery to a landing pad. Blueprints unlock new builds
- [x] v0.24: Base upgrades: bigger build zone, storage, workbench tiers, a radio warning which mutant types are coming
- [x] v1.0: Balance and polish: difficulty settings, first-time hints, performance pass, standalone Linux export, README as a short manual

### Focus after 1.0 (owner, 2026-11-26)
(The visuals part of this was replaced on 2026-11-29: see M11.) Keep the visuals simple (low-poly primitives, no art or animation work) and put the effort into **game logic, physics, building and digging**. M7 to M9 below are in order; player feedback still comes first.

### M7: Digging and terrain
- [x] v1.1: **Deformable ground.** Replace the base area (first the build zone, later the whole map) with a finer height grid in chunks (1 m cells) that can be lowered and raised. Rebuild a chunk's mesh and collision when it changes, and save changes as height deltas (old saves load flat). **Shovel** (workbench and shop): left click digs a 1 m patch (gives **sand**), right click fills (uses sand). Bedrock about 4 m down, and pieces can't be undermined without falling. Tests for dig, fill, collision height, saving
- [x] v1.2: **Trenches and pits.** Mutants can't climb steep pit walls: they fall in and climb out slowly (or not at all past 2 m), so a trench ring is a defence. Spiked pit trap (a pit with stakes), ramps and ladders out of pits for you. Sandbags made from sand + cloth. Foundations level the ground under them
- [x] v1.3: **Mining.** Pickaxe: rocks become breakable for **stone**, and digging deeper hits clay and stone layers. A stone building tier between scrap metal and concrete. Buried caches found with a craftable metal detector
- [x] v1.4: **Water well.** Dig down at the base to strike water: a well piece gives a slow, endless water supply. Digging and building use stamina

### M8: Building capabilities
- [x] v1.5: **Structural stability.** Each piece gets a support value counted from the ground (foundation 100%, less with every piece out or up from it). Long overhangs and tall towers lose stability, heavier tiers need more support, and the hammer shows the %. Pieces below a minimum collapse, with simple physics debris (rigid-body chunks that settle, then vanish)
- [x] v1.6: **More pieces:** half wall and low wall (to shoot over), gun slit wall, corner pillar, ladder, trapdoor in floors, triangle foundation and roof for round-ish towers, metal door. Simple shapes only
- [x] v1.7: **Faster building:** drag to lay a line of walls or foundations, upgrade or repair everything in an area at once (paid from your pockets or a chest in reach), pick up a piece and put it down elsewhere
- [x] v1.8: **Doors, switches and wiring:** gates that close by themselves at night, a lockable metal gate, and power carried by cables you lay from the generator to switches, lights, fences and turrets (instead of the fixed 18 m range)

### Owner requests (2026-11-27)
Building is to be a big part of the game, with the fine-tuned feel of survival-builder games: turn pieces freely before placing them, ready-made buildings such as cabins, and a stand with a button that calls the enemies to you.
- [x] v1.9: **Building overhaul:** objects turn in 15° steps (Z / X) and the preview swings round smoothly; ready-made buildings (shelter, cabin, big cabin, watchtower, gatehouse) laid as free blueprints and built piece by piece with E (hold to keep going), paid from pockets and chests; the **horde button** stand at the spawn point calls a wave on demand; build-mode key help; walls at corners no longer blocked
- [x] v2.4: **Blueprint materials:** G in ready-made building mode picks wood, scrap metal, stone or concrete; every piece goes up straight in that material for its wooden price plus the hammer upgrades
- [x] v2.5: **More ready-made buildings:** a walled compound (5×5 ring of walls, gate, gun slits, open yard) and a bunker with a well (3×3, gun slits, metal door, roof, the well over a shaft you dig in its middle)
- [x] v2.6: **Blueprint menu:** T in build mode opens a menu of ready-made buildings, each a card with a drawing in the material picked and its full price; click or 1-7 to pick, material row (or G), T again for single pieces

### Owner request (2026-11-30): inventory and developer mode
- [x] v2.23: **Clearer inventory and a developer mode.** Items sorted into weapons, tools, ammo, supplies and resources; resources never go on the hotbar (1-9) except a stone to throw; Tab opens the Weapons & tools page and I the Resources page, with tabs for Supplies and All; drawn icons on every slot and the HUD hotbar; Sort pockets. A **Developer** difficulty at New game: every weapon and tool, ammo and resources, no weight limit; the test crates and the horde button only exist there, and the horde button can be pressed again during a wave to send more

### Owner requests (2026-11-27, later)
Resource gathering and processing: trees and an axe, rocks to pick up, machines bought for cash and delivered by drone (a rock crusher for cement), and traps made from gathered resources.
- [x] v1.11: **Gathering and processing:** groves of palms and acacias felled with an axe for logs (they grow back), loose stones to pick up, a sawmill, rock crusher and nail press bought by drone and run on generator power, splitting logs by hand at the workbench, log stakes trap
- [x] v2.7: **Machines feed a chest:** a sawmill, rock crusher, nail press or furnace with a storage chest on a square next to it puts what it makes straight into the chest
- [x] v2.8: **Water purifier:** a machine by drone (unlocked at 2.5% green with the dew collector) that filters main-well water, or a watering can poured in, into bottles of drinking water
- [x] v2.8.1: **Purifier at an outpost:** a purifier by a claimed outpost's pond fills from the spring; fix: nothing can be built in an oasis pond any more
- [x] v2.8.2: **Sprinklers at an outpost:** a sprinkler by a claimed outpost's pond runs on the spring (no hand pump, no main-well water), and passes it on through pipes to sprinklers in that outpost's zone
- [x] v2.8.3: **Piped purifier:** a water pipe from the main well (with the hand pump, through sprinklers too) feeds a water purifier anywhere; at an outpost, a pipe from a spring's sprinkler brings it spring water; holding a water pipe at a pipe end shows the pipe's prompt
- [x] v2.8.4: **Water on the map:** pipes, sprinklers, purifiers and dew collectors on the map (blue with water, grey without, dark when off), and the mouse wheel zooms the map in on the base
- [x] v2.8.5: **Reach circles while placing:** a sprinkler, dew collector or weather station shows a dashed circle of what it waters (like the turret's range), each in its own colour, and the build line says how far
- [x] v2.8.6: **Reach circles with the hammer:** pointing the hammer at a built sprinkler, dew collector, weather station or turret shows its reach circle again, and the hammer prompt says how far
- [x] v2.9: **Base status page (J):** every machine, furnace and generator with where it stands and whether it is working, idle or stuck, and why (no input, no power and which part of the power is missing, full, full chest), stuck ones first
- [x] v2.9.3: **Problems on the map:** every stuck piece from the base status page gets a red ! on the map (M) at its spot (each piece of a stuck fence), named when zoomed in, with a count at the top
- [x] v2.9.5: **Top up turrets:** L on the base status page (J) loads every turret within 60 m from your pockets, emptiest first, all up to 40 rounds before any fills up
- [x] v2.9.8: **Low generators on the map:** a generator that defences hang on with under 3 cans of fuel gets an amber ! on the map (M), counted in the line at the top
- [x] v2.9.9: **Dusk compass guide:** from the siren to nightfall a line under the compass points to the nearest defence that needs fixing (or a generator they hang on), then says when all are ready
- [x] v2.9.11: **Floating ! over the guided piece:** while the compass guide (dusk or K) is on, an orange ! floats over the piece it names, seen through walls and bigger from far away
- [x] v2.9.13: **Guide beeps:** a soft beep when the compass guide's piece is fixed and it moves on to the next, a rising chime when all are fixed; a Settings switch turns them off
- [x] v2.9.14: **Fix count:** the green line when the compass guide is done says how many pieces were fixed while it ran ("All defences ready for the night  (3 fixed)")
- [x] v2.9.6: **Fuel generators too:** L on the base status page also pours fuel cans from your pockets into every generator within 60 m, driest first, all up to 3 cans (about a night) before any fills up
- [x] v2.9.18: **Outposts on the J page:** the base status page lists each claimed outpost's pieces under their own heading (BASE, OUTPOST 1...), each with how many are stuck, and says where each stands from the outpost's post
- [x] v2.9.19: **Ignore a problem:** N while a guide names a piece skips it; the guide, map marks and dusk warning leave it out until it has another problem; the J page greys it out and N there clears the marks (saved with the piece)
- [x] v2.9.20: **Ignored pieces on the map:** a piece skipped with N shows as a small grey mark on the map (named when zoomed), and the line above the map counts it ("(+1 ignored)")
- [x] v2.9.21: **L says where it served:** with a claimed outpost, the top-up line on the J page names where the turrets and generators it loaded stand ("into 1 turret at outpost 1", "at the base and outpost 2"); a long line wraps instead of running off the screen
- [x] v2.9.16: **Outposts on a zoomed map:** O on the map zooms in (x4) on your first claimed outpost so its pipes, sprinklers and purifiers can be seen, O again goes to the next one and then back to the base

### Owner request (2026-11-29, later): game quality, most of all UI and UX
Focus on how the game **looks, moves and feels**: animations, visuals and graphics, with **most of the effort on UI and UX**. M12 below comes first (after Player feedback); after it, or every third run, take M11's graphics and animation items (v2.11 light, v2.14 ground, v2.16 materials, v2.18 mutant motion, v2.20 effects, v2.22 presets) before its enemy and physics items. See *Focus* in CLAUDE.md for what good UI and UX means here.

Rules for every M12 run:
- M12 items have names, not version numbers: the run uses the next version after the newest DEVLOG entry (v2.11, v2.12...), and M11's numbers are only labels from now on.
- **Before and after screenshots** of every screen touched, at 1280×720 and one at 1920×1080, and the DEVLOG says what got better.
- Restyle and improve what exists; new screens only where the item says so. Keep every key and action working (`tools/flow_test.gd` must pass).
- An item too big for one run may be split into steps; tick it only when all of it works.

### M12: UI and UX
- [ ] **UI theme:** one theme made in code (`scripts/ui_theme.gd`): a desert palette, font sizes, panels, buttons with hover, pressed, focus and disabled states, sliders, tabs, scroll bars, tooltips. Applied to the title screen, pause menu, settings and death screen first, with the hard-coded styles in `hud.gd` and `menu_ui.gd` moved into it. A **UI scale** setting (80 to 150%)
- [ ] **Menus that move:** screens fade and slide in and out, buttons ease on hover and press with a soft click sound, Esc always backs out one step, keyboard focus is visible and arrow keys move it, a **Reduce motion** setting turns the motion off
- [ ] **HUD redesign:** health, hunger, thirst, stamina and warmth as compact bars with icons that ease when they change and pulse when low, a red edge flash when hurt, ammo and the held item by the hotbar, the compass slimmer; parts that aren't changing fade back; the wave, day and green % in one tidy corner. Readable over bright sand and dark night
- [ ] **Item icons:** every item gets an icon drawn from its low-poly model (rendered once into a cached texture at start-up, or simple shapes drawn in code), used in the hotbar, inventory, chests, shop, pickup pop-ups and build costs
- [ ] **Inventory and chests:** drag and drop, shift-click to move between pockets and chest, right-click to split a stack, a sort button, tooltips with weight, use and value, a clear weight bar; refused moves say why
- [ ] **Prompts and messages:** the interact prompt shows the bound key as a key cap and a ring for hold actions; pickups, sales and warnings as toasts that stack, slide and fade instead of overlapping lines; a short message log (last 20) in the pause menu
- [ ] **Build mode UX:** pieces in categories (foundations, walls, doors, roofs, traps, power, water, farming, ready-made buildings) on a bar or radial menu with icons (this is the "building manual with categories" from Player feedback); the cost shows have / need in green and red; a red preview says why it can't be placed
- [ ] **Shop and market:** item cards with icons, price, what you have and a buy or sell button with an amount; tabs for categories; price change arrows on the market; the drone's arrival time shown
- [ ] **Map:** a styled map with clear icons and a legend, smooth zoom and drag, your heading arrow, hover names, and the layers (water, problems, outposts) as toggles instead of keys you have to remember
- [ ] **Title screen and saves:** a slow camera over the desert behind the title, save slots as cards with a picture taken at save time, day, version and play time; New game options laid out clearly; a confirm step before overwriting or deleting
- [ ] **First-time help:** hints as a small, tidy objective card (what to do next and the key for it) instead of text lines, that can be shown again from the pause menu; a controls page with all keys, grouped
- [ ] **Hands and weapons feel:** view-model sway, bob tied to speed, eased aim down sights, a weapon raise when switching, recoil that kicks and settles, swing arcs for melee and tools, hit markers on the crosshair

### Owner request (2026-11-29): refine, physics, enemies and better graphics
No more small add-ons for now. Make what is already there **work better and look better**: game logic, physics, enemy behaviour and the graphics. This replaces the "keep the visuals simple" rule from 2026-11-26: graphics work is wanted now, still made in code (low-poly shapes, shaders, particles, lights; no outside assets or addons), working in both Forward+ and gl_compatibility, and smooth on a GTX 1650-class laptop. M11 comes after M12 (see the request above); its graphics and animation items go first.

Rules for every M11 run:
- **Refine, don't pile on.** Improve an existing system; don't add new items, pieces or menus unless the item says so.
- **Measure first.** For enemies and physics, write a test or bench that shows the problem (mutants stacking, getting stuck, falling through) before changing code, and keep it.
- **Before and after.** For graphics, take the screenshots before the change too and say in DEVLOG.md what got better. Every new effect has a Settings quality level and turns off on Low.
- An item too big for one run may be split into steps (v2.10.1, v2.10.2...); tick it only when all of it works.
- Bugs found on the way go first (CLAUDE.md "Bugs before features").

### M11: Polish: enemies, physics, graphics
Enemies, physics and graphics take turns, so each evening there is something to feel or see.
- [x] v2.10: **Mutant senses.** Sight in a cone that depends on light (dark nights and shade hide you, floodlights and fires show you, crouching helps); hearing with a noise radius (gunshots far, digging and generators middle, footsteps near); a mutant that loses you goes to where it last saw or heard you and searches before giving up. Shown on the debug line in tests, tuned so day play doesn't get harder
- [x] v2.11: **Light and sky.** Better sky and sun colours through the day, a darker but readable night with moonlight, height fog, glow on fires, floodlights and muzzle flashes, SSAO on Forward+ (Medium and up). Settings quality levels control the new parts
- [x] v2.12: **Player movement feel.** Acceleration and friction instead of instant speed, smooth slopes and steps (no jitter on stairs, ramps and pieces), a short grace time for jumping off a ledge, landing dip, head bob tied to speed, no snagging on piece edges
- [x] v2.13: **Mutant groups.** Mutants spread out round you instead of stacking on one spot (separation and surround slots), Runners flank, Spitters keep a clear line of fire and don't shoot through their friends, hurt Runners back off, mutants no longer push through each other
- [x] v2.14: **The ground.** A sand shader with ripples and slope colour from noise, darker wet soil round water and sprinklers, soft edges between sand, soil and grass, dug walls showing layers (sand, clay, stone). Both renderers
- [x] v2.15: **Mutant attacks.** Clear wind-ups before each attack that you can see and step out of, hits checked at the moment of the swing (reach and angle), a Brute charge with a run-up, Spitters aiming ahead of a moving target with acid that splashes on walls
- [x] v2.16: **Materials and props.** Colour variation per instance (MultiMesh colours for rocks, plants, trees), wood, metal, stone and concrete pieces that look like their material (tint, edge trim, rivets or planks as simple shapes), damage shown more clearly, a water shader for the well, ponds and sprinkler spray. *Split:* v2.16.1 done (pieces look like their material, colour variants per piece, damage wear); v2.16.2 done (colour variation and weathered looks for rocks, cacti, shrubs, stones and trees, also at the oases); v2.16.3 done (the water shader for the wells and ponds, and the sprinkler spray)
- [ ] v2.17: **Stuck mutants and paths.** Find mutants that stop moving (a stuck timer) and get them out (repath, break the piece in the way, or step back); smoother paths round corners; mutants use stairs and ramps into the base the way you do. Measured with `tools/nav_bench.gd` and `tools/soak_test.gd`. *Split:* v2.17.1 done (as v2.22.5: a stuck check and wall following round rocks, wrecks, crates and dead ends, the nav learning stuck spots, open gate leaves on the nav map; `tools/stuck_probe.gd`, stuck counts in the soak test); step 2 left: smoother paths round corners, and mutants using stairs and ramps up to you (the probe's `stairs` scenario: none of the four types gets up yet)
- [x] v2.18: **Mutant looks and motion.** Better low-poly models per type, walk and run cycles made in code (legs and arms swinging by speed), lunge and stagger poses, a death fall that follows the hit, a short flash when hit
- [x] v2.19: **Impacts and debris physics.** Bullets that can't skip through thin pieces at speed, collapse debris that hurts mutants and you, falling pieces knocking others, dead mutants falling with the hit, dropped items settling without jitter, debris pooled so big collapses stay smooth. *Split:* v2.19.1 done (as v2.20.4: rubble per material and size, pooled chunks, rolling dust, landing puffs, sinking into the sand); v2.19.3 done (as v2.22.2: corpses lie along the ground under them and fall into dug holes, a hard killing blow knocks them off their feet, thrown stones tumble to a stop instead of skipping on; dropped bags measured, they already settle cleanly); v2.19.2 done (as v2.22.3: measured that no shot skips through a piece (`tools/bullet_probe.gd`); an upstairs piece that gives way lands on mutants and you under it, fast rubble hits and knocks back what it falls through, heavy rubble from upstairs chips the pieces it lands on, runaway chunks capped)
- [x] v2.20: **Effects.** Particles for footstep dust, bullet hits per material (sand, wood, metal, stone, flesh), digging sand, fire smoke and sparks, a sandstorm you can see blowing; screen shake tuned. Quality levels in Settings. *Split:* v2.20.1 done (bullet and melee hits per material with pooled emitters and bullet marks, footstep and landing dust, shovel spray); v2.20.2 done (smoke, embers and glowing coals from fire pits, molotov pools and burning nests; a sandstorm with rolling dust clouds and sand snaking along the ground); v2.20.3 done (screen shake from blasts, blows, hard landings, guns, crashing pieces and a charging Brute, with a Settings slider)
- [ ] v2.21: **Logic audit.** A soak test that plays several days and nights with a big base and checks the save/load round trip of the whole world, the economy and wave numbers gathered in one table with a short balance pass, and any bugs it finds fixed
- [ ] v2.22: **Graphics presets and speed.** Low, Medium, High and Ultra presets covering everything from M11, render scale (with FSR on Forward+), the FPS measured with the soak test on both renderers and written in DEVLOG.md. *Split:* v2.22.1 done (Ultra preset, render scale slider with FSR on Forward+, FPS counter, two-column Settings page); v2.22.2 done (as v2.22.4: `./play.sh --bench` times every preset on the soak fortress by day and in a night wave and shows the table; software numbers for Compatibility in DEVLOG.md, as the dev machine has no GPU or Vulkan); step 3 left: the owner's bench tables (Forward+ and Compatibility on the GTX 1650 laptop, from Player feedback) written into DEVLOG.md, then tick

### New direction (owner, 2026-11-27): terraform the desert
The aim of the game shifts from pure base defence to **turning the dead desert green and making it livable**. A **main well** at the centre (the spawn point) is the heart of the base: all water starts there, it greens the land through a watering system, and its water is what draws the mutants in at night. Water brings life: **animals by day** (food), **mutants by night**. Seeds are bought, crops are grown and sold, and cash buys food and goods (grow exotic crops, sell them, buy what you need). Base defence stays as one part of the game, not the whole of it. M10 comes **before** the rest of M9 (v2.0 to v2.3 wait until M10 is done, unless the owner says otherwise).

Design notes for every M10 run:
- Track greening on a **coarse grid** over the whole map (for example 4 to 8 m cells: moisture and a stage from dead sand to firm ground, soil, grassland and grove) and blend ground colour and MultiMesh plants from it. Keep the fine diggable ground only where you build. Smooth on a GTX 1650-class laptop.
- Every step must be playable on its own and saved.
- Keep the existing systems (digging, dug wells, power, machines, shop and drone, waves) and connect them rather than replace them. Dug wells (v1.4) stay as smaller extra water sources.
- Plants have different jobs: **food** (millet, melons, dates), **resources** (cotton to cloth, agave to fibre and rope, fast acacia to wood), **flowers** (speed up crops and greening nearby, sell well), **fruit trees** (slow, give shade and fruit for years, push the green out) and **exotic cash crops** (saffron, dragon fruit: dear seeds, fussy, big profit).

### M10: Terraforming
- [x] v1.13: **The main well and watering:** a big main well at the spawn point (next to the flag) with a water store that refills each day and can be deepened with upgrades; a watering can, then a hand pump, pipes and sprinklers fed from it; watered sand turns to soil on a coarse map-wide grid and slowly greens (grass, small plants), shown on the ground. Saved
- [x] v1.14: **Seeds and farming:** seeds in the shop (by drone), seed beds and planting on soil, growth stages over days needing water (and shade for some), dying in the midday heat when dry; harvests by type (food, resources, flowers, fruit trees, exotic crops) with their own benefits
- [x] v1.15: **The market:** sell crops, flowers, fruit and goods at the shop terminal for cash; daily prices, prices that drop when you sell a lot of one thing, exotic crops worth the most; buy food and goods with the cash
- [x] v1.16: **Water draws life:** by day animals (gazelles, birds, jackals) come to water and green land, hunted for meat (cooked at the fire pit); by night mutants are drawn to the main well, wave size grows with water use and green land rather than only the night count, and they go for fields and pipes too
- [x] v1.17: **Green and livable:** a **green %** for the whole map and a **livable** score for the base (shade, water, food, plants, shelter) on the HUD and map; fruit trees and groves spread on their own; livable milestones give comforts (faster healing, resting through the heat, a better shelter)
- [x] v1.18: **Oases and outposts:** 3 to 5 hidden oases with springs, rare and exotic seeds, clay and reeds, guarded by mutants or a nest; claim one as an outpost with its own build zone, water and defences; nests keep the land round them dead until burned out
- [x] v1.19: **Goals and an ending:** green % milestones (10, 25, 50) unlock new seeds, machines and a weather station; the final milestone brings back rain (an ending, then free play); a peaceful terraform-only mode in the difficulty settings (built with the milestones at 1, 2.5, 5 and 10%: 10% is about 1,000 fully green squares; see DEVLOG v1.19)

### M9: Game logic, AI and physics
- [x] v1.10: **Mutant navigation:** a navigation mesh, rebuilt when the base or the ground changes, so mutants path round walls to an open gate or the weakest wall instead of walking straight in. Brutes go straight through, pits and wire are taken into account, and groups pick the same weak point
- [x] v1.12: **Physics pass, part 1:** knockback and stagger tuned per weapon, mine blasts throw mutants (and their bodies) and scatter debris, a Brute's fist shoves you, mutants knocked into pits and off roofs, and long falls hurt them
- [x] v2.0: **Physics pass, part 2:** dropped items become physics props, throwables (molotov, pipe bomb, rocks) with arcs and bounces that use the v1.12 blasts
- [x] v2.1: **Survival depth:** cold nights (fire pits and walls keep you warm), bleeding wounds fixed with bandages, cooking at the fire pit, food that spoils, and carried weight slowing digging and climbing
- [x] v2.2: **Crafting chain:** a furnace (scrap to metal plates, sand to glass, clay to bricks), building parts made at the workbench, better tools (a steel shovel digs faster, a sledgehammer demolishes) (built with brick walls and a glass window wall as the building parts; see DEVLOG v2.2)
- [x] v2.3: **Events:** sandstorms (short view range, mutants out by day, dug holes slowly fill in), a boss mutant every 10 nights, and day raids on outposts away from the base (the boss is the Behemoth; see DEVLOG v2.3)

### Later (not scheduled, the owner picks)
A buggy, outposts, animated low-poly characters, a generated soundtrack, Windows and Steam Deck builds.

### Defaults until the owner says otherwise
- Death: respawn at the base and keep your items
- Hunger and thirst: gentle
- Night: 4 minutes
- Camera: first person only
- Weapons: realistic guns
- Order: building before combat
- Aim: terraform the desert and make it livable around a main well at the centre (owner, 2026-11-27); base defence is one part of the game
- Visuals: low-poly shapes made in code, but better lighting, shaders, particles and procedural motion are now wanted (owner, 2026-11-29; was "simple, no art or animation work")
- Priority: game quality. UI and UX first, then animation, then visuals and graphics; game logic, AI and physics only for bugs (owner, 2026-11-29)
- Testing aid: a green **test box** next to the spawn point holds a stack of every item and tops your cash up to $2000 (`TEST_BOX` in `scripts/main.gd`). Keep it until the owner asks to remove it, and add new items to it automatically (it fills from `Items.ITEMS`)
