#include "winmips64_host.h"

#include <filesystem>
#include <string>
#include <vector>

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

}  // namespace

WinMips64Host::WinMips64Host() = default;

WinMips64Host::~WinMips64Host() {
  Stop();
}

bool WinMips64Host::Start(const std::wstring& executable_path,
                          const std::wstring& source_path,
                          std::string* error) {
  Stop();

  std::wstring command_line =
      QuoteArgument(executable_path) + L" " + QuoteArgument(source_path);
  std::vector<wchar_t> mutable_command_line(command_line.begin(),
                                             command_line.end());
  mutable_command_line.push_back(L'\0');

  STARTUPINFOW startup_info{};
  startup_info.cb = sizeof(startup_info);
  PROCESS_INFORMATION process_info{};
  const std::filesystem::path executable(executable_path);
  const std::wstring working_directory = executable.parent_path().wstring();
  if (!CreateProcessW(executable_path.c_str(), mutable_command_line.data(),
                      nullptr, nullptr, FALSE, 0, nullptr,
                      working_directory.c_str(), &startup_info,
                      &process_info)) {
    *error = "Could not start WinMIPS64. Windows error " +
             std::to_string(GetLastError()) + ".";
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

bool WinMips64Host::SendInput(const std::wstring& text,
                              std::string* error) {
  if (io_view_window_ == nullptr || !IsWindow(io_view_window_)) {
    *error = "The WinMIPS64 terminal view is unavailable.";
    return false;
  }

  for (const wchar_t character : text) {
    if (character == L'\r' || character == L'\n') {
      continue;
    }
    if (!PostMessageW(io_view_window_, WM_CHAR,
                      static_cast<WPARAM>(character), 1)) {
      *error = "Could not send input to the WinMIPS64 terminal.";
      return false;
    }
  }

  if (!PostMessageW(io_view_window_, WM_CHAR, L'\r', 1)) {
    *error = "Could not submit input to the WinMIPS64 terminal.";
    return false;
  }
  return true;
}

void WinMips64Host::Stop() {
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
}
