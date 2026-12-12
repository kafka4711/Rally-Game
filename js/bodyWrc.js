'use strict';

/**
 * World Rally Car nach dem Reglement ab 2027 (Daten: js/modelWrcData.js, umgewandelt von
 * tools/convert_wrc27.py aus dem Generator tools/wrc27/rally_car_wrc27.py). Die Lackfelder
 * (carpaint, livery1–3, flare) färbt die gewählte Lackierung aus spec.liveries, der Aufbau
 * kommt aus buildModelBody. Die übrigen Farben folgen den Materialien des Generators.
 */
const WRC_BODY = {
  paint: 0xf2f3f5,              // Lack, falls keine Lackierung gewählt ist
  plateText: ['K', 'WR 17'],    // Kennzeichen: Unterscheidungszeichen, Erkennungsnummer
  number: '3',                  // Startnummer an den Türen
  numberFrame: '#111111',
  rallyRaise: 0,                // Bodenfreiheit steckt schon im Modell
  // Material je Materialname: [Farbe (null = Lack), Glanz (0 = matt), Deckkraft]
  materials: {
    carpaint: [null, 60, 1],
    livery1: [0x0c2a6b, 60, 1],
    livery2: [0x3d9be0, 60, 1],
    livery3: [0x0c2a6b, 60, 1],
    flare: [0x0c2a6b, 40, 1],
    black: [0x212122, 5, 1],
    glossblack: [0x161618, 110, 1],
    grille: [0x191919, 2, 1],
    carbon: [0x1d1d1e, 14, 1],
    rubber: [0x303030, 0, 1],
    alu: [0xe5e6e7, 18, 1],
    steel: [0xc4c5c8, 20, 1],
    cage: [0xdddee1, 14, 1],
    damper: [0xedce61, 20, 1],
    spring: [0x505055, 14, 1],
    exhaust: [0xa09599, 14, 1],
    engine: [0x616165, 8, 1],
    caliper: [0xed4538, 14, 1],
    mirror: [0xe7eaed, 110, 1],
    red: [0xe73030, 10, 1],
    yellow: [0xf9e127, 6, 1],
    interior: [0x38383c, 4, 1],
    seat: [0x303035, 0, 1],
    seataccent: [0xcb3f3f, 0, 1],
    harness: [0xe12727, 0, 1],
    button: [0xe1e1e1, 10, 1],
    screen: [0x0d3f63, 60, 1],
    suit: [0x1d3f8a, 0, 1],
    helmet: [0xf2f2f2, 90, 1],
    visor: [0x101214, 110, 1],
    glove: [0x141414, 0, 1],
    paper: [0xf0efe6, 0, 1],
    rim: [0xf6f6f3, 14, 1],
    tire: [0x242424, 0, 1],
    brakedisk: [0xb3b3b5, 12, 1],
    headlight: [0xf2f4f8, 110, 1],
    windowglass: [0x1d2a33, 110, 0.45],
    clearglass: [0xf6faff, 120, 0.25],
    orangeglass: [0xff8c1a, 80, 0.85],
    redglass: [0xc42727, 100, 0.8],
  },
  // Augenpunkt des Fahrers und Blickziel, Motorhauben-Kamera (vorwärts und rückwärts)
  view: {
    eye: [-0.17, 1.18, -0.38],
    look: [9, 0.95, -0.38],
    hoodEye: [0.95, 1.12, 0],
    hoodLook: [12, 0.75, 0],
    hoodBackEye: [-2.35, 1.0, 0],
    hoodBackLook: [-14, 0.85, 0],
  },
};

CAR_BODIES.wrc = {
  build: (shell, spec) => buildModelBody(shell, spec, WRC_MODEL_DATA, WRC_BODY),
};
