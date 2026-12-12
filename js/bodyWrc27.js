'use strict';

/**
 * WRC 27: Rally1-Wagen nach dem Reglement ab 2027 (Daten: js/modelWrc27Data.js, umgewandelt von
 * tools/convert_rally27.py aus dem Generator tools/rally27/rally27.py). Der Lack (carpaint) trägt
 * die Tarnfolie als Textur; die Lackierung aus spec.liveries legt fest, ob sie sichtbar ist.
 * Die Farben folgen den Materialien des Generators (linear nach sRGB umgerechnet).
 */
const WRC27_BODY = {
  paint: 0xe7e8eb,              // Lack, falls keine Lackierung gewählt ist
  plateText: ['K', 'WR 27'],    // Kennzeichen: Unterscheidungszeichen, Erkennungsnummer
  number: '27',                 // Startnummer an den Türen
  numberFrame: '#c8102e',
  rallyRaise: 0,                // Bodenfreiheit steckt schon im Modell
  // Material je Materialname: [Farbe (null = Lack), Glanz (0 = matt), Deckkraft, Textur, einseitig]
  // Lack und Innenverkleidung sind einseitig: außen Lack, innen schwarze Verkleidung.
  materials: {
    carpaint: [null, 30, 1, true, true],
    trim_in: [0x272729, 1, 1, false, true],
    glass: [0x3a4a56, 110, 0.35],
    headlight: [0x3f4248, 120, 1],
    led: [0xf9fcff, 48, 1],
    auxlight: [0xf6f8ff, 120, 1],
    glossblack: [0x121214, 120, 1],
    lens: [0x301919, 120, 1],
    taillight: [0xc42727, 87, 1],
    marker: [0xffa000, 4, 1],
    grille: [0x212121, 2, 1],
    vent: [0x191919, 0, 1],
    black: [0x272727, 1, 1],
    carbon: [0x303035, 14, 1],
    metal: [0xaaaaad, 20, 1],
    cage: [0xeff0ef, 14, 1],
    seat: [0x303035, 0, 1],
    harness: [0xda3030, 1, 1],
    net: [0x272727, 0, 1],
    suede: [0x303030, 0, 1],
    screen: [0x273f50, 48, 1],
    button: [0xe1e1e1, 10, 1],
    red: [0xe73027, 10, 1],
    suit: [0x8a1420, 0, 1],
    helmet: [0xf2f2f2, 90, 1],
    visor: [0x101214, 110, 1],
    glove: [0x141414, 0, 1],
    paper: [0xf0efe6, 0, 1],
    rim: [0x616365, 5, 1],
    tire: [0x2c2c2c, 0, 1],
    brake: [0xa0a0a2, 6, 1],
    caliper: [0xe1c461, 10, 1],
  },
  // Augenpunkt des Fahrers und Blickziel, Motorhauben-Kamera (vorwärts und rückwärts)
  view: {
    eye: [-0.04, 1.11, -0.37],
    look: [9, 0.95, -0.37],
    hoodEye: [0.95, 1.1, 0],
    hoodLook: [12, 0.75, 0],
    hoodBackEye: [-2.2, 1.0, 0],
    hoodBackLook: [-14, 0.85, 0],
  },
};

CAR_BODIES.wrc27 = {
  build: (shell, spec) => buildModelBody(shell, spec, WRC27_MODEL_DATA, WRC27_BODY),
};
