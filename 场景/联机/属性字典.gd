extends Node
class_name 需要同步的属性

## 伪节点属性的类型名。写 "Node" 表示：两端传的是**节点标识**（int 或路径字符串），不是对象本身。
## 取值时用 双端物体查找逻辑.获取标识(节点) 转出去，写回时用 解析标识(流ID, 标识) 换回来。
## 空值统一传 null 或 ""（两者都会被解析成 null）。
const 类型_伪节点: String = "Node"

## 内置属性按维度分组（2d / 3d），自定义组件属性直接列在最外层
## 自定义属性的类名自带维度（如 移动组件_2D），所以不需要再分组
var 属性配置: Dictionary = {
	"2d": {
		"position": "Vector2",
		"rotation": "float",
		"modulate": "Color",
		"visible": "bool",
	},
	"3d": {
		"position": "Vector3",
		"rotation": "Vector3",
		"visible": "bool",
	},

	## ===== 自定义属性（不分维度）=====
	"移动组件_2D.正在移动": "bool",
	"移动组件_2D.正在跳跃": "bool",
	"移动组件_2D.当前跳跃段数": "int",
	"移动组件_2D.当前输入方向": "Vector2",

	"生命组件.当前血量": "float",
	"生命组件.最大血量": "float",
	"背包组件.items_sync": "Array",
	"背包组件.current_capacity": "float",
	"背包组件.max_capacity": "float",
}

## 取当前维度可同步的属性名列表：内置的按维度挑，自定义的全收
func 获取属性名列表(维度: String = "2d") -> Array:
	var 列表: Array = []
	if 属性配置.has(维度):
		列表.append_array(属性配置[维度].keys())
	for 键 in 属性配置.keys():
		if 键 == "2d" or 键 == "3d":
			continue
		列表.append(键)
	return 列表

## 取某个属性的类型；不在白名单里返回空字符串
func 获取类型(属性名: String, 维度: String = "2d") -> String:
	if 属性配置.has(维度) and 属性配置[维度].has(属性名):
		return str(属性配置[维度][属性名])
	return str(属性配置.get(属性名, ""))

func 获取默认值(属性名: String, 维度: String = "2d"):
	var 类型: String = 获取类型(属性名, 维度)
	match 类型:
		"Vector2": return Vector2.ZERO
		"Vector3": return Vector3.ZERO
		"Color": return Color.WHITE
		"float": return 0.0
		"int": return 0
		"bool": return false
		"String": return ""
		"Array": return []
		"Dictionary": return {}
		类型_伪节点: return null
		_: return null
