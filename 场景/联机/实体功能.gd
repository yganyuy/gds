extends Node
class_name 生成物体

var 是联机么: bool = false
@export var 网络管理器: 联机创建器 = null
@export var 数据流管理: 数据流管理器_类 = null 
@export var 属性同步需要调用的节点: 属性同步的依赖 = null
@export var 属性同步方式: int = 2
@export var 场景同步器: 场景同步 = null
@export var ID功能: ID功能_类 = null #  接入 ID 功能

var 服务还是客户: int = 0##0=单机,1=服务端,2=客户端 
var 查找器: CXT = CXT.new()

@warning_ignore("unused_signal")
signal 生成时(生成物, 流ID, 当前ID)##这*玩意儿别删 ID功能得用了 !

func _ready():
	# 1. 挂载场景同步器
	if 场景同步器 == null:
		场景同步器 = 场景同步.new()
		场景同步器.name = "场景同步" 
		add_child(场景同步器)
	
	# 2. 挂载数据流管理器（解决相互依赖，将其收编为子节点）
	if 数据流管理 == null:
		数据流管理 = 数据流管理器_类.new()
		数据流管理.name = "数据流管理器"
		add_child(数据流管理)
		
	# 3. 挂载 ID功能
	if ID功能 == null:
		ID功能 = ID功能_类.new()
		ID功能.name = "ID功能"
		add_child(ID功能)
		
	# 4. 其他依赖获取
	if get_parent() == get_tree().root:
		if 网络管理器 == null: 网络管理器 = ENT联机创建器
		if 属性同步需要调用的节点 == null: 属性同步需要调用的节点 = 属性设置需要的依赖
	
	类型判断()

func 类型判断():
	if 网络管理器 != null: 是联机么 = true
	if 是联机么:
		if not 网络管理器.服务器是否开放 and not 网络管理器.客户端是否开放: return
	if 网络管理器 != null and 网络管理器.ENET.get_unique_id() == 1:
		服务还是客户 = 1
	else:
		服务还是客户 = 2

# ============ 寻址工具（全项目唯一实现，属性同步等系统都复用它）============
## 有 id 就用 id（两端路径不同也没事），没有 id 就用节点路径（本地手动挂载的也能跑）
func 获取物体标识(节点) -> Variant:
	if 节点 == null: return ""
	if 节点.has_meta("id"): return int(节点.get_meta("id"))
	return str(节点.get_path())

func 解析物体标识(流ID: int, 标识) -> Node:
	if 标识 is int:
		var 流 = 数据流管理.获取数据流(流ID)
		if 流 != null and 流.物体表 != null:
			return 流.物体表.查找物体(int(标识))
		return null
	elif 标识 is String:
		if (标识 as String).is_empty(): return null
		##get_path() 给的是 /root 开头的绝对路径，从场景树根解析最稳
		var 节点 = get_tree().root.get_node_or_null(NodePath(标识))
		if 节点 == null:
			节点 = get_node_or_null(NodePath(标识))
		return 节点
	return null

# ============ 生成接口 ============
func 生成物体(生成素材:PackedScene=null, 目标节点:Node=null, 挂载属性同步器:bool=true, 申请者的ID:int=-1, 流ID:int=-1)->int:
	print(生成素材,申请者的ID)
	类型判断()
	
	##排查用：把"生成不了"的原因分开说清，别都归到"无法推断流ID"
	if 生成素材 == null:
		push_error("[生成失败] 生成素材(PackedScene)为空")
		return 0
	if 目标节点 == null:
		push_error("[生成失败] 目标节点为空，实体没有地方挂")
		return 0
	
	# 自动推断流ID
	if 流ID == -1:
		var 临时节点 = 目标节点
		while 临时节点 != null:
			if 临时节点 is 数据流_子:
				流ID = 临时节点.流ID
				break
			临时节点 = 临时节点.get_parent()
		
		if 流ID == -1 and 服务还是客户 == 2:
			流ID = 数据流管理.当前客户端流ID
			
		if 流ID == -1:
			push_error("[生成失败] 无法推断流ID：目标节点 '" + str(目标节点.get_path()) + "' 的父链里没有 数据流_子（实体必须挂在 数据流_子/物理空间 下面）")
			return 0

	var 流 = 数据流管理.获取数据流(流ID)
	if 流 == null: 
		push_error("生成失败：找不到流ID " + str(流ID))
		return 0
	
	if 是联机么 and 服务还是客户 != 0:
		if 服务还是客户 == 2:
			var pid = ENT基础数据.A3_账号ID if 申请者的ID == -1 else 申请者的ID
			rpc请求生成.rpc_id(1, 流ID, 生成素材.resource_path, 获取物体标识(目标节点), pid, 挂载属性同步器)
			return -1 
		elif 服务还是客户 == 1:
			var pid = ENT基础数据.A3_账号ID if 申请者的ID == -1 else 申请者的ID
			# ★ 直接执行生成，拿回分配的 ID
			var 分配ID = _执行生成(流, 生成素材, 目标节点, -1, pid, 挂载属性同步器)
			# 只发给"本流名单里的人"，跨房间的收不到（以前 rpc() 是全场广播）
			for 账号ID in 流.在当前房间内的玩家:
				var peer:int = int(流.在当前房间内的玩家[账号ID])
				if peer <= 1: continue##0=离线标记，1=房主本机
				rpc_id(peer, "rpc同步生成", 流ID, 生成素材.resource_path, 获取物体标识(目标节点), 分配ID, pid, 挂载属性同步器)
			return 分配ID
	elif 服务还是客户 == 0:
		# 单机模式
		return _执行生成(流, 生成素材, 目标节点, -1, 0, false)
	return 0

func 删除物体(ID: int, 流ID: int = -1):
	# 客户端的宽容：自动使用当前客户端流ID
	if 流ID == -1 and 服务还是客户 == 2:
		流ID = 数据流管理.当前客户端流ID
	
	# 服务端的严谨：如果不传流ID，直接报错并终止！
	if 流ID == -1:
		push_error("★ [删除失败] 服务端/单机调用删除物体时，必须显式传入 流ID！物体ID: " + str(ID))
		return

	var 流 = 数据流管理.获取数据流(流ID)
	if 流 == null:
		push_error("★ [删除失败] 找不到流ID: " + str(流ID))
		return

	if 服务还是客户 == 0 or 服务还是客户 == 1:
		_执行删除(流ID, ID)
		if 是联机么: 
			## 只发给本流名单里的人
			for 账号ID in 流.在当前房间内的玩家:
				var peer:int = int(流.在当前房间内的玩家[账号ID])
				if peer <= 1: continue##0=离线标记，1=房主本机
				rpc_id(peer, "rpc同步删除", 流ID, ID)
	elif 服务还是客户 == 2:
		rpc_id(1, "rpc请求删除", 流ID, ID)

# ============ 底层生成逻辑 ============
# ★ 这里现在极其干净，只负责实例化、挂载树、物理隔离
func _执行生成(流: 数据流_子, 生成素材: PackedScene, 目标节点: Node, ID: int, pid: int, 挂载属性同步器: bool, 名称: String = "") -> int:
	if 生成素材 == null or 目标节点 == null: return -1
	var 生成物 = 生成素材.instantiate()
	
	if 名称 != "":
		生成物.name = 名称##客户端重建时用服务端下发的名字，不用场景根名
	生成物.set_meta("scene_path", 生成素材.resource_path)
	生成物.set_meta("pid", pid)
	生成物.set_meta("lid", 流.流ID) 
	生成物.name = str(生成物.name) + "_待分配"
	
	目标节点.add_child(生成物)
	
	# 注册物理隔离
	var 临时节点 = 目标节点
	var 物理空间节点 = null
	while 临时节点 != null:
		if 临时节点.has_method("register_node"):##2D/3D 的物理空间都提供这个方法，不写死类型
			物理空间节点 = 临时节点
			break
		临时节点 = 临时节点.get_parent()
		
	if 物理空间节点 != null and 物理空间节点.has_method("register_node"):
		物理空间节点.register_node(生成物)
		#print("★ [物理隔离] 已将动态生成的 ", 生成物.name, " 塞入独立物理空间")
		
	# ★ 核心：把发号、挂同步器、入表全扔给 ID功能
	ID功能.ID分配(生成物, 挂载属性同步器, 0, ID, 流)
	
	return 生成物.get_meta("id")

func _执行删除(流ID: int, ID: int) -> bool:
	var 流 = 数据流管理.获取数据流(流ID)
	if 流 != null and 流.物体表 != null:
		var 物体 = 流.物体表.查找物体(ID)
		if 物体 != null:
			物体.queue_free()
			return true
		##排查用：删不掉时把这条流现有的 ID 列出来，最常见的原因是把 pid 当成 id 传了
		push_warning("[删除物体] 流" + str(流ID) + " 里没有 ID=" + str(ID) + " 的实体；现有 ID：" + str(流.物体表.获取所有ID()))
	return false

# ============ RPC 网络同步 ============
@rpc("any_peer", "reliable")
func rpc同步生成(流ID: int, 素材路径: String, 目标节点标识, ID: int, pid: int, 挂载属性同步器: bool):
	if 服务还是客户 == 1: return
	var 流 = 数据流管理.获取数据流(流ID)
	if 流 == null: return
	var 目标节点 = 解析物体标识(流ID, 目标节点标识)
	if 目标节点 == null: return
	
	流.内部物体ID计数 = max(流.内部物体ID计数, ID) 
	_执行生成(流, load(素材路径), 目标节点, ID, pid, 挂载属性同步器)

@rpc("any_peer", "reliable")
func rpc请求生成(流ID: int, 素材路径: String, 目标节点标识, pid, 挂载属性同步器: bool):
	if 服务还是客户 == 2: return
	var 流 = 数据流管理.获取数据流(流ID)
	if 流 == null: return
	var 目标节点 = 解析物体标识(流ID, 目标节点标识)
	if 目标节点 == null: return
	
	# 服务端处理客户端的生成请求
	var 分配ID = _执行生成(流, load(素材路径), 目标节点, -1, pid, 挂载属性同步器)
	## 只发给本流名单里的人
	for 账号ID in 流.在当前房间内的玩家:
		var peer:int = int(流.在当前房间内的玩家[账号ID])
		if peer <= 1: continue##0=离线标记，1=房主本机
		rpc_id(peer, "rpc同步生成", 流ID, 素材路径, 目标节点标识, 分配ID, pid, 挂载属性同步器)

@rpc("any_peer", "reliable")
func rpc同步删除(流ID: int, ID: int):
	if 服务还是客户 != 1: _执行删除(流ID, ID)

@rpc("any_peer", "reliable")
func rpc请求删除(流ID: int, ID: int):
	if 服务还是客户 != 1: return
	删除物体(ID, 流ID)
