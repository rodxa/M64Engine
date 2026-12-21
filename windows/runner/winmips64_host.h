#ifndef RUNNER_WINMIPS64_HOST_H_
#define RUNNER_WINMIPS64_HOST_H_

#include <windows.h>

#include <string>

class WinMips64Host {
 public:
  WinMips64Host();
  ~WinMips64Host();

  bool Start(const std::wstring& executable_path,
             const std::wstring& source_path, std::string* error);
  bool SendInput(const std::wstring& text, std::string* error);
  void Stop();

 private:
  HWND simulator_window_ = nullptr;
  HWND io_view_window_ = nullptr;
  PROCESS_INFORMATION process_info_{};
};

#endif  // RUNNER_WINMIPS64_HOST_H_
