#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <strsafe.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"

#include "resource.h"

namespace {

// The icon id and message of the tray_manager plugin (0.5.2, pinned in
// pubspec.yaml), which owns the tray icon that notifications come from.
constexpr UINT kTrayIconId = 1;
constexpr UINT kTrayMessage = WM_USER + 1;

// Copies UTF-8 [text], cut to what fits.
template <size_t N>
void CopyText(const std::string& text, wchar_t (&out)[N]) {
  const int size = static_cast<int>(text.size());
  std::wstring wide(::MultiByteToWideChar(CP_UTF8, 0, text.data(), size,
                                          nullptr, 0),
                    L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, text.data(), size, wide.data(),
                        static_cast<int>(wide.size()));
  ::StringCchCopyW(out, N, wide.c_str());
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

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "ply/window",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleWindowCall(call, std::move(result));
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

void FlutterWindow::HandleWindowCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() == "closeToTray") {
    const auto* on = std::get_if<bool>(call.arguments());
    close_to_tray_ = on != nullptr && *on;
  } else if (call.method_name() == "notify") {
    const auto* text = std::get_if<flutter::EncodableList>(call.arguments());
    if (text != nullptr && text->size() == 2 &&
        std::holds_alternative<std::string>((*text)[0]) &&
        std::holds_alternative<std::string>((*text)[1])) {
      Notify(std::get<std::string>((*text)[0]),
             std::get<std::string>((*text)[1]));
    }
  } else if (call.method_name() == "show") {
    BringToFront();
  } else if (call.method_name() == "quit") {
    // Posted, as closing destroys the engine that is making this call.
    close_to_tray_ = false;
    ::PostMessage(GetHandle(), WM_CLOSE, 0, 0);
  } else {
    result->NotImplemented();
    return;
  }
  result->Success();
}

void FlutterWindow::Notify(const std::string& title, const std::string& body) {
  NOTIFYICONDATA data = {};
  data.cbSize = sizeof(data);
  data.hWnd = GetHandle();
  data.uID = kTrayIconId;
  data.uFlags = NIF_INFO;
  data.dwInfoFlags = NIIF_USER | NIIF_LARGE_ICON | NIIF_NOSOUND |
                     NIIF_RESPECT_QUIET_TIME;
  data.hBalloonIcon = ::LoadIcon(::GetModuleHandle(nullptr),
                                 MAKEINTRESOURCE(IDI_APP_ICON));
  CopyText(title, data.szInfoTitle);
  CopyText(body, data.szInfo);
  ::Shell_NotifyIcon(NIM_MODIFY, &data);
}

void FlutterWindow::BringToFront() {
  HWND window = GetHandle();
  ::ShowWindow(window, ::IsIconic(window) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(window);
}

void FlutterWindow::OnDestroy() {
  channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  static const UINT show_message = ::RegisterWindowMessage(kShowMessageName);
  if (show_message != 0 && message == show_message) {
    BringToFront();
    return 0;
  }
  if (message == WM_CLOSE && close_to_tray_ && channel_) {
    ::ShowWindow(hwnd, SW_HIDE);
    channel_->InvokeMethod("hidden", nullptr);
    return 0;
  }
  if (message == kTrayMessage && lparam == NIN_BALLOONUSERCLICK && channel_) {
    BringToFront();
    channel_->InvokeMethod("notificationClicked", nullptr);
    return 0;
  }
  // Windows is shutting down, or the installer is replacing kiv: really close.
  if (message == WM_ENDSESSION && wparam) {
    ::DestroyWindow(hwnd);
    return 0;
  }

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
