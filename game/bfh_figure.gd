extends GSPlayerFigure

const BfhPaths := preload("bfh_paths.gd")
const BfhViewmodel := preload("bfh_viewmodel.gd")

## What somebody ELSE looks like: the family's default other player ([GSPlayerFigure]) in their own colours, with the
## hammer in the hand. Client side only. Carried by its player node rather than placed every frame: not top level, and
## the person measures its own speed ([member GSPlayerFigure.auto_animate]).

## Runners are drawn as a crowd, one of six ordinary people chosen by their id, so two runners standing together can
## be told apart: the family's own list.
static var RUNNER_ATLASES: Array[String] = ATLASES

## A driver on foot wears the uniform. Rare: a driver is drawn AS the bus for almost the whole round, but one whose bus
## is wrecked, or who is between seats, is on the other side from every runner near them and should not look like one.
static var DRIVER_ATLAS := BfhPaths.rebase("res://assets/kenney/characters/Textures/texture-j.png")

## The hammer in the right hand, or null when the figure holds nothing (a driver on foot).
var hammer: Node3D = null

## The hammer's size in the hand mount, which is itself [member GSHumanoidFigure.held_scale]
## times life size: this brings the drawn hammer back to about life size.
const HAMMER_SCALE := 0.6

var _holds_hammer: bool = false


func _init() -> void:
	top_level = false
	auto_animate = true
	channel = "bfh.figure"


## The hammer hung off the old person's hand and went with it: put back as it was.
func _built(_look_used: GSHumanoidLook) -> void:
	hammer = null
	hold_hammer(_holds_hammer)


## Puts the hammer in the right hand (and the arms in the melee hold), or takes it away. Kept over
## a rebuild.
func hold_hammer(on: bool) -> void:
	_holds_hammer = on
	if person == null:
		return
	if not on:
		if hammer != null and is_instance_valid(hammer):
			hammer.queue_free()
		hammer = null
		person.set_hold(GSHumanoidFigure.Hold.NONE)
		return
	person.set_hold(GSHumanoidFigure.Hold.MELEE)
	if hammer != null and is_instance_valid(hammer):
		return
	var hand := person.attachment(&"right_hand")
	if hand == null:
		return
	hammer = BfhViewmodel.build_hammer(hand, true)
	hammer.scale = Vector3.ONE * HAMMER_SCALE


## A hammer blow over whatever the legs are doing; an empty hand punches.
func swing() -> void:
	if person != null:
		person.swing()


func describe() -> Dictionary:
	var out := super()
	out["hammer"] = hammer != null
	return out
