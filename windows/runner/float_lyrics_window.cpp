#include "float_lyrics_window.h"

#include <algorithm>
#include <cmath>
#include <iterator>
#include <memory>

// GDI+ headers use unqualified min/max, which NOMINMAX removes, and some of
// their parameters hide class members (C4458), which /W4 /WX would reject.
using std::max;
using std::min;
#pragma warning(push, 3)
#include <gdiplus.h>
#pragma warning(pop)

#include <commctrl.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <windowsx.h>

#pragma comment(lib, "comctl32.lib")

namespace {
using flutter::EncodableMap;
using flutter::EncodableValue;
using namespace Gdiplus;

constexpr wchar_t kClassName[] = L"AsasfansNextFloatLyrics";
constexpr wchar_t kKey[] = L"Software\\Asasfans Next";
constexpr wchar_t kPosition[] = L"FloatLyricsTopLeft";
constexpr UINT_PTR kPollTimer = 1;
constexpr UINT kPollInterval = 120;

// Layout in pixels at 96 dpi.
constexpr int kStrip = 40;  // control bar strip above the rows
constexpr int kRowGap = 4;
constexpr int kPadding = 12;  // below the last row
constexpr float kInset = 24;
constexpr float kBarWidth = 286;
constexpr float kDividers[] = {102, 215};

struct Button {
  const char* action;
  const wchar_t* icon;  // Segoe MDL2 Assets, or a Segoe UI label
  const wchar_t* tip;
  int x;  // from the left end of the bar
};

constexpr Button kButtons[] = {
    {"previous", L"\uE892", L"\u4E0A\u4E00\u9996", 0},
    {"toggle", L"\uE768", L"\u64AD\u653E", 32},
    {"next", L"\uE893", L"\u4E0B\u4E00\u9996", 64},
    {"smaller", L"A\u2212", L"\u7F29\u5C0F\u5B57\u53F7", 113},
    {"larger", L"A+", L"\u653E\u5927\u5B57\u53F7", 145},
    {"color", L"\uE790", L"\u6B4C\u8BCD\u989C\u8272", 177},
    {"lock", L"\uE72E", L"\u9501\u5B9A", 226},
    {"close", L"\uE711", L"\u5173\u95ED", 258},
    // Shown alone at the top centre while locked.
    {"unlock", L"\uE785", L"\u89E3\u9501", 0},
};
constexpr int kButtonCount = static_cast<int>(std::size(kButtons));
// The bar's buttons are the ones before it.
constexpr int kUnlock = kButtonCount - 1;

bool Enabled(int index, int size) {
  return !(index == 3 && size == 0) && !(index == 4 && size == 3);
}

int FontPixels(int size) { return 24 + size * 6; }

// round(font * 1.4)
int RowHeight(int size) { return (FontPixels(size) * 14 + 5) / 10; }

int Height(int rows, int size) {
  return kStrip + rows * RowHeight(size) + (rows - 1) * kRowGap + kPadding;
}

RectF ButtonBounds(int index, float width) {
  if (index == kUnlock) return RectF(width / 2 - 16, 4, 32, 32);
  return RectF(width / 2 - kBarWidth / 2 +
                   static_cast<float>(kButtons[index].x),
               6, 28, 28);
}

TOOLINFOW Tool(HWND window, int index) {
  TOOLINFOW tool{};
  // The runner has no manifest for common controls 6, and version 5 rejects
  // the full structure.
  tool.cbSize = static_cast<UINT>(TTTOOLINFOW_V2_SIZE);
  tool.hwnd = window;
  tool.uId = static_cast<UINT_PTR>(index);
  return tool;
}

template <typename T>
const T* Field(const EncodableMap& args, const char* key) {
  const auto it = args.find(EncodableValue(key));
  return it == args.end() ? nullptr : std::get_if<T>(&it->second);
}

std::optional<LyricSweep> ReadSweep(const EncodableMap& args) {
  const auto* from = Field<int32_t>(args, "from");
  const auto* to = Field<int32_t>(args, "to");
  const auto* fraction = Field<double>(args, "fraction");
  if (!from || !to || !fraction) return std::nullopt;
  return LyricSweep{*from, *to, static_cast<float>(*fraction)};
}

// 0xAARRGGBB, which arrives as a 64-bit integer above 0x7FFFFFFF.
std::optional<uint32_t> Argb(const EncodableMap& args) {
  if (const auto* wide = Field<int64_t>(args, "color")) {
    return static_cast<uint32_t>(*wide);
  }
  if (const auto* narrow = Field<int32_t>(args, "color")) {
    return static_cast<uint32_t>(*narrow);
  }
  return std::nullopt;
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

float InkWidth(const FontFamily& family, const std::wstring& text,
               float font) {
  GraphicsPath path;
  path.AddString(text.c_str(), -1, &family, FontStyleBold, font, PointF(),
                 StringFormat::GenericTypographic());
  RectF bounds;
  path.GetBounds(&bounds);
  return bounds.Width;
}

// Cuts the tail of |text| behind an ellipsis until it is |width| wide.
std::wstring Fit(const FontFamily& family, const std::wstring& text,
                 float font, float width) {
  if (InkWidth(family, text, font) <= width) return text;
  // |low| characters fit with the ellipsis, |high| do not.
  size_t low = 0;
  size_t high = text.size();
  while (high - low > 1) {
    const size_t middle = low + (high - low) / 2;
    if (InkWidth(family, text.substr(0, middle) + L'\u2026', font) <= width) {
      low = middle;
    } else {
      high = middle;
    }
  }
  if (low > 0 && IS_HIGH_SURROGATE(text[low - 1])) --low;
  return text.substr(0, low) + L'\u2026';
}

// A soft shadow, then the outline, then the fill on top so the glyphs keep
// their full shape.
void Outline(Graphics& g, const FontFamily& family, const std::wstring& text,
             const RectF& box, StringAlignment align, float font,
             const Color& fill, std::optional<LyricSweep> sweep = std::nullopt) {
  if (text.empty()) return;
  // The visible outline; the pen is twice as wide since the fill covers its
  // inner half, as on macOS and Android.
  const float stroke = max(1.5f, font * .075f);
  StringFormat format(StringFormat::GenericTypographic());
  format.SetAlignment(align);
  format.SetLineAlignment(StringAlignmentCenter);
  // Laid out as InkWidth measured it.
  format.SetFormatFlags(format.GetFormatFlags() | StringFormatFlagsNoWrap);
  format.SetTrimming(StringTrimmingNone);
  GraphicsPath path;
  const auto viewport = g.Save();
  RectF layout = box;
  float edge = 0;
  if (sweep) {
    const float width = InkWidth(family, text, font);
    auto prefix = [&](int32_t index) {
      return index <= 0 ? 0.f : InkWidth(family, text.substr(0, static_cast<size_t>(index)), font);
    };
    const float start = prefix(sweep->from);
    edge = start + (prefix(sweep->to) - start) * sweep->fraction;
    if (width > box.Width) {
      layout.X -= std::clamp(edge - .55f * box.Width, 0.f, width - box.Width);
      layout.Width = width + 2 * font;
      format.SetAlignment(StringAlignmentNear);
    }
    g.SetClip(RectF(box.X - stroke, box.Y, box.Width + 2 * stroke, box.Height), CombineModeIntersect);
  }
  const auto fitted = sweep ? text : Fit(family, text, font, box.Width - 2 * stroke);
  path.AddString(fitted.c_str(), -1, &family, FontStyleBold, font, layout, &format);
  Pen shadow(Color(56, 0, 0, 0), 2 * stroke + 2);
  shadow.SetLineJoin(LineJoinRound);
  const GraphicsState state = g.Save();
  g.TranslateTransform(0.f, 1.5f);
  g.DrawPath(&shadow, &path);
  g.Restore(state);
  Pen pen(Color(179, 0, 0, 0), 2 * stroke);
  pen.SetLineJoin(LineJoinRound);
  g.DrawPath(&pen, &path);
  if (sweep) {
    SolidBrush rest(fill.GetValue() == 0xFFFFFFFFu ? Color(210, 210, 210) : Color(255, 255, 255));
    g.FillPath(&rest, &path);
    RectF bounds;
    path.GetBounds(&bounds);
    g.SetClip(RectF(bounds.X, bounds.Y, edge, bounds.Height), CombineModeIntersect);
  }
  SolidBrush brush(fill);
  g.FillPath(&brush, &path);
  g.Restore(viewport);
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
            SetPolling(false);
            if (tips_) SendMessageW(tips_, TTM_POP, 0, 0);
            ShowWindow(window_, SW_HIDE);
          }
          return result->Success();
        }
        if (method == "resetPosition") {
          if (!ResetPosition(main_window)) {
            return result->Error("float_lyrics_window");
          }
          return result->Success();
        }
        if (method == "progress") {
          const auto* data = std::get_if<EncodableMap>(call.arguments());
          if (data && window_ && IsWindowVisible(window_)) {
            sweep_ = ReadSweep(*data);
            Render();
          }
          return result->Success();
        }
        if (method != "show") return result->NotImplemented();

        const auto* args = std::get_if<EncodableMap>(call.arguments());
        if (!args) return result->Error("invalid_arguments");
        const auto* line = Field<std::string>(*args, "line");
        const auto* next = Field<std::string>(*args, "next");
        const auto* first = Field<bool>(*args, "first");
        const auto* rows = Field<int32_t>(*args, "rows");
        const auto color = Argb(*args);
        const auto* playing = Field<bool>(*args, "playing");
        const auto* locked = Field<bool>(*args, "locked");
        const auto* size = Field<int32_t>(*args, "size");
        if (!line || !rows || *rows < 1 || *rows > 2 || !color || !playing ||
            !locked || !size || *size < 0 || *size > 3) {
          return result->Error("invalid_arguments");
        }
        const bool lock_changed = locked_ != *locked;
        line_ = Wide(*line);
        sweep_ = ReadSweep(*args);
        next_ = next ? Wide(*next) : L"";
        first_ = first ? std::optional<bool>(*first) : std::nullopt;
        rows_ = *rows;
        color_ = *color;
        size_ = *size;
        playing_ = *playing;
        locked_ = *locked;
        if (!Show(main_window, lock_changed)) {
          return result->Error("float_lyrics_window");
        }
        result->Success();
      });
}

FloatLyricsWindow::~FloatLyricsWindow() {
  channel_.SetMethodCallHandler(nullptr);
  if (window_) {
    // Messages sent while it is destroyed go straight to DefWindowProc. The
    // tooltip window is owned by it and goes with it.
    HWND window = window_;
    window_ = nullptr;
    DestroyWindow(window);
  }
  if (gdiplus_) {
    UnregisterClassW(kClassName, GetModuleHandle(nullptr));
    Gdiplus::GdiplusShutdown(gdiplus_);
  }
}

bool FloatLyricsWindow::Show(HWND main_window, bool lock_changed) {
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

    // The buttons work without tooltips if the control is missing. Always
    // shown, as the window is never active.
    INITCOMMONCONTROLSEX controls{sizeof(controls), ICC_TAB_CLASSES};
    InitCommonControlsEx(&controls);
    tips_ = CreateWindowExW(
        WS_EX_TOPMOST, TOOLTIPS_CLASSW, nullptr,
        WS_POPUP | TTS_ALWAYSTIP | TTS_NOPREFIX, CW_USEDEFAULT, CW_USEDEFAULT,
        CW_USEDEFAULT, CW_USEDEFAULT, window_, nullptr,
        GetModuleHandle(nullptr), nullptr);
    if (tips_) {
      for (int i = 0; i < kButtonCount; ++i) {
        TOOLINFOW tool = Tool(window_, i);
        tool.uFlags = TTF_SUBCLASS;
        // LPSTR_TEXTCALLBACKW without its 32-bit cast: text comes from
        // TTN_GETDISPINFOW.
        tool.lpszText = reinterpret_cast<LPWSTR>(static_cast<INT_PTR>(-1));
        SendMessageW(tips_, TTM_ADDTOOLW, 0, reinterpret_cast<LPARAM>(&tool));
      }
    }
  }

  if (lock_changed || !IsWindowVisible(window_)) {
    hover_ = false;
    hot_ = pressed_ = -1;
    if (GetCapture() == window_) ReleaseCapture();
    EndDrag();
    if (tips_) SendMessageW(tips_, TTM_POP, 0, 0);
  }
  UpdateClickThrough();
  if (!Render(center)) return false;
  if (!IsWindowVisible(window_)) ShowWindow(window_, SW_SHOWNOACTIVATE);
  SetPolling(locked_);
  return true;
}

bool FloatLyricsWindow::ResetPosition(HWND main_window) {
  const LSTATUS status =
      RegDeleteKeyValueW(HKEY_CURRENT_USER, kKey, kPosition);
  if (status != ERROR_SUCCESS && status != ERROR_FILE_NOT_FOUND) return false;
  if (!window_) return true;
  // A drag in progress is dropped without saving where it got to.
  dragging_ = false;
  if (GetCapture() == window_) ReleaseCapture();
  // The default place on the screen with the app's window.
  RECT frame;
  GetWindowRect(main_window, &frame);
  return Render(true, &frame);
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
  // 800 wide, or the work area less 32 when that is narrower.
  SIZE size{min<LONG>(MulDiv(800, dpi, 96),
                      area.right - area.left - MulDiv(32, dpi, 96)),
            MulDiv(Height(rows_, size_), dpi, 96)};
  if (center) {
    origin = {area.left + (area.right - area.left - size.cx) / 2,
              area.bottom - size.cy - MulDiv(96, dpi, 96)};
  }
  // A drag in progress is brought back on screen when it ends.
  if (!dragging_) {
    origin.x = std::clamp(origin.x, area.left, area.right - size.cx);
    origin.y = std::clamp(origin.y, area.top, area.bottom - size.cy);
  }
  const float width = static_cast<float>(size.cx) / scale_;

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
    Draw(graphics, width);
  }
  POINT source{};
  BLENDFUNCTION blend{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
  const BOOL updated = UpdateLayeredWindow(window_, nullptr, &origin, &size, dc,
                                           &source, 0, &blend, ULW_ALPHA);
  SelectObject(dc, previous);
  DeleteObject(dib);
  DeleteDC(dc);
  PlaceTips(width);
  return updated != FALSE;
}

void FloatLyricsWindow::Draw(Gdiplus::Graphics& g, float width) const {
  using namespace Gdiplus;
  // A zero-alpha pixel is click-through even when unlocked, so the idle
  // window keeps an invisible backing for hover and drag.
  g.Clear(Color(static_cast<BYTE>(locked_ ? 0 : 1), 0, 0, 0));
  g.SetSmoothingMode(SmoothingModeAntiAlias);
  g.SetTextRenderingHint(TextRenderingHintAntiAliasGridFit);
  const float height = static_cast<float>(Height(rows_, size_));

  if (hover_ && !locked_) {
    GraphicsPath backdrop;
    const float right = width - 32;
    const float bottom = height - 32;
    backdrop.AddArc(0.f, 0.f, 32.f, 32.f, 180.f, 90.f);
    backdrop.AddArc(right, 0.f, 32.f, 32.f, 270.f, 90.f);
    backdrop.AddArc(right, bottom, 32.f, 32.f, 0.f, 90.f);
    backdrop.AddArc(0.f, bottom, 32.f, 32.f, 90.f, 90.f);
    backdrop.CloseFigure();
    SolidBrush dark(Color(174, 23, 20, 28));
    g.FillPath(&dark, &backdrop);
    SolidBrush divider(Color(76, 255, 255, 255));
    for (float x : kDividers) {
      g.FillRectangle(&divider, width / 2 - kBarWidth / 2 + x, 12.f, 1.f,
                      16.f);
    }
  }
  if (hover_) {
    Font icons(L"Segoe MDL2 Assets", 16, FontStyleRegular, UnitPixel);
    Font labels(L"Segoe UI", 13, FontStyleBold, UnitPixel);
    StringFormat format;
    format.SetAlignment(StringAlignmentCenter);
    format.SetLineAlignment(StringAlignmentCenter);
    format.SetFormatFlags(StringFormatFlagsNoWrap);
    SolidBrush highlight(Color(41, 255, 255, 255));
    if (locked_) {
      SolidBrush dark(Color(174, 23, 20, 28));
      g.FillEllipse(&dark, ButtonBounds(kUnlock, width));
    }
    const int from = locked_ ? kUnlock : 0;
    const int to = locked_ ? kButtonCount : kUnlock;
    for (int i = from; i < to; ++i) {
      const RectF box = ButtonBounds(i, width);
      const bool enabled = Enabled(i, size_);
      if (hot_ == i && enabled) g.FillEllipse(&highlight, box);
      SolidBrush ink(
          Color(static_cast<BYTE>(enabled ? 255 : 102), 255, 255, 255));
      const wchar_t* icon = i == 1 && playing_ ? L"\uE769" : kButtons[i].icon;
      g.DrawString(icon, -1, i == 3 || i == 4 ? &labels : &icons, box,
                   &format, &ink);
    }
  }

  FontFamily family(L"Microsoft YaHei UI");
  const float font = static_cast<float>(FontPixels(size_));
  const float row = static_cast<float>(RowHeight(size_));
  const float strip = static_cast<float>(kStrip);
  const float inner = width - kInset * 2;
  const Color current(static_cast<ARGB>(color_));
  const Color other(210, 255, 255, 255);
  if (rows_ == 2 && first_.has_value()) {
    // Lines take turns between a left-aligned top row and a right-aligned
    // bottom row.
    const bool top = *first_;
    const float upper = strip + row / 2;
    const float lower = upper + row + static_cast<float>(kRowGap);
    Outline(g, family, top ? line_ : next_,
            RectF(kInset, upper - font, inner, font * 2), StringAlignmentNear,
            font, top ? current : other, top ? sweep_ : std::nullopt);
    Outline(g, family, top ? next_ : line_,
            RectF(kInset, lower - font, inner, font * 2), StringAlignmentFar,
            font, top ? other : current, top ? std::nullopt : sweep_);
  } else {
    const float middle = (strip + height - static_cast<float>(kPadding)) / 2;
    Outline(g, family, line_, RectF(kInset, middle - font, inner, font * 2),
            StringAlignmentCenter, font, current, sweep_);
  }
}

void FloatLyricsWindow::PlaceTips(float width) {
  static_assert(sizeof(tip_areas_) / sizeof(tip_areas_[0]) ==
                std::size(kButtons));
  if (!tips_) return;
  const auto pixel = [this](float value) {
    return static_cast<LONG>(std::lround(value * scale_));
  };
  for (int i = 0; i < kButtonCount; ++i) {
    // Only the buttons this lock state can show have an area.
    RECT area{};
    if (locked_ == (i == kUnlock)) {
      const RectF bounds = ButtonBounds(i, width);
      area = {pixel(bounds.X), pixel(bounds.Y), pixel(bounds.GetRight()),
              pixel(bounds.GetBottom())};
    }
    RECT& placed = tip_areas_[i];
    if (EqualRect(&area, &placed)) continue;
    placed = area;
    TOOLINFOW tool = Tool(window_, i);
    tool.rect = area;
    SendMessageW(tips_, TTM_NEWTOOLRECTW, 0, reinterpret_cast<LPARAM>(&tool));
  }
}

int FloatLyricsWindow::ButtonAt(POINT point) const {
  RECT rect;
  GetClientRect(window_, &rect);
  const float width = static_cast<float>(rect.right) / scale_;
  const float x = static_cast<float>(point.x) / scale_;
  const float y = static_cast<float>(point.y) / scale_;
  if (locked_) {
    return ButtonBounds(kUnlock, width).Contains(x, y) ? kUnlock : -1;
  }
  for (int i = 0; i < kUnlock; ++i) {
    if (ButtonBounds(i, width).Contains(x, y)) return i;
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

void FloatLyricsWindow::Poll() {
  POINT cursor{};
  RECT frame;
  GetWindowRect(window_, &frame);
  const bool inside = GetCursorPos(&cursor) && PtInRect(&frame, cursor);
  const int hot =
      inside ? ButtonAt({cursor.x - frame.left, cursor.y - frame.top}) : -1;
  const bool changed = inside != hover_ || hot != hot_;
  hover_ = inside;
  hot_ = hot;
  UpdateClickThrough();
  if (changed) Render();
}

void FloatLyricsWindow::SetPolling(bool on) {
  if (on == polling_) return;
  if (on) {
    polling_ = SetTimer(window_, kPollTimer, kPollInterval, nullptr) != 0;
  } else {
    KillTimer(window_, kPollTimer);
    polling_ = false;
  }
}

void FloatLyricsWindow::UpdateClickThrough() {
  // Locked, the window takes the pointer only over the unlock button.
  const bool through = locked_ && hot_ != kUnlock;
  const LONG_PTR style = GetWindowLongPtr(window_, GWL_EXSTYLE);
  if (through != ((style & WS_EX_TRANSPARENT) != 0)) {
    SetWindowLongPtr(window_, GWL_EXSTYLE, style ^ WS_EX_TRANSPARENT);
  }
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
    case WM_NCHITTEST: {
      // The system move loop handles WS_EX_NOACTIVATE windows poorly, so the
      // whole window is client area and drags are done by hand below.
      // Locked, only the unlock button takes the pointer.
      if (!self->locked_) return HTCLIENT;
      POINT point{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      ScreenToClient(window, &point);
      return self->ButtonAt(point) == kUnlock ? HTCLIENT : HTTRANSPARENT;
    }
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
      if (self->locked_) {
        self->Poll();
      } else {
        self->Hover(true, self->ButtonAt(
                              {GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)}));
      }
      return 0;
    }
    case WM_MOUSELEAVE:
      if (self->locked_) {
        self->Poll();
      } else if (!self->dragging_) {
        self->Hover(false, -1);
      }
      return 0;
    case WM_TIMER:
      if (wparam == kPollTimer) {
        if (self->locked_) self->Poll();
        return 0;
      }
      break;
    case WM_LBUTTONDOWN: {
      const POINT point{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      const int button = self->ButtonAt(point);
      if (self->locked_) {
        // Only the unlock button is pressed; the window never moves.
        self->pressed_ = button;
        if (button < 0) return 0;
      } else {
        // Anywhere but a shown control moves the window.
        self->pressed_ = self->hover_ ? button : -1;
        self->dragging_ = self->pressed_ < 0;
        self->grab_ = point;
      }
      SetCapture(window);
      return 0;
    }
    case WM_LBUTTONUP: {
      const int button = self->pressed_;
      self->pressed_ = -1;
      ReleaseCapture();
      self->EndDrag();
      // ButtonAt only finds the controls of the current lock state.
      if (button >= 0 && Enabled(button, self->size_) &&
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
    case WM_NOTIFY: {
      auto* tip = reinterpret_cast<NMTTDISPINFOW*>(lparam);
      if (tip->hdr.hwndFrom == self->tips_ &&
          tip->hdr.code == TTN_GETDISPINFOW &&
          tip->hdr.idFrom < std::size(kButtons)) {
        const int index = static_cast<int>(tip->hdr.idFrom);
        // The play button's tip follows its icon.
        tip->lpszText = const_cast<LPWSTR>(
            index == 1 && self->playing_ ? L"\u6682\u505C"
                                         : kButtons[index].tip);
      }
      return 0;
    }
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
