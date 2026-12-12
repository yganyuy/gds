extends Node

@export var 查找深度: int = -1
@export var 是否仅查找脚本名: bool = true
@export var 校验权限: bool = false
@export var debug: bool = false

signal 收到调用(物体: Node, 组件名: String, 函数名: String, 参数: Array, 请求者: int)
var _节点缓存: Dictionary = {}
## 排查用：同一个（流ID, 标识, 原因）只警告一次，避免刷屏
var _已警告: Dictionary = {}

# 传输模式：1 = 可靠(默认), 0 = 不可靠, -1 = 不可靠有序
## 物体标识：有 id 时是 int（走物体表），没有 id 时是节点路径字符串（静态物 / 本地手动挂载也能调）
## 寻址规则和属性同步完全一致，实现在 双端物体查找逻辑，这里不重复实现
func 申请调用(物体标识, 组件名: String, 函数名: String, 参数: Array = [], 流ID: int = -1, 传输模式: int = 1) -> void:
	var ef = 实体功能
	if ef == null: return
	ef.类型判断()

	if 流ID == -1:
		流ID = _推断流ID(物体标识)
		if 流ID == -1:
			_警告一次(-1, 物体标识, "无法推断流ID（路径标识请在参数里显式传 流ID）")
			return

	match ef.服务还是客户:
		0: _本地执行(流ID, 物体标识, 组件名, 函数名, 参数, 0)
		1: _本地执行(流ID, 物体标识, 组件名, 函数名, 参数, multiplayer.get_unique_id())
		2:
			# 根据传入的数字，走不同的 RPC 通道
			match 传输模式:
				1:
					rpc_id(1, "rpc_接收调用请求_可靠", 流ID, 物体标识, 组件名, 函数名, 参数)
				0:
					rpc_id(1, "rpc_接收调用请求_不可靠", 流ID, 物体标识, 组件名, 函数名, 参数)
				-1:
					rpc_id(1, "rpc_接收调用请求_不可靠有序", 流ID, 物体标识, 组件名, 函数名, 参数)
				_:
					# 兜底：如果瞎填别的数字，默认走可靠
					rpc_id(1, "rpc_接收调用请求_可靠", 流ID, 物体标识, 组件名, 函数名, 参数)

## 只有 int 标识能推断（要去物体表里翻）；路径标识请显式传 流ID
func _推断流ID(物体标识) -> int:
	if 实体功能.服务还是客户 == 2:
		return 实体功能.数据流管理.当前客户端流ID
	if not (物体标识 is int):
		return -1

	var 所有流ID = 实体功能.数据流管理.数据流表.获取所有ID()
	for id in 所有流ID:
		var 流 = 实体功能.数据流管理.获取数据流(id)
		if 流 != null and 流.物体表 != null:
			if 流.物体表.查找物体(int(物体标识)) != null:
				return id
	return -1

# ==========================================
# 接收端：保持三通道分离
# ==========================================

@rpc("any_peer", "reliable")
func rpc_接收调用请求_可靠(流ID: int, 物体标识, 组件名: String, 函数名: String, 参数: Array) -> void:
	var ef = 实体功能 
	if ef == null or ef.服务还是客户 != 1: return
	_本地执行(流ID, 物体标识, 组件名, 函数名, 参数, multiplayer.get_remote_sender_id())

@rpc("any_peer", "unreliable")
func rpc_接收调用请求_不可靠(流ID: int, 物体标识, 组件名: String, 函数名: String, 参数: Array) -> void:
	var ef = 实体功能 
	if ef == null or ef.服务还是客户 != 1: return
	_本地执行(流ID, 物体标识, 组件名, 函数名, 参数, multiplayer.get_remote_sender_id())

@rpc("any_peer", "unreliable_ordered")
func rpc_接收调用请求_不可靠有序(流ID: int, 物体标识, 组件名: String, 函数名: String, 参数: Array) -> void:
	var ef = 实体功能 
	if ef == null or ef.服务还是客户 != 1: return
	_本地执行(流ID, 物体标识, 组件名, 函数名, 参数, multiplayer.get_remote_sender_id())

# ==========================================

func _本地执行(流ID: int, 物体标识, 组件名: String, 函数名: String, 参数: Array, 请求者: int) -> void:
	var ef = 实体功能
	if ef == null or ef.数据流管理 == null:
		_警告一次(流ID, 物体标识, "数据流管理器未初始化")
		return
		
	var 流 = ef.数据流管理.获取数据流(流ID)
	if 流 == null or 流.物体表 == null:
		_警告一次(流ID, 物体标识, "找不到流")
		return
	
	var 物体 = 双端物体查找逻辑.解析标识(流ID, 物体标识)
	if 物体 == null:
		_警告一次(流ID, 物体标识, "找不到实物（ID 不在物体表里，或路径在本地不存在）")
		return

	if 校验权限 and not _有权操作(流, 物体, 请求者):
		_警告一次(流ID, 物体标识, "请求者 " + str(请求者) + " 无权操作这个物体")
		return

	var 目标 = _查找目标节点(物体, 组件名)
	if 目标 == null:
		_警告一次(流ID, 物体标识, "在 " + str(物体.name) + " 上找不到组件 '" + 组件名 + "'（按脚本名找，不是 class_name）")
		return

	if not 目标.has_method(函数名):
		_警告一次(流ID, 物体标识, "组件 " + 组件名 + " 上没有方法 '" + 函数名 + "'")
		return

	目标.callv(函数名, 参数)
	收到调用.emit(物体, 组件名, 函数名, 参数, 请求者)

## 权限判定：pid 是「账号ID」，请求者拿到的是「这次连接的编号（ENET 随机分配的）」，必须先换成账号ID 再比
## 放行规则：单机/房主本地调用 → 放行；pid == -1（服务器所有/中立物）→ 放行；否则必须同账号
func _有权操作(流, 物体: Node, 请求者: int) -> bool:
	if 请求者 == 0 or 请求者 == 1:
		return true
	var pid:int = int(物体.get_meta("pid", -1))
	if pid == -1:
		return true
	var 请求者账号:int = -1
	for 账号ID in 流.在当前房间内的玩家.keys():
		if int(流.在当前房间内的玩家[账号ID]) == 请求者:
			请求者账号 = int(账号ID)
			break
	if 请求者账号 == -1:
		return false
	return pid == 请求者账号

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

## 排查用：同一目标 + 同一原因只警告一次
func _警告一次(流ID: int, 物体标识, 原因: String) -> void:
	var 键:String = str(流ID) + "|" + str(物体标识) + "|" + 原因
	if _已警告.has(键): return
	_已警告[键] = true
	push_warning("[远程调用] " + 原因 + "：流" + str(流ID) + " 标识=" + str(物体标识))

func 清理物体缓存(物体: Node) -> void:
	if 物体 == null: return
	var 前缀 = str(物体.get_instance_id()) + "|"
	for k in _节点缓存.keys():
		if k.begins_with(前缀):
			_节点缓存.erase(k)
