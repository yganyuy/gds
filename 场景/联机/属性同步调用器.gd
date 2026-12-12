extends Node

@export var debug: bool = false
@export var 属性依赖覆盖: 属性同步的依赖 = null
signal 属性已同步(流ID: int, 物体标识, 数据: Dictionary)

## 排查用：同一个（流ID, 标识）只警告一次，避免刷屏
var 已警告: Dictionary = {}

## 物体标识：有 id 时是 int（两端路径不同也不影响），没有 id 时是节点路径字符串
## 规则由 实体功能.获取物体标识 / 解析物体标识 统一决定，这里不重复实现
func 属性同步(流ID: int, 物体标识, 数据: Dictionary) -> void:
	实体功能.类型判断()
	match 实体功能.服务还是客户:
		0: _执行同步(流ID, 物体标识, 数据)
		1:
			## 服务端自己先应用：改成定向发送后，服务端不会再收到自己的包
			_执行同步(流ID, 物体标识, 数据)
			## 只发给"本流名单里的人"，跨房间的收不到（以前 rpc() 是全场广播）
			var 流 = 实体功能.数据流管理.获取数据流(流ID)
			if 流 != null:
				for 账号ID in 流.在当前房间内的玩家:
					var peer:int = int(流.在当前房间内的玩家[账号ID])
					if peer <= 1: continue##0=离线标记，1=房主本机
					rpc_id(peer, "rpc同步属性", 流ID, 物体标识, 数据)
		2: pass

func 申请同步(流ID: int, 物体标识, 数据: Dictionary) -> void:
	if 实体功能.服务还是客户 == 2:
		rpc_id(1, "rpc请求同步属性", 流ID, 物体标识, 数据)
	else:
		属性同步(流ID, 物体标识, 数据)

@rpc("any_peer", "reliable")
func rpc同步属性(流ID: int, 物体标识, 数据: Dictionary) -> void:
	_执行同步(流ID, 物体标识, 数据) 

@rpc("any_peer", "reliable")
func rpc请求同步属性(流ID: int, 物体标识, 数据: Dictionary) -> void:
	if 实体功能.服务还是客户 == 1:
		属性同步(流ID, 物体标识, 数据)

func _执行同步(流ID: int, 物体标识, 数据: Dictionary) -> bool:
	var 流 = 实体功能.数据流管理.获取数据流(流ID) # ★ 修改
	if 流 == null or 流.物体表 == null: 
		_警告一次(流ID, 物体标识, "找不到流或物体表")
		return false
		
	var 物体 = 实体功能.解析物体标识(流ID, 物体标识)
	if 物体 == null: 
		_警告一次(流ID, 物体标识, "解析不到实体（ID 不在物体表里，或路径在本地不存在）")
		return false
		
	var 依赖 = 属性依赖覆盖 if 属性依赖覆盖 != null else 实体功能.属性同步需要调用的节点
	if 依赖 == null: 
		_警告一次(流ID, 物体标识, "依赖节点未设置")
		return false
	
	依赖.进行属性设置同步(物体, 数据)
	属性已同步.emit(流ID, 物体标识, 数据)
	return true

## 排查用：同一目标只警告一次
func _警告一次(流ID: int, 物体标识, 原因: String) -> void:
	var 键:String = str(流ID) + "|" + str(物体标识)
	if 已警告.has(键): return
	已警告[键] = true
	push_warning("[属性同步] " + 原因 + "：流" + str(流ID) + " 标识=" + str(物体标识))

## 新玩家加入时用：把这条流下所有 同步属性 的当前值打包，定向发给他（不广播）
## 必须在"场景映射"之后调用，否则客户端还没有实体可写
func 发送全量属性给(接收者: int, 流ID: int) -> void:
	if 实体功能.服务还是客户 != 1: return
	var 流 = 实体功能.数据流管理.获取数据流(流ID)
	if 流 == null: return
	var 快照:Dictionary = {}
	##从流开始遍历（不能用物体表，静态物不在表里）
	for 节点 in 流.find_children("*", "", true, false):
		var 同步器:同步属性 = 节点 as 同步属性
		if 同步器 == null: continue
		var 数据:Dictionary = 同步器.取全量数据()
		if 数据.is_empty(): continue
		快照[同步器.物体标识] = 数据
	if 快照.is_empty(): return
	rpc_id(接收者, "rpc应用属性快照", 流ID, 快照)

@rpc("any_peer", "reliable")
func rpc应用属性快照(流ID: int, 快照: Dictionary) -> void:
	if 实体功能.服务还是客户 == 1: return
	for 标识 in 快照.keys():
		_执行同步(流ID, 标识, 快照[标识])

var 服务还是客户: int:
	get: return 实体功能.服务还是客户 if 实体功能 != null else 0
var 查找器:
	get: return 实体功能.查找器 if 实体功能 != null else null
