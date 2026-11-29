extends Node


func _ready() -> void:
	#实体转换完会发这个信号，那时 pid 一定已经写好
	实体功能.生成时.connect(_尝试设置)
	_尝试设置()

func _尝试设置(_物体 = null, _流ID = 0, _当前ID = 0):
	var 玩家节点:Node = get_parent()
	if 玩家节点 == null:
		return
	#pid 是动态物写的，可能比 _ready 晚；还没写就等下一个 生成时 再判
	if not 玩家节点.has_meta("pid"):
		return
	if ENT基础数据.A3_账号ID != 玩家节点.get_meta("pid"):
		return
	#借 autoload 的树：本节点可能已被动态物移出场景树，自己的 get_tree() 会是 null
	var 场景树:SceneTree = 实体功能.get_tree()
	var cxt = CXT.new()
	var 摄像头 = cxt.FIND(场景树.current_scene,"摄像头管理",-1,true)
	while 摄像头 == null:
		await 场景树.create_timer(0.1).timeout##等待类型设置
		摄像头 = cxt.FIND(场景树.current_scene,"摄像头管理",-1,true)
	摄像头.方式=1
	摄像头.目标缩放=0.7
	self.queue_free()
