#pragma once
#include <cstdint>
#include <string>
#include <vector>
namespace policy {
inline std::string object_path(const std::string& full){auto i=full.find(' ');return i==std::string::npos?std::string{}:full.substr(i+1);}
inline bool relevant(const std::string& type) {
    const char* names[]={"A_ClientHPreviewManager","A_ClientHPreviewGroup","A_ClientHManager","A_HPerformer","SelectMoodPoseUI","HCard","PoseCard"};
    for(auto name:names)if(type.find(name)!=std::string::npos)return true;
    return false;
}
inline bool token(const std::string& s) {
    if(s.empty()||s.size()>64)return false;
    for(unsigned char c:s)if(!((c>='a'&&c<='z')||(c>='A'&&c<='Z')||(c>='0'&&c<='9')||c=='_'||c=='-'))return false;
    return true;
}
inline std::string quote(const std::string& s) {
    std::string r="\"";const char* hex="0123456789abcdef";
    for(unsigned char c:s){if(c=='"'||c=='\\'){r+='\\';r+=char(c);}else if(c<32){r+="\\u00";r+=hex[c>>4];r+=hex[c&15];}else r+=char(c);}
    return r+'"';
}
struct Budget {
    static constexpr uint64_t max_rows=20000,max_bytes=16*1024*1024;
    uint64_t rows{},bytes{},window{},in_window{},dropped{};
    bool allow(uint64_t now,size_t size,bool paired=false) {
        if(now/1000!=window){window=now/1000;in_window=0;}
        if(rows>=max_rows||bytes+size>max_bytes||(!paired&&in_window>=256)){++dropped;return false;}
        ++rows;bytes+=size;++in_window;return true;
    }
};
struct Nesting {
    uint64_t epoch{};uint32_t depth{};
    void begin(uint64_t e){if(epoch!=e){epoch=e;depth=0;}++depth;}
    void end(){if(depth)--depth;}
};
}
