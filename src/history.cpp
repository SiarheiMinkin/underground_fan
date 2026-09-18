#include "history.h"

#include <Preferences.h>
#include <cmath>
#include <ctime>

static constexpr uint16_t HISTORY_MAGIC = 0x4849;
static constexpr uint32_t HOUR_MS = 3600000UL;
static constexpr uint32_t HOUR_SEC = 3600UL;
static constexpr uint32_t MIN_VALID_EPOCH = 1700000000UL; // ~2023-11

struct HistoryHeader {
  uint16_t magic;
  uint16_t head;
  uint16_t count;
  uint16_t reserved;
} __attribute__((packed));

static Preferences histPrefs;
static HistoryHeader header = {HISTORY_MAGIC, 0, 0, 0};
static HistoryEntry entries[HISTORY_CAPACITY];
static uint32_t lastLogMillis = 0;
static bool loaded = false;

static size_t blobSize() {
  return sizeof(HistoryHeader) + sizeof(entries);
}

static void persist() {
  uint8_t blob[sizeof(HistoryHeader) + sizeof(entries)];
  memcpy(blob, &header, sizeof(header));
  memcpy(blob + sizeof(header), entries, sizeof(entries));
  histPrefs.putBytes("ring", blob, blobSize());
}

static void load() {
  header = {HISTORY_MAGIC, 0, 0, 0};
  memset(entries, 0, sizeof(entries));

  const size_t expected = blobSize();
  if (histPrefs.getBytesLength("ring") != expected) {
    persist();
    loaded = true;
    return;
  }

  uint8_t blob[sizeof(HistoryHeader) + sizeof(entries)];
  histPrefs.getBytes("ring", blob, expected);
  memcpy(&header, blob, sizeof(header));
  memcpy(entries, blob + sizeof(header), sizeof(entries));

  if (header.magic != HISTORY_MAGIC || header.head >= HISTORY_CAPACITY ||
      header.count > HISTORY_CAPACITY) {
    header = {HISTORY_MAGIC, 0, 0, 0};
    memset(entries, 0, sizeof(entries));
    persist();
  }
  // После перезагрузки не пишем сразу вторую точку — ждём час (если нет RTC).
  if (header.count > 0) {
    lastLogMillis = millis();
  }
  loaded = true;
}

void historyBegin() {
  histPrefs.begin("hist", false);
  load();
}

void historyAppend(float t1, float h1, float t2, float h2) {
  if (!loaded) {
    load();
  }

  time_t now = time(nullptr);
  uint32_t ts = (now > (time_t)MIN_VALID_EPOCH) ? static_cast<uint32_t>(now) : 0;

  HistoryEntry entry = {
      .ts = ts,
      .t1x10 = static_cast<int16_t>(lroundf(t1 * 10.0f)),
      .t2x10 = static_cast<int16_t>(lroundf(t2 * 10.0f)),
      .h1 = static_cast<uint8_t>(constrain(lroundf(h1), 0, 100)),
      .h2 = static_cast<uint8_t>(constrain(lroundf(h2), 0, 100)),
  };

  entries[header.head] = entry;
  header.head = static_cast<uint16_t>((header.head + 1) % HISTORY_CAPACITY);
  if (header.count < HISTORY_CAPACITY) {
    header.count++;
  }
  persist();
  lastLogMillis = millis();

  Serial.printf(
      "History saved [%u/%u]: t1=%.1f h1=%u t2=%.1f h2=%u ts=%lu\n",
      header.count,
      (unsigned)HISTORY_CAPACITY,
      t1,
      entry.h1,
      t2,
      entry.h2,
      (unsigned long)entry.ts);
}

void historyMaybeLog(float t1, float h1, float t2, float h2) {
  if (!loaded) {
    load();
  }

  if (header.count == 0) {
    historyAppend(t1, h1, t2, h2);
    return;
  }

  HistoryEntry latest;
  if (!historyGetFromNewest(0, &latest)) {
    historyAppend(t1, h1, t2, h2);
    return;
  }

  time_t now = time(nullptr);
  if (now > (time_t)MIN_VALID_EPOCH && latest.ts >= MIN_VALID_EPOCH) {
    if (static_cast<uint32_t>(now) - latest.ts < HOUR_SEC) {
      return;
    }
    historyAppend(t1, h1, t2, h2);
    return;
  }

  if (lastLogMillis != 0 && (millis() - lastLogMillis) < HOUR_MS) {
    return;
  }
  historyAppend(t1, h1, t2, h2);
}

size_t historyCount() {
  if (!loaded) {
    load();
  }
  return header.count;
}

bool historyGetFromNewest(size_t offset, HistoryEntry *out) {
  if (!loaded) {
    load();
  }
  if (out == nullptr || offset >= header.count) {
    return false;
  }
  // newest is at (head - 1); offset 0 = newest
  size_t idx = (header.head + HISTORY_CAPACITY - 1 - offset) % HISTORY_CAPACITY;
  *out = entries[idx];
  return true;
}

size_t historyFillFromNewest(size_t offset, size_t maxCount, HistoryEntry *out, size_t outCap) {
  if (out == nullptr || outCap == 0) {
    return 0;
  }
  size_t n = 0;
  while (n < maxCount && n < outCap) {
    if (!historyGetFromNewest(offset + n, &out[n])) {
      break;
    }
    n++;
  }
  return n;
}
