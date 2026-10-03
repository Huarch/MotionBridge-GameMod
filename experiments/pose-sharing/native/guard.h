#pragma once
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <bcrypt.h>
#include <array>
#include <vector>
#include <cstring>
#include <cstdio>
#include <string>
namespace guard {
inline bool hash_file(const wchar_t* path,char out[65]) {
    BCRYPT_ALG_HANDLE alg{};BCRYPT_HASH_HANDLE h{};DWORD size{},got{};std::vector<unsigned char> state;std::array<unsigned char,32> digest{};
    HANDLE file=CreateFileW(path,GENERIC_READ,FILE_SHARE_READ|FILE_SHARE_WRITE|FILE_SHARE_DELETE,nullptr,OPEN_EXISTING,0,nullptr);bool ok=false;
    if(file==INVALID_HANDLE_VALUE)return false;
    if(BCryptOpenAlgorithmProvider(&alg,BCRYPT_SHA256_ALGORITHM,nullptr,0)<0)goto done;
    if(BCryptGetProperty(alg,BCRYPT_OBJECT_LENGTH,reinterpret_cast<PUCHAR>(&size),sizeof(size),&got,0)<0)goto done;
    state.resize(size);if(BCryptCreateHash(alg,&h,state.data(),size,nullptr,0,0)<0)goto done;
    {std::array<unsigned char,65536>b{};DWORD n{};for(;;){if(!ReadFile(file,b.data(),DWORD(b.size()),&n,nullptr))goto done;if(!n)break;if(BCryptHashData(h,b.data(),n,0)<0)goto done;}}
    if(BCryptFinishHash(h,digest.data(),32,0)<0)goto done;
    for(unsigned i=0;i<32;i++)std::sprintf(out+i*2,"%02x",digest[i]);out[64]=0;ok=true;
done:if(h)BCryptDestroyHash(h);if(alg)BCryptCloseAlgorithmProvider(alg,0);CloseHandle(file);return ok;
}
inline bool executable_name(const std::wstring& path) {
    auto i=path.find_last_of(L"\\/");auto name=path.substr(i==std::wstring::npos?0:i+1);
    return _wcsicmp(name.c_str(),L"Paralogue-Win64-Shipping.exe")==0;
}
inline bool approved_executable(const std::wstring& path) {
    if(!executable_name(path))return false;
    char digest[65]{};return hash_file(path.c_str(),digest)&&!std::strcmp(digest,"290760a7b8c57d4a841fb3484f3159aec8f3164cb9a797e185c60f851b51f57d");
}
}
