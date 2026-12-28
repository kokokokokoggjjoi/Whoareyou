# ClimbBase: Monkey War

Black monkeys against white monkeys, 5 v 5, first team to 30 knockouts.
You fight on one team and bots fill the other nine places.

## Install

`ClimbBase.apk` is the **old build without the war in it**. To play the war:

1. Open the ClimbBase project in Unity (it was made with 6000.0.84f1).
2. Copy the `Assets/MonkeyWar` folder into the project's `Assets` folder.
3. Build to your headset as usual.

The war starts by itself. It looks for the objects ClimbBase already has (`Player`, `Head`,
`Left controller`, `Right controller`, `Right hand`, `Floor`), so don't rename those.

## Controls

| Button | Action |
| --- | --- |
| Right trigger | Shoot (hold for the AR) |
| B | Change gun: pistol, AR, RPG |
| X | Reload (empty guns reload by themselves) |
| Y | Change team |
| A / right stick | Restart / turn, as before |

## Changing things

- Gun damage, fire rate, ammo: `Weapons.cs`
- Team size, winning score, crates: top of `WarGame.cs`
- Bot aim, speed, reactions: top of `BotMonkey.cs`
- Colors and models: `Models.cs`
