extends Node
## C++ 中文测试：编辑器里对当前场景按 F6 即可运行
## 验证：中文类名、中文方法名、中文字符串在 GDScript ↔ C++ 之间是否正常

func _ready() -> void:
	var 调试器: 中文调试 = 中文调试.new()
	调试器.打印中文()
	print("从 C++ 取回：", 调试器.取中文())
