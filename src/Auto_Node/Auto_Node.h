#ifndef AUTO_NODE_H
#define AUTO_NODE_H

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/core/object_id.hpp>

namespace godot {

class AutoNode : public RefCounted {
    GDCLASS(AutoNode, RefCounted)

private:
    // 核心：只存 8 字节的 ObjectID，不存裸指针
    ObjectID target_id;

protected:
    static void _bind_methods();

public:
    AutoNode();
    ~AutoNode();

    // 暴露给 GDScript 的 setter 和 getter
    void set_node(Node *p_node);
    Node *get_node() const;

    // 辅助方法：判断当前引用的节点是否有效
    bool is_valid() const;
};

}

#endif // AUTO_NODE_H