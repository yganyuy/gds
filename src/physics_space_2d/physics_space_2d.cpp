#include "physics_space_2d.h"

namespace godot {

PhysicsSpace2D::PhysicsSpace2D() {
    space_rid = PhysicsServer2D::get_singleton()->space_create();
    PhysicsServer2D::get_singleton()->space_set_active(space_rid, true);
}

PhysicsSpace2D::~PhysicsSpace2D() {
    if (space_rid.is_valid()) {
        PhysicsServer2D::get_singleton()->free_rid(space_rid);
    }
}

void PhysicsSpace2D::_bind_methods() {
    ClassDB::bind_method(D_METHOD("get_space_rid"), &PhysicsSpace2D::get_space_rid);
    ClassDB::bind_method(D_METHOD("register_node", "node"), &PhysicsSpace2D::register_node);
}

void PhysicsSpace2D::_notification(int p_what) {
    if (p_what == NOTIFICATION_READY) {
        connect("child_entered_tree", callable_mp(this, &PhysicsSpace2D::_on_child_entered_tree));
        _propagate_enter_space(this);
    }
}

void PhysicsSpace2D::_on_child_entered_tree(Node *p_node) {
    if (p_node) {
        // ★ 传递 instance_id 的 uint64 值
        callable_mp(this, &PhysicsSpace2D::_deferred_enter_space)
            .call_deferred(static_cast<uint64_t>(p_node->get_instance_id()));
    }
}

void PhysicsSpace2D::_deferred_enter_space(uint64_t p_id) {
    // ★ 从 uint64 重建 ObjectID，并安全获取节点
    ObjectID oid(p_id);
    Node *p_node = Object::cast_to<Node>(ObjectDB::get_instance(oid));
    if (p_node) {
        _propagate_enter_space(p_node);
    }
}

void PhysicsSpace2D::register_node(Node *p_node) {
    _propagate_enter_space(p_node);
}

RID PhysicsSpace2D::get_space_rid() const {
    return space_rid;
}

void PhysicsSpace2D::_propagate_enter_space(Node *p_node) {
    if (!p_node) return;

    CollisionObject2D *collision_obj = Object::cast_to<CollisionObject2D>(p_node);
    if (collision_obj) {
        PhysicsServer2D::get_singleton()->body_set_space(collision_obj->get_rid(), space_rid);
    }

    TypedArray<Node> children = p_node->get_children();
    for (int i = 0; i < children.size(); i++) {
        Node *child = Object::cast_to<Node>(children[i]);
        
        if (Object::cast_to<PhysicsSpace2D>(child) && child != this) {
            continue;
        }
        
        _propagate_enter_space(child);
    }
}

} // namespace godot