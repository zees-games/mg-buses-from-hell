extends GSGameNetLink

## This game's end of gs-game's wire: the node name and log channel both ends share.

const CHANNEL := "bfh.link"

## The node name both ends must use. It is the routing, so it is a constant.
const NODE_NAME := &"Buses"


func _init() -> void:
	channel = CHANNEL


static func attached_to(_parent: Node, p_bridge: Node, server: bool) -> Node:
	# new() and not a self-preload: a script holding itself is never freed at exit.
	var link := new()
	link.name = NODE_NAME
	link.bridge = p_bridge
	link.is_server = server
	return link
