#ifndef LEDMATRIX_H
#define LEDMATRIX_H

#include <Arduino.h>
#include <Adafruit_NeoPixel.h>

// ---------------------------------------------------------
// WcNeoPixel: Adafruit_NeoPixel mit zentral gesteuertem show()
//  - Unterdrueckbar (z.B. waehrend ein Ziel-Frame vorberechnet wird),
//    damit Zwischenstaende nie sichtbar auf den LEDs landen.
//  - Identische Frames werden nicht erneut uebertragen, ausser zur
//    periodischen Auffrischung (heilt evtl. Uebertragungsfehler).
//    Weniger Uebertragungen = weniger Gelegenheiten fuer Stoerungen
//    durch WLAN-Interrupts (sichtbar als kurz aufblitzende Buchstaben).
// ---------------------------------------------------------
class WcNeoPixel : public Adafruit_NeoPixel {
public:
    using Adafruit_NeoPixel::Adafruit_NeoPixel;

    // Hides Adafruit_NeoPixel::show() for all calls via WcNeoPixel*.
    void show();
    // Always transmits (ignores de-duplication, still honors suppression).
    void forceShow();

    static void pushSuppress() { sSuppressDepth++; }
    static void popSuppress() { if (sSuppressDepth > 0) sSuppressDepth--; }
    static bool isSuppressed() { return sSuppressDepth > 0; }

private:
    static constexpr uint16_t MAX_CACHE_BYTES = 512;
    static constexpr uint32_t KEEPALIVE_MS = 250;
    static uint8_t sSuppressDepth;

    void transmit();

    uint8_t lastShown[MAX_CACHE_BYTES] = {0};
    uint8_t lastBrightness = 0;
    bool hasLastShown = false;
    uint32_t lastShowMs = 0;
};

// RAII: show() ist innerhalb des Scopes wirkungslos.
struct ShowSuppressGuard {
    ShowSuppressGuard() { WcNeoPixel::pushSuppress(); }
    ~ShowSuppressGuard() { WcNeoPixel::popSuppress(); }
    ShowSuppressGuard(const ShowSuppressGuard&) = delete;
    ShowSuppressGuard& operator=(const ShowSuppressGuard&) = delete;
};

class LEDMatrix {
public:
    LEDMatrix(uint16_t pin, uint16_t width, uint16_t height);
    
    // Initialisierung
    void init();
    
    // Pixel-Operationen
    void setPixelXY(int x, int y, uint32_t color);
    void setPixelXY(int x, int y);  // Nutzt globale color-Variable
    void setPixel(uint16_t index, uint32_t color);
    void setPixel(uint16_t index);  // Nutzt globale color-Variable
    
    // Set pixel directly with RGB color
    void setPixelDirect(uint16_t index, uint32_t rgb) {
        if (index >= strip.numPixels()) return;
        uint8_t r = (rgb >> 16) & 0xFF;
        uint8_t g = (rgb >> 8) & 0xFF;
        uint8_t b = rgb & 0xFF;
        strip.setPixelColor(index, strip.Color(r, g, b));
    }
    void setPixelXYDirect(int x, int y, uint32_t rgb) {
        uint16_t index = xy(x, y);
        setPixelDirect(index, rgb);
    }
    
    // Matrix-Operationen
    void clear();
    void show();
    void fill(uint32_t color);
    
    // Farb-Konvertierung und -Effekte
    uint32_t makeColor(uint8_t r, uint8_t g, uint8_t b);
    uint32_t colorHSV(uint16_t hue, uint8_t saturation, uint8_t value);
    uint32_t gamma32(uint32_t color);
    
    // Koordinaten-Mapping (Serpentine Layout)
    uint16_t xy(int x, int y) const;
    
    // Brightness-Verwaltung
    void setBrightness(uint8_t brightness);
    uint8_t getBrightness() const;
    
    // Direct access to strip (if needed for legacy code)
    WcNeoPixel* getStrip() { return &strip; }
    const WcNeoPixel* getStrip() const { return &strip; }
    
    // Matrix-Dimensionen
    uint16_t getWidth() const { return width; }
    uint16_t getHeight() const { return height; }
    uint16_t getPixelCount() const { return width * height; }
    
private:
    WcNeoPixel strip;
    uint16_t width;
    uint16_t height;
    uint16_t pin;
};

#endif
