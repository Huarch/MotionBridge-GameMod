#pragma once
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>
namespace card_id_policy {
struct Property { std::string name,type; int64_t offset{},element{},dimension{}; uint64_t flags{}; };
struct Layout { uint32_t num{},size{},returned{}; bool complete{}; std::vector<Property> properties; };
inline bool exact(const Layout& layout) {
    if (!layout.complete || layout.num != 1 || layout.size != 4 || layout.returned != 65535 || layout.properties.size() != 1) return false;
    const auto& field = layout.properties.front();
    return (field.name == "CardID" || field.name == "CardId") && field.type == "IntProperty" && field.offset == 0
        && field.element == 4 && field.dimension == 1 && (field.flags & 0x80u)
        && !(field.flags & (0x100u | 0x400u | 0x08000000u));
}
struct Result { bool copied{},valid{}; int32_t value{}; const char* reason{}; };
template<class Readable>
Result read(const Layout& layout, const void* params, Readable readable) {
    if (!exact(layout)) return {false,false,0,"unverified_layout"};
    const auto address = reinterpret_cast<uintptr_t>(params);
    if (!address || address > UINTPTR_MAX - sizeof(int32_t) || !readable(address,sizeof(int32_t)))
        return {false,false,0,"unreadable_params"};
    int32_t id{}; std::memcpy(&id,params,sizeof(id));
    if (id < 0) return {true,false,0,"negative_card_id"};
    return {true,true,id,"read"};
}
}
