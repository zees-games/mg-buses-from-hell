extends "bfh_game_blocks.gd"
## What the stand-in drivers need of the game. How they steer, back off, line up for the ramp and get unstuck is gs-sim's
## `GSSimBusPilot`, asked by `bfh_game_lookout.gd`; without the library no bot drives.

const BfhArena := preload("bfh_arena.gd")
const BfhConfig := preload("bfh_config.gd")
const BfhTextures := preload("bfh_textures.gd")

@export var config: BfhConfig = null

var arena: BfhArena = null
var vehicles: GSVehicleSpawner = null
var ride: GSVehicleRide = null

## player id -> BfhPlayer.
var players: Dictionary = {}

## Gathers a tick's rows of the players and buses: who walks into the toys.
var _player_rows: Object = GSNativeHooks.make(&"GSSimPlayerRows", "nobody pushes a toy")

## gs-sim's `GSSimBusPilot`: every bot's driving and every bus's stuck and upside-down clocks. Null without the library.
var _pilot: RefCounted = GSNativeHooks.make(&"GSSimBusPilot", "no bot drives and no stuck bus is freed")

## Overridden by the game: the runner team.
func runners() -> Array[BfhPlayer]:
	return []

## Overridden by the game: whether the horn sounded.
func sound_horn(_player: BfhPlayer) -> bool:
	return false

## The preset a bot's numbers are taken relative to, so medium drives as before presets.
static var _MEDIUM: GSBotProfile = GSBotProfile.new()

## Releases every static resource the game holds, plus the family's shared caches, for a suite
## to call before quit(); after it the statics are unusable until the script reloads.
static func clear_cache() -> void:
	_MEDIUM = null
	BfhTextures.clear_cache()
	GSHumanoidFigure.clear_cache()
	GSHudPiece.clear_cache()
	GSMenuKit.clear_cache()
	GSPropBodyLook.clear_cache()
	GSPropModel.clear_cache()
	GSLog.clear_cache()
	GSRegistry.clear_cache()
