extends LineEdit

func _ready() -> void:
	text_changed.connect(修改账号名称)
	
func 修改账号名称(newname):
	ENT基础数据.A1_账号名称=newname
	print("修改账号名称",ENT基础数据.A1_账号名称)
