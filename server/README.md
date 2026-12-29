# Playing over the internet without PlayFab

The game normally uses PlayFab for this, and then none of this is needed: see the main README. This is for people
who would rather run something of their own. It is only used when the game has no PlayFab title ID.

Headsets on the same Wi-Fi find each other without any of this. To play with someone in another house, both
headsets have to reach a small server that passes messages between them. This folder is that server. It keeps
nothing and knows nothing about the game: a host opens a room with a 6-digit code, others join with it, and
the room is gone when the host leaves.

## Putting it online

It runs anywhere that runs Node 20 or later and gives you an `https://` address. For example on
[Render](https://render.com), with your own account:

1. Choose **New**, then **Web Service**, and connect this GitHub repository.
2. Pick the branch that has this folder.
3. Root directory: `server`. Build command: `npm ci`. Start command: `node relay.js`.
4. Pick the free instance type and create it.
5. Open the address it gives you. It should say `Monkey War relay. 0 rooms open.`

[Render's free servers](https://render.com/docs/faq) go to sleep when nobody has used them for 15 minutes, and
take about a minute to wake up. The game waits for that, so the first person to make a room may wait a while for
their code.

## Telling the game about it

Put the address at the top of `godot/scripts/net.gd`, with `wss` in place of `https`:

```
const SERVER := "wss://your-server.onrender.com"
```

Then build the APK again, and everyone who plays needs that new one.

## Trying it on a computer

```
npm ci
npm test
npm start
```

`godot/tools/test_link.sh path/to/godot` starts it with four real copies of the game that join each other.
