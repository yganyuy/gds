extends LineEdit

func _ready() -> void:
	text_changed.connect(修改账号密码)
	
func 修改账号密码(newname):
	ENT基础数据.A2_账号密码=newname
	print("修改账号密码",ENT基础数据.A2_账号密码)
