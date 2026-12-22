#include "notices.h"

#include <flutter/standard_method_codec.h>
#include <mmsystem.h>
#include <shellapi.h>
#include <strsafe.h>

#include "resource.h"

namespace {

constexpr UINT kIconMessage = WM_APP + 1;
constexpr UINT kIconId = 1;

std::wstring Wide(const std::string& utf8) {
  const int length =
      ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                            static_cast<int>(utf8.size()), nullptr, 0);
  std::wstring wide(length, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        wide.data(), length);
  return wide;
}

const std::string* Text(const flutter::EncodableMap& map, const char* key) {
  const auto found = map.find(flutter::EncodableValue(key));
  return found == map.end() ? nullptr
                            : std::get_if<std::string>(&found->second);
}

NOTIFYICONDATAW Icon(HWND window) {
  NOTIFYICONDATAW data = {};
  data.cbSize = sizeof(data);
  data.hWnd = window;
  data.uID = kIconId;
  return data;
}

}  // namespace

Notices::Notices(HWND window, flutter::BinaryMessenger* messenger)
    : window_(window),
      channel_(std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "io.github.empi69.guardian/notices",
          &flutter::StandardMethodCodec::GetInstance())) {
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() != "show") {
      return result->NotImplemented();
    }
    const auto* map = std::get_if<flutter::EncodableMap>(call.arguments());
    const std::string* title = map ? Text(*map, "title") : nullptr;
    const std::string* body = map ? Text(*map, "body") : nullptr;
    const std::string* target = map ? Text(*map, "target") : nullptr;
    if (!title || !body || !target) {
      return result->Error("arguments", "title, body and target are needed");
    }
    const auto urgent = map->find(flutter::EncodableValue("urgent"));
    Show(Wide(*title), Wide(*body), *target,
         urgent != map->end() &&
             urgent->second == flutter::EncodableValue(true));
    result->Success();
  });
}

Notices::~Notices() {
  channel_->SetMethodCallHandler(nullptr);
  RemoveIcon();
}

void Notices::Show(const std::wstring& title, const std::wstring& body,
                   const std::string& target, bool urgent) {
  if (urgent) {
    // The alarm Windows itself uses; its plain alert sound without one.
    if (!::PlaySoundW(L"Notification.Looping.Alarm", nullptr,
                      SND_ALIAS | SND_ASYNC | SND_NODEFAULT)) {
      ::MessageBeep(MB_ICONEXCLAMATION);
    }
  }
  if (InFront()) {
    return;
  }

  NOTIFYICONDATAW data = Icon(window_);
  data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP;
  data.uCallbackMessage = kIconMessage;
  data.hIcon = ::LoadIconW(::GetModuleHandleW(nullptr),
                           MAKEINTRESOURCEW(IDI_APP_ICON));
  ::StringCchCopyW(data.szTip, ARRAYSIZE(data.szTip), L"Guardian");
  if (!icon_shown_) {
    icon_shown_ = ::Shell_NotifyIconW(NIM_ADD, &data) != FALSE;
    data.uVersion = NOTIFYICON_VERSION_4;
    ::Shell_NotifyIconW(NIM_SETVERSION, &data);
    target_.clear();
  }
  data.uFlags = NIF_INFO;
  // An alert has its own sound, and shows in quiet hours too.
  data.dwInfoFlags =
      NIIF_USER | (urgent ? NIIF_NOSOUND : NIIF_RESPECT_QUIET_TIME);
  ::StringCchCopyW(data.szInfoTitle, ARRAYSIZE(data.szInfoTitle),
                   title.c_str());
  ::StringCchCopyW(data.szInfo, ARRAYSIZE(data.szInfo), body.c_str());
  ::Shell_NotifyIconW(NIM_MODIFY, &data);
  if (urgent || target_ != "alert") {
    target_ = target;
  }

  if (urgent) {
    ComeForward();
  }
  FLASHWINFO flash = {sizeof(flash), window_,
                      static_cast<DWORD>(urgent ? FLASHW_ALL | FLASHW_TIMERNOFG
                                                : FLASHW_TRAY),
                      urgent ? 0u : 3u, 0};
  ::FlashWindowEx(&flash);
}

bool Notices::InFront() const {
  return ::GetForegroundWindow() == window_ && !::IsIconic(window_);
}

void Notices::ComeForward() {
  if (::IsIconic(window_)) {
    ::ShowWindow(window_, SW_SHOWNOACTIVATE);
  }
  // Windows lets no other app take the focus, and typing must not end up
  // here, but the window may be on top.
  constexpr UINT kFlags = SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE;
  ::SetWindowPos(window_, HWND_TOPMOST, 0, 0, 0, 0, kFlags);
  ::SetWindowPos(window_, HWND_NOTOPMOST, 0, 0, 0, 0, kFlags);
}

void Notices::Open() {
  const std::string target = target_;
  if (::IsIconic(window_)) {
    ::ShowWindow(window_, SW_RESTORE);
  }
  ::SetForegroundWindow(window_);
  RemoveIcon();
  if (!target.empty()) {
    channel_->InvokeMethod("open",
                           std::make_unique<flutter::EncodableValue>(target));
  }
}

void Notices::RemoveIcon() {
  target_.clear();
  if (!icon_shown_) {
    return;
  }
  icon_shown_ = false;
  NOTIFYICONDATAW data = Icon(window_);
  ::Shell_NotifyIconW(NIM_DELETE, &data);
}

std::optional<LRESULT> Notices::HandleMessage(UINT message, WPARAM wparam,
                                              LPARAM lparam) {
  if (message == kIconMessage) {
    switch (LOWORD(lparam)) {
      case NIN_BALLOONUSERCLICK:
      case NIN_SELECT:
      case NIN_KEYSELECT:
        Open();
        break;
    }
    return 0;
  }
  // They came back by themselves. A tap on the notification may do this
  // first, so what it opens is kept until its own message has arrived.
  if (message == WM_ACTIVATE && LOWORD(wparam) != WA_INACTIVE && icon_shown_) {
    ::SetTimer(window_, kIconMessage, 1000, nullptr);
  }
  if (message == WM_TIMER && wparam == kIconMessage) {
    ::KillTimer(window_, kIconMessage);
    if (InFront()) {
      RemoveIcon();
    }
    return 0;
  }
  return std::nullopt;
}
