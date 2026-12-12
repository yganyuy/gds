extends LineEdit
@export var 要修改的数据流:Node=null

func 修改目标数据流  (目标房间号:String):##bata
	if 要修改的数据流!=null:
		要修改的数据流.数据流id=目标房间号.to_int()
