#pragma once
#include <cstdint>
#include <cstddef>
#include <stdexcept>
#include <cmath>
#include <cstring>
#include <vector>
namespace host_values {
struct Header {uintptr_t data{};int32_t num{},capacity{};};
static_assert(sizeof(Header)==16);
inline void require(bool good,const char* error){if(!good)throw std::runtime_error(error);}
inline bool shape(Header h,int32_t limit) {
 return h.num>=0&&h.capacity>=h.num&&h.capacity<=65536&&h.num<=limit&&(!h.num||h.data)&&(!h.capacity||h.data)&& (h.data||h.capacity==0);
}
inline size_t extent(size_t offset,size_t width,size_t container) {
 require(width&&offset<=container&&width<=container-offset,"property outside typed extent");return offset;
}
inline bool boolean(uint8_t byte,uint8_t field_mask,uint8_t byte_mask) {
 require(field_mask&&byte_mask&&!(byte_mask&~field_mask)&&(field_mask==255||(!(field_mask&(field_mask-1))&&field_mask==byte_mask)),"unproven packed bool mask");
 return (byte&field_mask)!=0;
}
inline size_t product(size_t count,size_t stride) {
 require(stride&&count<=4096&&stride<=65536&&count<=4*1024*1024/stride,"array extent budget");return count*stride;
}
template<class T>inline T finite(T number){require(std::isfinite(number),"nonfinite setting value");return number;}
}
