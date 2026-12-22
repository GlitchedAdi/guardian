#ifndef RUNNER_NOTICES_H_
#define RUNNER_NOTICES_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <optional>
#include <string>

// Makes alerts and messages noticed while Guardian isn't in front. The Dart
// side, which decides what is new, is
// lib/features/background_alerts/desktop_notices.dart.
//
// The notification needs an icon beside the clock. It is there only while
// there is something the person hasn't come back to.
class Notices {
 public:
  Notices(HWND window, flutter::BinaryMessenger* messenger);
  ~Notices();

  Notices(const Notices&) = delete;
  Notices& operator=(const Notices&) = delete;

  // Returns a result when the message was for this.
  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam,
                                       LPARAM lparam);

 private:
  void Show(const std::wstring& title, const std::wstring& body,
            const std::string& target, bool urgent);
  bool InFront() const;
  // In front of other windows, without taking the keyboard from them.
  void ComeForward();
  void Open();
  void RemoveIcon();

  HWND window_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  // What a tap opens; an alert is never replaced by a message.
  std::string target_;
  bool icon_shown_ = false;
};

#endif  // RUNNER_NOTICES_H_
