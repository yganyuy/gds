extends Node2D

@export var 出生点2D坐标:Array[Vector2]=[]##可手动创建,也可以由出生点2D节点设置
signal 当有玩家进入时
signal 当创建房间时
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	ENT联机创建器.有人进来.connect(_当有玩家进入)
	ENT联机创建器.创建了房间.connect(_当创建房间)
	if ENT联机创建器.服务器是否开放:
		call_deferred("_当创建房间")

func _当有玩家进入(pid:int):
	当有玩家进入时.emit()

func _当创建房间():
	当创建房间时.emit()
