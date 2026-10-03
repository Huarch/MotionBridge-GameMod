#pragma once
#include <Windows.h>
#include <cstddef>
#include <stdexcept>
namespace host_read_guard {
struct EncodedBudget {
 static constexpr size_t limit=480*1024;
 size_t used{};
 void add(size_t count){if(count>limit-used)throw std::runtime_error("encoded setting budget");used+=count;}
};
inline int filter(unsigned code){return code==EXCEPTION_ACCESS_VIOLATION||code==EXCEPTION_IN_PAGE_ERROR||code==EXCEPTION_DATATYPE_MISALIGNMENT?EXCEPTION_EXECUTE_HANDLER:EXCEPTION_CONTINUE_SEARCH;}
// No mutex, busy flag owner, or C++ automatic destructor may live in this frame.
// Callee host temporaries can be abandoned on a hardware fault; borrowed engine
// values are never destroyed. Caller quarantines this reader and cleans its RAII.
using Work=void(*)(void*);
__declspec(noinline) inline bool run(Work work,void* context){
 __try{work(context);return true;}
 __except(filter(GetExceptionCode())){return false;}
}
}
