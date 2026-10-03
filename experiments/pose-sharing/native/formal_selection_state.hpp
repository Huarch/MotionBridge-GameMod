#pragma once
#include <cstdint>
#include <limits>
// Host-owned observation only. Does not read params, UObjects or write game state.
namespace formal_selection {
struct Key {uintptr_t pointer{};int32_t index{},serial{};};
struct Observation {uint64_t epoch{},generation{},call{};Key context{};bool observed{},card_valid{};int32_t card{};};
struct Journal {
    Observation value{};
    uint64_t begin(uint64_t epoch,uint64_t call,Key context) {
        if(value.epoch!=epoch)value={epoch};
        if(!epoch||!call||!context.pointer||context.index<0||context.serial<0
            ||value.generation==uint64_t(std::numeric_limits<int64_t>::max())) {value.observed=false;value.card_valid=false;return 0;}
        ++value.generation;value.call=call;value.context=context;value.observed=true;value.card_valid=false;value.card=0;
        return value.generation;
    }
    bool confirm(uint64_t epoch,uint64_t generation,bool valid,int32_t card) {
        if(!value.observed||!generation||value.epoch!=epoch||value.generation!=generation)return false;
        value.card_valid=valid&&card>=0;value.card=value.card_valid?card:0;return value.card_valid;
    }
    Observation snapshot(uint64_t epoch) const {return value.observed&&value.epoch==epoch?value:Observation{};}
};
}
