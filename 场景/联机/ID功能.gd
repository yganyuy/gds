extends Node
class_name ID功能_类

# ===== 涉及成员变量 =====
@export var 属性_黑名单表路径: String = "res://黑名单配置.json"
var 属性同步黑名单表: Dictionary = {}

var ID分配栈: Array = [] # 存放队列任务
var ID计数器: int = 0

func _ready() -> void:
	_初始化时()

func _初始化时() -> void:
	_加载黑名单表()
	
	# 开启主循环（20次/秒，处理批量静态物防卡顿）
	while true:
		await get_tree().create_timer(0.05).timeout 
		_处理队列()

# ===== 补充：加载黑名单表 =====
func _加载黑名单表() -> void:
	if 属性_黑名单表路径.is_empty() or not FileAccess.file_exists(属性_黑名单表路径):
		# 如果文件不存在，给一些默认的黑名单，防止踩坑
		属性同步黑名单表 = {"地图背景": true, "纯特效": true}
		return
		
	var 文件 = FileAccess.open(属性_黑名单表路径, FileAccess.READ)
	if 文件:
		var 解析结果 = JSON.parse_string(文件.get_as_text())
		if 解析结果 != null and 解析结果.has("rows"):
			for 节点名 in 解析结果["rows"].keys():
				属性同步黑名单表[节点名] = true
			print("★ [ID功能] 成功加载黑名单，共 ", 属性同步黑名单表.size(), " 项。")

# ===== 内部：队列处理 =====
func _处理队列():
	if ID分配栈.is_empty(): return
	var 本轮处理数 = 0
	while 本轮处理数 < 5 and not ID分配栈.is_empty():
		var 任务 = ID分配栈.pop_front()
		本轮处理数 += 1
		
		var 节点 = 任务["节点"].get_ref()
		if is_instance_valid(节点):
			# ★ 核心修复：因为 ID分配 内部会自动推断流对象，所以这里不需要传流对象
			ID分配(节点, 任务["挂载标志"], 0, 任务["目标ID"])

# ===== 1. 加入分配栈（适用于地图初始化时的批量静态物） =====
func 加入ID分配栈(节点: Node, 目标ID: int = -1, 挂载标志: bool = true):
	if 节点 == null: return
	ID分配栈.append({
		"节点": weakref(节点),
		"目标ID": 目标ID,
		"挂载标志": 挂载标志
	})

# ===== 2. 核心直接分配（适用于动态生成，立即发号） =====
# 流对象放最后，不传则自动通过节点向上查找
func ID分配(节点: Node, 挂载标志: bool = true, 分配深度: int = 0, 目标ID: int = -1, 流对象: 数据流_子 = null):
	if not is_instance_valid(节点): return
	
	# ★ 自动推断流对象
	if 流对象 == null:
		var 临时节点 = 节点.get_parent()
		while 临时节点 != null:
			if 临时节点 is 数据流_子:
				流对象 = 临时节点
				break
			临时节点 = 临时节点.get_parent()
	if 流对象 == null:
		push_error("★ [ID功能] 无法推断节点所属数据流: " + 节点.name)
		return

	# 1. 处理 ID
	if 目标ID == -1:
		ID计数器 += 1
		目标ID = ID计数器
		if 实体功能.服务还是客户 == 1:
			流对象.内部物体ID计数 = max(流对象.内部物体ID计数, ID计数器)
	else:
		ID计数器 = max(ID计数器, 目标ID)
	
	##排查用：同一条流里 ID 不能重复，最常见原因是 动态物.目标ID 和自动分配撞了
	if 流对象.物体表 != null and 流对象.物体表.查找物体(目标ID) != null:
		push_error("[ID功能] 流" + str(流对象.流ID) + " 里 ID=" + str(目标ID) + " 已被占用，本次会覆盖掉旧实体（检查 动态物.目标ID 是否和自动分配撞了）")

	# 2. 挂载 Meta
	节点.set_meta("id", 目标ID)
	节点.set_meta("lid", 流对象.流ID)
	##名字统一成 原名_ID；客户端重建时名字已经带好ID，别再拼一次
	var 基础名:String = str(节点.name).replace("_待分配", "")
	if 基础名.ends_with("_" + str(目标ID)):
		节点.name = 基础名
	else:
		节点.name = 基础名 + "_" + str(目标ID)
	
	# 3. 挂载同步器
	##黑名单按"改名前的名字"判，改完名就永远匹配不上了；用基础名当键
	if 挂载标志 and not 属性同步黑名单表.has(基础名):
		挂载属性同步器(节点, 分配深度, false, 目标ID)

	# 4. 加入物体表（核心！）
	if 流对象.物体表 != null:
		流对象.物体表.加入物体(节点, 目标ID)
	
	# 5. 触发信号
	实体功能.生成时.emit(节点, 流对象.流ID, 目标ID)

# ===== 3. 挂载属性同步器（完全独立） =====
func 挂载属性同步器(节点: Node, 分配深度: int = 0, 参考黑名单: bool = true, 目标ID: int = -1):
	if 实体功能.属性同步方式 != 2: return
	
	if 参考黑名单 and 属性同步黑名单表.has(节点.name):
		return

	var 目标列表: Array = []
	_收集节点(节点, 目标列表, 分配深度, 0)
	
	for n in 目标列表:
		if n.has_node("同步属性"): continue
		var 同步器 = 同步属性.new()
		n.add_child(同步器)
		同步器.name = "网络状态同步器_" + str(目标ID if n == 节点 else n.name)

# ===== 补充：递归收集节点（配合深度分配） =====
func _收集节点(当前节点: Node, 列表: Array, 允许深度: int, 当前深度: int):
	##判断一个东西是不是实体，就看它有没有 id 这个元数据；静态装饰不配挂同步器
	if 当前节点.has_meta("id"):
		列表.append(当前节点)
	
	# 如果允许深度是 0，或者达到了正数深度上限，就停止递归
	if 允许深度 == 0: return
	if 允许深度 > 0 and 当前深度 >= 允许深度: return

	for 子节点 in 当前节点.get_children():
		_收集节点(子节点, 列表, 允许深度, 当前深度 + 1)
