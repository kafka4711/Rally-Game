'use strict';

/**
 * Karosserie aus einem fertigen 3D-Modell (Daten aus tools/convert_*.py, siehe
 * CarGeometry.decodeMeshes). Modellkoordinaten in Metern: +X vorne, +Y oben,
 * +Z rechts, Boden bei y = 0. Teile: body, interior, wheel (rechtes Vorderrad,
 * Mitte im Ursprung), steer (Lenkrad, dreht um x), decalL/decalR (Startnummern).
 *
 * cfg: {
 *   materials: { <Materialname>: [Farbe, Glanz (0 = matt), Deckkraft, textured, einseitig] },
 *   paint: Lackfarbe für Farbe null,
 *   number, numberFrame: Startnummer und Rahmenfarbe,
 *   plateText: [Unterscheidungszeichen, Erkennungsnummer] oder null (keine Schilder),
 *   rallyRaise: Höherlegung der Karosserie in m,
 *   view: Kamerapunkte (Modellkoordinaten, ohne Höherlegung),
 * }
 * spec.liveries[spec.livery || 0].colors ersetzt die Farben einzelner Materialien (Lackierung);
 * texture: false in der Lackierung blendet die Textur (data.livery) auf den Lackflächen aus.
 */
function buildModelBody(shell, spec, data, cfg) {
  const G = CarGeometry;
  const livery = data.livery ? new THREE.TextureLoader().load(data.livery) : null;
  if (livery) livery.anisotropy = 4;
  const materials = {};
  const scheme = (spec.liveries && spec.liveries[spec.livery || 0]) || { colors: {} };
  const material = (name) => {
    if (!materials[name]) {
      const [base, shininess, opacity, textured, single] = cfg.materials[name] || cfg.materials.black;
      const color = name in scheme.colors ? scheme.colors[name] : base;
      const params = { color: color === null ? cfg.paint : color, side: single ? THREE.FrontSide : THREE.DoubleSide };
      if (textured && livery && scheme.texture !== false) params.map = livery;
      if (opacity < 1) Object.assign(params, { transparent: true, opacity, depthWrite: false });
      materials[name] = shininess
        ? new THREE.MeshPhongMaterial({ ...params, shininess, specular: shininess > 90 ? 0x888888 : 0x333333 })
        : new THREE.MeshLambertMaterial(params);
      materials[name].name = name;
    }
    return materials[name];
  };

  // Räder auf den Reifenradius der Physik skalieren; die Karosserie hebt sich um
  // denselben Betrag plus Höherlegung, damit sie zu den Rädern passt
  const modelRadius = data.wheelRadius || data.wheelCenter[1];
  const tireRadius = spec.wheelRadius / WORLD_SCALE;
  const car = new THREE.Group();
  car.position.y = tireRadius - modelRadius + cfg.rallyRaise;
  shell.add(car);

  const wheelParts = [];
  const steerSpin = new THREE.Group();
  const numberMat = new THREE.MeshLambertMaterial({
    map: modelNumberTexture(data.decalRect, cfg.number, cfg.numberFrame),
    transparent: true, alphaTest: 0.5, side: THREE.DoubleSide, polygonOffset: true, polygonOffsetFactor: -2,
  });
  for (const { part, material: matName, geometry } of G.decodeMeshes(data)) {
    if (part === 'wheel') {
      wheelParts.push(new THREE.Mesh(geometry, material(matName)));
    } else if (part === 'steer') {
      steerSpin.add(new THREE.Mesh(geometry, material(matName)));
    } else if (part === 'decalL' || part === 'decalR') {
      // Seitenprojektion; links gespiegelt, damit die Zahl lesbar bleibt
      const [x0, y0, x1, y1] = data.decalRect;
      if (part === 'decalR') G.sideUV(geometry, x0, x1, y0, y1);
      else G.sideUV(geometry, x1, x0, y0, y1);
      car.add(new THREE.Mesh(geometry, numberMat));
    } else {
      car.add(new THREE.Mesh(geometry, material(matName)));
    }
  }

  // Kennzeichen vorne und hinten (eigene Schilder statt der Vorlage)
  if (cfg.plateText) {
    for (const p of data.plates) {
      const front = p.normal[0] > 0;
      const mesh = new THREE.Mesh(new THREE.PlaneGeometry(p.width, p.height),
        new THREE.MeshLambertMaterial({ map: modelPlateTexture(cfg.plateText, !front) }));
      mesh.position.set(p.center[0] + (front ? 1 : -1) * (p.depth / 2 + 0.002), p.center[1], p.center[2]);
      mesh.rotation.y = front ? Math.PI / 2 : -Math.PI / 2;
      car.add(mesh);
    }
  }

  // Lenkrad: dreht um die Lenksäule (lokale x-Achse der Gruppe)
  if (data.steering) {
    const holder = new THREE.Group();
    holder.position.set(...data.steering.center);
    holder.quaternion.setFromUnitVectors(new THREE.Vector3(1, 0, 0),
      new THREE.Vector3(...data.steering.axis).normalize());
    holder.add(steerSpin);
    car.add(holder);
  }

  // Räder: Vorlage ist das rechte Vorderrad (Außenseite +z), in Welt-Einheiten; links gespiegelt
  const wheelScale = (tireRadius / modelRadius) * WORLD_SCALE;
  const createWheel = (left) => {
    const g = new THREE.Group();
    for (const m of wheelParts) g.add(m.clone());
    g.scale.set(wheelScale, wheelScale, left ? -wheelScale : wheelScale);
    return g;
  };

  const lift = car.position.y;
  const up = (p) => [p[0], p[1] + lift, p[2]];
  const v = cfg.view;
  return {
    scale: WORLD_SCALE,
    axleFront: data.wheelCenter[0],
    eye: up(v.eye),
    look: up(v.look),
    hoodEye: up(v.hoodEye),
    hoodLook: up(v.hoodLook),
    hoodBackEye: up(v.hoodBackEye),
    hoodBackLook: up(v.hoodBackLook),
    wheel: { z: data.wheelCenter[2] * WORLD_SCALE, create: createWheel },
    buildInterior: (model) => {
      if (data.steering) model.steeringWheel = steerSpin;
    },
  };
}

/**
 * Deutsches Kennzeichen als Canvas-Textur (520 × 110 mm, 2 px/mm): Euroband,
 * Unterscheidungszeichen, Plaketten, Erkennungsnummer, alles waagrecht mittig
 * im Feld rechts vom Euroband. rear = true: zusätzlich die runde Prüfplakette.
 */
function modelPlateTexture([district, ident], rear) {
  const c = document.createElement('canvas');
  c.width = 1040;
  c.height = 220;
  const ctx = c.getContext('2d');
  const round = (x, y, w, h, r) => {
    ctx.beginPath();
    ctx.moveTo(x + r, y);
    ctx.arcTo(x + w, y, x + w, y + h, r);
    ctx.arcTo(x + w, y + h, x, y + h, r);
    ctx.arcTo(x, y + h, x, y, r);
    ctx.arcTo(x, y, x + w, y, r);
    ctx.closePath();
  };
  ctx.fillStyle = '#111';
  round(0, 0, 1040, 220, 18);
  ctx.fill();
  ctx.fillStyle = '#f4f4f0';
  round(8, 8, 1024, 204, 12);
  ctx.fill();
  // Euroband mit Sternenkreis und Länderkennung
  const bandRight = 98;
  ctx.fillStyle = '#1f3f9a';
  round(8, 8, 90, 204, 12);
  ctx.fill();
  ctx.fillRect(60, 8, bandRight - 60, 204);
  ctx.fillStyle = '#f5c400';
  for (let i = 0; i < 12; i++) {
    const a = (i / 12) * Math.PI * 2;
    ctx.beginPath();
    ctx.arc(53 + Math.cos(a) * 26, 68 + Math.sin(a) * 26, 4.5, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.fillStyle = '#fff';
  ctx.font = 'bold 64px sans-serif';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText('D', 53, 168);

  // Schrift: schmale, fette Groteskschrift, zusätzlich etwas gestaucht.
  // Erst die Gesamtbreite messen, dann mittig im Schriftfeld setzen.
  ctx.textAlign = 'left';
  ctx.font = 'bold 172px "DIN Condensed", "DIN Alternate", "Arial Narrow", sans-serif';
  const squeeze = 0.8;
  const stickerR = 30;
  const gap = 16;
  const wDistrict = ctx.measureText(district).width * squeeze;
  const wIdent = ctx.measureText(ident).width * squeeze;
  const total = wDistrict + gap + 2 * stickerR + gap + wIdent;
  const fieldLeft = bandRight;
  const fieldRight = 1032;
  const x0 = fieldLeft + (fieldRight - fieldLeft - total) / 2;
  const drawText = (text, x) => {
    ctx.save();
    ctx.translate(x, 118);
    ctx.scale(squeeze, 1);
    ctx.fillStyle = '#111';
    ctx.fillText(text, 0, 0);
    ctx.restore();
  };
  drawText(district, x0);
  // Plaketten zwischen Unterscheidungszeichen und Erkennungsnummer
  const sx = x0 + wDistrict + gap + stickerR;
  const sticker = (y, fill, line) => {
    ctx.fillStyle = fill;
    ctx.beginPath();
    ctx.arc(sx, y, stickerR, 0, Math.PI * 2);
    ctx.fill();
    ctx.strokeStyle = line;
    ctx.lineWidth = 3;
    ctx.stroke();
  };
  if (rear) sticker(66, '#e8a6c8', '#7a4060');
  sticker(rear ? 152 : 110, '#d9d9d9', '#555');
  drawText(ident, sx + stickerR + gap);
  const tex = new THREE.CanvasTexture(c);
  tex.anisotropy = 4;
  return tex;
}

/**
 * Startnummernfeld für die Türen: füllt das Rechteck rect (Seitenansicht,
 * x0, y0, x1, y1 in m), der Rand ist durchsichtig (alphaTest).
 */
function modelNumberTexture(rect, number, frame) {
  const pxPerM = 400;
  const c = document.createElement('canvas');
  c.width = Math.round((rect[2] - rect[0]) * pxPerM);
  c.height = Math.round((rect[3] - rect[1]) * pxPerM);
  const ctx = c.getContext('2d');
  const m = 10;
  ctx.fillStyle = frame;
  ctx.fillRect(m, m, c.width - 2 * m, c.height - 2 * m);
  ctx.fillStyle = '#fff';
  ctx.fillRect(m + 8, m + 8, c.width - 2 * m - 16, c.height - 2 * m - 16);
  ctx.fillStyle = '#111';
  ctx.font = `bold ${Math.round(c.height * 0.7)}px sans-serif`;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(number, c.width / 2, c.height * 0.54);
  const tex = new THREE.CanvasTexture(c);
  tex.anisotropy = 4;
  return tex;
}
