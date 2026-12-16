#include "float_lyrics_window.h"

#include <algorithm>
#include <iterator>
#include <memory>

// GDI+ headers use unqualified min/max, which NOMINMAX removes, and some of
// their parameters hide class members (C4458), which /W4 /WX would reject.
using std::max;
using std::min;
#pragma warning(push, 3)
#include <gdiplus.h>
#pragma warning(pop)

#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <windowsx.h>

namespace {
using flutter::EncodableMap;
using flutter::EncodableValue;
using namespace Gdiplus;

constexpr wchar_t kClassName[] = L"AsasfansNextFloatLyrics";
constexpr wchar_t kKey[] = L"Software\\Asasfans Next";
constexpr wchar_t kPosition[] = L"FloatLyricsTopLeft";

struct Button {
  const char* action;
  const wchar_t* icon;
  int x;
};

constexpr Button kButtons[] = {
    {"previous", L"\uE892", 5}, {"toggle", L"\uE768", 37},
    {"next", L"\uE893", 69},    {"smaller", L"A\u2212", 118},
    {"larger", L"A+", 150},     {"lock", L"\uE72E", 199},
    {"close", L"\uE711", 231},
};
constexpr int kCount = static_cast<int>(std::size(kButtons));

bool Enabled(int index, int size) {
  return !(index == 3 && size == 0) && !(index == 4 && size == 3);
}

template <typename T>
const T* Field(const EncodableMap& args, const char* key) {
  const auto it = args.find(EncodableValue(key));
  return it == args.end() ? nullptr : std::get_if<T>(&it->second);
}

std::wstring Wide(const std::string& text) {
  const int length = static_cast<int>(text.size());
  const int count =
      MultiByteToWideChar(CP_UTF8, 0, text.data(), length, nullptr, 0);
  std::wstring result(static_cast<size_t>(count), L'\0');
  if (count) {
    MultiByteToWideChar(CP_UTF8, 0, text.data(), length, result.data(), count);
  }
  return result;
}

void Backdrop(Graphics& g, const RectF& rect, Color color) {
  GraphicsPath path;
  const float right = rect.GetRight() - 32;
  const float bottom = rect.GetBottom() - 32;
  path.AddArc(rect.X, rect.Y, 32.f, 32.f, 180.f, 90.f);
  path.AddArc(right, rect.Y, 32.f, 32.f, 270.f, 90.f);
  path.AddArc(right, bottom, 32.f, 32.f, 0.f, 90.f);
  path.AddArc(rect.X, bottom, 32.f, 32.f, 90.f, 90.f);
  path.CloseFigure();
  SolidBrush brush(color);
  g.FillPath(&brush, &path);
}

void DrawLine(Graphics& g, const std::wstring& text, float width, float center,
              float size, bool main) {
  Font font(L"Microsoft YaHei UI", size,
            main ? FontStyleBold : FontStyleRegular, UnitPixel);
  StringFormat format;
  format.SetAlignment(StringAlignmentCenter);
  format.SetLineAlignment(StringAlignmentCenter);
  format.SetFormatFlags(StringFormatFlagsNoWrap);
  format.SetTrimming(StringTrimmingEllipsisCharacter);
  RectF bounds(18, center - size, width - 36, size * 2);
  SolidBrush shadow(Color(65, 0, 0, 0));
  for (float x : {-1.f, 1.f}) {
    for (float y : {0.f, 2.f}) {
      RectF offset = bounds;
      offset.Offset(x, y);
      g.DrawString(text.c_str(), -1, &font, offset, &format, &shadow);
    }
  }
  SolidBrush ink(Color(static_cast<BYTE>(main ? 255 : 174), 255, 255, 255));
  g.DrawString(text.c_str(), -1, &font, bounds, &format, &ink);
}
}  // namespace

FloatLyricsWindow::FloatLyricsWindow(flutter::BinaryMessenger* messenger,
                                     HWND main_window)
    : channel_(messenger, "asasfans.next/float_lyrics",
               &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler(
      [this, main_window](
          const flutter::MethodCall<EncodableValue>& call,
          std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
        const auto& method = call.method_name();
        if (method == "available" || method == "permitted") {
          return result->Success(EncodableValue(true));
        }
        if (method == "requestPermission") {
          return result->Success();
        }
        if (method == "hide") {
          if (window_) {
            if (GetCapture() == window_) ReleaseCapture();
            EndDrag();
            ShowWindow(window_, SW_HIDE);
          }
          return result->Success();
        }
        if (method != "show") return result->NotImplemented();

        const auto* args = std::get_if<EncodableMap>(call.arguments());
        if (!args) return result->Error("invalid_arguments");
        const auto* line = Field<std::string>(*args, "line");
        const auto* next = Field<std::string>(*args, "next");
        const auto* size = Field<int32_t>(*args, "size");
        const auto* opacity = Field<double>(*args, "opacity");
        const auto* playing = Field<bool>(*args, "playing");
        const auto* locked = Field<bool>(*args, "locked");
        if (!line || !size || !opacity || !playing || !locked) {
          return result->Error("invalid_arguments");
        }
        line_ = Wide(*line);
        next_ = next ? Wide(*next) : L"";
        size_ = *size;
        opacity_ = *opacity;
        playing_ = *playing;
        locked_ = *locked;
        if (!Show(main_window)) return result->Error("float_lyrics_window");
        result->Success();
      });
}

FloatLyricsWindow::~FloatLyricsWindow() {
  channel_.SetMethodCallHandler(nullptr);
  if (window_) {
    // Messages sent while it is destroyed go straight to DefWindowProc.
    HWND window = window_;
    window_ = nullptr;
    DestroyWindow(window);
  }
  if (gdiplus_) {
    UnregisterClassW(kClassName, GetModuleHandle(nullptr));
    Gdiplus::GdiplusShutdown(gdiplus_);
  }
}

bool FloatLyricsWindow::Show(HWND main_window) {
  if (!gdiplus_) {
    Gdiplus::GdiplusStartupInput input;
    if (Gdiplus::GdiplusStartup(&gdiplus_, &input, nullptr) != Gdiplus::Ok) {
      return false;
    }
    WNDCLASSW wc{};
    wc.lpfnWndProc = WindowProc;
    wc.hInstance = GetModuleHandle(nullptr);
    wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
    wc.lpszClassName = kClassName;
    if (!RegisterClassW(&wc)) return false;
  }

  bool center = false;
  if (!window_) {
    POINT origin{};
    DWORD bytes = sizeof(origin);
    if (RegGetValueW(HKEY_CURRENT_USER, kKey, kPosition, RRF_RT_REG_BINARY,
                     nullptr, &origin, &bytes) != ERROR_SUCCESS ||
        !MonitorFromPoint(origin, MONITOR_DEFAULTTONULL)) {
      RECT frame;
      GetWindowRect(main_window, &frame);
      origin = {(frame.left + frame.right) / 2, (frame.top + frame.bottom) / 2};
      center = true;
    }
    window_ = CreateWindowExW(
        WS_EX_LAYERED | WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE,
        kClassName, L"", WS_POPUP, origin.x, origin.y, 1, 1, nullptr, nullptr,
        GetModuleHandle(nullptr), this);
    if (!window_) return false;
  }

  const LONG_PTR style = GetWindowLongPtr(window_, GWL_EXSTYLE);
  if (locked_ != ((style & WS_EX_TRANSPARENT) != 0)) {
    SetWindowLongPtr(window_, GWL_EXSTYLE, style ^ WS_EX_TRANSPARENT);
  }
  if (locked_ || !IsWindowVisible(window_)) {
    hover_ = false;
    hot_ = pressed_ = -1;
    if (GetCapture() == window_) ReleaseCapture();
    EndDrag();
  }
  if (!Render(center)) return false;
  if (!IsWindowVisible(window_)) ShowWindow(window_, SW_SHOWNOACTIVATE);
  return true;
}

bool FloatLyricsWindow::Render(bool center, const RECT* suggested) {
  RECT frame;
  if (suggested) {
    frame = *suggested;
  } else {
    GetWindowRect(window_, &frame);
  }
  POINT origin{frame.left, frame.top};
  HMONITOR monitor = MonitorFromRect(&frame, MONITOR_DEFAULTTONEAREST);
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (!GetMonitorInfo(monitor, &info)) return false;
  const RECT& area = info.rcWork;
  const int dpi = static_cast<int>(FlutterDesktopGetDpiForMonitor(monitor));
  scale_ = static_cast<float>(dpi) / 96;
  const int extra = next_.empty() ? 0 : 24 + size_ * 6;
  SIZE size{min<LONG>(MulDiv(760, dpi, 96), area.right - area.left),
            MulDiv(108 + extra, dpi, 96)};
  if (center) {
    origin = {area.left + (area.right - area.left - size.cx) / 2,
              area.bottom - size.cy - MulDiv(96, dpi, 96)};
  }
  // A drag in progress is brought back on screen when it ends.
  if (!dragging_) {
    origin.x = std::clamp(origin.x, area.left, area.right - size.cx);
    origin.y = std::clamp(origin.y, area.top, area.bottom - size.cy);
  }

  BITMAPINFO bitmap{};
  bitmap.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bitmap.bmiHeader.biWidth = size.cx;
  bitmap.bmiHeader.biHeight = -size.cy;
  bitmap.bmiHeader.biPlanes = 1;
  bitmap.bmiHeader.biBitCount = 32;
  void* pixels = nullptr;
  HDC dc = CreateCompatibleDC(nullptr);
  if (!dc) return false;
  HBITMAP dib =
      CreateDIBSection(dc, &bitmap, DIB_RGB_COLORS, &pixels, nullptr, 0);
  if (!dib) {
    DeleteDC(dc);
    return false;
  }
  HGDIOBJ previous = SelectObject(dc, dib);
  {
    Gdiplus::Bitmap surface(size.cx, size.cy, size.cx * 4,
                            PixelFormat32bppPARGB, static_cast<BYTE*>(pixels));
    Gdiplus::Graphics graphics(&surface);
    graphics.SetPageUnit(Gdiplus::UnitPixel);
    graphics.ScaleTransform(scale_, scale_);
    Draw(graphics, static_cast<float>(size.cx) / scale_);
  }
  POINT source{};
  BLENDFUNCTION blend{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
  const BOOL updated = UpdateLayeredWindow(window_, nullptr, &origin, &size, dc,
                                           &source, 0, &blend, ULW_ALPHA);
  SelectObject(dc, previous);
  DeleteObject(dib);
  DeleteDC(dc);
  return updated != FALSE;
}

void FloatLyricsWindow::Draw(Gdiplus::Graphics& g, float width) const {
  using namespace Gdiplus;
  g.Clear(Color(0, 0, 0, 0));
  g.SetSmoothingMode(SmoothingModeAntiAlias);
  g.SetTextRenderingHint(TextRenderingHintAntiAliasGridFit);
  const float size = 24.f + static_cast<float>(size_) * 6;
  // A zero-alpha pixel is click-through even when unlocked.
  const BYTE alpha =
      static_cast<BYTE>(max(locked_ ? 0.0 : 1.0, opacity_ * 255 + 0.5));
  Backdrop(g, RectF(0, 0, width, 108 + (next_.empty() ? 0 : size)),
           Color(alpha, 18, 18, 18));
  DrawLine(g, line_, width, 68, size, true);
  if (!next_.empty()) {
    DrawLine(g, next_, width, 68 + size * 1.25f, size * 2 / 3, false);
  }
  if (!hover_ || locked_) return;

  const float left = width / 2 - 132;
  Backdrop(g, RectF(left, 6, 264, 32), Color(97, 0, 0, 0));
  SolidBrush divider(Color(76, 255, 255, 255));
  for (float x : {107.f, 188.f}) {
    g.FillRectangle(&divider, left + x, 14.f, 1.f, 16.f);
  }
  Font icons(L"Segoe MDL2 Assets", 16, FontStyleRegular, UnitPixel);
  Font labels(L"Segoe UI", 13, FontStyleBold, UnitPixel);
  StringFormat format;
  format.SetAlignment(StringAlignmentCenter);
  format.SetLineAlignment(StringAlignmentCenter);
  format.SetFormatFlags(StringFormatFlagsNoWrap);
  for (int i = 0; i < kCount; ++i) {
    const Button& button = kButtons[i];
    const float x = left + static_cast<float>(button.x);
    const bool enabled = Enabled(i, size_);
    if (hot_ == i && enabled) {
      SolidBrush highlight(Color(41, 255, 255, 255));
      g.FillEllipse(&highlight, x, 8.f, 28.f, 28.f);
    }
    SolidBrush ink(
        Color(static_cast<BYTE>(enabled ? 255 : 102), 255, 255, 255));
    const wchar_t* icon = i == 1 && playing_ ? L"\uE769" : button.icon;
    g.DrawString(icon, -1, i == 3 || i == 4 ? &labels : &icons,
                 RectF(x, 8, 28, 28), &format, &ink);
  }
}

int FloatLyricsWindow::ButtonAt(POINT point) const {
  RECT rect;
  GetClientRect(window_, &rect);
  const float x =
      (static_cast<float>(point.x) - static_cast<float>(rect.right) / 2) /
          scale_ +
      132;
  const float y = static_cast<float>(point.y) / scale_;
  if (y < 8 || y >= 36) return -1;
  for (int i = 0; i < kCount; ++i) {
    const float left = static_cast<float>(kButtons[i].x);
    if (x >= left && x < left + 28) return i;
  }
  return -1;
}

void FloatLyricsWindow::EndDrag() {
  if (!dragging_) return;
  dragging_ = false;
  // Back inside a work area, then remembered for the next run.
  Render();
  RECT rect;
  GetWindowRect(window_, &rect);
  const POINT origin{rect.left, rect.top};
  RegSetKeyValueW(HKEY_CURRENT_USER, kKey, kPosition, REG_BINARY, &origin,
                  static_cast<DWORD>(sizeof(origin)));
}

void FloatLyricsWindow::Hover(bool inside, int button) {
  if (locked_ || (hover_ == inside && hot_ == button)) return;
  hover_ = inside;
  hot_ = button;
  Render();
}

LRESULT CALLBACK FloatLyricsWindow::WindowProc(HWND window, UINT message,
                                               WPARAM wparam, LPARAM lparam) {
  if (message == WM_NCCREATE) {
    auto* create = reinterpret_cast<CREATESTRUCTW*>(lparam);
    SetWindowLongPtr(window, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(create->lpCreateParams));
  }
  auto* self = reinterpret_cast<FloatLyricsWindow*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
  if (!self || !self->window_) {
    return DefWindowProc(window, message, wparam, lparam);
  }

  switch (message) {
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;
    case WM_NCHITTEST:
      // The system move loop handles WS_EX_NOACTIVATE windows poorly, so the
      // whole window is client area and drags are done by hand below.
      return self->locked_ ? HTTRANSPARENT : HTCLIENT;
    case WM_MOUSEMOVE: {
      // A window that is never foreground holds no real capture and can miss
      // the button-up outside itself.
      if (self->dragging_ && !(wparam & MK_LBUTTON)) self->EndDrag();
      if (self->dragging_) {
        POINT cursor;
        GetCursorPos(&cursor);
        SetWindowPos(window, nullptr, cursor.x - self->grab_.x,
                     cursor.y - self->grab_.y, 0, 0,
                     SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
        return 0;
      }
      TRACKMOUSEEVENT track{sizeof(track), TME_LEAVE, window, 0};
      TrackMouseEvent(&track);
      self->Hover(true,
                  self->ButtonAt({GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)}));
      return 0;
    }
    case WM_MOUSELEAVE:
      if (!self->dragging_) self->Hover(false, -1);
      return 0;
    case WM_LBUTTONDOWN: {
      const POINT point{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      // Anywhere but a shown control moves the window.
      self->pressed_ = self->hover_ ? self->ButtonAt(point) : -1;
      self->dragging_ = self->pressed_ < 0;
      self->grab_ = point;
      SetCapture(window);
      return 0;
    }
    case WM_LBUTTONUP: {
      const int button = self->pressed_;
      self->pressed_ = -1;
      ReleaseCapture();
      self->EndDrag();
      if (!self->locked_ && button >= 0 && Enabled(button, self->size_) &&
          button ==
              self->ButtonAt({GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)})) {
        self->channel_.InvokeMethod("action", std::make_unique<EncodableValue>(
                                                  kButtons[button].action));
      }
      return 0;
    }
    case WM_CAPTURECHANGED:
      self->pressed_ = -1;
      self->EndDrag();
      return 0;
    case WM_DPICHANGED:
      self->Render(false, reinterpret_cast<const RECT*>(lparam));
      return 0;
    case WM_DISPLAYCHANGE:
    case WM_SETTINGCHANGE:
      if (IsWindowVisible(window)) self->Render();
      break;
    case WM_CLOSE:
      self->channel_.InvokeMethod("action",
                                  std::make_unique<EncodableValue>("close"));
      return 0;
  }
  return DefWindowProc(window, message, wparam, lparam);
}
