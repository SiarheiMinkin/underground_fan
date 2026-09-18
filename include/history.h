#pragma once

#include <Arduino.h>

struct HistoryEntry {
  uint32_t ts;
  int16_t t1x10;
  int16_t t2x10;
  uint8_t h1;
  uint8_t h2;
} __attribute__((packed));

static constexpr size_t HISTORY_CAPACITY = 168; // 7 дней × 24 часа

void historyBegin();
void historyAppend(float t1, float h1, float t2, float h2);
void historyMaybeLog(float t1, float h1, float t2, float h2);
size_t historyCount();
bool historyGetFromNewest(size_t offset, HistoryEntry *out);
size_t historyFillFromNewest(size_t offset, size_t maxCount, HistoryEntry *out, size_t outCap);
