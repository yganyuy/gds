#include "中文调试.h"
#include <godot_cpp/variant/utility_functions.hpp>

using namespace godot;

void 中文调试::_bind_methods() {
    // 关键：不能直接写 D_METHOD("打印中文")。
    // StringName 没有 const char* 构造，会先隐式转成 String(const char*)，
    // 而那个构造是按 Latin-1 逐字节展开的，中文会变成乱码（æå°ä¸æ）。
    // 必须显式走 String::utf8。
    ClassDB::bind_method(StringName(String::utf8("打印中文")), &中文调试::打印中文);
    ClassDB::bind_method(StringName(String::utf8("取中文")), &中文调试::取中文);
}

中文调试::中文调试() {}
中文调试::~中文调试() {}

void 中文调试::打印中文() {
    // 中文字符串必须走 String::utf8
    // godot-cpp 的 String(const char*) 是按 Latin-1 逐字节展开的，
    // 直接传裸字面量会变成乱码（实测：c++æ¯æä¸­æ）
    UtilityFunctions::print(String::utf8("c++支持中文!!!"));
}

String 中文调试::取中文() {
    return String::utf8("C++ 中文类名编译正常，字符串也没乱码");
}
