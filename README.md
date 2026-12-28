# Monkey War

A Gorilla Tag fan game: black monkeys against white monkeys on the Plains map, 5 v 5,
first team to 30 knockouts. You play on one team and bots fill the other nine places.

The monkeys are the game's own Ape model with new textures.

## Install

The APKs uploaded here were built **before** the war was added. To play it:

1. Open the game's project in Unity (6000.0.84f1), the version with the Ape and the Plains map.
2. Copy the `Assets/MonkeyWar` folder into the project's `Assets` folder.
3. Build to your headset as usual.

The war starts by itself. It looks for these objects, so don't rename them:
`Player`, `Right hand`, `Ape`, `Ape in the mirror`, `Plains`.

## Controls

| Button | Action |
| --- | --- |
| Right trigger | Shoot (hold for the AR) |
| Left trigger | Reload (empty guns reload by themselves) |
| B | Change gun: pistol, AR, RPG |
| Y | Change team |
| A / X / right stick | Restart / change animal / turn, as before |

## Changing things

- Ape textures: the pictures in `Assets/MonkeyWar/Resources/MonkeyWar`
- Gun damage, fire rate, ammo: `Weapons.cs`
- Team size, winning score, crates: top of `WarGame.cs`
- Bot aim, speed, reactions: top of `BotMonkey.cs`
