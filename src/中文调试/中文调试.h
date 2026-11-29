#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/string.hpp>

namespace godot {

// 中文类名测试类：验证 MSVC 在 /utf-8 下能正常处理中文类名与中文字符串
class 中文调试 : public RefCounted {
    GDCLASS(中文调试, RefCounted)

protected:
    static void _bind_methods();

public:
    中文调试();
    ~中文调试();

    void 打印中文();
    String 取中文();
};

}
