# Monkey War

A Gorilla Tag fan game: black monkeys against white monkeys in the trenches. You play on one
team, alone or with up to 7 friends, and bots fill the other places, up to 7 v 7. Contains blood and gore, which the menu can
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

## Playing together

Up to 8 people can be in a room. Everyone needs the same version of the game. The two boards to the left of
your scores do it all:

- **PLAY ONLINE**: puts you in a room with other people who pressed it. If there isn't one, you get a room of
  your own for the next person to find. Anyone with the game can end up in it.
- **MAKE A ROOM**: a room only for people who have its code, which comes up on the board beside it.
- **Joining with a code**: type it and push JOIN. It can take up to 20 seconds. Codes with 6 numbers work from
  anywhere, codes with 5 only on the same Wi-Fi.
- **On the same Wi-Fi**: rooms show up on the board by themselves. Push one. This needs no internet.
- **NEXT NAME** changes what others see over your head. Names come from a list, so nobody can type a rude one.

PLAY ONLINE and 6-number codes need PlayFab, which has to be set up once: see
[Setting up PlayFab](#setting-up-playfab).

Pick teams as usual. Whoever made the room sets the rules in their menu and starts the war, and bots fill
the empty places. You can join in the middle of a war. The menu doesn't pause a shared war, and has LEAVE
ROOM. If someone leaves, a bot takes over. If the host leaves, everyone goes back to their own lobby.

The host's headset runs the bots and decides who was hit, so the person with the best Wi-Fi should make the
room. There is no voice chat.

## Setting up PlayFab

[PlayFab](https://playfab.com) is Microsoft's service for games. Here it signs people in, keeps the list of rooms, and
introduces headsets to each other.

1. Make an account at [developer.playfab.com](https://developer.playfab.com) and create a title (their word for a game).
2. Copy the **Title ID** from the title's card, or from Settings. It's a few letters and numbers.
3. Put it between the quotes after `const TITLE :=` at the top of `godot/scripts/playfab.gd`, and build the game again.

The Title ID isn't a secret. The **secret key** on the same site is: never put it in the game or in this repository.

If the board says PLAYFAB ISN'T LETTING THIS GAME SIGN UP NEW PLAYERS, look in the title's Settings, under API
Features, for a setting that stops new players being created, and turn it off.

Good to know:

- PlayFab only makes the introductions. After that the headsets talk straight to each other, which is fast and costs
  nothing, but it means their internet addresses are visible to the others in the room.
- The game signs in with a random number it makes up, and sends no names or email addresses. Rooms carry the monkey name
  from the list.
- Two people on very strict networks (some schools, offices and mobile internet) can't reach each other directly.
  The board says so. A TURN server fixes that: add its address to `ICE` at the top of `godot/scripts/online.gd`.
- To ban someone, find them under Players in PlayFab. The board tells them.
- The relay in `server/` is another way to do codes without PlayFab. It's only used when there is no Title ID.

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
match is paused while it is open, unless you're playing with friends, and settings are saved.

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
- How hands meet walls and the ground: `godot/scripts/paw.gd`
- Playing together: `godot/scripts/net.gd` for who tells whom what, `link.gd` for getting it there on the same
  Wi-Fi, `playfab.gd` and `online.gd` for getting it there over the internet, `pose.gd` for how others move, and `friend.gd` for what you see of them. If you change what's sent, raise `VERSION`
- Ape textures: the `Ape_*` pictures in `godot/assets`

## Testing and building

```
godot --headless --path godot --import
godot --headless --path godot --script tools/test_game.gd              # everything, or for one part:
godot --headless --path godot --script tools/test_game.gd -- battle    # lobby moving menu guns things arms gore battle flags stand
godot --headless --path godot --script tools/test_net.gd               # three games playing together, or for one part:
godot --headless --path godot --script tools/test_net.gd -- war        # lobby fight things coming war rubbish
godot --headless --path godot --script tools/test_hands.gd             # hands against walls: rest run trench fast turn wall climb lobby
godot/tools/test_online.sh path/to/godot                               # rooms and codes, against a pretend PlayFab
godot/tools/test_link.sh path/to/godot                                 # four copies over a real network. VIA=playfab for PlayFab
godot --headless --path godot --export-release Quest raw.apk
python godot/tools/quest_apk.py raw.apk HLP.apk debug.keystore MonkeyWar.apk
```

The connections use [webrtc-native](https://github.com/godotengine/webrtc-native) 1.2.2, in `godot/addons`, with its licences.
Only the parts for Quest and 64-bit Linux are included. To open the project on Windows or a Mac, unpack the whole
download there.

`Assets/MonkeyWar` is an earlier version of the war for the original Unity project. It has
never been run, and the APK doesn't use it.
