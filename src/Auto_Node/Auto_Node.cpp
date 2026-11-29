#include "Auto_Node.h" // <--- 注意这里大小写要和文件名完全一致
#include <godot_cpp/core/class_db.hpp>

using namespace godot;

void AutoNode::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_node", "node"), &AutoNode::set_node);
    ClassDB::bind_method(D_METHOD("get_node"), &AutoNode::get_node);
    ClassDB::bind_method(D_METHOD("is_valid"), &AutoNode::is_valid);

    ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "Node", PROPERTY_HINT_NODE_TYPE, "Node"), "set_node", "get_node");
}

AutoNode::AutoNode() {
    target_id = ObjectID();
}

AutoNode::~AutoNode() {}

void AutoNode::set_node(Node *p_node) {
    if (p_node) {
        target_id = p_node->get_instance_id();
    } else {
        target_id = ObjectID();
    }
}

Node *AutoNode::get_node() const {
    if (target_id.is_valid()) {
        Object *obj = ObjectDB::get_instance(target_id);
        if (obj) {
            return Object::cast_to<Node>(obj);
        }
    }
    return nullptr;
}

bool AutoNode::is_valid() const {
    return get_node() != nullptr;
}