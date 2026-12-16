#ifndef RUNNER_FLOAT_LYRICS_WINDOW_H_
#define RUNNER_FLOAT_LYRICS_WINDOW_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <string>

namespace Gdiplus {
class Graphics;
}

class FloatLyricsWindow {
 public:
  FloatLyricsWindow(flutter::BinaryMessenger* messenger, HWND main_window);
  ~FloatLyricsWindow();

 private:
  static LRESULT CALLBACK WindowProc(HWND window, UINT message, WPARAM wparam,
                                     LPARAM lparam);
  bool Show(HWND main_window);
  bool Render(bool center = false, const RECT* suggested = nullptr);
  void Draw(Gdiplus::Graphics& graphics, float width) const;
  int ButtonAt(POINT point) const;
  void Hover(bool inside, int button);
  void EndDrag();

  flutter::MethodChannel<flutter::EncodableValue> channel_;
  HWND window_ = nullptr;
  ULONG_PTR gdiplus_ = 0;
  float scale_ = 1;
  std::wstring line_;
  std::wstring next_;
  int size_ = 1;
  double opacity_ = 0;
  bool playing_ = false;
  bool locked_ = false;
  bool hover_ = false;
  int hot_ = -1;
  int pressed_ = -1;
  // Set while the window follows the mouse; |grab_| is where it was pressed,
  // in window pixels.
  bool dragging_ = false;
  POINT grab_{};
};

#endif  // RUNNER_FLOAT_LYRICS_WINDOW_H_
