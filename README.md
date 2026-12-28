# Monkey War

A Gorilla Tag fan game: black monkeys against white monkeys in the trenches. You play on one
team and bots fill the other places, up to 7 v 7. Contains blood and gore, which the menu can
turn off.

The game is in `godot/`. It was rebuilt in Godot 4.7.2 from `HLP.apk`, using that game's own
models, map, textures and movement settings. It installs next to the original as its own app.

## The lobby

You start in a hollow tree stump, and come back to it after every match. Push the buttons with
your hands:

- **GAMEMODES**: war is the only one for now. Push START, or go through the door marked TO THE WAR.
- **PICK YOUR TEAM**: black or white.
- **NEXT HAT**, beside the mirror: tries on the hats you've unlocked.

Your rank and scores are on the wall. You can also climb out over the back wall and look around.

In war, bots shoot from the fire steps until a whistle blows, then go over the top. The first team
to the winning score wins.

Two more gamemodes, capture the flags and last stand, are finished but switched off. To put them on
the board, add `FLAGS` or `STAND` to `OPEN` at the top of `godot/scripts/modes.gd`.

## Controls

| Button | Action |
| --- | --- |
| Grip (hold) | Grab a gun, magazine, slide, front grip, grenade, banana or the machine gun |
| Trigger | Shoot, pull a grenade's pin, or click in the menu |
| A or B (right hand), X (left hand) | Drop the magazine of the gun in that hand |
| Three lines (left controller), or Y | Menu |
| Right stick | Turn |

Run, jump and climb by pushing off things with your hands. Punches hurt too.

Your rifle is over your right shoulder, your pistol on your right hip, ammo on your left hip,
grenades on your chest and a shovel on your lower back. "Gun hand" in the menu swaps the sides.
Let go of a gun at a free place on your body to put it away, or anywhere else to drop it.

Reloading:

- **Pistol, rifle, SMG**: drop the magazine, push a new one in, pull the slide back and let go.
- **Sniper**: the same, and work the bolt after every shot. Hold the scope to your eye to use it.
- **Shotgun**: push shells in underneath, two at a time, and pump it after every shot.
- **RPG**: push a rocket into the front of the tube.

Bullets leave holes that bleed down the fur, bodies go limp, and big hits take off heads and arms.
A direct hit from a rocket leaves only pieces. Put a hand in blood and it leaves prints. "Gore" in
the menu turns all of that off.

Dead monkeys drop their guns. Spare guns, grenades and bananas (they heal you) lie on the tables
in the back trench. Five knockouts without dying earns a red smoke canister, which calls down
artillery where you throw it. Points raise your rank, and ranks unlock hats.

The menu also has back to lobby, team, team size, bot difficulty, winning score, time of day,
turning, dark edges when moving, gun hand, grip (hold or tap), volume, gore, hat and scores. The
match is paused while it is open, and settings are saved.

## Changing things

- Guns: `godot/scripts/guns.gd`
- Bots: top of `godot/scripts/bot.gd`
- Movement: top of `godot/scripts/player.gd`
- Trenches, craters and wire: top of `godot/tools/build_trenches.gd`, then run it
- Gun models: `godot/tools/build_guns.gd`, then run it
- Gamemodes: `godot/scripts/modes.gd`
- Lobby: `godot/scripts/lobby.gd`, and `godot/tools/build_lobby.gd` for the stump (then run it)
- Ranks and hats: top of `godot/scripts/record.gd`
- Sky, rain and times of day: `godot/scripts/weather.gd`
- Sounds: `godot/tools/build_sounds.py`, then run it. Smoke, cloud and blood pictures: `build_pictures.py`
- Blood and wounds: `godot/scripts/gore.gd`, and `rig.gd` for the ones on the fur. Limp bodies:
  `ragdoll.gd`. Torn-off pieces: `godot/tools/build_gore.gd`, then run it
- How the arms and hands move: `godot/scripts/rig.gd`
- Ape textures: the `Ape_*` pictures in `godot/assets`

## Testing and building

```
godot --headless --path godot --import
godot --headless --path godot --script tools/test_game.gd              # everything, or for one part:
godot --headless --path godot --script tools/test_game.gd -- battle    # lobby moving menu guns things arms gore battle flags stand
godot --headless --path godot --export-release Quest raw.apk
python godot/tools/quest_apk.py raw.apk HLP.apk debug.keystore MonkeyWar.apk
```

`Assets/MonkeyWar` is an earlier version of the war for the original Unity project. It has
never been run, and the APK doesn't use it.
