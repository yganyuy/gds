extends SceneTree
func _initialize() -> void:
	var c:Callable = Callable(self, "_foo")
	print("--- 开始测 rpc_id ---")
	c.rpc_id(1)
	print("--- 没报错，说明能调（但这里没有 multiplayer 上下文，一般会报别的）---")
	quit()
func _foo() -> void: pass
