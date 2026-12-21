#include "flutter_window.h"

#include <optional>
#include <string>

#include <flutter/encodable_value.h>
#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"

namespace {

bool GetStringArgument(const flutter::EncodableMap& arguments,
                       const char* name, std::string* value) {
  const auto found = arguments.find(flutter::EncodableValue(name));
  if (found == arguments.end()) {
    return false;
  }
  const auto* string_value = std::get_if<std::string>(&found->second);
  if (string_value == nullptr) {
    return false;
  }
  *value = *string_value;
  return true;
}

std::wstring Utf8ToWide(const std::string& value) {
  const int length = MultiByteToWideChar(CP_UTF8, 0, value.c_str(), -1,
                                         nullptr, 0);
  if (length <= 1) {
    return {};
  }
  std::wstring wide_value(static_cast<size_t>(length), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, value.c_str(), -1, wide_value.data(),
                      length);
  wide_value.pop_back();
  return wide_value;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  winmips64_host_ = std::make_unique<WinMips64Host>();
  winmips64_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "m64_engine/winmips64",
          &flutter::StandardMethodCodec::GetInstance());
  winmips64_channel_->SetMethodCallHandler(
      [this](
          const flutter::MethodCall<flutter::EncodableValue>& call,
          std::unique_ptr<
              flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() == "start") {
          const auto* arguments =
              std::get_if<flutter::EncodableMap>(call.arguments());
          std::string executable;
          std::string source;
          if (arguments == nullptr ||
              !GetStringArgument(*arguments, "executablePath", &executable) ||
              !GetStringArgument(*arguments, "sourcePath", &source)) {
            result->Error("invalid_arguments",
                          "WinMIPS64 executable and source paths are required.");
            return;
          }

          std::string error;
          if (!winmips64_host_->Start(Utf8ToWide(executable),
                                      Utf8ToWide(source), &error)) {
            result->Error("winmips64_start_failed", error);
            return;
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }

        if (call.method_name() == "sendInput") {
          const auto* arguments =
              std::get_if<flutter::EncodableMap>(call.arguments());
          std::string text;
          if (arguments == nullptr ||
              !GetStringArgument(*arguments, "text", &text)) {
            result->Error("invalid_arguments",
                          "Terminal input text is required.");
            return;
          }

          std::string error;
          if (!winmips64_host_->SendInput(Utf8ToWide(text), &error)) {
            result->Error("winmips64_input_failed", error);
            return;
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }

        if (call.method_name() == "stop") {
          winmips64_host_->Stop();
          result->Success(flutter::EncodableValue(true));
          return;
        }

        result->NotImplemented();
      });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  winmips64_channel_.reset();
  winmips64_host_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
