#pragma once
#include "formal_selection_state.hpp"
#include <cstdio>
#include <string>
// Host-owned serialization only. Missing observations have no fabricated keys.
// No UObject access, parameter reads or game-state mutation occurs here.
namespace formal_selection_json {
inline std::string serialize(const formal_selection::Observation& s,
                             formal_selection::Key current, uint64_t epoch) {
    const bool live=s.observed&&s.context.pointer&&current.pointer==s.context.pointer
        &&current.index==s.context.index&&current.serial==s.context.serial;
    std::string out="{\"schema\":\"fd-pose-selection-observation/v1\",\"status\":\"";
    out+=live?"observed":"notavailable";
    out+="\",\"observed\":";out+=live?"true":"false";
    out+=",\"trace_epoch\":"+std::to_string(epoch);
    if(live) {
        char pointer[32]{};
        std::snprintf(pointer,sizeof(pointer),"0x%llx",static_cast<unsigned long long>(current.pointer));
        out+=",\"generation\":"+std::to_string(s.generation)
            +",\"selection_call\":"+std::to_string(s.call)
            +",\"context\":{\"valid\":true,\"pointer\":\""+pointer
            +"\",\"index\":"+std::to_string(current.index)+",\"serial\":"+std::to_string(current.serial)+"}";
    }
    out+=",\"card_valid\":";out+=live&&s.card_valid?"true":"false";
    if(live&&s.card_valid)out+=",\"card_id\":"+std::to_string(s.card);
    out+=",\"selection_callback_observation_complete\":false,\"local_owner_verified\":false,\"formal_generation_bound\":false}";
    return out;
}
}
