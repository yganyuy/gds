extends Node2D

var a:AutoNode=AutoNode.new()
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	a.Node=$"2D节点"


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
