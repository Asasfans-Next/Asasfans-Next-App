#ifndef RUNNER_FLOAT_LYRICS_WINDOW_H_
#define RUNNER_FLOAT_LYRICS_WINDOW_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <cstdint>
#include <optional>
#include <string>

namespace Gdiplus {
class Graphics;
}

struct LyricSweep {
  int32_t from;
  int32_t to;
  float fraction;
};

class FloatLyricsWindow {
 public:
  FloatLyricsWindow(flutter::BinaryMessenger* messenger, HWND main_window);
  ~FloatLyricsWindow();

 private:
  static LRESULT CALLBACK WindowProc(HWND window, UINT message, WPARAM wparam,
                                     LPARAM lparam);
  bool Show(HWND main_window, bool lock_changed);
  bool ResetPosition(HWND main_window);
  bool Render(bool center = false, const RECT* suggested = nullptr);
  void Draw(Gdiplus::Graphics& graphics, float width) const;
  void PlaceTips(float width);
  int ButtonAt(POINT point) const;
  void Hover(bool inside, int button);
  void Poll();
  void SetPolling(bool on);
  void UpdateClickThrough();
  void EndDrag();

  flutter::MethodChannel<flutter::EncodableValue> channel_;
  HWND window_ = nullptr;
  // Tooltips for the buttons; null when the control could not be created.
  HWND tips_ = nullptr;
  ULONG_PTR gdiplus_ = 0;
  float scale_ = 1;
  std::wstring line_;
  std::wstring next_;
  std::optional<LyricSweep> sweep_;
  // Two-row placement of |line_|: true the top row, false the bottom row,
  // none a single centred line.
  std::optional<bool> first_;
  int rows_ = 1;
  int size_ = 1;
  uint32_t color_ = 0xFFFFFFFF;
  bool playing_ = false;
  bool locked_ = false;
  // Pointer over the window: shows the bar, or the unlock button if locked.
  bool hover_ = false;
  int hot_ = -1;
  int pressed_ = -1;
  // Locked and visible: the pointer is polled to find the unlock button.
  bool polling_ = false;
  // Areas last given to |tips_|, in window pixels: the bar's buttons, then
  // the unlock button.
  RECT tip_areas_[9] = {};
  // Set while the window follows the mouse; |grab_| is where it was pressed,
  // in window pixels.
  bool dragging_ = false;
  POINT grab_{};
};

#endif  // RUNNER_FLOAT_LYRICS_WINDOW_H_
