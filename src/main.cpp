#include <Arduino.h>
#include <Preferences.h>
#include <Wire.h>
#include <Adafruit_Sensor.h>
#include <Adafruit_BME280.h>
#include <U8g2lib.h>

#include "ble_server.h"
#include "history.h"

// ==================== ДИСПЛЕЙ (SW I2C) ====================
U8G2_SSD1306_128X64_NONAME_F_SW_I2C
u8g2(U8G2_R0, /* SCL=*/ 25, /* SDA=*/ 26, /* reset=*/ U8X8_PIN_NONE);

// ==================== ДАТЧИКИ ====================
#define BME1_ADDR 0x76
#define BME2_ADDR 0x77
Adafruit_BME280 bme1;
Adafruit_BME280 bme2;

// ==================== ВЕНТИЛЯТОР ====================
#define FAN_PIN 25

static Preferences prefs;
static FanSettings settings = {
  .tempTarget = 5.0f,
  .humTarget = 90.0f,
  .tempHyst = 1.0f,
  .humHyst = 5.0f,
  .fanMode = FanMode::Auto,
  .deviceName = {},
};

static void saveSettings(const FanSettings &s) {
  prefs.putFloat("tempTarget", s.tempTarget);
  prefs.putFloat("humTarget", s.humTarget);
  prefs.putFloat("tempHyst", s.tempHyst);
  prefs.putFloat("humHyst", s.humHyst);
  prefs.putUChar("fanMode", static_cast<uint8_t>(s.fanMode));
  prefs.putString("deviceName", s.deviceName);
}

static void loadSettings() {
  settings.tempTarget = prefs.getFloat("tempTarget", 5.0f);
  settings.humTarget = prefs.getFloat("humTarget", 90.0f);
  settings.tempHyst = prefs.getFloat("tempHyst", 1.0f);
  settings.humHyst = prefs.getFloat("humHyst", 5.0f);
  settings.fanMode = static_cast<FanMode>(prefs.getUChar("fanMode", static_cast<uint8_t>(FanMode::Auto)));
  String name = prefs.getString("deviceName", "UndergroundFan");
  sanitizeDeviceName(name.c_str(), settings.deviceName, sizeof(settings.deviceName));
}

static void onSettingsChanged(const FanSettings &s) {
  settings = s;
  saveSettings(settings);
  Serial.printf(
      "Settings saved: T=%.1f H=%.0f dT=%.1f dH=%.0f mode=%s name=%s\n",
      settings.tempTarget,
      settings.humTarget,
      settings.tempHyst,
      settings.humHyst,
      bleFanModeToStr(settings.fanMode),
      settings.deviceName);
}

static bool decideFan(float t1, float h1, float t2, float h2) {
  switch (settings.fanMode) {
    case FanMode::On:
      return true;
    case FanMode::Off:
      return false;
    case FanMode::Auto:
    default:
      if (isnan(t1) || isnan(h1) || isnan(t2) || isnan(h2)) {
        return false;
      }
      return (t1 > settings.tempTarget + settings.tempHyst ||
              h1 > settings.humTarget + settings.humHyst) &&
             (t2 < t1 - 0.5f && h2 < h1 - 2.0f);
  }
}

static const char *modeLabelRu(FanMode mode) {
  switch (mode) {
    case FanMode::On:
      return "ВКЛ";
    case FanMode::Off:
      return "ВЫКЛ";
    case FanMode::Auto:
    default:
      return "АВТО";
  }
}

void setup() {
  Serial.begin(115200);

  pinMode(FAN_PIN, OUTPUT);
  digitalWrite(FAN_PIN, LOW);

  prefs.begin("fan", false);
  loadSettings();
  if (settings.deviceName[0] == '\0') {
    sanitizeDeviceName("UndergroundFan", settings.deviceName, sizeof(settings.deviceName));
  }
  historyBegin();

  Wire.begin(21, 22);
  Wire.setClock(25000);

  u8g2.begin();
  u8g2.enableUTF8Print();
  u8g2.setFontPosTop();
  u8g2.setDrawColor(1);

  if (!bme1.begin(BME1_ADDR)) {
    Serial.println("BME280 подвал не найден");
  }
  if (!bme2.begin(BME2_ADDR)) {
    Serial.println("BME280 улица не найдена");
  }

  bleServerBegin(settings, onSettingsChanged);
}

void loop() {
  float t1 = bme1.readTemperature();
  float h1 = bme1.readHumidity();
  float t2 = bme2.readTemperature();
  float h2 = bme2.readHumidity();

  bool fan = decideFan(t1, h1, t2, h2);
  digitalWrite(FAN_PIN, fan ? HIGH : LOW);
  historyMaybeLog(t1, h1, t2, h2);

  Serial.printf(
      "Подвал: %.1f C, %.0f %% | Улица: %.1f C, %.0f %% | Fan=%s mode=%s\n",
      t1, h1, t2, h2, fan ? "ON" : "OFF", bleFanModeToStr(settings.fanMode));

  FanStatus status = {
      .t1 = t1,
      .h1 = h1,
      .t2 = t2,
      .h2 = h2,
      .fan = fan,
      .mode = settings.fanMode,
  };
  bleServerNotifyStatus(status);

  u8g2.clearBuffer();
  u8g2.setFont(u8g2_font_unifont_t_cyrillic);

  u8g2.drawUTF8(0, 0, "Подв:");
  u8g2.setCursor(40, 0);
  u8g2.print(t1, 1);
  u8g2.print("C");
  u8g2.setCursor(90, 0);
  u8g2.print(h1, 0);
  u8g2.print("%");

  u8g2.drawUTF8(0, 15, "Ул:");
  u8g2.setCursor(40, 15);
  u8g2.print(t2, 1);
  u8g2.print("C");
  u8g2.setCursor(90, 15);
  u8g2.print(h2, 0);
  u8g2.print("%");

  char fanLine[32];
  snprintf(fanLine, sizeof(fanLine), "Вент: %s [%s]", fan ? "ВКЛ" : "ВЫКЛ", modeLabelRu(settings.fanMode));
  u8g2.drawUTF8(0, 30, fanLine);

  char targetLine[32];
  snprintf(
      targetLine,
      sizeof(targetLine),
      "Цель: %.1fC %.0f%%",
      settings.tempTarget,
      settings.humTarget);
  u8g2.drawUTF8(0, 50, targetLine);

  u8g2.sendBuffer();

  delay(1000);
}
