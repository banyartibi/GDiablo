# GDiablo – Diablo on Godot

![GDiablo's emblem, a burning horn and a cold wing round the letters GD, beside the name. Old rules. New fire.](docs/images/gdiablo.jpg)

**Diablo (1996) and its expansion Hellfire as a Definitive Edition, running on the modern Godot 4.8 engine, on Windows, Linux and Android.**

The rules are the original's: monsters, items, spells, levels and quests come from the [DevilutionX](https://github.com/diasurgical/devilutionX)
core, which runs inside the game. What you see and touch is new: the picture, the light, the HUD, the menus, the controls. And there is a new
class to play, the **Warlock**.

![The main menu: the heroes at the fire before the cathedral](docs/images/menu.jpg)

> You need your own copy of Diablo: the file `DIABDAT.MPQ` from the CD or from GOG.com. Hellfire's files are optional.
> No game data is in this repository or in its packages.

| ![Hell](docs/images/hell.jpg) | ![The Cathedral](docs/images/cathedral.jpg) |
|---|---|
| Hell, level 14 | The Cathedral, level 3 |

*Every picture here shows the project's own art, drawn by the game.*

## What is in it

* **Two looks, one key (`G`).**
  * **Definitive Edition:** new art made for this project. Town, all dungeons (Hellfire's Hive and Crypt too), heroes, monsters, items and
    spells are 3D models and effects, with light and shadows from torches, fires and spells.
  * **Legacy:** the original pixels of 1996 from your own game file, smoothed and lit by Godot.
* **A HUD of stone, demon and angel:** life and mana in their orbs, six skills with the attack and the right mouse button among them, potions, town portal, and a button for every window; the potion belt lies in the bag. With Speedbook, stash, a small and a big map, message log and new menus. In both looks.
* **Seven heroes:** Warrior, Rogue, Sorcerer, Monk, Bard, Barbarian and the new Warlock.
* **An end worth fighting for** (single player): Diablo leaves things made for your class, better in each difficulty, and a red portal ends the
  quest when you are ready. The victory is saved: Nightmare opens after Normal, Hell after Nightmare, and the hero keeps everything he has.
* **Checkpoints:** a stone circle on every level, from the Cathedral to Hell, the Nest and the Crypt, and one in Town. It is grey until you find it, then it
  shines blue and takes you to all others you have found, in each difficulty anew. A journey costs a Town Portal (mana, a staff's charge or a scroll), or
  nothing with *Checkpoint Free to Use*. *Checkpoint System* turns it all off. Both are in the main menu: Settings, Gameplay.
* **Autosave, if you want it** (Settings, Gameplay, or Options in the game; off at first): a second save beside the hero's own, `Biti_autosave` beside `Biti`, at each new level of
  the hero, on arriving at another level of the dungeon and every 1, 3, 5, 10 or 30 minutes. The hero's own save is never touched. Play on from an autosave and save it yourself, and it is a hero of its own.
* **FPS limit** beside V-Sync: 30 to 360 or unlimited on the PC, 20 to 60 on the phone.
* **Three systems:** Windows, Linux and Android, with mouse and keyboard, a gamepad, or touch controls made for the phone.
* **21 languages besides English**, the new menus and texts too. Machine-translated except Hungarian: corrections are welcome
  (`godot_d1_3d/texts/<language>.po`). Japanese, Korean and Chinese are written with a font of your system; a Linux without one needs a
  package such as `fonts-noto-cjk`.

### The Warlock

* **He fights with demons and pays with life.** One demon of his own goes with him to every level but Town and grows with him (new shapes at
  levels 15 and 30). With *Bind* he takes weakened demons of the level into his service. They hunt
  over your whole screen by themselves; a demon's head counts the bound ones (beside the life orb, on a phone at the top left). His own demon locks 20% of his life while it lives, every bound one 10%.
* **His spells cost life, not mana:** Blood Arrow from the start; Drain Life, Demonic Fury, Trade Places, Blood Ritual and Doom Serpents from
  his own five books. He pays for Blood Star with life too. He gets life back from his blows, from his own spells and from the hits of his demons.
* **Everything about him**, with all numbers and what changed in which version: [WARLOCK.md](WARLOCK.md).
* **With a flail he fights hand to hand:** it hangs on a chain, he swings it with both hands and strikes three enemies at once. His Vitality adds to the blow, more of it comes back as life, and *Demonic Fury* applies to him too.
* **He holds** staves, flails (with both hands) and two-handed unique swords, axes and mauls. Half of his Vitality counts towards what a weapon needs, but not towards what armor needs.
* **He cannot bind** animals and undead, the Butcher, Diablo, Na-Krul, or any monster that has a name or talks. A monster weak enough wears a
  red ring that beats. On leaving the level the bound ones stay behind, and when he comes back they are his again. He can have one bound, two from level 15 and three from level 30.
* Single player, with Diablo alone or with Hellfire. *Warlock Class* in the settings takes him out of the list of new heroes.

## Download and play

The packages are under [Releases](../../releases):

| System | Package | Needs |
|---|---|---|
| Windows, 64-bit | `...-windows.zip`: unpack it, start `DiabloDefinitiveEdition.exe` | Vulkan graphics card with its current driver. The program is not signed, so Windows may ask first ("More info", "Run anyway") |
| Linux, 64-bit | `...-linux.tar.gz`: unpack it, start `./DiabloDefinitiveEdition.x86_64` | Vulkan, glibc 2.35 or newer (Ubuntu 22.04, Debian 12 and later) |
| Android, arm64 | `...-android.apk` | Vulkan. Install a new version over the old one: removing the app removes your heroes too |

**Your game files.** On a PC the first start looks for `DIABDAT.MPQ` beside the program, in DevilutionX's and GOG's folders and among your
downloads; otherwise it asks. The files stay where they are, the game only remembers the place. On a phone it opens the file chooser and copies them. Hellfire's four files (`hellfire.mpq`,
`hfmonk.mpq`, `hfmusic.mpq`, `hfvoice.mpq`) can be added later.

**No Diablo yet?** *Download the Free Demo* on the first page fetches Blizzard's own demo of 1996 (about 50 MB): the Warrior or the Warlock, Town and
the first two levels of the Cathedral. It comes from Blizzard's server, or from a copy when that one does not answer, and only when you ask for it. The
demo is Blizzard's and not part of GDiablo or of its licence. On Android the game asks for access to the internet for this download only.

**Your heroes** are in `%APPDATA%\DiabloDefinitiveEdition` on Windows, in `~/.local/share/diasurgical/devilution` on Linux, and in the app's own
folder on Android. Leaving the app on a phone saves the game. *Export Hero* and *Import Hero* in the choice of heroes write one hero to a file
and take one in, from a phone to a PC or back. A hero that is replaced is kept in the folder `before_import`; the stash is not part of a hero.

This is a fan project in the making. The Windows package has so far been tested under Wine only; reports from real PCs are welcome under
[Issues](../../issues).

## Controls

### Keyboard and mouse

| Key | What it does |
|---|---|
| `G` | Legacy / Definitive Edition look |
| `F1`–`F8` | potion belt (its eight places are in the bag; the keys work with the bag closed too) |
| `1`–`4`, `F9`–`F12` | quick-cast; an empty `1`–`4` opens the Speedbook; with the Speedbook open, `1`–`4` binds the spell under the mouse |
| left click on a skill of the bar | casts it, at the nearest enemy |
| right click on a skill of the bar | opens the Speedbook for this place, and closes it again; a left click on a spell there puts it in the place |
| `S` | Speedbook, for the right mouse button |
| left / right button | walk, strike, pick up (the thing or its name) / cast |
| `Shift` + left / right button | strike / cast from where the hero stands |
| `C` `I` `B` `J`/`L` `M` | character, inventory, spellbook, quests, message log |
| `Tab` | the map: small in the corner, then big, then none; the arrow keys move the big one, `+` and `-` change its size |
| `Q` `W` `E` `T` | healing, mana, rejuvenation potion, town portal |
| mouse wheel | zoom |
| `Esc` | menu and options (light, effects, quality, sound) |

The keys can be changed: main menu → Settings → Keymapping.

There are no debug-only keys. A new one goes behind `D1DE_DEBUG_KEYS=1` and is listed here.

### Gamepad (Xbox names)

Left stick or d-pad walks, right stick moves the pointer. **B** attack / talk, **Y** open / pick up, **X** cast, **A** choose the spell,
**LB / RB** healing / mana potion, **LT / RT** character / inventory, left stick click: the map, as `Tab`. Hold **BACK** with A/B/X/Y for the four quick
spells, or with LT / RT for quests / spellbook. Hold **START** and press d-pad up for the game menu. Shops and options still need the mouse or
the keyboard.

### Touch

| Finger | What it does |
|---|---|
| Joystick, bottom left | walk; the ring round it is life (left) and mana (right) |
| Big button, bottom right | what its picture shows: attack, talk, open, pick up, take the stairs (where they lead stands at the top) or a checkpoint; hold it to go on attacking |
| Five skills round it | tap: cast at the nearest enemy; drag: aim; hold: choose another spell. The fifth, on top, is the spell of the PC's right mouse button |
| Potions, portal | drink; Town Portal |
| The tag beside the portal | the names of the things on the floor on and off |
| Top left | menu, bag, character |
| Bag, stash, shops | tap an item, its buttons do the rest |
| Small map | tap: the big map; how much is seen through both: Options, *Map Transparency* |
| Anywhere else | tap a monster, an item, a chest, a townsman, stairs; two fingers zoom |

## Building from the source

Everything is built on Linux.

```bash
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
./build_gdextension.sh                      # the DevilutionX core as a Godot extension
./run_d1_godot3d.sh                         # play from the source
./scripts/build_desktop.sh windows          # a package in build/<version>/ (or: linux)
./scripts/build_android.sh                  # the APK
```

* The Godot 4.8 editor goes to `tools/godot4/godot4`, a [godot-cpp](https://github.com/godotengine/godot-cpp) checkout for 4.8 to
  `godot-cpp-4.8/`. The first build downloads the core's libraries. SDL is not needed.
* Windows packages need `g++-mingw-w64-x86-64` and `libz-mingw-w64-dev`; Android needs the SDK with NDK r29. All packages need Godot's export
  templates.
* Your `DIABDAT.MPQ` goes to `~/.local/share/diasurgical/devilution/`.

```bash
./scripts/check_all.sh            # parse gate, engine-free test suites, source gates
./scripts/run_tests.sh --all      # with the suites that drive the engine (needs your game files)
```

How it works inside (threads, the bridge between the core and Godot, the renderers, the art made by code) is in
[CODEBASE_DOCUMENTATION.md](CODEBASE_DOCUMENTATION.md). In code and there the Definitive Edition look is called *Definitive*.

## Support

GDiablo is free and stays free: nothing in it is sold, locked or held back. If you like it, you can
[buy its maker a coffee](https://buymeacoffee.com/banyartibin). That is a present for the work on this project's own part; it buys nothing in the game.

## Credits and licences

* **[DevilutionX](https://github.com/diasurgical/devilutionX)** by the Diasurgical team and its contributors: the reverse engineered Diablo engine
  this game stands on. **The copy in `DevilutionX/` is modified:** SDL is out, it runs inside Godot, and the Warlock is new. It is under the
  [Sustainable Use License](DevilutionX/LICENSE.md): free of charge and for non-commercial use only. That goes for GDiablo as a whole.
* **GDiablo's own part** (the Godot project, the bridge, the tools, all the new art) is by banyartibi, under the same
  [Sustainable Use License](LICENSE.md): play it, change it, share it, free of charge and for non-commercial use.
* **[Godot Engine](https://godotengine.org)** (MIT).
* The other libraries and the font, with their licences: [LICENSES.txt](assets/LICENSES.txt).
* **Diablo and Hellfire** are the work and the trademarks of Blizzard Entertainment and their owners. GDiablo is a free fan project. It is not
  made, supported or approved by Blizzard Entertainment, and it is of no use without your own copy of the game.
