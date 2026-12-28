# Monkey War

A Gorilla Tag fan game: black monkeys against white monkeys in the trenches, 5 v 5, first team
to 30 knockouts. You play on one team and bots fill the other nine places. Bots shoot from the
fire steps until a whistle blows, then go over the top. Contains blood and gore, which the menu
can turn off.

The game is in `godot/`. It was rebuilt in Godot 4.7.2 from `HLP.apk`, using that game's own
models, map, textures and movement settings. It installs next to the original as its own app.

## Controls

| Button | Action |
| --- | --- |
| Grip (hold) | Grab a gun, magazine, slide or front grip. Let go to drop it |
| Trigger | Shoot the gun in that hand, or click in the menu (right hand) |
| A or B (right hand), X (left hand) | Drop the magazine of the gun in that hand |
| Three lines (left controller), or Y | Menu |
| Right stick | Turn |

Your rifle is over your right shoulder, your pistol is on your right hip and fresh magazines
are on your left hip. Let go of a gun at a free place on your body to put it away. Either hand
can hold any gun.

To reload, drop the magazine, take a new one from your left hip, push it into the gun, then
grab the slide (on the rifle, the handle at the back), pull it back and let go. For the RPG,
push a rocket from your hip into the front of the tube.

Dead monkeys drop their guns, and spare guns lie on the tables in the back trench.
Run, jump and climb by pushing off things with your hands.

The menu has: team, team size, bot difficulty, winning score, turning, grip (hold or tap), gore,
back to base, restart and quit. The match is paused while it is open.

## Changing things

- Guns: `godot/scripts/guns.gd`
- Bots: top of `godot/scripts/bot.gd`
- Movement: top of `godot/scripts/player.gd`
- Trenches, craters and wire: top of `godot/tools/build_trenches.gd`, then run it
- Gun models: `godot/tools/build_guns.gd`, then run it
- Blood: `godot/scripts/gore.gd`
- Ape textures: the `Ape_*` pictures in `godot/assets`

## Testing and building

```
godot --headless --path godot --import
godot --headless --path godot --script tools/test_game.gd
godot --headless --path godot --export-release Quest raw.apk
python godot/tools/quest_apk.py raw.apk HLP.apk debug.keystore MonkeyWar.apk
```

`Assets/MonkeyWar` is an earlier version of the war for the original Unity project. It has
never been run, and the APK doesn't use it.
