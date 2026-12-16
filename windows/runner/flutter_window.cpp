#include "flutter_window.h"

#include <optional>
#include "resource.h"

namespace {
const UINT kButtonCreated = RegisterWindowMessageW(L"TaskbarButtonCreated");
constexpr UINT kPrevious = 201;
constexpr UINT kTrayMessage = WM_APP + 21;
const UINT kTaskbarCreated = RegisterWindowMessageW(L"TaskbarCreated");
constexpr int kClose = 1, kMinimize = 2, kToggle = 4;
}  // namespace

#include "flutter/generated_plugin_registrant.h"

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
  tray_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "metrolist/tray",
      &flutter::StandardMethodCodec::GetInstance());
  tray_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "fullscreen" && call.arguments()) {
      HWND hwnd = GetHandle();
      const bool enter = std::get<bool>(*call.arguments());
      if (enter && !fullscreen_) {
        MONITORINFO monitor{};
        monitor.cbSize = sizeof(monitor);
        placement_.length = sizeof(placement_);
        if (GetWindowPlacement(hwnd, &placement_) &&
            GetMonitorInfo(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &monitor)) {
          const RECT& r = monitor.rcMonitor;
          saved_style_ = GetWindowLongPtr(hwnd, GWL_STYLE);
          SetWindowLongPtr(hwnd, GWL_STYLE, saved_style_ & ~static_cast<LONG_PTR>(WS_OVERLAPPEDWINDOW));
          fullscreen_ = SetWindowPos(hwnd, HWND_TOP, r.left, r.top,
              r.right - r.left, r.bottom - r.top, SWP_FRAMECHANGED | SWP_NOOWNERZORDER) != FALSE;
          if (!fullscreen_) SetWindowLongPtr(hwnd, GWL_STYLE, saved_style_);
        }
      } else if (!enter && fullscreen_) {
        SetWindowLongPtr(hwnd, GWL_STYLE, saved_style_);
        SetWindowPlacement(hwnd, &placement_);
        SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
            SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER);
        fullscreen_ = false;
      }
      result->Success(flutter::EncodableValue(fullscreen_));
    } else if (call.method_name() == "configure" && call.arguments()) {
      tray_options_ = std::get<int32_t>(*call.arguments());
      if (!tray_ready_) RegisterTray();
      result->Success(flutter::EncodableValue(tray_ready_));
    } else if (call.method_name() == "progress" && call.arguments()) {
      const auto& args = std::get<flutter::EncodableList>(*call.arguments());
      const auto& state = std::get<std::string>(args.at(0));
      const int progress = std::get<int32_t>(args.at(1));
      if (!taskbar_ && SUCCEEDED(CoCreateInstance(CLSID_TaskbarList, nullptr,
              CLSCTX_INPROC_SERVER, IID_PPV_ARGS(taskbar_.GetAddressOf())))) {
        if (FAILED(taskbar_->HrInit())) taskbar_.Reset();
      }
      const bool active = std::get<bool>(args.at(2));
      const bool playing = std::get<bool>(args.at(3));
      if (!thumbnail_added_ || active != has_track_ || playing != playing_) {
        has_track_ = active;
        playing_ = playing;
        UpdateThumbnail();
      }
      if (taskbar_) {
        if (state == "playing" || state == "paused") {
          taskbar_->SetProgressState(GetHandle(), state == "paused" ? TBPF_PAUSED : TBPF_NORMAL);
          taskbar_->SetProgressValue(GetHandle(), static_cast<ULONGLONG>(progress), 100);
        } else {
          taskbar_->SetProgressState(GetHandle(), state == "loading" ? TBPF_INDETERMINATE : TBPF_NOPROGRESS);
        }
      }
      result->Success();
    } else if (call.method_name() == "allowForeground" && call.arguments()) {
      AllowSetForegroundWindow(static_cast<DWORD>(std::get<int32_t>(*call.arguments())));
      result->Success();
    } else if (call.method_name() == "show") {
      RestoreWindow();
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::UpdateThumbnail() {
  if (!thumbnail_ready_ || !taskbar_) return;
  THUMBBUTTON buttons[3]{};
  const int icons[] = {IDI_PREVIOUS, playing_ ? IDI_PAUSE : IDI_PLAY, IDI_NEXT};
  const wchar_t* labels[] = {L"Previous", playing_ ? L"Pause" : L"Play", L"Next"};
  for (UINT i = 0; i < 3; ++i) {
    auto& button = buttons[i];
    button.iId = kPrevious + i;
    button.dwMask = THB_ICON | THB_TOOLTIP | THB_FLAGS;
    button.dwFlags = has_track_ ? THBF_ENABLED : THBF_DISABLED;
    wcscpy_s(button.szTip, labels[i]);
    button.hIcon = static_cast<HICON>(LoadImageW(
        GetModuleHandle(nullptr), MAKEINTRESOURCEW(icons[i]), IMAGE_ICON,
        GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), LR_SHARED));
  }
  if (thumbnail_added_) {
    taskbar_->ThumbBarUpdateButtons(GetHandle(), 3, buttons);
  } else {
    thumbnail_added_ = SUCCEEDED(taskbar_->ThumbBarAddButtons(GetHandle(), 3, buttons));
  }
}

void FlutterWindow::RegisterTray() {
  tray_.cbSize = sizeof(tray_);
  tray_.hWnd = GetHandle();
  tray_.uID = 1;
  tray_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  tray_.uCallbackMessage = kTrayMessage;
  tray_.hIcon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  wcscpy_s(tray_.szTip, L"Metrolist Flutter");
  tray_ready_ = Shell_NotifyIconW(NIM_ADD, &tray_) != FALSE;
  if (!tray_ready_ && !IsWindowVisible(GetHandle())) RestoreWindow();
}

void FlutterWindow::RestoreWindow() {
  HWND window = GetHandle();
  ShowWindow(window, IsIconic(window) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(window);
}

void FlutterWindow::TrayMenu() {
  HMENU menu = CreatePopupMenu();
  if (!menu) return;
  AppendMenuW(menu, MF_STRING, 1, L"Show Metrolist");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, 2, L"Previous");
  AppendMenuW(menu, MF_STRING, 3, L"Play / Pause");
  AppendMenuW(menu, MF_STRING, 4, L"Next");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, 5, L"Quit Metrolist");
  POINT point{};
  GetCursorPos(&point);
  HWND window = GetHandle();
  SetForegroundWindow(window);
  const int action = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                                   point.x, point.y, 0, window, nullptr);
  DestroyMenu(menu);
  PostMessageW(window, WM_NULL, 0, 0);
  if (action == 1) RestoreWindow();
  if (action >= 2 && action <= 4 && tray_channel_) {
    const char* commands[] = {"previous", "toggle", "next"};
    tray_channel_->InvokeMethod(commands[action - 2], nullptr);
  }
  if (action == 5) {
    tray_options_ = 0;
    PostMessageW(window, WM_CLOSE, 0, 0);
  }
}

void FlutterWindow::OnDestroy() {
  if (tray_ready_) Shell_NotifyIconW(NIM_DELETE, &tray_);
  tray_ready_ = false;
  taskbar_.Reset();
  tray_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == kButtonCreated) {
    thumbnail_ready_ = true;
    thumbnail_added_ = false;
    UpdateThumbnail();
  }
  if (message == WM_COMMAND && HIWORD(wparam) == THBN_CLICKED && tray_channel_) {
    const UINT index = static_cast<UINT>(LOWORD(wparam)) - kPrevious;
    const char* commands[] = {"previous", "toggle", "next"};
    if (index < 3 && has_track_) tray_channel_->InvokeMethod(commands[index], nullptr);
    return 0;
  }
  if (message == kTaskbarCreated && tray_.hWnd) RegisterTray();
  if (tray_ready_) {
    if (message == WM_CLOSE && (tray_options_ & kClose)) {
      ShowWindow(hwnd, SW_HIDE);
      return 0;
    }
    if (message == WM_SIZE && wparam == SIZE_MINIMIZED && (tray_options_ & kMinimize)) {
      ShowWindow(hwnd, SW_HIDE);
    }
    if (message == kTrayMessage) {
      if (lparam == WM_LBUTTONUP) {
        if ((tray_options_ & kToggle) && IsWindowVisible(hwnd) && !IsIconic(hwnd)) {
          ShowWindow(hwnd, SW_HIDE);
        } else {
          RestoreWindow();
        }
      } else if (lparam == WM_RBUTTONUP) {
        TrayMenu();
      }
      return 0;
    }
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
