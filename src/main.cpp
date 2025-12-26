#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_Sensor.h>
#include <Adafruit_BME280.h>
#include <U8g2lib.h>

// ==================== ДИСПЛЕЙ (SW I2C: GPIO13 / GPIO12) ====================
U8G2_SSD1306_128X64_NONAME_F_SW_I2C
u8g2(U8G2_R0, /* SCL=*/ 25, /* SDA=*/ 26, /* reset=*/ U8X8_PIN_NONE);

// ==================== ДАТЧИКИ ====================
#define BME1_ADDR 0x76
#define BME2_ADDR 0x77
Adafruit_BME280 bme1;
Adafruit_BME280 bme2;

// ==================== ВЕНТИЛЯТОР ====================
#define FAN_PIN 25

// ==================== НАСТРОЙКИ ====================
float TEMP_TARGET = 5.0;
float HUM_TARGET  = 90.0;
float TEMP_HYST   = 1.0;
float HUM_HYST    = 5.0;

void setup() {
  Serial.begin(115200);

  pinMode(FAN_PIN, OUTPUT);
  digitalWrite(FAN_PIN, LOW);

  // --- Hardware I2C для BME280 ---
  Wire.begin(21, 22);
  Wire.setClock(25000);

  // --- OLED ---
  u8g2.begin();
  u8g2.enableUTF8Print();
  u8g2.setFontPosTop();
  u8g2.setDrawColor(1);

  // --- BME280 ---
  if (!bme1.begin(BME1_ADDR)) Serial.println("BME280 подвал не найден");
  if (!bme2.begin(BME2_ADDR)) Serial.println("BME280 улица не найдена");
}

void loop() {
  float t1 = bme1.readTemperature();
  float h1 = bme1.readHumidity();
  float t2 = bme2.readTemperature();
  float h2 = bme2.readHumidity();

Serial.print("Подвал: ");
Serial.print(t1, 1);
Serial.print(" °C, ");
Serial.print(h1, 0);
Serial.println(" %");

Serial.print("Улица: ");
Serial.print(t2, 1);
Serial.print(" °C, ");
Serial.print(h2, 0);
Serial.println(" %");

Serial.println("----------------------");


  bool fan = false;
  if ((t1 > TEMP_TARGET + TEMP_HYST || h1 > HUM_TARGET + HUM_HYST) &&
      (t2 < t1 - 0.5 && h2 < h1 - 2.0)) {
    fan = true;
  }
  digitalWrite(FAN_PIN, fan ? HIGH : LOW);

  // === Экран ===
  u8g2.clearBuffer();
  u8g2.setFont(u8g2_font_unifont_t_cyrillic);

  u8g2.drawUTF8(0, 0, "Подв:");
  u8g2.setCursor(40, 0);
  u8g2.print(t1, 1); u8g2.print("°C");
  u8g2.setCursor(90, 0);
  u8g2.print(h1, 0); u8g2.print("%");

  u8g2.drawUTF8(0, 15, "Ул:");
  u8g2.setCursor(40, 15);
  u8g2.print(t2, 1); u8g2.print("°C");
  u8g2.setCursor(90, 15);
  u8g2.print(h2, 0); u8g2.print("%");

  u8g2.drawUTF8(0, 30, fan ? "Вентилятор: ВКЛ" : "Вентилятор: ВЫКЛ");
  u8g2.drawUTF8(0, 50, "Цель: 5.0°C  90%");

  u8g2.sendBuffer();

  delay(2000);
}
