#ifndef RUNNER_WINMIPS64_HOST_H_
#define RUNNER_WINMIPS64_HOST_H_

#include <windows.h>

#include <atomic>
#include <mutex>
#include <string>
#include <thread>

constexpr UINT kWinMips64TerminalUpdateMessage = WM_APP + 1;

class WinMips64Host {
 public:
  WinMips64Host();
  ~WinMips64Host();

  bool Start(const std::wstring& executable_path,
             const std::wstring& source_path, HWND terminal_window,
             std::string* error);
  bool SendInput(const std::wstring& text, std::string* error);
  bool SendCharacterState(const std::wstring& character, bool is_down,
                         std::string* error);
  std::string TakeTerminalUpdate();
  void Stop();

 private:
  void ReadTerminalUpdates();

  HWND simulator_window_ = nullptr;
  HWND io_view_window_ = nullptr;
  HWND terminal_window_ = nullptr;
  PROCESS_INFORMATION process_info_{};
  std::wstring terminal_pipe_name_;
  std::atomic<bool> stop_terminal_thread_{false};
  std::mutex terminal_pipe_mutex_;
  std::mutex terminal_update_mutex_;
  std::string latest_terminal_update_;
  bool terminal_update_pending_ = false;
  HANDLE terminal_pipe_ = INVALID_HANDLE_VALUE;
  HANDLE terminal_thread_done_event_ = nullptr;
  std::thread terminal_thread_;
};

#endif  // RUNNER_WINMIPS64_HOST_H_
