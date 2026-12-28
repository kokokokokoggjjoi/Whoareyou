# Monkey War

A Gorilla Tag fan game: black monkeys against white monkeys on the Plains map, 5 v 5,
first team to 30 knockouts. You play on one team and bots fill the other nine places.

The game is in `godot/`. It was rebuilt in Godot 4.7.2 from `HLP.apk`, using that game's own
models, map, textures and movement settings. It installs next to the original as its own app.

## Controls

| Button | Action |
| --- | --- |
| Three lines (left controller), or Y | Menu |
| Right trigger | Shoot (hold for the AR), or click in the menu |
| Left trigger | Reload (empty guns reload by themselves) |
| B | Change gun: pistol, AR, RPG |
| X | Change monkey: ape, frog, red panda |
| A | Back to your base |
| Right stick | Turn |

Run and jump by pushing off the ground with your hands.

The menu has: team, monkey, team size, bot difficulty, winning score, turning, restart and quit.
The match is paused while it is open.

## Changing things

- Guns: `godot/scripts/guns.gd`
- Bots: top of `godot/scripts/bot.gd`
- Movement: top of `godot/scripts/player.gd`
- Crates: `COVER` in `godot/scripts/land.gd` (then run `tools/build_assets.gd` again)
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
