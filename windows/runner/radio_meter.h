#ifndef RUNNER_RADIO_METER_H_
#define RUNNER_RADIO_METER_H_

#include <audiopolicy.h>
#include <endpointvolume.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>

// Only the current process's active render session. The endpoint meter also
// includes other applications, which must not change the radio's gain.
class RadioMeter {
 public:
  double Read() {
    AudioSessionState state = AudioSessionStateInactive;
    if (!session_ || FAILED(session_->GetState(&state)) ||
        state != AudioSessionStateActive) {
      session_.Reset();
      meter_.Reset();
      const ULONGLONG now = GetTickCount64();
      if (now < retry_at_) return 0;
      retry_at_ = now + 1000;
      FindSession();
    }
    float value = 0;
    if (meter_ && FAILED(meter_->GetPeakValue(&value))) {
      session_.Reset();
      meter_.Reset();
      return 0;
    }
    return value;
  }

 private:
  void FindSession() {
    using Microsoft::WRL::ComPtr;
    ComPtr<IMMDeviceEnumerator> devices;
    ComPtr<IMMDevice> device;
    ComPtr<IAudioSessionManager2> manager;
    ComPtr<IAudioSessionEnumerator> sessions;
    int count = 0;
    if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr,
                                CLSCTX_ALL, IID_PPV_ARGS(&devices))) ||
        FAILED(devices->GetDefaultAudioEndpoint(eRender, eMultimedia, &device)) ||
        FAILED(device->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL,
                                nullptr, reinterpret_cast<void**>(manager.GetAddressOf()))) ||
        FAILED(manager->GetSessionEnumerator(&sessions)) ||
        FAILED(sessions->GetCount(&count))) return;

    for (int i = 0; i < count; ++i) {
      ComPtr<IAudioSessionControl> control;
      ComPtr<IAudioSessionControl2> info;
      DWORD pid = 0;
      AudioSessionState state = AudioSessionStateInactive;
      if (SUCCEEDED(sessions->GetSession(i, &control)) &&
          SUCCEEDED(control.As(&info)) &&
          info->GetProcessId(&pid) == S_OK && pid == GetCurrentProcessId() &&
          SUCCEEDED(info->GetState(&state)) && state == AudioSessionStateActive &&
          SUCCEEDED(control.As(&meter_))) {
        session_ = control;
        return;
      }
    }
  }

  ULONGLONG retry_at_ = 0;
  Microsoft::WRL::ComPtr<IAudioSessionControl> session_;
  Microsoft::WRL::ComPtr<IAudioMeterInformation> meter_;
};

#endif  // RUNNER_RADIO_METER_H_
