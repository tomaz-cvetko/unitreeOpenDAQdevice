/**
 * Server application
 */

#include <csignal>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <iostream>
#include <opendaq/opendaq.h>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

using namespace daq;

namespace
{
    // Without these, a failure ends the process silently and the console window just closes.
    // They print what happened, so a screenshot of the window tells where it went wrong.

    // abort() is where an exception that nobody catches ends up, on any thread (also DDS and openDAQ threads).
    void onAbort(int)
    {
        std::fputs("\nFATAL: the server aborted (usually an error that nobody caught, possibly on a background thread)\n", stderr);
        std::fflush(stderr);
    }

#ifdef _WIN32
    const char* describeExceptionCode(DWORD code)
    {
        switch (code)
        {
            case EXCEPTION_ACCESS_VIOLATION:
                return "access violation";
            case EXCEPTION_STACK_OVERFLOW:
                return "stack overflow";
            case EXCEPTION_ILLEGAL_INSTRUCTION:
                return "illegal instruction";
            case EXCEPTION_INT_DIVIDE_BY_ZERO:
                return "integer division by zero";
            default:
                return "crash";
        }
    }

    // Crashes on any thread. Names the module and thread it happened in: ddsc.dll = CycloneDDS,
    // opendaq-64-3.dll / native_stream_srv_module = openDAQ, unitree_module = this project.
    LONG WINAPI onCrash(EXCEPTION_POINTERS* info)
    {
        const EXCEPTION_RECORD* rec = info->ExceptionRecord;
        constexpr DWORD CppExceptionCode = 0xE06D7363;

        // CycloneDDS and openDAQ name their threads (e.g. "recvUC", "dq.builtins", "UnitreeDogThread")
        PWSTR threadName = nullptr;
        const bool hasThreadName = SUCCEEDED(GetThreadDescription(GetCurrentThread(), &threadName)) && threadName && *threadName;
        const auto threadId = static_cast<unsigned long>(GetCurrentThreadId());
        const wchar_t* threadText = hasThreadName ? threadName : L"";

        if (rec->ExceptionCode == CppExceptionCode)
        {
            // Raised by the C++ runtime, so the address is always in KERNELBASE.dll: the thread is what tells more
            std::fprintf(stderr, "\nFATAL: C++ exception that nobody caught (0x%08lX), thread %lu \"%ls\"\n",
                         static_cast<unsigned long>(rec->ExceptionCode), threadId, threadText);
        }
        else
        {
            char modulePath[MAX_PATH] = "unknown module";
            unsigned long long offset = 0;
            HMODULE module = nullptr;
            if (GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                                   static_cast<LPCSTR>(rec->ExceptionAddress),
                                   &module))
            {
                GetModuleFileNameA(module, modulePath, MAX_PATH);
                offset = reinterpret_cast<uintptr_t>(rec->ExceptionAddress) - reinterpret_cast<uintptr_t>(module);
            }
            const char* moduleName = std::strrchr(modulePath, '\\') ? std::strrchr(modulePath, '\\') + 1 : modulePath;

            std::fprintf(stderr, "\nFATAL: %s (0x%08lX) in %s +0x%llX, thread %lu \"%ls\"\n",
                         describeExceptionCode(rec->ExceptionCode), static_cast<unsigned long>(rec->ExceptionCode),
                         moduleName, offset, threadId, threadText);
        }
        std::fflush(stderr);
        if (threadName)
            LocalFree(threadName);

        // Windows then ends the process as usual (exit code, Event Viewer entry)
        return EXCEPTION_CONTINUE_SEARCH;
    }
#endif
}

int main(int /*argc*/, const char* /*argv*/[])
{
    std::signal(SIGABRT, onAbort);
#ifdef _WIN32
    SetUnhandledExceptionFilter(onCrash);
#endif

    std::cout << ":)" << std::endl;

    try
    {
        // Modules (unitree_module, native streaming server) are loaded from this executable's folder
        const auto instance = InstanceBuilder()
                                .setRootDevice("daq.dog://DewesoftRobotics_B42D4000O4N9D402")
                                .addDiscoveryServer("mdns")
                                .build();
        instance.addServer("OpenDAQNativeStreaming", nullptr).enableDiscovery();
        std::cout << "Press \"enter\" to exit the application..." << std::endl;
        std::cin.get();
    }
    catch (const DaqException& e)
    {
        std::cerr << "\nERROR: the server could not start: " << e.what() << " (openDAQ error 0x" << std::hex << e.getErrCode()
                  << std::dec << ")" << std::endl;
        return 1;
    }
    catch (const std::exception& e)
    {
        std::cerr << "\nERROR: the server could not start: " << e.what() << std::endl;
        return 1;
    }
    catch (...)
    {
        std::cerr << "\nERROR: the server could not start (unknown error)" << std::endl;
        return 1;
    }

    return 0;
}
