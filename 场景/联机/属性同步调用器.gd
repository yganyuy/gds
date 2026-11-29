extends Node

@export var debug: bool = false
@export var 属性依赖覆盖: 属性同步的依赖 = null
signal 属性已同步(流ID: int, 物体ID: int, 数据: Dictionary)

func 属性同步(流ID: int, 物体ID: int, 数据: Dictionary) -> void:
	实体功能.类型判断()
	match 实体功能.服务还是客户:
		0: _执行同步(流ID, 物体ID, 数据)
		1: rpc("rpc同步属性", 流ID, 物体ID, 数据)
		2: pass

func 申请同步(流ID: int, 物体ID: int, 数据: Dictionary) -> void:
	if 实体功能.服务还是客户 == 2:
		rpc_id(1, "rpc请求同步属性", 流ID, 物体ID, 数据)
	else:
		属性同步(流ID, 物体ID, 数据)

@rpc("any_peer", "call_local", "reliable")
func rpc同步属性(流ID: int, 物体ID: int, 数据: Dictionary) -> void:
	_执行同步(流ID, 物体ID, 数据) 

@rpc("any_peer", "reliable")
func rpc请求同步属性(流ID: int, 物体ID: int, 数据: Dictionary) -> void:
	if 实体功能.服务还是客户 == 1:
		属性同步(流ID, 物体ID, 数据)

func _执行同步(流ID: int, 物体ID: int, 数据: Dictionary) -> bool:
	var 流 = 实体功能.数据流管理.获取数据流(流ID) # ★ 修改
	if 流 == null or 流.物体表 == null: 
		if debug: push_warning("[属性同步] 找不到流或物体表")
		return false
		
	var 物体 = 流.物体表.查找物体(物体ID)
	if 物体 == null: 
		if debug: push_warning("[属性同步] 找不到物体 ID=" + str(物体ID))
		return false
		
	var 依赖 = 属性依赖覆盖 if 属性依赖覆盖 != null else 实体功能.属性同步需要调用的节点
	if 依赖 == null: 
		if debug: push_warning("[属性同步] 依赖节点未设置")
		return false
	
	依赖.进行属性设置同步(物体, 数据)
	属性已同步.emit(流ID, 物体ID, 数据)
	return true

var 服务还是客户: int:
	get: return 实体功能.服务还是客户 if 实体功能 != null else 0
var 查找器:
	get: return 实体功能.查找器 if 实体功能 != null else null
