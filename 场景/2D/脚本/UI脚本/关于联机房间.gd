extends TextureButton

var 自身:Node=self




func 创建房间():
	ENT联机创建器.开放服务器()
	
	
	


func 加入房间():
	ENT联机创建器.加入服务器()
	
	
	
	




func _on_button_down() -> void:
	if 自身.name=="创建房间":
		创建房间()
	elif 自身.name=="加入房间":
		加入房间()
