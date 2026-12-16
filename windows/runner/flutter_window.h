#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

#include <memory>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <wrl/client.h>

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
  WINDOWPLACEMENT placement_{};
  LONG_PTR saved_style_ = 0;
  bool fullscreen_ = false;
  void RegisterTray();
  void UpdateThumbnail();
  bool thumbnail_ready_ = false;
  bool thumbnail_added_ = false;
  bool has_track_ = false;
  bool playing_ = false;
  void RestoreWindow();
  void TrayMenu();
  Microsoft::WRL::ComPtr<ITaskbarList3> taskbar_;
  NOTIFYICONDATAW tray_{};
  bool tray_ready_ = false;
  int tray_options_ = 0;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> tray_channel_;

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
