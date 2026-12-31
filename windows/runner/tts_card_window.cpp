#include "tts_card_window.h"

#include <flutter/standard_method_codec.h>
#include <windowsx.h>

#include <algorithm>
#include <cmath>
#include <string>

namespace {

constexpr wchar_t kWindowClassName[] = L"MasiroTtsCardWindow";
constexpr double kCardWidth = 360.0;
constexpr double kCardHeight = 126.0;
constexpr double kCollapsedWidth = 280.0;
constexpr double kCollapsedHeight = 52.0;

std::wstring GetString(const flutter::EncodableMap& map, const char* key) {
  const auto iterator = map.find(flutter::EncodableValue(std::string(key)));
  if (iterator == map.end()) return L"";
  const auto* value = std::get_if<std::string>(&iterator->second);
  if (value == nullptr) return L"";
  return TtsCardWindow::Utf8ToWide(*value);
}

double GetDouble(const flutter::EncodableMap& map, const char* key,
                 double fallback) {
  const auto iterator = map.find(flutter::EncodableValue(std::string(key)));
  if (iterator == map.end()) return fallback;
  if (const auto* value = std::get_if<double>(&iterator->second)) return *value;
  if (const auto* value32 = std::get_if<int32_t>(&iterator->second)) {
    return static_cast<double>(*value32);
  }
  return fallback;
}

bool GetBool(const flutter::EncodableMap& map, const char* key,
             bool fallback) {
  const auto iterator = map.find(flutter::EncodableValue(std::string(key)));
  if (iterator == map.end()) return fallback;
  const auto* value = std::get_if<bool>(&iterator->second);
  return value == nullptr ? fallback : *value;
}

}  // namespace

TtsCardWindow::TtsCardWindow(flutter::BinaryMessenger* messenger)
    : messenger_(messenger) {
  const int dpi = GetDpiForSystem();
  scale_ = dpi > 0 ? static_cast<double>(dpi) / 96.0 : 1.0;
  channel_ = std::make_unique<
      flutter::MethodChannel<flutter::EncodableValue>>(
      messenger_, "com.qingnovel.masiro/tts_card",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "show" || call.method_name() == "update") {
          if (call.arguments() != nullptr) {
            const auto* map =
                std::get_if<flutter::EncodableMap>(call.arguments());
            if (map != nullptr) UpdateState(*map);
          }
          ShowCard();
          result->Success();
          return;
        }
        if (call.method_name() == "hide") {
          HideCard();
          result->Success();
          return;
        }
        result->NotImplemented();
      });
  EnsureWindow();
}

TtsCardWindow::~TtsCardWindow() {
  if (hwnd_ != nullptr) {
    DestroyWindow(hwnd_);
    hwnd_ = nullptr;
  }
  if (title_font_ != nullptr) DeleteObject(title_font_);
  if (body_font_ != nullptr) DeleteObject(body_font_);
  if (button_font_ != nullptr) DeleteObject(button_font_);
}

std::wstring TtsCardWindow::Utf8ToWide(const std::string& value) {
  if (value.empty()) return L"";
  const int size = MultiByteToWideChar(CP_UTF8, 0, value.c_str(),
                                       static_cast<int>(value.size()), nullptr,
                                       0);
  if (size <= 0) return L"";
  std::wstring result(static_cast<size_t>(size), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, value.c_str(),
                      static_cast<int>(value.size()), result.data(), size);
  return result;
}

void TtsCardWindow::EnsureWindow() {
  if (hwnd_ != nullptr) return;
  HINSTANCE instance = GetModuleHandleW(nullptr);
  WNDCLASSEXW window_class = {};
  window_class.cbSize = sizeof(window_class);
  window_class.lpfnWndProc = &TtsCardWindow::WndProc;
  window_class.hInstance = instance;
  window_class.hCursor = LoadCursorW(nullptr, IDC_ARROW);
  window_class.lpszClassName = kWindowClassName;
  RegisterClassExW(&window_class);

  RECT work_area = {};
  SystemParametersInfoW(SPI_GETWORKAREA, 0, &work_area, 0);
  const int width = CardWidth();
  const int height = CardHeight();
  const int x = std::max(0, static_cast<int>(work_area.right) - width - 16);
  const int y = std::max(0, static_cast<int>(work_area.bottom) - height - 16);
  hwnd_ = CreateWindowExW(
      WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE, kWindowClassName,
      L"", WS_POPUP, x, y, width, height, nullptr, nullptr, instance, this);
  if (hwnd_ == nullptr) return;
  SetWindowRgn(
      hwnd_,
      CreateRoundRectRgn(0, 0, width + 1, height + 1,
                         static_cast<int>(22 * scale_),
                         static_cast<int>(22 * scale_)),
      TRUE);
}

bool TtsCardWindow::IsCollapsed() const { return collapsed_; }

int TtsCardWindow::CardWidth() const {
  return static_cast<int>(
      (collapsed_ ? kCollapsedWidth : kCardWidth) * scale_ + 0.5);
}

int TtsCardWindow::CardHeight() const {
  return static_cast<int>(
      (collapsed_ ? kCollapsedHeight : kCardHeight) * scale_ + 0.5);
}

void TtsCardWindow::ApplySize(bool show) {
  if (hwnd_ == nullptr) return;
  RECT work_area = {};
  SystemParametersInfoW(SPI_GETWORKAREA, 0, &work_area, 0);
  const int width = CardWidth();
  const int height = CardHeight();
  const int x = std::max(0, static_cast<int>(work_area.right) - width - 16);
  const int y = std::max(0, static_cast<int>(work_area.bottom) - height - 16);
  UINT flags = SWP_NOACTIVATE | SWP_NOOWNERZORDER;
  if (show) flags |= SWP_SHOWWINDOW;
  SetWindowPos(hwnd_, HWND_TOPMOST, x, y, width, height, flags);
  SetWindowRgn(
      hwnd_,
      CreateRoundRectRgn(0, 0, width + 1, height + 1,
                         static_cast<int>(22 * scale_),
                         static_cast<int>(22 * scale_)),
      TRUE);
}

void TtsCardWindow::SetCollapsed(bool collapsed) {
  if (collapsed_ == collapsed) return;
  collapsed_ = collapsed;
  if (hwnd_ != nullptr) ApplySize(visible_);
  if (hwnd_ != nullptr) InvalidateRect(hwnd_, nullptr, FALSE);
}

RECT TtsCardWindow::ToggleRect() const {
  return LogicalRect(CardWidth() / scale_ - 42, 8, CardWidth() / scale_ - 12,
                     34);
}

RECT TtsCardWindow::CollapsedPlayRect() const {
  return LogicalRect(CardWidth() / scale_ - 84, 8,
                     CardWidth() / scale_ - 50, 42);
}

void TtsCardWindow::UpdateState(const flutter::EncodableMap& state) {
  const std::wstring next_title = GetString(state, "title");
  if (!next_title.empty()) title_ = next_title;
  chapter_ = GetString(state, "chapter");
  rate_ = GetDouble(state, "rate", 1.0);
  playing_ = GetBool(state, "playing", playing_);
  if (hwnd_ != nullptr) InvalidateRect(hwnd_, nullptr, FALSE);
}

void TtsCardWindow::ShowCard() {
  if (hwnd_ == nullptr) EnsureWindow();
  if (hwnd_ == nullptr) return;
  visible_ = true;
  ShowWindow(hwnd_, SW_SHOWNOACTIVATE);
  ApplySize(true);
  InvalidateRect(hwnd_, nullptr, FALSE);
}

void TtsCardWindow::HideCard() {
  collapsed_ = false;
  visible_ = false;
  if (hwnd_ != nullptr) {
    ApplySize(false);
    ShowWindow(hwnd_, SW_HIDE);
  }
}

void TtsCardWindow::SendCommand(const char* command) {
  if (channel_ == nullptr) return;
  channel_->InvokeMethod(
      "command",
      std::make_unique<flutter::EncodableValue>(std::string(command)));
}

RECT TtsCardWindow::LogicalRect(double left, double top, double right,
                                double bottom) const {
  return RECT{
      static_cast<LONG>(left * scale_ + 0.5),
      static_cast<LONG>(top * scale_ + 0.5),
      static_cast<LONG>(right * scale_ + 0.5),
      static_cast<LONG>(bottom * scale_ + 0.5),
  };
}

RECT TtsCardWindow::ButtonRect(int index) const {
  constexpr double button_size = 44.0;
  constexpr double gap = 10.0;
  const double row_width = button_size * 4 + gap * 3;
  const double start = (kCardWidth - row_width) / 2.0;
  const double left = start + index * (button_size + gap);
  return LogicalRect(left, 80.0, left + button_size, 117.0);
}

void TtsCardWindow::OnClick(int x, int y) {
  const POINT point{x, y};
  RECT toggle = ToggleRect();
  if (PtInRect(&toggle, point) != FALSE) {
    SetCollapsed(!collapsed_);
    return;
  }
  if (collapsed_) {
    RECT play = CollapsedPlayRect();
    if (PtInRect(&play, point) != FALSE) SendCommand("toggle");
    return;
  }
  for (int index = 0; index < 4; ++index) {
    const RECT rect = ButtonRect(index);
    if (PtInRect(&rect, point) == FALSE) continue;
    switch (index) {
      case 0:
        SendCommand("toggle");
        break;
      case 1:
        SendCommand("speedDown");
        break;
      case 2:
        SendCommand("speedUp");
        break;
      case 3:
        SendCommand("stop");
        break;
    }
    return;
  }
}

void TtsCardWindow::PaintButton(HDC dc, const RECT& rect,
                                const wchar_t* glyph) {
  HBRUSH brush = CreateSolidBrush(RGB(52, 52, 54));
  HPEN pen = CreatePen(PS_SOLID, 1, RGB(74, 74, 78));
  const HGDIOBJ old_brush = SelectObject(dc, brush);
  const HGDIOBJ old_pen = SelectObject(dc, pen);
  RoundRect(dc, rect.left, rect.top, rect.right, rect.bottom,
            static_cast<int>(10 * scale_), static_cast<int>(10 * scale_));
  SelectObject(dc, old_pen);
  SelectObject(dc, old_brush);
  DeleteObject(pen);
  DeleteObject(brush);

  if (button_font_ == nullptr) {
    button_font_ = CreateFontW(
        -static_cast<int>(18 * scale_), 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
        DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
        CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI Symbol");
  }
  const HGDIOBJ old_font = SelectObject(dc, button_font_);
  SetBkMode(dc, TRANSPARENT);
  SetTextColor(dc, RGB(255, 255, 255));
  DrawTextW(dc, glyph, -1, const_cast<RECT*>(&rect),
            DT_CENTER | DT_VCENTER | DT_SINGLELINE);
  SelectObject(dc, old_font);
}

void TtsCardWindow::Paint() {
  PAINTSTRUCT paint = {};
  HDC dc = BeginPaint(hwnd_, &paint);
  RECT client = {};
  GetClientRect(hwnd_, &client);

  HBRUSH background = CreateSolidBrush(RGB(28, 28, 30));
  HPEN border = CreatePen(PS_SOLID, 1, RGB(64, 64, 68));
  const HGDIOBJ old_brush = SelectObject(dc, background);
  const HGDIOBJ old_pen = SelectObject(dc, border);
  RoundRect(dc, 0, 0, client.right, client.bottom,
            static_cast<int>(22 * scale_), static_cast<int>(22 * scale_));
  SelectObject(dc, old_pen);
  SelectObject(dc, old_brush);
  DeleteObject(border);
  DeleteObject(background);

  if (title_font_ == nullptr) {
    title_font_ = CreateFontW(
        -static_cast<int>(18 * scale_), 0, 0, 0, FW_SEMIBOLD, FALSE, FALSE,
        FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
        CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");
    body_font_ = CreateFontW(
        -static_cast<int>(13 * scale_), 0, 0, 0, FW_NORMAL, FALSE, FALSE,
        FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
        CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");
  }
  SetBkMode(dc, TRANSPARENT);
  if (collapsed_) {
    const HGDIOBJ old_font = SelectObject(dc, title_font_);
    SetTextColor(dc, RGB(255, 255, 255));
    RECT title_rect = LogicalRect(16, 8, kCollapsedWidth - 96, 44);
    DrawTextW(dc, title_.c_str(), -1, &title_rect,
              DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS);
    SelectObject(dc, old_font);
    PaintButton(dc, CollapsedPlayRect(),
                playing_ ? L"\u275A\u275A" : L"\u25B6");
    PaintButton(dc, ToggleRect(), L"\u25B4");
  } else {
    const HGDIOBJ old_font = SelectObject(dc, title_font_);
    SetTextColor(dc, RGB(255, 255, 255));
    RECT title_rect = LogicalRect(18, 14, kCardWidth - 48, 42);
    DrawTextW(dc, title_.c_str(), -1, &title_rect,
              DT_LEFT | DT_SINGLELINE | DT_END_ELLIPSIS);

    SelectObject(dc, body_font_);
    SetTextColor(dc, RGB(190, 190, 196));
    RECT body_rect = LogicalRect(18, 42, kCardWidth - 48, 72);
    std::wstring body = chapter_;
    if (!body.empty()) body += L" · ";
    wchar_t rate_text[32] = {};
    swprintf_s(rate_text, L"%.1f\u00D7", rate_);
    body += rate_text;
    DrawTextW(dc, body.c_str(), -1, &body_rect,
              DT_LEFT | DT_SINGLELINE | DT_END_ELLIPSIS);
    SelectObject(dc, old_font);

    PaintButton(dc, ButtonRect(0), playing_ ? L"\u275A\u275A" : L"\u25B6");
    PaintButton(dc, ButtonRect(1), L"\u2212");
    PaintButton(dc, ButtonRect(2), L"+");
    PaintButton(dc, ButtonRect(3), L"\u25A0");
    PaintButton(dc, ToggleRect(), L"\u25BE");
  }
  EndPaint(hwnd_, &paint);
}

LRESULT CALLBACK TtsCardWindow::WndProc(HWND window, UINT message,
                                        WPARAM wparam, LPARAM lparam) {
  if (message == WM_NCCREATE) {
    const auto* create = reinterpret_cast<CREATESTRUCTW*>(lparam);
    auto* self = static_cast<TtsCardWindow*>(create->lpCreateParams);
    SetWindowLongPtrW(window, GWLP_USERDATA,
                      reinterpret_cast<LONG_PTR>(self));
    self->hwnd_ = window;
  }
  auto* self = reinterpret_cast<TtsCardWindow*>(
      GetWindowLongPtrW(window, GWLP_USERDATA));
  if (self != nullptr) return self->HandleMessage(window, message, wparam, lparam);
  return DefWindowProcW(window, message, wparam, lparam);
}

LRESULT TtsCardWindow::HandleMessage(HWND window, UINT message, WPARAM wparam,
                                     LPARAM lparam) {
  switch (message) {
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;
    case WM_ERASEBKGND:
      return 1;
    case WM_LBUTTONDOWN:
      OnClick(GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam));
      return 0;
    case WM_PAINT:
      Paint();
      return 0;
    case WM_DESTROY:
      hwnd_ = nullptr;
      return 0;
  }
  return DefWindowProcW(window, message, wparam, lparam);
}
