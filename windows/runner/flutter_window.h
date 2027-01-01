#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>

#include "win32_window.h"

// Sent by a second kiv to the one already running, to show its window.
// Named as in versions called Ply, which understand it too.
constexpr const wchar_t kShowMessageName[] = L"Simpledog1.Ply.Show";

// A window that hosts a Flutter view and can be kept in the tray.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Handles the `ply/window` channel, which the tray icon uses.
  void HandleWindowCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  // Shows a silent notification from the tray icon.
  void Notify(const std::string& title, const std::string& body);

  // Shows the window in front, also when it is minimised or in the tray.
  void BringToFront();

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;

  // Closing the window hides it instead; the tray icon brings it back.
  bool close_to_tray_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
