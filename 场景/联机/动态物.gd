extends Node
class_name 动态物

@export var 属于玩家: int = 0 ## 0=中立环境；大于0=房间名单里的第几个玩家（第1个是房主）
@export_enum("玩家未到时隐藏","玩家未到时保留") var 玩家未到时: int = 0 ## 0=隐藏（移出场景树），1=保留
@export_enum("动态物", "静态物") var 属于: int = 0
@export var 目标ID: int = -1 ## 固定操作ID，一般留 -1 自动分配
@export var debug:bool=true

func _ready() -> void:
	# 确保实体功能已初始化判断状态
	if 实体功能:
		实体功能.类型判断()
		
		# ★ 核心修复：如果当前是客户端 (2)，直接删掉父节点（本地静态占位物）！
		# 必须删，否则会和从服务端同步过来的真身产生幽灵重影、位置错乱。
		if 实体功能.服务还是客户 == 2:
			var 父节点 = get_parent()
			if 父节点:
				父节点.queue_free() # 干掉本地的假箱子
			queue_free() # 干掉自己
			return
			
	# 延迟到当前帧末尾执行，确保父节点已经安全进入场景树
	call_deferred("_处理初始化")

func _处理初始化() -> void:
	var 父节点 = get_parent()
	if 父节点 == null:
		queue_free()
		return

	# 1. 如果是静态物，直接销毁自身，什么都不做
	if 属于 == 1:
		queue_free()
		return

	# 2. 找到自己所属的数据流（物件 -> 物理空间 -> 数据流_子）
	var 流:数据流_子 = _找所属数据流()
	if 流 == null:
		push_error("★ [动态物] 找不到所属数据流: " + str(父节点.name))
		queue_free()
		return

	# 3. 决定归属 pid；属于玩家>0 时要等房间里真的出现那个人
	if 属于玩家 <= 0:
		父节点.set_meta("pid", -1)##中立/服务器所有
	else:
		##玩家没来时把它整个移出场景树：不参与物理、不跑代码、不渲染，等于不存在
		var 原父节点:Node = null
		var 原索引:int = 0
		if 玩家未到时 == 0 and 父节点.get_parent() != null:
			原父节点 = 父节点.get_parent()
			原索引 = 父节点.get_index()
			原父节点.remove_child(父节点)
		
		# 等房间名单里出现第 属于玩家 个人（名单按加入顺序，房主是第1个）
		while 流.在当前房间内的玩家.size() < 属于玩家:
			await 流.玩家名单变化
		
		var 名单:Array = 流.在当前房间内的玩家.keys()
		父节点.set_meta("pid", 名单[属于玩家 - 1])
		
		if 原父节点 != null:
			原父节点.add_child(父节点)##放回世界，位置/缩放等属性都还在原样
			原父节点.move_child(父节点, 原索引)
			_重新登记物理空间(父节点)##自定义物理空间不认"回来"的节点，必须重新登记
			if debug==true:
				print("★ [动态物] 放回世界：", 父节点.name, " pid=", 父节点.get_meta("pid"))
	
	# ★ 核心修复2：必须补全 scene_path，否则无法被场景同步
	if not 父节点.has_meta("scene_path"):
		if 父节点.scene_file_path != "":
			父节点.set_meta("scene_path", 父节点.scene_file_path)
		else:
			push_warning("★ [动态物] " + 父节点.name + " 没有场景路径，客户端将无法同步！请确保它是独立场景。")
	
	# 4. 推入队列转动态
	if 实体功能 and 实体功能.ID功能:
		实体功能.ID功能.加入ID分配栈(父节点, 目标ID, true)
	else:
		push_error("★ [动态物] 实体功能或 ID功能 未就绪: " + 父节点.name)
	
	# 5. 使命完成，组件自身销毁
	queue_free()

func _找所属数据流() -> 数据流_子:
	var 临时:Node = get_parent()
	while 临时 != null:
		if 临时 is 数据流_子:
			return 临时
		临时 = 临时.get_parent()
	return null

func _重新登记物理空间(节点:Node) -> void:
	#和 实体功能._执行生成 里一样的动作：向上找最近的物理空间并登记（2D/3D 都认）
	var 临时:Node = 节点.get_parent()
	while 临时 != null:
		if 临时.has_method("register_node"):
			临时.register_node(节点)
			return
		临时 = 临时.get_parent()
