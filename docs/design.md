<p align="right"><a href="../README.md">← Back to docs</a></p>

# The design, and the decisions that shape it

**The first asymmetric game in the family.** The drivers cannot lose except to the clock; the runners cannot win except on the clock. Neither side can hurt the other's *position*: a driver cannot be killed and a runner cannot outrun a bus. The only thing either side can change is **the shape of the bowl between them**, which is why the crates are the game rather than scenery in it. Every decision below follows from that.

## Metres and seconds, not a genre's units

game-airdrift speaks a long-established community's units because its operators know them and its records must compare with theirs. Nothing here compares with anything, and a second set of units is a second place a ratio can drift. A bus does 22 m/s and the file says 22.

## The hammer cannot kill, and that is the runners' whole side

The obvious version gives the runners something to shoot the drivers with, and it is a deathmatch in a bowl: the buses and crates stop mattering and the round is decided by aim. The hammer changes the map instead: break the crate somebody is behind, shove one into a bus's line, open a path, close one. Every use is about geometry, the only thing a person on foot has against a vehicle.

It is deliberately **not** a `GSWeapon` and there is no gs-loadout: both are about choosing between things, and there is exactly one thing.

## Concrete blocks, so the last thirty seconds are a game

A round where every piece of cover can be removed ends the same way every time: the drivers flatten the crates and the runners have nowhere to be. A few blocks that cannot be broken or pushed are the floor under the round. They are the crate's `GSPropDef` with three fields different, and the suite asserts the design (data), not the code.

## No bunny hopping

Every other 3D game here turns auto-hop on, because their genres are about carrying speed. This one is about a top speed a bus beats comfortably: you **cannot** outrun it, so you put something between you and it. Measured: hopping on every landing is 5.23 m/s, slower than the 6.5 m/s run.

## Closing speed, never the bus's speed

A runner sprinting into a parked bus is not run over; nor is one running away from a bus reversing slower than them. Using the bus's own speed makes both kills, which reads as unfair in a way nobody can point at. Below `bus_lethal_speed` a runner is hurt in proportion and knocked away; above it they are gone. **Knocked away either way**: a bus passing through somebody and leaving them standing would look broken from every angle.

**Nothing above the roof is hit.** The bus hits whoever is in a generous sphere round its centre, and a sphere round a box wider than it is tall reaches over the top: a runner three crates up was killed by a bus driving along the foot of the stack. The roof is read off the bus's own collider (the art is a truck twice the hull's height, so the picture's number is wrong).

**gs-sim takes the whole bus turn.** `GSSimBuses.take_turns` finds which runners and props each bus reaches, breaks the props and calls the script only for a runner that was hit: `_bus_hit` and `is_loading` in `bfh_game_hazards.gd` are the two hooks a game can override. With no library no bus hits anybody.

**The bots' searches are gs-sim's, to the bit.** `GSSimBusPilot` (the drivers and the stuck clocks, one call a tick), `GSSimBusRoads` (`steer_around`, `floor_clear_at`), `GSSimBusStreets` (`bfh_route.gd`; the path search stays the engine's `AStarGrid2D`) and `GSSimBusLookout` (`bfh_game_lookout.gd`: the block ahead) give the script's own answer. There is no script version: with no library no bot drives. A game that overrides one of `ROADS_HOOKS`, `STREET_HOOKS` or `CHASE_HOOKS` is asked instead.

## Two sides, and gs-match must be told about both

`BfhGame.sides` is this game's answer to who is on which side, and gs-match's elimination rule counts survivors off its own teams. Keep them in step:

- gs-match's team setup lives in `_build_match` (the game's two teams, `force_balance` off, **`max_difference` 0**). `GSTeamManager.max_difference` defaults to 1 and refuses a join that puts one side more than one ahead; `force_balance = false` turns off the mover, not the refuser. A refused join is logged at ERROR.
- **A swap goes through `switch_team`**; flipping `sides` alone scored every later round on the old sides.
- A player who leaves leaves gs-match too.
- **A round with one side empty is an infinite loop**: elimination ends a round when a side has nobody alive, and a side with nobody at all satisfies that on the first tick.
- **Somebody has to be on foot, and only a person can be.** Bots only drive, and the module removes one that ends up on foot. So the first person on a server runs (`_side_for_new_player`), and a swap is skipped while nobody driving is a person (`_swap_sides`). Before, the first joiner of a dedicated server took a seat, a bot took the other, and the match sat in warmup for ever.

`headless_run` checks a 2-against-4 server and the round after a swap, the two shapes that show these; an exactly balanced four-player test shows neither.

## Seeds: one random manager per world

Two `GSRandomManager`s in one process fight over the registry name (the last to register wins), and two worlds in one process is the normal case here: a server and a client in one editor session, and every section of the suite. With it on, two worlds from one seed laid out different bowls. `_build_random` sets `register_as_service = false`; keep it off.

## What the addons gained

gs-props' notes listed both as deliberately absent; they were right about the boundary and wrong about the gap. Detail in [gs-props/docs/damage-and-carry.md](../../gs-props/docs/damage-and-carry.md).

- **`GSPropDamage`** holds hit points and decides when a prop breaks. It hurts nobody: a barrel *describes* its blast, and gs-combat's `explode()` turns that into hurt people.
- **`GSPropCarry`** is standing on a prop: riding it and pressing down on it. Outside the motor on purpose, because the motor's `GSFpsState.ground_id` is a local physics handle that is deliberately not part of the simulation.

## How the map grew

Each feature in [map.md](map.md) exists because the bowl had run out of something: the stacks (a turning circle, west), the hook (somewhere to lose a bus without crossing open floor), the tank farm (cover you cannot see through, east), the scaffold (height, made of crates so it is spent), the back yard and the stacks' second lane (covered ways to the height), and the colonnade (the drivers' empty quarter). Two halves of a bowl asking for different things is two things for a round to be about.

## The bowl vote

This game has no map files and no gs-map catalogue: its map is `BfhArena.build(radius)`. So the players vote between **bowls**, which are named radii (`game/bfh_bowls.gd`; see [map.md](map.md#minimum-radii)), over gs-vote (`game/bfh_vote.gd`, a `GSVoteDirector` over a `GSVoteListSource` of `BfhBowls.allowed`, narrowed by `bowl_ids`). The bowl is only ever rebuilt between rounds, so a ballot opens `bfh_vote_after` (20) seconds into every round (gs-vote's MANUAL trigger) and is applied at the round's end (`apply: END_OF_ROUND`), setting `BfhGame.next_bowl_id`, which the next round's start builds once (and drops, with a WARN, if the server no longer offers it). The module advances the director once a server tick (`self_advance` off, `round_based` on), calls `note_round_end` from `GSMatch.round_ended`, and starts the director over on every `round_began`; the warmup has no ballot. gs-vote's ROUND_END trigger would apply a choice one round late.

- **Rock the vote opens the ballot in the game, not in gs-vote.** Under MANUAL the director hands every opening to its host, a passed rock-the-vote included: without `BfhVote`'s handler on `director.clock.expired` (reason `rtv`), `!rtv` answered "Rocked. 1 of 1." and nothing opened. A rocked vote still waits for the round's end (`rtv_apply`): a wall moving through the people beside it is not a map change. `rtv_delay_sec` is 0, because gs-vote's two minutes are most of a round.
- The rebuild reaches clients as a BOWL event ([netcode.md](netcode.md#what-crosses)), and a client joining later gets the bowl in its HELLO as before, so `arena_radius` is still not a cvar: what changes the bowl is a round boundary, never a live setting.
- No time limit (`duration_sec` 0), the current bowl is on the ballot, no cooldown in plays. Bots do not vote, so a server of bots never opens one.
- gs-vote's commands (`vote`, `rtv`, `nominate`, …) are the module's, so `!vote 2` in chat reaches them through `_on_chat_command` as the player who typed it.
- The client shell draws the ballot from the `map_ballot` notice (`GSVoteBallotFeed` → `GSBallotPanel` down the right-hand side); nothing of it is in this game's client. `tools/shot.sh 8 ballot.png --ballot` draws the same panel from this game's own vote.
- `cfg/maps.yml` (gs-map's `GSMapRotationFile`, found through `--config`; `sv_map_rotation_file`, `bfh_rotation`, `bfh_maps_reload`) says which bowls rotate: the ballot, nominations and the pick for a round nobody voted on follow it, the map menu marks the others "(not in rotation)" and still loads them; no file rotates every bowl.
- An owner reshapes it in `user://cfg/buses_vote.json` or `game.yml`'s `metadata: bowl_vote:`, keyed as `GSVoteRules`; `{"enabled": false}` keeps the server's own bowl.

`examples/dedicated`'s "the bowl vote" drives it through the console as a player's chat would, through to the next round rebuilt in the voted bowl. Not yet tried in a browser.
