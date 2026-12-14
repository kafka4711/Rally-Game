'use strict';

const SETTINGS_KEY = 'rallye.settings';

/**
 * Einstellungen mit Standardwerten, Beschriftung und Erklärung.
 * Schalter (an/aus) wechseln mit Enter, ← → oder Klick.
 */
const SETTINGS = {
  steerAssist: {
    label: 'Lenkhilfe',
    default: true,
    on: 'Die Vorderräder folgen beim Driften von selbst der Fahrtrichtung und lenken automatisch gegen.',
    off: 'Kein automatisches Gegenlenken: Drifts fängst du selbst ab, indem du in die Rutschrichtung lenkst.',
  },
  ghost: {
    label: 'Geisterauto',
    default: true,
    on: 'Ein durchsichtiges Auto fährt deine Bestrunde mit diesem Auto nach. Jede schnellere Runde ersetzt es.',
    off: 'Kein Geisterauto. Deine Bestrunde wird trotzdem weiter aufgezeichnet.',
  },
};

/** Gespeicherte Einstellungen (im Browser, bleiben nach dem Neuladen erhalten). */
class Settings {
  constructor() {
    this.values = {};
    let saved = {};
    try {
      saved = JSON.parse(localStorage.getItem(SETTINGS_KEY)) || {};
    } catch {
      // ohne Speicher (z. B. privater Modus) gelten die Standardwerte
    }
    for (const [key, def] of Object.entries(SETTINGS)) {
      this.values[key] = typeof saved[key] === typeof def.default ? saved[key] : def.default;
    }
  }

  get(key) {
    return this.values[key];
  }

  toggle(key) {
    this.values[key] = !this.values[key];
    try {
      localStorage.setItem(SETTINGS_KEY, JSON.stringify(this.values));
    } catch {
      // Speichern nicht möglich – Einstellung gilt nur bis zum Neuladen
    }
  }

  /** Menüpunkte der Einstellungsseite: [Aktion, Beschriftung], Aktion „toggle:<Schlüssel>“. */
  menuItems() {
    return Object.entries(SETTINGS).map(([key, def]) =>
      [`toggle:${key}`, `${def.label}: ${this.values[key] ? 'An' : 'Aus'}`]
    ).concat([['back', 'Zurück']]);
  }

  /** Erklärung zu einer Einstellung im aktuellen Zustand (HTML-frei). */
  describe(key) {
    const def = SETTINGS[key];
    return def ? (this.values[key] ? def.on : def.off) : '';
  }
}
