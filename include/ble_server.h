#pragma once

#include <Arduino.h>

enum class FanMode : uint8_t {
  Auto = 0,
  On = 1,
  Off = 2,
};

static constexpr size_t DEVICE_NAME_MAX = 20;

struct FanSettings {
  float tempTarget;
  float humTarget;
  float tempHyst;
  float humHyst;
  FanMode fanMode;
  char deviceName[DEVICE_NAME_MAX + 1];
};

struct FanStatus {
  float t1;
  float h1;
  float t2;
  float h2;
  bool fan;
  FanMode mode;
};

using SettingsChangedCallback = void (*)(const FanSettings &settings);

void bleServerBegin(const FanSettings &initial, SettingsChangedCallback onSettingsChanged);
void bleServerNotifyStatus(const FanStatus &status);
void bleServerUpdateSettings(const FanSettings &settings);
void bleServerApplyDeviceName(const char *name);
void bleServerSyncTime(uint32_t epochSec);
FanMode bleParseFanMode(const char *mode);
const char *bleFanModeToStr(FanMode mode);
void sanitizeDeviceName(const char *input, char *output, size_t outputSize);
