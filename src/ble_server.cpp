#include "ble_server.h"
#include "history.h"

#include <ArduinoJson.h>
#include <NimBLEDevice.h>
#include <cmath>
#include <cstring>
#include <sys/time.h>

static const char *DEFAULT_DEVICE_NAME = "UndergroundFan";
static const char *SERVICE_UUID = "6E400001-B5A3-F393-E0A9-E50E24DCCA9E";
static const char *STATUS_UUID = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E";
static const char *SETTINGS_UUID = "6E400003-B5A3-F393-E0A9-E50E24DCCA9E";
static const char *COMMAND_UUID = "6E400004-B5A3-F393-E0A9-E50E24DCCA9E";
static const char *HISTORY_UUID = "6E400005-B5A3-F393-E0A9-E50E24DCCA9E";

static NimBLECharacteristic *statusChar = nullptr;
static NimBLECharacteristic *settingsChar = nullptr;
static NimBLECharacteristic *historyChar = nullptr;
static FanSettings currentSettings;
static SettingsChangedCallback settingsCallback = nullptr;

void sanitizeDeviceName(const char *input, char *output, size_t outputSize) {
  if (output == nullptr || outputSize == 0) {
    return;
  }
  if (input == nullptr || input[0] == '\0') {
    strncpy(output, DEFAULT_DEVICE_NAME, outputSize - 1);
    output[outputSize - 1] = '\0';
    return;
  }

  size_t out = 0;
  for (size_t i = 0; input[i] != '\0' && out + 1 < outputSize && out < DEVICE_NAME_MAX; i++) {
    const unsigned char c = static_cast<unsigned char>(input[i]);
    if (c >= 32 && c <= 126) {
      output[out++] = static_cast<char>(c);
    }
  }
  output[out] = '\0';
  if (out == 0) {
    strncpy(output, DEFAULT_DEVICE_NAME, outputSize - 1);
    output[outputSize - 1] = '\0';
  }
}

void bleServerApplyDeviceName(const char *name) {
  char safe[DEVICE_NAME_MAX + 1];
  sanitizeDeviceName(name, safe, sizeof(safe));
  strncpy(currentSettings.deviceName, safe, sizeof(currentSettings.deviceName) - 1);
  currentSettings.deviceName[sizeof(currentSettings.deviceName) - 1] = '\0';

  NimBLEDevice::setDeviceName(safe);
  NimBLEAdvertising *advertising = NimBLEDevice::getAdvertising();
  if (advertising != nullptr) {
    advertising->stop();
    advertising->setName(safe);
    advertising->addServiceUUID(SERVICE_UUID);
    advertising->enableScanResponse(true);
    if (NimBLEDevice::getServer() == nullptr ||
        NimBLEDevice::getServer()->getConnectedCount() == 0) {
      advertising->start();
    }
  }
  Serial.printf("BLE device name set to: %s\n", safe);
}

FanMode bleParseFanMode(const char *mode) {
  if (mode == nullptr) {
    return FanMode::Auto;
  }
  if (strcmp(mode, "on") == 0) {
    return FanMode::On;
  }
  if (strcmp(mode, "off") == 0) {
    return FanMode::Off;
  }
  return FanMode::Auto;
}

const char *bleFanModeToStr(FanMode mode) {
  switch (mode) {
    case FanMode::On:
      return "on";
    case FanMode::Off:
      return "off";
    case FanMode::Auto:
    default:
      return "auto";
  }
}

void bleServerSyncTime(uint32_t epochSec) {
  timeval tv = {};
  tv.tv_sec = static_cast<time_t>(epochSec);
  settimeofday(&tv, nullptr);
  Serial.printf("Time synced: %lu\n", (unsigned long)epochSec);
}

static String settingsToJson(const FanSettings &settings) {
  JsonDocument doc;
  doc["tempTarget"] = settings.tempTarget;
  doc["humTarget"] = settings.humTarget;
  doc["tempHyst"] = settings.tempHyst;
  doc["humHyst"] = settings.humHyst;
  doc["deviceName"] = settings.deviceName;
  String out;
  serializeJson(doc, out);
  return out;
}

static void setJsonFloatOrNull(JsonDocument &doc, const char *key, float value) {
  if (isnan(value) || isinf(value)) {
    doc[key] = nullptr;
  } else {
    doc[key] = value;
  }
}

static String statusToJson(const FanStatus &status) {
  JsonDocument doc;
  setJsonFloatOrNull(doc, "t1", isnan(status.t1) ? status.t1 : roundf(status.t1 * 10.0f) / 10.0f);
  setJsonFloatOrNull(doc, "h1", isnan(status.h1) ? status.h1 : roundf(status.h1));
  setJsonFloatOrNull(doc, "t2", isnan(status.t2) ? status.t2 : roundf(status.t2 * 10.0f) / 10.0f);
  setJsonFloatOrNull(doc, "h2", isnan(status.h2) ? status.h2 : roundf(status.h2));
  doc["fan"] = status.fan ? 1 : 0;
  doc["mode"] = bleFanModeToStr(status.mode);
  String out;
  serializeJson(doc, out);
  return out;
}

static String historyPageToJson(size_t offset, size_t count) {
  HistoryEntry buf[24];
  if (count > 24) {
    count = 24;
  }
  size_t n = historyFillFromNewest(offset, count, buf, 24);

  JsonDocument doc;
  doc["total"] = historyCount();
  doc["capacity"] = HISTORY_CAPACITY;
  doc["offset"] = offset;
  JsonArray items = doc["items"].to<JsonArray>();
  for (size_t i = 0; i < n; i++) {
    JsonObject o = items.add<JsonObject>();
    o["ts"] = buf[i].ts;
    o["t1"] = buf[i].t1x10 / 10.0f;
    o["h1"] = buf[i].h1;
    o["t2"] = buf[i].t2x10 / 10.0f;
    o["h2"] = buf[i].h2;
  }
  String out;
  serializeJson(doc, out);
  return out;
}

static void publishSettings() {
  if (settingsChar == nullptr) {
    return;
  }
  String json = settingsToJson(currentSettings);
  settingsChar->setValue(json.c_str());
  settingsChar->notify();
}

static void publishHistoryPage(size_t offset, size_t count) {
  if (historyChar == nullptr) {
    return;
  }
  String json = historyPageToJson(offset, count);
  historyChar->setValue(json.c_str());
  historyChar->notify();
}

static bool applySettingsFromJson(const std::string &payload) {
  JsonDocument doc;
  DeserializationError err = deserializeJson(doc, payload);
  if (err) {
    Serial.printf("Settings JSON error: %s\n", err.c_str());
    return false;
  }

  if (doc["tempTarget"].is<float>()) {
    currentSettings.tempTarget = doc["tempTarget"].as<float>();
  }
  if (doc["humTarget"].is<float>()) {
    currentSettings.humTarget = doc["humTarget"].as<float>();
  }
  if (doc["tempHyst"].is<float>()) {
    currentSettings.tempHyst = doc["tempHyst"].as<float>();
  }
  if (doc["humHyst"].is<float>()) {
    currentSettings.humHyst = doc["humHyst"].as<float>();
  }

  bool nameChanged = false;
  if (doc["deviceName"].is<const char *>()) {
    char nextName[DEVICE_NAME_MAX + 1];
    sanitizeDeviceName(doc["deviceName"].as<const char *>(), nextName, sizeof(nextName));
    if (strcmp(currentSettings.deviceName, nextName) != 0) {
      nameChanged = true;
      strncpy(currentSettings.deviceName, nextName, sizeof(currentSettings.deviceName) - 1);
      currentSettings.deviceName[sizeof(currentSettings.deviceName) - 1] = '\0';
    }
  }

  if (settingsCallback != nullptr) {
    settingsCallback(currentSettings);
  }
  if (nameChanged) {
    bleServerApplyDeviceName(currentSettings.deviceName);
  }
  publishSettings();
  return true;
}

static bool applyCommandFromJson(const std::string &payload) {
  JsonDocument doc;
  DeserializationError err = deserializeJson(doc, payload);
  if (err) {
    Serial.printf("Command JSON error: %s\n", err.c_str());
    return false;
  }

  if (doc["syncTime"].is<uint32_t>()) {
    bleServerSyncTime(doc["syncTime"].as<uint32_t>());
  }

  const char *mode = doc["fanMode"];
  if (mode != nullptr) {
    currentSettings.fanMode = bleParseFanMode(mode);
    publishSettings();
    if (settingsCallback != nullptr) {
      settingsCallback(currentSettings);
    }
  }
  return true;
}

static bool applyHistoryRequestFromJson(const std::string &payload) {
  size_t offset = 0;
  size_t count = 24;
  if (!payload.empty()) {
    JsonDocument doc;
    DeserializationError err = deserializeJson(doc, payload);
    if (!err) {
      if (doc["offset"].is<int>()) {
        offset = doc["offset"].as<int>();
      }
      if (doc["count"].is<int>()) {
        count = doc["count"].as<int>();
      }
    }
  }
  publishHistoryPage(offset, count);
  return true;
}

class SettingsCallbacks : public NimBLECharacteristicCallbacks {
  void onWrite(NimBLECharacteristic *pCharacteristic, NimBLEConnInfo &connInfo) override {
    (void)connInfo;
    applySettingsFromJson(pCharacteristic->getValue());
  }
};

class CommandCallbacks : public NimBLECharacteristicCallbacks {
  void onWrite(NimBLECharacteristic *pCharacteristic, NimBLEConnInfo &connInfo) override {
    (void)connInfo;
    applyCommandFromJson(pCharacteristic->getValue());
  }
};

class HistoryCallbacks : public NimBLECharacteristicCallbacks {
  void onWrite(NimBLECharacteristic *pCharacteristic, NimBLEConnInfo &connInfo) override {
    (void)connInfo;
    applyHistoryRequestFromJson(pCharacteristic->getValue());
  }

  void onRead(NimBLECharacteristic *pCharacteristic, NimBLEConnInfo &connInfo) override {
    (void)connInfo;
    if (pCharacteristic->getValue().size() == 0) {
      publishHistoryPage(0, 24);
    }
  }
};

class ServerCallbacks : public NimBLEServerCallbacks {
  void onConnect(NimBLEServer *pServer, NimBLEConnInfo &connInfo) override {
    Serial.println("BLE client connected");
    pServer->updateConnParams(connInfo.getConnHandle(), 24, 48, 0, 180);
  }

  void onDisconnect(NimBLEServer *pServer, NimBLEConnInfo &connInfo, int reason) override {
    (void)pServer;
    (void)connInfo;
    Serial.printf("BLE client disconnected, reason=%d\n", reason);
    NimBLEAdvertising *advertising = NimBLEDevice::getAdvertising();
    if (advertising != nullptr) {
      advertising->setName(currentSettings.deviceName);
      advertising->start();
    }
  }
};

static SettingsCallbacks settingsCallbacks;
static CommandCallbacks commandCallbacks;
static HistoryCallbacks historyCallbacks;
static ServerCallbacks serverCallbacks;

void bleServerBegin(const FanSettings &initial, SettingsChangedCallback onSettingsChanged) {
  currentSettings = initial;
  if (currentSettings.deviceName[0] == '\0') {
    sanitizeDeviceName(DEFAULT_DEVICE_NAME, currentSettings.deviceName, sizeof(currentSettings.deviceName));
  } else {
    char tmp[DEVICE_NAME_MAX + 1];
    sanitizeDeviceName(currentSettings.deviceName, tmp, sizeof(tmp));
    strncpy(currentSettings.deviceName, tmp, sizeof(currentSettings.deviceName) - 1);
    currentSettings.deviceName[sizeof(currentSettings.deviceName) - 1] = '\0';
  }
  settingsCallback = onSettingsChanged;

  NimBLEDevice::init(currentSettings.deviceName);
  NimBLEDevice::setPower(ESP_PWR_LVL_P9);

  NimBLEServer *server = NimBLEDevice::createServer();
  server->setCallbacks(&serverCallbacks);

  NimBLEService *service = server->createService(SERVICE_UUID);

  statusChar = service->createCharacteristic(
      STATUS_UUID,
      NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::NOTIFY);

  settingsChar = service->createCharacteristic(
      SETTINGS_UUID,
      NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::WRITE | NIMBLE_PROPERTY::NOTIFY);
  settingsChar->setCallbacks(&settingsCallbacks);

  NimBLECharacteristic *commandChar = service->createCharacteristic(
      COMMAND_UUID,
      NIMBLE_PROPERTY::WRITE);
  commandChar->setCallbacks(&commandCallbacks);

  historyChar = service->createCharacteristic(
      HISTORY_UUID,
      NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::WRITE | NIMBLE_PROPERTY::NOTIFY);
  historyChar->setCallbacks(&historyCallbacks);
  publishHistoryPage(0, 24);

  service->start();
  publishSettings();

  NimBLEAdvertising *advertising = NimBLEDevice::getAdvertising();
  advertising->setName(currentSettings.deviceName);
  advertising->addServiceUUID(SERVICE_UUID);
  advertising->enableScanResponse(true);
  advertising->start();

  Serial.printf("BLE advertising as %s\n", currentSettings.deviceName);
}

void bleServerNotifyStatus(const FanStatus &status) {
  if (statusChar == nullptr) {
    return;
  }
  String json = statusToJson(status);
  statusChar->setValue(json.c_str());
  statusChar->notify();
}

void bleServerUpdateSettings(const FanSettings &settings) {
  currentSettings = settings;
  publishSettings();
}
