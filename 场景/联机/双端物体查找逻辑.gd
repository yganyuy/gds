extends RefCounted
class_name 双端物体查找逻辑

## 双端通用的物体查找：**有 id 用 id，没有 id 用节点路径**。
##
## 设计约定（重要）：
##   1. 这里**只负责"找到"**，一句日志都不打。
##      解析失败怎么报、报什么话、要不要去重，全部由调用方自己负责
##      —— 因为三个调用方的"失败含义"完全不同（属性同步是正常容忍、删除是传错 ID、远程调用是要排查）。
##   2. 服务端和客户端共用同一套规则，不许各写一份。
##   3. 以后下沉 C++ 时，只替换这两个静态函数，调用点一行都不用动。
##
## 用法：
##   var 标识 = 双端物体查找逻辑.获取标识(节点)          # 发送端：拿到要发出去的标识
##   var 节点 = 双端物体查找逻辑.解析标识(流ID, 标识)     # 接收端：把标识还原成节点


## 发送端：有 meta("id") 就返回 int，否则返回节点路径字符串（形如 /root/场景2/地图1/机关3）
static func 获取标识(节点: Node) -> Variant:
	if 节点 == null:
		return ""
	if 节点.has_meta("id"):
		return int(节点.get_meta("id"))
	return str(节点.get_path())


## 接收端：按标识的类型分派，找不到就是 null（**不会**换另一种方式再试一次）
static func 解析标识(流ID: int, 标识) -> Node:
	if 标识 is int:
		var 流 = 实体功能.数据流管理.获取数据流(int(流ID))
		if 流 != null and 流.物体表 != null:
			return 流.物体表.查找物体(int(标识))
		return null
	elif 标识 is String:
		if (标识 as String).is_empty():
			return null
		var 场景树:SceneTree = 实体功能.get_tree()
		if 场景树 == null:
			return null
		## get_path() 给的是 /root 开头的绝对路径，从场景树根解析最稳
		var 节点:Node = 场景树.root.get_node_or_null(NodePath(标识))
		if 节点 == null:
			节点 = 实体功能.get_node_or_null(NodePath(标识))
		return 节点
	return null
