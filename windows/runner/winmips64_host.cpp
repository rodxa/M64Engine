#include "winmips64_host.h"

#include <filesystem>
#include <cstdint>
#include <string>
#include <utility>
#include <vector>

#include "../../third_party/WinMIPS64/key_state_message.h"

namespace {

struct WindowSearch {
  DWORD process_id;
  HWND window;
};

BOOL CALLBACK FindSimulatorWindow(HWND window, LPARAM parameter) {
  auto* search = reinterpret_cast<WindowSearch*>(parameter);
  if (GetWindow(window, GW_OWNER) != nullptr) {
    return TRUE;
  }

  DWORD process_id = 0;
  GetWindowThreadProcessId(window, &process_id);
  if (process_id != search->process_id) {
    return TRUE;
  }

  wchar_t class_name[256] = {};
  GetClassNameW(window, class_name,
                static_cast<int>(sizeof(class_name) / sizeof(class_name[0])));
  if (lstrcmpW(class_name, L"#32770") == 0) {
    return TRUE;
  }

  search->window = window;
  return FALSE;
}

BOOL CALLBACK FindIoViewWindow(HWND window, LPARAM parameter) {
  auto* result = reinterpret_cast<HWND*>(parameter);
  if (GetPropW(window, L"M64Engine.WinMIPS64.IOView") != nullptr) {
    *result = window;
    return FALSE;
  }
  return TRUE;
}

std::wstring QuoteArgument(const std::wstring& value) {
  return L"\"" + value + L"\"";
}

bool ReadExact(HANDLE pipe, void* buffer, DWORD size) {
  auto* bytes = static_cast<unsigned char*>(buffer);
  DWORD total_read = 0;
  while (total_read < size) {
    DWORD bytes_read = 0;
    if (!ReadFile(pipe, bytes + total_read, size - total_read, &bytes_read,
                  nullptr) ||
        bytes_read == 0) {
      return false;
    }
    total_read += bytes_read;
  }
  return true;
}

}  // namespace

WinMips64Host::WinMips64Host() = default;

WinMips64Host::~WinMips64Host() {
  Stop();
}

bool WinMips64Host::Start(const std::wstring& executable_path,
                          const std::wstring& source_path,
                          HWND terminal_window,
                          std::string* error) {
  Stop();

  const std::filesystem::path executable(executable_path);
  const std::wstring working_directory = executable.parent_path().wstring();
  const std::wstring session_name =
      executable.parent_path().filename().wstring();
  if (session_name.empty() || terminal_window == nullptr) {
    *error = "Could not initialize the WinMIPS64 terminal bridge.";
    return false;
  }
  terminal_window_ = terminal_window;
  terminal_pipe_name_ = L"\\\\.\\pipe\\M64Engine." + session_name;
  terminal_thread_done_event_ = CreateEventW(nullptr, TRUE, FALSE, nullptr);
  if (terminal_thread_done_event_ == nullptr) {
    *error = "Could not initialize the WinMIPS64 terminal listener.";
    Stop();
    return false;
  }
  stop_terminal_thread_ = false;
  terminal_thread_ = std::thread(&WinMips64Host::ReadTerminalUpdates, this);

  std::wstring command_line =
      QuoteArgument(executable_path) + L" " + QuoteArgument(source_path);
  std::vector<wchar_t> mutable_command_line(command_line.begin(),
                                             command_line.end());
  mutable_command_line.push_back(L'\0');

  STARTUPINFOW startup_info{};
  startup_info.cb = sizeof(startup_info);
  PROCESS_INFORMATION process_info{};
  if (!CreateProcessW(executable_path.c_str(), mutable_command_line.data(),
                      nullptr, nullptr, FALSE, 0, nullptr,
                      working_directory.c_str(), &startup_info,
                      &process_info)) {
    *error = "Could not start WinMIPS64. Windows error " +
             std::to_string(GetLastError()) + ".";
    Stop();
    return false;
  }
  process_info_ = process_info;

  const ULONGLONG deadline = GetTickCount64() + 15000;
  while (GetTickCount64() < deadline) {
    if (WaitForSingleObject(process_info_.hProcess, 0) == WAIT_OBJECT_0) {
      DWORD exit_code = 0;
      GetExitCodeProcess(process_info_.hProcess, &exit_code);
      *error = "WinMIPS64 exited before opening its simulator window (exit " +
               std::to_string(exit_code) + ").";
      Stop();
      return false;
    }

    WindowSearch search{process_info_.dwProcessId, nullptr};
    EnumWindows(FindSimulatorWindow, reinterpret_cast<LPARAM>(&search));
    if (search.window != nullptr) {
      simulator_window_ = search.window;
      EnumChildWindows(simulator_window_, FindIoViewWindow,
                       reinterpret_cast<LPARAM>(&io_view_window_));
      if (io_view_window_ != nullptr) {
        break;
      }
    }
    Sleep(25);
  }

  if (simulator_window_ == nullptr || io_view_window_ == nullptr) {
    *error = "WinMIPS64 did not initialize its terminal view.";
    Stop();
    return false;
  }

  ShowWindow(simulator_window_, SW_HIDE);
  return true;
}

void WinMips64Host::ReadTerminalUpdates() {
  constexpr DWORD kMaximumSnapshotSize = 16 * 1024 * 1024;
  while (!stop_terminal_thread_) {
    HANDLE pipe = CreateNamedPipeW(
        terminal_pipe_name_.c_str(), PIPE_ACCESS_INBOUND,
        PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT, 1, 0, 64 * 1024, 0,
        nullptr);
    if (pipe == INVALID_HANDLE_VALUE) {
      if (stop_terminal_thread_) break;
      Sleep(25);
      continue;
    }

    {
      std::lock_guard<std::mutex> lock(terminal_pipe_mutex_);
      if (stop_terminal_thread_) {
        CloseHandle(pipe);
        break;
      }
      terminal_pipe_ = pipe;
    }

    const BOOL connected = ConnectNamedPipe(pipe, nullptr);
    const DWORD connect_error = connected ? ERROR_SUCCESS : GetLastError();
    if (connected || connect_error == ERROR_PIPE_CONNECTED) {
      DWORD snapshot_size = 0;
      if (ReadExact(pipe, &snapshot_size, sizeof(snapshot_size)) &&
          snapshot_size <= kMaximumSnapshotSize) {
        std::string snapshot(snapshot_size, '\0');
        if (ReadExact(pipe, snapshot.data(), snapshot_size) &&
            !stop_terminal_thread_) {
          std::lock_guard<std::mutex> lock(terminal_update_mutex_);
          latest_terminal_update_ = std::move(snapshot);
          if (!terminal_update_pending_) {
            terminal_update_pending_ = true;
            if (!PostMessageW(terminal_window_,
                              kWinMips64TerminalUpdateMessage, 0, 0)) {
              terminal_update_pending_ = false;
              OutputDebugStringW(
                  L"Could not notify Flutter about terminal output.\n");
            }
          }
        }
      }
    }

    {
      std::lock_guard<std::mutex> lock(terminal_pipe_mutex_);
      if (terminal_pipe_ == pipe) terminal_pipe_ = INVALID_HANDLE_VALUE;
    }
    CloseHandle(pipe);
  }
  SetEvent(terminal_thread_done_event_);
}

bool WinMips64Host::SendInput(const std::wstring& text,
                              std::string* error) {
  if (io_view_window_ == nullptr || !IsWindow(io_view_window_)) {
    *error = "The WinMIPS64 terminal view is unavailable.";
    return false;
  }

  for (const wchar_t character : text) {
    if (character == L'\n') continue;
    if (!PostMessageW(io_view_window_, WM_CHAR,
                      static_cast<WPARAM>(character), 1)) {
      *error = "Could not send input to the WinMIPS64 terminal.";
      return false;
    }
  }

  return true;
}

bool WinMips64Host::SendCharacterState(const std::wstring& character,
                                       bool is_down, std::string* error) {
  if (io_view_window_ == nullptr || !IsWindow(io_view_window_)) {
    *error = "The WinMIPS64 terminal view is unavailable.";
    return false;
  }
  uint32_t character_code = 0;
  if (character.size() == 1 &&
      (character[0] == L'\b' || character[0] == L'\t' ||
       character[0] == L'\r' ||
       character[0] >= 0x20) &&
      !(character[0] >= 0xD800 && character[0] <= 0xDFFF)) {
    character_code = static_cast<uint32_t>(character[0]);
  } else if (character.size() == 2 && character[0] >= 0xD800 &&
             character[0] <= 0xDBFF && character[1] >= 0xDC00 &&
             character[1] <= 0xDFFF) {
    character_code =
        0x10000 + ((static_cast<uint32_t>(character[0]) - 0xD800) << 10) +
        (static_cast<uint32_t>(character[1]) - 0xDC00);
  } else {
    *error = "A single Unicode character is required.";
    return false;
  }

  if (!PostMessageW(io_view_window_, kWinMips64CharacterStateMessage,
                    static_cast<WPARAM>(character_code),
                    static_cast<LPARAM>(is_down))) {
    *error = "Could not update character state in the WinMIPS64 simulator.";
    return false;
  }
  return true;
}

std::string WinMips64Host::TakeTerminalUpdate() {
  std::lock_guard<std::mutex> lock(terminal_update_mutex_);
  terminal_update_pending_ = false;
  std::string snapshot = std::move(latest_terminal_update_);
  latest_terminal_update_.clear();
  return snapshot;
}

void WinMips64Host::Stop() {
  stop_terminal_thread_ = true;
  while (terminal_thread_.joinable() &&
         WaitForSingleObject(terminal_thread_done_event_, 50) == WAIT_TIMEOUT) {
    CancelSynchronousIo(terminal_thread_.native_handle());
    {
      std::lock_guard<std::mutex> lock(terminal_pipe_mutex_);
      if (terminal_pipe_ != INVALID_HANDLE_VALUE) {
        CancelIoEx(terminal_pipe_, nullptr);
      }
    }
  }
  if (terminal_thread_.joinable()) terminal_thread_.join();
  {
    std::lock_guard<std::mutex> lock(terminal_update_mutex_);
    latest_terminal_update_.clear();
    terminal_update_pending_ = false;
  }
  if (terminal_thread_done_event_ != nullptr) {
    CloseHandle(terminal_thread_done_event_);
    terminal_thread_done_event_ = nullptr;
  }

  if (simulator_window_ != nullptr && IsWindow(simulator_window_)) {
    PostMessageW(simulator_window_, WM_CLOSE, 0, 0);
  }

  if (process_info_.hProcess != nullptr) {
    if (WaitForSingleObject(process_info_.hProcess, 3000) == WAIT_TIMEOUT) {
      TerminateProcess(process_info_.hProcess, 0);
      WaitForSingleObject(process_info_.hProcess, 3000);
    }
    CloseHandle(process_info_.hProcess);
    CloseHandle(process_info_.hThread);
    process_info_ = {};
  }

  simulator_window_ = nullptr;
  io_view_window_ = nullptr;
  terminal_window_ = nullptr;
  terminal_pipe_name_.clear();
}
