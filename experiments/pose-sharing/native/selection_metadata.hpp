#pragma once
// Metadata only. No parameter-buffer argument is accepted by this collector.
#include <Unreal/UFunction.hpp>
#include <Unreal/FProperty.hpp>
#include <unordered_set>
#include <sstream>
#include <limits>
#include "card_id_policy.hpp"

namespace selection_meta {
using namespace RC::Unreal;
inline std::string hex64(uint64_t value) {
    std::ostringstream out; out << "0x" << std::hex << value; return out.str();
}
struct Report { std::string json; card_id_policy::Layout layout; };
template<class Readable, class Utf8, class Quote>
Report collect(UFunction* function, Readable readable, Utf8 utf8, Quote quote) {
    // Caller must first prove the exact live UObject/serial, function path, build,
    // bound game thread and active observer session. No setter is called here.
    if (!readable(uintptr_t(function), 0xe0)) throw std::runtime_error("selection_function_metadata_unreadable");
    const auto count = uint32_t(function->GetNumParms());
    const auto size = uint32_t(function->GetParmsSize());
    const auto returned = uint32_t(function->GetReturnValueOffset());
    const auto function_flags = uint32_t(function->GetFunctionFlags());
    card_id_policy::Layout layout{count,size,returned,false,{}};
    std::string properties = "[";
    std::unordered_set<FProperty*> seen;
    bool complete = true;
    uint32_t declared = 0, parameters = 0;
    auto* property = function->GetFirstProperty();
    while (property) {
        if (declared >= 64 || !readable(uintptr_t(property), 0x50) || !seen.insert(property).second) {
            complete = false; break;
        }
        auto type = property->GetClass();
        if (!type.IsValid()) { complete = false; break; }
        const auto name = utf8(property->GetName());
        const auto kind = utf8(type.GetName());
        const auto offset = int64_t(property->GetOffset_Internal());
        const auto element = int64_t(property->GetElementSize());
        const auto dimension = int64_t(property->GetArrayDim());
        const auto flags = uint64_t(property->GetPropertyFlags());
        const bool parm = !!(flags & uint64_t(CPF_Parm));
        const bool out = !!(flags & uint64_t(CPF_OutParm));
        const bool ret = !!(flags & uint64_t(CPF_ReturnParm));
        const bool ref = !!(flags & uint64_t(CPF_ReferenceParm));
        const bool span = offset >= 0 && element > 0 && dimension > 0
            && element <= 65535 && dimension <= 65535
            && element <= (65535 - offset) / dimension
            && offset + element * dimension <= size;
        if (declared++) properties += ',';
        properties += "{\"name\":" + quote(name) + ",\"type\":" + quote(kind)
            + ",\"offset\":" + std::to_string(offset) + ",\"element_size\":" + std::to_string(element)
            + ",\"array_dim\":" + std::to_string(dimension) + ",\"flags_hex\":" + quote(hex64(flags))
            + ",\"is_parameter\":" + (parm ? "true" : "false")
            + ",\"is_out\":" + (out ? "true" : "false") + ",\"is_return\":" + (ret ? "true" : "false")
            + ",\"is_reference\":" + (ref ? "true" : "false") + ",\"within_parms_size\":" + (span ? "true" : "false") + "}";
        if (parm) ++parameters;
        layout.properties.push_back({name,kind,offset,element,dimension,flags});
        property = property->GetNextFieldAsProperty();
    }
    properties += ']';
    layout.complete = complete;
    const bool confirmed = card_id_policy::exact(layout);
    std::string json = "\"schema\":\"fd-selection-function-metadata/v1\",\"function_flags_hex\":" + quote(hex64(function_flags))
        + ",\"num_parms\":" + std::to_string(count) + ",\"parms_size\":" + std::to_string(size)
        + ",\"return_value_offset\":" + std::to_string(returned) + ",\"property_count\":" + std::to_string(declared)
        + ",\"parameter_property_count\":" + std::to_string(parameters)
        + ",\"metadata_complete\":" + (complete ? "true" : "false")
        + ",\"card_id_layout_confirmed\":" + (confirmed ? "true" : "false")
        + ",\"local_selection_proven\":false,\"original_primary_proven\":false,\"properties\":" + properties;
    return {json,layout};
}
}
