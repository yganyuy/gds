extends Node

@export var 查找深度: int = -1
@export var 是否仅查找脚本名: bool = true
@export var 校验权限: bool = false
@export var debug: bool = false

signal 收到调用(物体: Node, 组件名: String, 函数名: String, 参数: Array, 请求者: int)
var _节点缓存: Dictionary = {}

# ★ 修改：使用数字作为传输模式参数
# 传输模式：1 = 可靠(默认), 0 = 不可靠, -1 = 不可靠有序
func 申请调用(物体ID: int, 组件名: String, 函数名: String, 参数: Array = [], 流ID: int = -1, 传输模式: int = 1) -> void:
	var ef = 实体功能
	if ef == null: return
	ef.类型判断()

	if 流ID == -1:
		流ID = _推断流ID(物体ID)
		if 流ID == -1:
			if debug: push_warning("[服务器调用] 无法推断流ID，请在参数最后显式传入")
			return

	match ef.服务还是客户:
		0: _本地执行(流ID, 物体ID, 组件名, 函数名, 参数, 0)
		1: _本地执行(流ID, 物体ID, 组件名, 函数名, 参数, multiplayer.get_unique_id())
		2: 
			# ★ 修改：根据传入的数字，走不同的 RPC 通道
			match 传输模式:
				1:
					rpc_id(1, "rpc_接收调用请求_可靠", 流ID, 物体ID, 组件名, 函数名, 参数)
				0:
					rpc_id(1, "rpc_接收调用请求_不可靠", 流ID, 物体ID, 组件名, 函数名, 参数)
				-1:
					rpc_id(1, "rpc_接收调用请求_不可靠有序", 流ID, 物体ID, 组件名, 函数名, 参数)
				_:
					# 兜底：如果瞎填别的数字，默认走可靠
					rpc_id(1, "rpc_接收调用请求_可靠", 流ID, 物体ID, 组件名, 函数名, 参数)

func _推断流ID(物体ID: int) -> int:
	if 实体功能.服务还是客户 == 2:
		return 实体功能.数据流管理.当前客户端流ID
	
	# ★ 直接调用 物体表_类 的接口，不需要任何类型判断
	var 所有流ID = 实体功能.数据流管理.数据流表.获取所有ID()
		
	for id in 所有流ID:
		var 流 = 实体功能.数据流管理.获取数据流(id)
		if 流 != null and 流.物体表 != null:
			if 流.物体表.查找物体(物体ID) != null:
				return id
	return -1

# ==========================================
# ★ 接收端：保持三通道分离
# ==========================================

@rpc("any_peer", "reliable")
func rpc_接收调用请求_可靠(流ID: int, 物体ID: int, 组件名: String, 函数名: String, 参数: Array) -> void:
	var ef = 实体功能 
	if ef == null or ef.服务还是客户 != 1: return
	_本地执行(流ID, 物体ID, 组件名, 函数名, 参数, multiplayer.get_remote_sender_id())

@rpc("any_peer", "unreliable")
func rpc_接收调用请求_不可靠(流ID: int, 物体ID: int, 组件名: String, 函数名: String, 参数: Array) -> void:
	var ef = 实体功能 
	if ef == null or ef.服务还是客户 != 1: return
	_本地执行(流ID, 物体ID, 组件名, 函数名, 参数, multiplayer.get_remote_sender_id())

@rpc("any_peer", "unreliable_ordered")
func rpc_接收调用请求_不可靠有序(流ID: int, 物体ID: int, 组件名: String, 函数名: String, 参数: Array) -> void:
	var ef = 实体功能 
	if ef == null or ef.服务还是客户 != 1: return
	_本地执行(流ID, 物体ID, 组件名, 函数名, 参数, multiplayer.get_remote_sender_id())

# ==========================================

func _本地执行(流ID: int, 物体ID: int, 组件名: String, 函数名: String, 参数: Array, 请求者: int) -> void:
	var ef = 实体功能
	if ef == null or ef.数据流管理 == null:
		if debug: push_warning("[服务器调用] 数据流管理器未初始化")
		return
		
	var 流 = ef.数据流管理.获取数据流(流ID)
	if 流 == null or 流.物体表 == null:
		push_warning("[服务器调用] 找不到流ID=" + str(流ID))
		return
	
	var 物体 = 流.物体表.查找物体(物体ID)
	if 物体 == null:
		push_warning("[服务器调用] 流" + str(流ID) + " 里找不到物体 ID=" + str(物体ID) + "；现有 ID：" + str(流.物体表.获取所有ID()))
		return

	if 校验权限:
		var pid = 物体.get_meta("pid", -1)
		if pid != 请求者:
			push_warning("[服务器调用] 请求者 %d 无权操作物体 %d（物体pid=%d）" % [请求者, 物体ID, pid])
			return

	var 目标 = _查找目标节点(物体, 组件名)
	if 目标 == null:
		push_warning("[服务器调用] 物体 " + str(物体.name) + " 上找不到组件 '" + 组件名 + "'（按脚本名找；请确认脚本文件名，而不是 class_name）")
		return

	if not 目标.has_method(函数名):
		push_warning("[服务器调用] 组件 " + 组件名 + " 上没有方法 '" + 函数名 + "'")
		return

	目标.callv(函数名, 参数)
	收到调用.emit(物体, 组件名, 函数名, 参数, 请求者)

func _查找目标节点(物体: Node, 组件名: String) -> Node:
	if 组件名 == "": return 物体

	var 缓存Key = str(物体.get_instance_id()) + "|" + 组件名
	if _节点缓存.has(缓存Key):
		var 缓存 = _节点缓存[缓存Key].get_ref()
		if is_instance_valid(缓存): return 缓存
		_节点缓存.erase(缓存Key)

	var ef = 实体功能
	var 找到: Node = null
	if ef != null and ef.查找器 != null:
		找到 = ef.查找器.FIND(物体, 组件名, 查找深度, 是否仅查找脚本名)
		
	if 找到 == null:
		找到 = 物体.get_node_or_null(组件名)

	if 找到 != null:
		_节点缓存[缓存Key] = weakref(找到)
	return 找到

func 清理物体缓存(物体: Node) -> void:
	if 物体 == null: return
	var 前缀 = str(物体.get_instance_id()) + "|"
	for k in _节点缓存.keys():
		if k.begins_with(前缀):
			_节点缓存.erase(k)
