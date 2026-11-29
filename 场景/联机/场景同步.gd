extends Node
class_name 场景同步
signal 场景同步完毕

# 接收端：根据标识查找父节点
func _解析父节点标识(流ID: int, 标识) -> Node:
	if 标识 is int:
		var 流 = 实体功能.数据流管理.获取数据流(流ID) # ★ 修改
		if 流 != null and 流.物体表 != null:
			return 流.物体表.查找物体(int(标识))
		return null
	elif 标识 is String:
		if 标识 == "": return null
		# 先尝试当作路径找
		var 节点 = get_node_or_null(NodePath(标识))
		if 节点 != null: return 节点
		# 找不到就去流里按名字找
		var 流 = 实体功能.数据流管理.获取数据流(流ID) # ★ 修改
		if 流 != null:
			return 流.find_child(标识, true, false)
	return null

# 服务端：发送场景映射
func 发送场景映射给客户端(接收者ID: int, 流ID: int):
	if 实体功能.服务还是客户 != 1: return
	
	var 流 = 实体功能.数据流管理.获取数据流(流ID) # ★ 修改
	if 流 == null: return
	
	var 原映射 = 流.物体表.获取所有物体的场景路径映射()
	var 新映射 = {}
	
	for ID in 原映射.keys():
		var 物体 = 流.物体表.查找物体(ID)
		if 物体 == null: continue
		
		var 父 = 物体.get_parent()
		var 父标识 = ""
		if 父 != null:
			if 父.has_meta("id"):
				父标识 = int(父.get_meta("id"))
			else:
				父标识 = str(父.name)
				
		新映射[ID] = 原映射[ID]
		新映射[ID]["父节点标识"] = 父标识
		新映射[ID].erase("父节点路径")

	rpc_id(接收者ID, "rpc_接收场景映射", 流ID, 新映射, 流.维度)

# 客户端：接收并重建场景
@rpc("any_peer", "call_local", "reliable")
func rpc_接收场景映射(流ID: int, 映射: Dictionary, 维度: int = -1):
	##维度：0=2D物理空间，1=3D物理空间，-1=不挂物理空间
	if 实体功能.服务还是客户 != 2: return
	
	实体功能.数据流管理.客户端创建数据流(流ID) # ★ 修改
	var 本流 = 实体功能.数据流管理.获取数据流(流ID)
	if 本流 != null:
		本流.挂载物理空间(维度)##建流时没挂空间，这里按服务端给的维度补挂，重建才有地方落
	var 排序后ID: Array = _拓扑排序(流ID, 映射)
	for ID in 排序后ID:
		var 流 = 实体功能.数据流管理.获取数据流(流ID) # ★ 修改
		if 流.物体表.查找物体(ID) != null:
			continue

		var 数据 = 映射[ID]
		var 路径 = 数据["路径"]
		var pid = 数据["pid"]
		var 场景 = load(路径)
		if 场景 == null: continue
		
		var 父标识 = 数据.get("父节点标识", "")
		var 实际父节点 = _解析父节点标识(流ID, 父标识)
		if 实际父节点 == null:
			实际父节点 = 流.物理空间 if 流.物理空间 != null else get_tree().current_scene
		##复用生成管线：设名/发号/物理隔离/入表/生成时信号 全在 _执行生成 里
		##客户端不挂属性同步器（它不采集），名字用服务端下发的那个
		实体功能._执行生成(流, 场景, 实际父节点, ID, pid, false, str(数据.get("名称","")))
	场景同步完毕.emit()

# 拓扑排序
func _拓扑排序(流ID: int, 映射: Dictionary) -> Array:
	var 剩余: Array = 映射.keys()
	var 已排: Array = []
	var 已就绪 := {}
	var 流 = 实体功能.数据流管理.获取数据流(流ID) # ★ 修改

	while 剩余.size() > 0:
		var 本轮: Array = []
		for ID in 剩余:
			var 父标识 = 映射[ID].get("父节点标识", "")
			var 可创建 := false
			if 父标识 is String:
				可创建 = true
			elif 父标识 is int:
				var 父ID = int(父标识)
				if 已就绪.has(父ID):
					可创建 = true
				elif 流 != null and 流.物体表.查找物体(父ID) != null:
					可创建 = true
			else:
				可创建 = true

			if 可创建:
				本轮.append(ID)

		if 本轮.size() == 0:
			for ID in 剩余: 已排.append(ID)
			break

		for ID in 本轮:
			已排.append(ID)
			已就绪[ID] = true
			剩余.erase(ID)

	return 已排

func 请求场景同步(流ID: int, 请求者ID: int):
	if 实体功能.服务还是客户 == 2:
		rpc_id(1, "rpc_请求场景映射", 流ID, 请求者ID)

@rpc("any_peer", "reliable")
func rpc_请求场景映射(流ID: int, 请求者ID: int):
	if 实体功能.服务还是客户 != 1: return
	发送场景映射给客户端(请求者ID, 流ID)
