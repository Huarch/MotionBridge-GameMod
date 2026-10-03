#pragma once
#include <cstdint>
#include <string>
#include <vector>
#include <limits>

namespace spawn_policy {
struct RawString { uintptr_t data{}; int32_t num{},capacity{}; };
static_assert(sizeof(RawString)==16);
inline bool shape(const RawString& v) {
    return v.num>=0 && v.capacity>=v.num && v.capacity<=65536
        && ((v.data==0 && v.num==0 && v.capacity==0) || (v.data && v.capacity>0));
}
struct ScriptFrame {std::string declaration;int32_t line{},column{};};
inline bool decimal(const std::string& s,int32_t& out) {
    if(s.empty()||s.size()>10)return false;uint64_t v=0;
    for(unsigned char c:s){if(c<'0'||c>'9')return false;v=v*10+c-'0';if(v>INT32_MAX)return false;}
    out=int32_t(v);return true;
}
inline std::vector<ScriptFrame> frames(const std::string& text) {
    std::vector<ScriptFrame> result;
    if(text.size()>32768)return result;
    size_t start=0;
    while(start<text.size() && result.size()<32) {
        auto end=text.find('\n',start);if(end==std::string::npos)end=text.size();
        auto row=text.substr(start,end-start);if(!row.empty()&&row.back()=='\r')row.pop_back();
        auto mark=row.find(" | Line "),col=row.find(" | Col ",mark==std::string::npos?0:mark+8);
        if(mark!=std::string::npos&&col!=std::string::npos) {
            auto first=row.find_first_not_of(" \t");
            if(first!=std::string::npos&&first<mark) {
                auto name=row.substr(first,mark-first);int32_t line{},column{};
                auto column_end=row.find_first_not_of("0123456789",col+7);
                auto column_text=row.substr(col+7,column_end==std::string::npos?std::string::npos:column_end-col-7);
                // Discard actor descriptions and every other suffix. Never dump
                // the raw formatted string or arbitrary stack memory.
                if(name.size()<=512 && name.find('(')!=std::string::npos
                    && name.find(')')!=std::string::npos
                    && decimal(row.substr(mark+8,col-mark-8),line)
                    && decimal(column_text,column))result.push_back({name,line,column});
            }
        }
        start=end+1;
    }
    return result;
}
inline const char* context_kind(const std::vector<ScriptFrame>& frames) {
    if(frames.empty())return "unresolved";
    // Actual 014 Desktop stacks prove innermost first; the prior semantic order inference was incorrect.
    const auto& text=frames.front().declaration;
    if(text.find("GenerateCharacter(")!=std::string::npos)return "named_generate_character";
    if(text.find("CreatePreview(")!=std::string::npos)return "named_create_preview";
    return "other_innermost_script_function";
}
template<class Function> inline auto forward(Function original,const void* c,const void* l,
    const void* r,const void* n,bool deferred,void* level) {
    return original(c,l,r,n,deferred,level);
}
}
