#ifndef RUNNER_TTS_CARD_WINDOW_H_
#define RUNNER_TTS_CARD_WINDOW_H_

#include <windows.h>

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>

// 应用自己维护的常驻 TTS 卡片。Windows Toast 在按钮点击后会被系统关闭，
// 因此 Windows 的 TTS 卡片不再走 Toast，而是这个不抢焦点、置顶的浮窗。
class TtsCardWindow {
 public:
  explicit TtsCardWindow(flutter::BinaryMessenger* messenger);
  ~TtsCardWindow();

  TtsCardWindow(const TtsCardWindow&) = delete;
  TtsCardWindow& operator=(const TtsCardWindow&) = delete;
  static std::wstring Utf8ToWide(const std::string& value);

 private:
  static LRESULT CALLBACK WndProc(HWND window, UINT message, WPARAM wparam,
                                  LPARAM lparam);
  LRESULT HandleMessage(HWND window, UINT message, WPARAM wparam, LPARAM lparam);
  void EnsureWindow();
  void UpdateState(const flutter::EncodableMap& state);
  void ShowCard();
  void HideCard();
  void ApplySize(bool show);
  void SetCollapsed(bool collapsed);
  bool IsCollapsed() const;
  int CardWidth() const;
  int CardHeight() const;
  RECT ToggleRect() const;
  RECT CollapsedPlayRect() const;
  void SendCommand(const char* command);
  void Paint();
  void PaintButton(HDC dc, const RECT& rect, const wchar_t* glyph);
  void OnClick(int x, int y);
  RECT ButtonRect(int index) const;
  RECT LogicalRect(double left, double top, double right, double bottom) const;
  flutter::BinaryMessenger* messenger_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  HWND hwnd_ = nullptr;
  std::wstring title_ = L"\u771F\u767D\u840C\u542C\u4E66";
  std::wstring chapter_;
  double rate_ = 1.0;
  bool playing_ = false;
  bool visible_ = false;
  bool collapsed_ = false;
  double scale_ = 1.0;
  HFONT title_font_ = nullptr;
  HFONT body_font_ = nullptr;
  HFONT button_font_ = nullptr;
};

#endif  // RUNNER_TTS_CARD_WINDOW_H_
