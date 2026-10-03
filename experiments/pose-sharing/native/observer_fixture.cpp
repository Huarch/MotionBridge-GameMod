#include "spawn_policy.hpp"
#include <cassert>
#include <iostream>
static const void* expected[4];static void* expected_level;static bool expected_bool;static int calls;
static void* original(const void* c,const void* l,const void* r,const void* n,bool d,void* level) {
    assert(c==expected[0]&&l==expected[1]&&r==expected[2]&&n==expected[3]&&d==expected_bool&&level==expected_level);
    ++calls;return expected_level;
}
int main() {
    using spawn_policy::RawString;unsigned checks=0;
    auto verify=[&](bool value){assert(value);++checks;};
    verify(spawn_policy::shape(RawString{}));
    verify(!spawn_policy::shape({0,1,1}));
    verify(!spawn_policy::shape({10,-1,1}));
    verify(!spawn_policy::shape({10,2,1}));
    verify(!spawn_policy::shape({10,1,65537}));
    verify(spawn_policy::shape({10,8193,9000})); // shape valid; payload still not read
    auto frames=spawn_policy::frames("  void A_HPerformer::GenerateCharacter(int, int, int) | Line 0 | Col 0\r\n  void A_HPerformer::OnRep_CardID() | Line 0 | Col 0\r\nActor: hidden-private-description\r\nUnknownSection\r\n");
    verify(frames.size()==2);
    verify(frames.front().declaration=="void A_HPerformer::GenerateCharacter(int, int, int)");
    verify(frames.front().line==0&&frames.front().column==0);
    verify(std::string(spawn_policy::context_kind(frames))=="named_generate_character");
    frames=spawn_policy::frames("  void CreatePreview(int) | Line 12 | Col 5 Actor: MUST_NOT_EXPORT\n");
    verify(frames.size()==1&&frames[0].declaration.find("MUST_NOT_EXPORT")==std::string::npos);
    verify(std::string(spawn_policy::context_kind(frames))=="named_create_preview");
    frames.insert(frames.begin(),{"void Construct()",0,0});
    verify(std::string(spawn_policy::context_kind(frames))=="other_innermost_script_function");
    verify(spawn_policy::frames("No Angelscript Context").empty());
    verify(spawn_policy::frames("  void F() | Line -1 | Col 0\n").empty());
    verify(spawn_policy::frames("  void F() | Line 2147483648 | Col 0\n").empty());
    verify(spawn_policy::frames("  "+std::string(513,'a')+"() | Line 0 | Col 0\n").empty());
    verify(spawn_policy::frames(std::string(32769,'a')).empty());
    int32_t count{};verify(spawn_policy::decimal("128",count)&&count==128);
    verify(!spawn_policy::decimal("+1",count));verify(!spawn_policy::decimal("1x",count));
    unsigned char values[6]={1,2,3,4,5,6};
    for(unsigned i=0;i<4;++i)expected[i]=&values[i];expected_level=&values[5];
    for(bool flag:{false,true}) {expected_bool=flag;calls=0;auto* returned=spawn_policy::forward(original,expected[0],expected[1],expected[2],expected[3],flag,expected_level);verify(calls==1&&returned==expected_level);}
    verify(values[0]==1&&values[1]==2&&values[2]==3&&values[3]==4&&values[5]==6);
    std::cout<<"{\"schema\":\"fd-017-observer-fixtures/v1\",\"passed\":true,\"checks\":"<<checks<<",\"fixture_only\":true,\"game_abi_verified\":false,\"role_replacement_performed\":false}\n";
}
