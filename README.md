# Blob Arena

A multiplayer blob-eating arena in a single HTML file, with rooms, mines and power-ups.
Supabase provides the multiplayer (Realtime) and the global leaderboard (Postgres with
row-level security). No accounts, no build step. Without Supabase configured it still
runs fully offline against bots.

## Run

Open `index.html` in any modern browser, or deploy the repository as a static site.

## How to play

- **Mouse** — your blob follows the cursor
- **Space** — split your blob toward the cursor (surprise-attack smaller blobs)
- **W** — eject a bit of mass: feed someone, slim down, or shoot a mine

Eat food pellets and smaller blobs to grow. Blobs 25% heavier than you can eat you.
Green spiky viruses pop any blob bigger than they are into many pieces.
Split pieces recombine after a cooldown. Big blobs move slower and slowly lose mass.

**Mines** (red, spiky, blinking) go off when a blob of mass 35 or more touches them, or
when a pellet shot with W hits them. The blast reaches everything inside the faint ring:
each cell loses 35% of its mass, most of it scattered as pellets anyone can grab, and is
thrown outwards. Small blobs can hide among mines; big ones can be blown up from a
distance by a well-aimed shot.

**Power-ups** appear around the map and last a few seconds:

| | Effect |
|---|---|
| ⚡ Speed boost | move 50% faster |
| 🛡️ Shield | cannot be eaten, immune to mine blasts |
| 🧲 Food magnet | pick up food from much further away |
| ×2 Double food | every food pellet counts twice |

An **event feed** in the bottom-left corner reports who ate whom, who set off a mine and
who joined or left the room.

**Score** = your current total mass. Touch devices: drag to steer, on-screen SPLIT / FEED.

## Rooms (Supabase Realtime)

The menu lists four public rooms with live player counts, a solo mode, and a button that
creates a private room: its code goes into the page address (`?room=CODE`), so sharing
the link invites people straight into it.

How it works:

- **One Realtime channel per room.** Presence tells every client who is there. The client
  that has been in the room longest is the host and runs the room's bots; when it leaves,
  the next one takes the same bots over.
- **Every blob has exactly one owner.** Your browser simulates your blob, so steering is
  instant. About 8 times a second each client broadcasts its own blobs; everyone else
  eases them towards the last reported position.
- **The owner decides when its blob is eaten** and tells the eater's owner how much mass
  to add. Nobody else can remove your cells.
- **The map is never sent.** Food, viruses, mines and power-ups are placed by a seeded
  function of (room code, object index, generation). Clients only broadcast "object i
  moved on to generation g", and the host repeats the full list of generations every few
  seconds for late joiners and to repair anything a dropped message left out of step.
- A second channel, the lobby, uses Presence only, for the per-room player counts.

Limits worth knowing: rooms are public Realtime channels and clients trust each other,
so this is built for friendly play, not for resisting cheaters. Each client sends up to
8 messages a second, so how many rooms can run at once depends on the project's Realtime
quota. A room is capped at 8 players in the lobby.

## Global leaderboard (Supabase Postgres)

There is no sign-up and no sign-in. Each browser keeps a random secret; when a run ends
the game calls the `record_run` Postgres function with it, and the database stores only
the secret's SHA-256 next to the player's best score. The "World best" panel reads the
top scores and updates live through Realtime; the death screen shows your world rank.

The `leaderboard` table has row-level security with a read-only policy and no
insert/update policies, so the only way to write is `record_run`, which updates only the
row matching the caller's secret and never lowers a best score. The hash column is not
readable through the API. Scores are still reported by the browser, so a determined
player can submit a fake one within the allowed range, and nothing stops someone from
adding rows under new secrets; the server does not replay the game.

## Supabase setup

1. Create a Supabase project.
2. Run the files in `supabase/migrations/` in order (SQL editor, or `supabase db push`).
   The first one creates an earlier, sign-in based version of the board that is no
   longer used; the second creates `leaderboard` and `record_run`.
3. Put the project URL and its publishable (anon) key in `SUPABASE_URL` / `SUPABASE_KEY`
   at the top of the `<script>` in `index.html`.

Rooms need no database objects, only step 3.

## What existed before the hackathon

The single-player game (simulation, bots, rendering, self-test) was written in July 2026.
Everything else was built during the hackathon: the Supabase leaderboard, multiplayer
rooms, mines and power-ups.

## Self-test

Open `index.html?test=1` to run the built-in test suite. It drives the simulation and
checks eating, splitting, merging, viruses, mines, power-ups, death and respawn, and it
feeds the game the messages another client would send to check the multiplayer logic
(remote blobs, eating across clients, shared objects, host hand-over). The Supabase
connection stays off during the test. Results appear as an overlay and in the page
title (`SELFTEST-PASS` / `SELFTEST-FAIL`).

Headless check:

```
msedge --headless=new --disable-gpu --virtual-time-budget=60000 --dump-dom "file:///<path>/index.html?test=1"
```

## Tuning

All gameplay and network constants (world size, food density, bot counts, mine blast,
power-up durations, room size, send rate) are at the top of the `<script>` in `index.html`.
