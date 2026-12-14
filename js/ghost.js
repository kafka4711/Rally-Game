'use strict';

/**
 * Geisterauto: Die schnellste Runde wird aufgezeichnet und in jeder Runde als
 * durchsichtiges Auto mitgefahren. Jedes Auto hat seinen eigenen Geist
 * (gespeichert im Browser unter rallye.ghost.<id>).
 */
const GHOST = {
  storagePrefix: 'rallye.ghost.',
  version: 1,
  sampleInterval: 50,    // ms zwischen zwei Aufzeichnungspunkten (20 pro Sekunde)
  maxLapTime: 600000,    // ms; längere Runden werden nicht aufgezeichnet (Speicherplatz)
  jump: 300,             // Welt-Einheiten: größerer Sprung zwischen zwei Punkten = Reset (R), nicht überblenden
  opacity: 0.38,         // Deckkraft des Geists
  fadeNear: 45,          // Welt-Einheiten: so nah am eigenen Auto ist der Geist fast unsichtbar …
  fadeFar: 140,          // … ab hier voll sichtbar (verdeckt nicht die Sicht beim Überholen)
  minOpacity: 0.06,
  minimapColor: 'rgba(255, 255, 255, 0.85)',
};

// Werte je Aufzeichnungspunkt: Zeit (ms), x, y, z, dann Winkel in Milliradiant:
// Fahrtrichtung, Längs- und Querneigung im Gelände, Radeinschlag, Wanken, Nicken
const GHOST_STRIDE = 10;

/** Aufzeichnung und Wiedergabe einer Runde (ohne THREE, nur Zahlen). */
class GhostLap {
  constructor(time = 0, data = []) {
    this.time = time;    // Rundenzeit in ms
    this.data = data;    // flaches Zahlenfeld, GHOST_STRIDE Werte pro Punkt
  }

  get count() {
    return this.data.length / GHOST_STRIDE;
  }

  /** Zustand des Autos zum Zeitpunkt t (ms ab Rundenbeginn) anhängen. */
  add(t, car) {
    const mr = (a) => Math.round((a || 0) * 1000);
    this.data.push(Math.round(t), Math.round(car.x), Math.round(car.y), Math.round(car.z || 0),
      mr(car.heading), mr(car.groundPitch), mr(car.groundRoll), mr(car.steerAngle), mr(car.bodyRoll), mr(car.bodyPitch));
  }

  /**
   * Zustand zum Zeitpunkt t in out schreiben (zwischen zwei Punkten
   * überblendet). Gibt false zurück, wenn die Runde schon zu Ende ist.
   */
  sample(t, out) {
    const d = this.data;
    const n = this.count;
    if (n === 0 || t > d[(n - 1) * GHOST_STRIDE]) return false;
    // Binäre Suche nach dem letzten Punkt mit Zeit ≤ t
    let lo = 0;
    let hi = n - 1;
    while (lo < hi) {
      const mid = (lo + hi + 1) >> 1;
      if (d[mid * GHOST_STRIDE] <= t) lo = mid;
      else hi = mid - 1;
    }
    const a = lo * GHOST_STRIDE;
    const b = Math.min(lo + 1, n - 1) * GHOST_STRIDE;
    const span = d[b] - d[a];
    let k = span > 0 ? Utils.clamp((t - d[a]) / span, 0, 1) : 0;
    // Nach einem Reset (R) springt das Auto: nicht über die halbe Strecke gleiten
    if (Math.hypot(d[b + 1] - d[a + 1], d[b + 2] - d[a + 2]) > GHOST.jump) k = 0;
    const lerp = (i) => d[a + i] + (d[b + i] - d[a + i]) * k;
    const angle = (i) => {
      const from = d[a + i] / 1000;
      const delta = d[b + i] / 1000 - from;
      return from + Math.atan2(Math.sin(delta), Math.cos(delta)) * k;
    };
    out.x = lerp(1);
    out.y = lerp(2);
    out.z = lerp(3);
    out.heading = angle(4);
    out.groundPitch = lerp(5) / 1000;
    out.groundRoll = lerp(6) / 1000;
    out.steerAngle = lerp(7) / 1000;
    out.bodyRoll = lerp(8) / 1000;
    out.bodyPitch = lerp(9) / 1000;
    // Tempo für die Raddrehung
    out.speed = span > 0 && k > 0 ? Math.hypot(d[b + 1] - d[a + 1], d[b + 2] - d[a + 2]) / (span / 1000) : out.speed || 0;
    return true;
  }
}

/** Bestrunden-Geist eines Autos: aufzeichnen, vergleichen, speichern, laden. */
class GhostStore {
  /** signature: Kennung der Strecke; ein Geist von einer anderen Strecke wird verworfen. */
  constructor(signature) {
    this.signature = signature;
  }

  load(carId) {
    try {
      const saved = JSON.parse(localStorage.getItem(GHOST.storagePrefix + carId));
      if (saved && saved.v === GHOST.version && saved.track === this.signature && Array.isArray(saved.data)) {
        return new GhostLap(saved.time, saved.data);
      }
    } catch {
      // ohne Speicher oder mit kaputtem Eintrag: kein Geist
    }
    return null;
  }

  save(carId, lap) {
    try {
      localStorage.setItem(GHOST.storagePrefix + carId,
        JSON.stringify({ v: GHOST.version, track: this.signature, time: lap.time, data: lap.data }));
    } catch {
      // Speicher voll oder nicht verfügbar: Der Geist gilt bis zum Neuladen
    }
  }
}

/**
 * Geisterauto im Spiel: zeichnet die laufende Runde auf, ersetzt nach einer
 * schnelleren Runde den Geist und zeigt ihn als durchsichtiges Auto.
 */
class Ghost {
  constructor(scene, track, spec) {
    this.scene = scene;
    this.store = new GhostStore(Ghost.trackSignature(track));
    this.enabled = true;
    this.state = { x: 0, y: 0, z: 0, heading: 0, speed: 0, wheelOmega: [0, 0, 0, 0] };
    this.model = null;
    this.setCar(spec);
  }

  /** Kennung der Strecke aus ihren Stützpunkten. */
  static trackSignature(track) {
    let sum = 0;
    for (const p of track.points) sum += p.x * 3 + p.y * 7;
    return `${track.N}:${Math.round(sum)}`;
  }

  /** Anderes Auto: dessen Geist laden und das passende Modell bauen. */
  setCar(spec) {
    this.spec = spec;
    this.best = this.store.load(spec.id);
    if (this.model) {
      this.scene.remove(this.model.root);
      this.model.dispose();
    }
    this.model = new CarModel(spec);
    this.materials = Ghost.makeTransparent(this.model.root);
    this.scene.add(this.model.root);
    this.model.root.visible = false;
    this.startLap();
  }

  /**
   * Alle Materialien durch durchsichtige Kopien ersetzen. Die Kopien schreiben
   * weiter in den Tiefenpuffer, damit nur die vorderste Fläche zu sehen ist
   * (sonst schimmern Innenraum und Räder durch die Karosserie).
   */
  static makeTransparent(root) {
    const copies = new Map();
    root.traverse((o) => {
      if (!o.isMesh) return;
      o.castShadow = false;
      o.receiveShadow = false;
      const swap = (m) => {
        if (!copies.has(m)) {
          const c = m.clone();
          c.userData.baseOpacity = m.transparent ? m.opacity : 1;
          c.transparent = true;
          copies.set(m, c);
          m.dispose();
        }
        return copies.get(m);
      };
      o.material = Array.isArray(o.material) ? o.material.map(swap) : swap(o.material);
    });
    return [...copies.values()];
  }

  /** Neue Runde beginnt: Aufzeichnung von vorn (nach Start, Neustart und jeder Runde). */
  startLap() {
    this.recording = new GhostLap();
    this.nextSample = 0;
  }

  /** Laufende Runde aufzeichnen; lapTime in ms ab Rundenbeginn. */
  record(lapTime, car) {
    if (!this.recording || lapTime < this.nextSample) return;
    if (lapTime > GHOST.maxLapTime) {
      this.recording = null;   // zu lang: diese Runde nicht mehr aufzeichnen
      return;
    }
    this.recording.add(lapTime, car);
    this.nextSample = lapTime + GHOST.sampleInterval;
  }

  /** Runde beendet: War sie schneller als der Geist, wird sie zum neuen Geist. */
  finishLap(lapTime, car) {
    const lap = this.recording;
    if (lap && lap.count > 1 && (!this.best || lapTime < this.best.time)) {
      lap.add(lapTime, car);   // letzter Punkt genau auf der Ziellinie
      lap.time = lapTime;
      this.best = lap;
      this.store.save(this.spec.id, lap);
    }
    this.startLap();
  }

  /** Geist nach der Rundenzeit lapTime (ms) zeigen; visible = im Rennen. */
  update(lapTime, visible, car, dt) {
    const root = this.model.root;
    const show = visible && this.enabled && this.best && this.best.sample(lapTime, this.state);
    root.visible = Boolean(show);
    if (!show) return;

    const s = this.state;
    const omega = s.speed / (this.spec.tireRadius * WORLD_SCALE);
    s.wheelOmega.fill(omega);
    this.model.update(s, dt);

    // In der Nähe des eigenen Autos ausblenden, damit der Geist nicht die Sicht verdeckt
    const dist = Math.hypot(s.x - car.x, s.y - car.y);
    const fade = Utils.clamp((dist - GHOST.fadeNear) / (GHOST.fadeFar - GHOST.fadeNear), 0, 1);
    const opacity = Math.max(GHOST.opacity * fade, GHOST.minOpacity);
    for (const m of this.materials) m.opacity = m.userData.baseOpacity * opacity;
  }

  /** Geist als Punkt auf der Minikarte (ox/oy: Rand der Karte). */
  drawMinimap(ctx, mm, ox, oy) {
    if (!this.model.root.visible) return;
    ctx.fillStyle = GHOST.minimapColor;
    ctx.beginPath();
    ctx.arc(ox + this.state.x * mm.scale, oy + this.state.y * mm.scale, 3.5, 0, Math.PI * 2);
    ctx.fill();
  }
}
