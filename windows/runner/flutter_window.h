#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <memory>

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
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

  // Whether the first painted Flutter frame should result in showing the
  // native Win32 window. Defaults to true (legacy behavior). Dart sets
  // this to false via the "tresorone/window" MethodChannel when silent
  // launch is enabled, so the window never paints visible at launch.
  // See flutter_window.cpp OnCreate.
  bool show_on_first_frame_ = true;

  // Custom MethodChannel used to coordinate native first-frame visibility
  // with Dart's startup flow. Registered in OnCreate after the Flutter
  // engine exists and before Dart's runApp() can paint its first frame.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_control_channel_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
