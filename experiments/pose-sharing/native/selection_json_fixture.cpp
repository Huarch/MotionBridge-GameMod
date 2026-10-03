#include "selection_observation_json.hpp"
#include <iostream>
#include <cstdlib>
static void must(bool okay) {if(!okay)std::abort();}
int main() {
    formal_selection::Journal journal;
    const formal_selection::Key key{0x3,3,13};
    auto emit=[&](const char* name,uint64_t epoch,formal_selection::Key current) {
        auto text=formal_selection_json::serialize(journal.snapshot(epoch),current,epoch);
        must(text.find("null")==std::string::npos);
        std::cout<<"{\"case\":\""<<name<<"\",\"value\":"<<text<<"}\n";
    };
    emit("notavailable",1,{});
    must(journal.begin(1,99,key)==1);
    emit("observed_invalid_card",1,key);
    must(journal.confirm(1,1,true,482));
    emit("observed_valid_card",1,key);
    emit("stale_context_serial",1,{key.pointer,key.index,key.serial+1});
    emit("stale_context_index",1,{key.pointer,key.index+1,key.serial});
    emit("stale_context_pointer",1,{0x4,key.index,key.serial});
    emit("negative_context_index",1,{key.pointer,-1,key.serial});
    emit("negative_context_serial",1,{key.pointer,key.index,-1});
    emit("missing_context",1,{});
    emit("stale_epoch",2,key);
    must(journal.confirm(1,1,true,0));
    emit("valid_zero_card",1,key);
}
