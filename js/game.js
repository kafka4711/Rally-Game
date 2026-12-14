'use strict';

const TOTAL_LAPS = 3;
const COUNTDOWN_SECONDS = 3;
const STORAGE_KEY = 'rallye.records';

/**
 * Kameraperspektiven, umschaltbar mit C. Mit gehaltener V-Taste blickt jede
 * Perspektive nach hinten; die Motorhauben-Kamera wechselt dafür ans Heck
 * (Kamerapunkte kommen aus dem Automodell).
 */
const CAMERA_MODES = [
  { name: 'Verfolger', dist: 95, height: 40, lookAhead: 45, lookHeight: 14, fov: 62, fovBoost: 14 },
  { name: 'Verfolger weit', dist: 165, height: 100, lookAhead: 60, lookHeight: 10, fov: 62, fovBoost: 14 },
  { name: 'Cockpit', cockpit: true, fov: 72, fovBoost: 8 },
  { name: 'Motorhaube', hood: true, fov: 66, fovBoost: 12 },
];

class Game {
  constructor() {
    this.input = new Input();
    this.track = new Track(TRACK_DEF);
    this.selection = new CarSelection(document.getElementById('car-select'));
    this.settings = new Settings();
    this.car = new Car(this.selection.spec);
    this.applySettings();
    this.sound = new EngineSound();
    this.records = loadRecords();

    // Audio muss innerhalb einer echten Nutzeraktion entsperrt werden (v. a. Safari)
    const unlockAudio = () => this.sound.init();
    window.addEventListener('keydown', unlockAudio);
    window.addEventListener('pointerdown', unlockAudio);

    // --- Three.js
    this.renderer = new THREE.WebGLRenderer({ antialias: true });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.renderer.domElement.id = 'game';
    document.body.prepend(this.renderer.domElement);

    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(62, 1, 1, 9000);
    this.terrain = new Terrain(this.track);
    this.world = new World(this.scene, this.track, this.renderer, this.terrain);
    this.slope = { x: 0, y: 0 };
    this.colliders = this.track.trees.map((t) => ({ x: t.x, y: t.y, r: t.r * 0.8 }))
      .concat(this.world.gatePosts, this.world.scenery.colliders);

    this.carModel = new CarModel(this.car.spec);
    this.scene.add(this.carModel.root);
    this.ghost = new Ghost(this.scene, this.track, this.car.spec);
    this.applySettings();
    this.dust = new Dust();
    this.scene.add(this.dust.points);
    this.skids = new SkidMarks();
    this.scene.add(this.skids.mesh);

    this.minimapCanvas = document.getElementById('minimap');
    this.minimapCtx = this.minimapCanvas.getContext('2d');
    this.minimapCanvas.width = this.track.minimap.canvas.width + 16;
    this.minimapCanvas.height = this.track.minimap.canvas.height + 16;

    this.ui = {
      hud: document.getElementById('hud'),
      lap: document.getElementById('hud-lap'),
      time: document.getElementById('hud-time'),
      lapTime: document.getElementById('hud-laptime'),
      best: document.getElementById('hud-best'),
      speed: document.getElementById('hud-speed'),
      surface: document.getElementById('hud-surface'),
      gear: document.getElementById('hud-gear'),
      rpm: document.getElementById('hud-rpm'),
      message: document.getElementById('message'),
      overlay: document.getElementById('overlay'),
      overlayTitle: document.getElementById('overlay-title'),
      overlaySub: document.getElementById('overlay-sub'),
      overlayBody: document.getElementById('overlay-body'),
      overlayHelp: document.getElementById('overlay-help'),
      startHint: document.querySelector('#overlay .start-hint'),
      garage: document.getElementById('garage'),
    };
    this.menuList = new MenuList(document.getElementById('menu-items'), (action) => this.menuAction(action));
    this.garageOrbit = new GarageOrbit(this.renderer.domElement);
    // Mit der Maus: Pfeile neben dem Autonamen und der Zurück-Knopf der Garage
    this.selection.el.addEventListener('click', (e) => {
      const arrow = e.target.closest('[data-dir]');
      if (arrow && this.state === 'garage') this.changeCar(Number(arrow.dataset.dir));
    });
    const back = document.getElementById('garage-back');
    back.addEventListener('mousedown', (e) => e.preventDefault());   // kein Fokus (Enter würde sonst klicken)
    back.addEventListener('click', () => {
      if (this.state === 'garage') this.showMainMenu('garage');
    });

    this.cameraMode = 0;
    this.lookingBack = false;
    this.camHeading = 0;
    this.menuOrbit = 0;
    this.shakeTime = 0;
    this.camPos = new THREE.Vector3();
    this.camLook = new THREE.Vector3();
    this.tmpPos = new THREE.Vector3();
    this.tmpLook = new THREE.Vector3();
    this.landingShake = 0;
    this.showMainMenu();

    window.addEventListener('resize', () => this.resize());
    this.resize();

    this.lastTime = performance.now();
    requestAnimationFrame((t) => this.loop(t));
  }

  resize() {
    const w = window.innerWidth;
    const h = window.innerHeight;
    this.renderer.setSize(w, h);
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
  }

  // ---------------------------------------------------------------- Ablauf

  /** Rekorde des gewählten Autos (jedes Auto hat eigene; leer, solange keine gefahren sind). */
  get carRecords() {
    return this.records[this.car.spec.id] || {};
  }

  /** Hauptmenü oder Garage: Das Auto steht am Start, die Kamera kreist darum. */
  get inMenu() {
    return this.state === 'menu' || this.state === 'garage' || this.state === 'settings';
  }

  /** Overlay mit Titel, Untertitel, Inhalt (HTML) und Menüpunkten zeigen. */
  showOverlay(title, sub, body, items, selected) {
    this.ui.overlayTitle.textContent = title;
    this.ui.overlaySub.textContent = sub;
    this.ui.overlayBody.innerHTML = body;
    this.ui.overlayHelp.classList.toggle('hidden', this.state !== 'menu');
    this.menuList.show(items, selected);
    this.ui.startHint.innerHTML = MENU_HINT;
    this.ui.overlay.classList.remove('hidden');
  }

  /** Hauptmenü mit „Fahren“ und „Garage“; selected: anfangs markierter Punkt. */
  showMainMenu(selected) {
    this.state = 'menu';
    this.garageOrbit.stop();
    this.ui.garage.classList.add('hidden');
    this.ui.hud.classList.add('hidden');
    this.minimapCanvas.classList.add('hidden');
    this.showMessage('', 0);
    this.resetRace();
    this.showOverlay('RALLYE 3D', `Schotterpiste · ${TOTAL_LAPS} Runden`,
      `<p class="menu-car">Auto: <b>${this.car.spec.name}</b></p>`, MENU_ITEMS.main, selected);
  }

  /** Garage: Auto mit ← → wechseln, mit der Maus drehen, Esc/Enter zurück. */
  showGarage() {
    this.state = 'garage';
    this.ui.overlay.classList.add('hidden');
    this.ui.garage.classList.remove('hidden');
    this.selection.render(true, this.carRecords);
    this.garageOrbit.start(this.car.heading);
  }

  /** Gewählten Menüpunkt ausführen (Tastatur oder Mausklick). */
  menuAction(action) {
    if (action === 'drive' || action === 'restart') this.startRace();
    else if (action === 'garage') this.showGarage();
    else if (action === 'main') this.showMainMenu();
    else if (action === 'resume') this.togglePause();
    else if (action === 'settings') this.showSettings();
    else if (action === 'back') this.closeSettings();
    else if (action.startsWith('toggle:')) {
      this.settings.toggle(action.slice(7));
      this.applySettings();
      this.showSettings(action);
    }
  }

  /**
   * Einstellungen (js/settings.js); selected: anfangs markierter Punkt.
   * Aus dem Pausemenü bleibt das Spiel im Zustand paused (eingefroren),
   * die Seite ist dann eine Unterseite der Pause (pauseSettings).
   */
  showSettings(selected) {
    if (this.state === 'paused') this.pauseSettings = true;
    else this.state = 'settings';
    const key = selected ? selected.replace('toggle:', '') : Object.keys(SETTINGS)[0];
    this.showOverlay('EINSTELLUNGEN', '', `<p class="settings-desc">${this.settings.describe(key)}</p>`,
      this.settings.menuItems(), selected);
  }

  /** Einstellungen offen (aus dem Hauptmenü oder aus der Pause). */
  get inSettings() {
    return this.state === 'settings' || (this.state === 'paused' && this.pauseSettings);
  }

  /** Einstellungen schließen: zurück ins Pausemenü bzw. ins Hauptmenü. */
  closeSettings() {
    if (this.state === 'paused') this.showPauseMenu('settings');
    else this.showMainMenu('settings');
  }

  showPauseMenu(selected) {
    this.pauseSettings = false;
    this.showOverlay('PAUSE', 'P oder Esc zum Weiterfahren', '', MENU_ITEMS.pause, selected);
  }

  /** Einstellungen auf das aktuelle Auto übertragen. */
  applySettings() {
    this.car.steerAssist = this.settings.get('steerAssist');
    if (this.ghost) this.ghost.enabled = this.settings.get('ghost');
  }

  /** Anderes Auto wählen (nur in der Garage). */
  changeCar(dir) {
    const spec = this.selection.step(dir);
    this.scene.remove(this.carModel.root);
    this.carModel.dispose();
    this.car = new Car(spec);
    this.applySettings();
    this.carModel = new CarModel(spec);
    this.scene.add(this.carModel.root);
    this.ghost.setCar(spec);
    this.resetRace();
    this.selection.render(true, this.carRecords);
  }

  resetRace() {
    const startIndex = 3;
    const p = this.track.points[startIndex];
    this.car.reset(p.x, p.y, this.track.directionAt(startIndex));
    this.placeOnGround();
    this.camHeading = this.car.heading;
    this.snapCamera = true;
    this.carModel.resetPose();

    this.lap = 1;
    this.nextCheckpoint = 0;
    this.lastCheckpointIndex = 0;
    this.raceTime = 0;
    this.lapStart = 0;
    this.lapTimes = [];
    this.countdown = COUNTDOWN_SECONDS;
    this.wrongWayTimer = 0;
    this.messageTimer = 0;
    this.surface = SURFACES.road;

    this.dust.clear();
    this.skids.clear();
    this.world.markerPosts.reset();
    this.world.scenery.reset();
    this.ghost.startLap();
    this.prevWheels = null;
  }

  startRace() {
    this.sound.init();
    this.resetRace();
    this.state = 'countdown';
    this.menuList.show(null);
    this.ui.overlay.classList.add('hidden');
    this.ui.hud.classList.remove('hidden');
    this.minimapCanvas.classList.remove('hidden');
  }

  finishRace() {
    this.state = 'finished';
    const total = this.raceTime;
    const bestLap = Math.min(...this.lapTimes);
    const id = this.car.spec.id;
    const records = this.records[id] || (this.records[id] = {});
    const newBestLap = records.bestLap == null || bestLap < records.bestLap;
    const newBestRace = records.bestRace == null || total < records.bestRace;
    if (newBestLap) records.bestLap = bestLap;
    if (newBestRace) records.bestRace = total;
    saveRecords(this.records);

    const rows = this.lapTimes.map((t, i) =>
      `<tr class="${t === bestLap ? 'best' : ''}"><td>Runde ${i + 1}</td><td>${Utils.formatTime(t)}</td></tr>`
    ).join('');
    this.showOverlay('ZIEL!', `Gesamtzeit ${Utils.formatTime(total)}`, `
      ${newBestRace ? '<p class="record">Neuer Streckenrekord!</p>' : ''}
      <table class="results">
        ${rows}
        <tr class="total"><td>Gesamt</td><td>${Utils.formatTime(total)}</td></tr>
        <tr><td>Rekord Rennen</td><td>${Utils.formatTime(records.bestRace)}</td></tr>
        <tr><td>Rekord Runde</td><td>${Utils.formatTime(records.bestLap)}</td></tr>
      </table>`, MENU_ITEMS.finished);
    this.showMessage('', 0);
  }

  togglePause() {
    if (this.state === 'racing' || this.state === 'countdown') {
      this.pausedFrom = this.state;
      this.state = 'paused';
      this.showPauseMenu();
    } else if (this.state === 'paused') {
      this.state = this.pausedFrom;
      this.pauseSettings = false;
      this.menuList.show(null);
      this.ui.overlay.classList.add('hidden');
    }
  }

  resetToCheckpoint() {
    const i = (this.lastCheckpointIndex + 2) % this.track.N;
    const p = this.track.points[i];
    this.car.reset(p.x, p.y, this.track.directionAt(i));
    this.placeOnGround();
    this.camHeading = this.car.heading;
    this.snapCamera = true;
    this.carModel.resetPose();
    this.prevWheels = null;
  }

  /** Auto auf den Boden setzen und am Gelände ausrichten (nach einem Reset). */
  placeOnGround() {
    const car = this.car;
    car.z = this.terrain.heightAt(car.x, car.y);
    car.vz = 0;
    car.airborne = false;
    this.alignToGround();
  }

  /** Nick- und Wankwinkel aus der Geländeneigung unter dem Auto. */
  alignToGround() {
    const car = this.car;
    const g = this.terrain.gradientAt(car.x, car.y, this.slope);
    const fx = Math.cos(car.heading);
    const fy = Math.sin(car.heading);
    car.groundPitch = Math.atan(g.x * fx + g.y * fy);       // bergauf = Nase hoch
    car.groundRoll = -Math.atan(g.x * -fy + g.y * fx);      // rechts höher = nach links geneigt
  }

  /**
   * Höhe des Autos: am Boden folgt es dem Gelände; fällt der Boden schneller
   * ab als die Wurfparabel (Kuppe bei hohem Tempo), hebt es ab.
   */
  updateVertical(dt) {
    const car = this.car;
    if (dt <= 0) return;
    const ground = this.terrain.heightAt(car.x, car.y);
    const g = GRAVITY * WORLD_SCALE;

    if (car.airborne) {
      car.vz -= g * dt;
      car.z += car.vz * dt;
      if (car.z <= ground) {
        const impact = -car.vz;
        car.z = ground;
        car.vz = 0;
        car.airborne = false;
        // harte Landung kostet etwas Tempo; Federweg (spec.suspensionTravel) fängt einen Teil ab
        const hard = Math.max(0, impact - landingAbsorb(car.spec));
        const loss = Utils.clamp(hard / 2000, 0, 0.15);
        car.vx *= 1 - loss;
        car.vy *= 1 - loss;
        this.landingShake = Utils.clamp(hard / 150, 0, 1.5);
      }
    } else {
      // Abheben, wenn die Krümmung der Fahrbahn (2. Ableitung entlang der
      // Fahrtrichtung, gemessen über ± zwei Rasterzellen) so stark nach unten
      // geht, dass v²·|h''| die Schwerkraft übersteigt – unabhängig von der Bildrate.
      const v = car.speed;
      const L = TERRAIN.cell * 2;
      let launch = false;
      let hf = ground;
      let hb = ground;
      if (v > 1) {
        const ux = car.vx / v;
        const uy = car.vy / v;
        hf = this.terrain.heightAt(car.x + ux * L, car.y + uy * L);
        hb = this.terrain.heightAt(car.x - ux * L, car.y - uy * L);
        const curvature = (hf - 2 * ground + hb) / (L * L);
        launch = -curvature * v * v > g;
      }
      if (launch) {
        car.airborne = true;
        car.z = ground;
        car.vz = ((hf - hb) / (2 * L)) * v;   // senkrechte Geschwindigkeit entlang der Rampe
      } else {
        car.vz = (ground - car.z) / dt;
        car.z = ground;
      }
    }
    if (!car.airborne) this.alignToGround();
  }

  showMessage(text, seconds, cls = '') {
    this.ui.message.textContent = text;
    this.ui.message.className = cls;
    if (!text) this.ui.message.classList.add('hidden');
    this.messageTimer = seconds;
  }

  // ---------------------------------------------------------------- Update

  loop(now) {
    const dt = Math.min((now - this.lastTime) / 1000, 0.05);
    this.lastTime = now;
    this.update(dt);
    this.render(dt);
    this.input.endFrame();
    requestAnimationFrame((t) => this.loop(t));
  }

  update(dt) {
    const input = this.input;

    if (input.wasPressed('KeyM')) {
      this.sound.init();
      this.sound.toggleMute();
      this.showMessage(this.sound.muted ? 'Ton aus' : 'Ton an', 0.8, 'small');
    }
    if (input.wasPressed('KeyC')) {
      this.cameraMode = (this.cameraMode + 1) % CAMERA_MODES.length;
      this.snapCamera = true;
      this.showMessage(`Kamera: ${CAMERA_MODES[this.cameraMode].name}`, 0.9, 'small');
    }

    if (this.state === 'garage') {
      if (input.wasPressed('ArrowLeft', 'KeyA')) this.changeCar(-1);
      if (input.wasPressed('ArrowRight', 'KeyD')) this.changeCar(1);
      if (input.wasPressed('Escape', 'Enter', 'NumpadEnter')) this.showMainMenu('garage');
    } else if (this.inSettings) {
      // ← → schaltet den markierten Schalter um, Esc führt zurück (nicht weiterfahren)
      const action = this.menuList.items[this.menuList.index][0];
      if (action.startsWith('toggle:') && input.wasPressed('ArrowLeft', 'ArrowRight', 'KeyA', 'KeyD')) {
        this.menuAction(action);
      } else if (input.wasPressed('Escape')) {
        this.closeSettings();
        return;
      } else if (this.menuList.update(input)) {
        return;
      }
    } else if (this.state === 'menu' || this.state === 'finished' || this.state === 'paused') {
      if (this.menuList.update(input)) return;
    }
    if (input.wasPressed('KeyP', 'Escape')) this.togglePause();

    if (this.messageTimer > 0) {
      this.messageTimer -= dt;
      if (this.messageTimer <= 0) this.showMessage('', 0);
    }

    if (this.state === 'paused' || this.inMenu) {
      this.sound.update(null, false);
      this.menuOrbit += dt * 0.25;
      if (this.state === 'garage') this.garageOrbit.update(dt);
      return;
    }

    if (this.state === 'countdown') {
      const before = Math.ceil(this.countdown);
      this.countdown -= dt;
      const after = Math.ceil(this.countdown);
      if (this.countdown <= 0) {
        this.state = 'racing';
        this.showMessage('LOS!', 0.8);
      } else if (after !== before || this.countdown + dt >= COUNTDOWN_SECONDS) {
        this.showMessage(String(after), 1.1);
      }
    }

    const racing = this.state === 'racing';
    if (racing) {
      this.raceTime += dt * 1000;
      if (input.wasPressed('KeyR')) this.resetToCheckpoint();
    }

    const near = this.track.nearest(this.car.x, this.car.y);
    this.surface = this.car.airborne ? SURFACES.air : this.track.surfaceAt(near.dist, near.index);
    const slope = this.car.airborne ? NO_SLOPE : this.terrain.gradientAt(this.car.x, this.car.y, this.slope);
    this.car.update(dt, racing ? input : NO_INPUT, this.surface, slope);
    this.handleCollisions();
    this.updateVertical(dt);
    this.world.markerPosts.update(dt, this.car);

    if (racing) {
      this.ghost.record(this.raceTime - this.lapStart, this.car);
      this.updateProgress(this.track.nearest(this.car.x, this.car.y));
      this.updateWrongWay(dt, near.index);
    }

    this.updateEffects(dt);
    this.sound.update(this.car, true);
    this.updateHud();
  }

  updateProgress(near) {
    const { track } = this;
    const ahead = (target) => (near.index - target + track.N) % track.N;
    const onTrack = near.dist < track.roadWidth;

    if (this.nextCheckpoint < track.checkpoints.length) {
      const cp = track.checkpoints[this.nextCheckpoint];
      if (onTrack && ahead(cp) < 20) {
        this.nextCheckpoint++;
        this.lastCheckpointIndex = cp;
        this.showMessage(`Checkpoint ${this.nextCheckpoint}/${track.checkpoints.length}`, 1, 'small');
      }
    } else if (onTrack && ahead(0) < 20) {
      const lapTime = this.raceTime - this.lapStart;
      this.ghost.finishLap(lapTime, this.car);
      this.lapTimes.push(lapTime);
      this.lapStart = this.raceTime;
      this.nextCheckpoint = 0;
      this.lastCheckpointIndex = 0;

      if (this.lap >= TOTAL_LAPS) {
        this.finishRace();
      } else {
        this.lap++;
        const best = Math.min(...this.lapTimes);
        const label = this.lap === TOTAL_LAPS ? 'Letzte Runde!' : `Runde ${this.lap}`;
        const star = lapTime === best && this.lapTimes.length > 1 ? ' ★' : '';
        this.showMessage(`${label}  ${Utils.formatTime(lapTime)}${star}`, 1.8, 'small');
      }
    }
  }

  updateWrongWay(dt, index) {
    const dir = this.track.directionAt(index);
    const dot = (this.car.vx * Math.cos(dir) + this.car.vy * Math.sin(dir)) / (this.car.speed || 1);
    if (this.car.speed > 80 && dot < -0.5) this.wrongWayTimer += dt;
    else this.wrongWayTimer = 0;
    if (this.wrongWayTimer > 1 && this.messageTimer <= 0) {
      this.showMessage('Falsche Richtung!', 0.5, 'small warn');
    }
  }

  handleCollisions() {
    const car = this.car;
    for (const c of this.colliders) {
      const dx = car.x - c.x;
      const dy = car.y - c.y;
      const minD = c.r + car.spec.radius;
      const d2 = dx * dx + dy * dy;
      if (d2 >= minD * minD) continue;
      const d = Math.sqrt(d2) || 0.001;
      const nx = dx / d;
      const ny = dy / d;
      car.x = c.x + nx * minD;
      car.y = c.y + ny * minD;
      const vn = car.vx * nx + car.vy * ny;
      if (vn < 0) {
        car.vx -= 1.4 * vn * nx;
        car.vy -= 1.4 * vn * ny;
        car.vx *= 0.6;
        car.vy *= 0.6;
        car.onCollision();
      }
    }

    // Weltgrenzen
    const m = 20;
    if (car.x < m || car.x > this.track.width - m) {
      car.x = Utils.clamp(car.x, m, this.track.width - m);
      car.vx *= -0.3;
    }
    if (car.y < m || car.y > this.track.height - m) {
      car.y = Utils.clamp(car.y, m, this.track.height - m);
      car.vy *= -0.3;
    }
  }

  updateEffects(dt) {
    const car = this.car;
    this.landingShake *= Math.exp(-6 * dt);
    if (car.airborne) {
      // In der Luft keine Spuren und kein Staub
      this.prevWheels = null;
      this.dust.update(dt);
      return;
    }
    const wheels = car.rearWheels();
    for (const w of wheels) w.h = this.terrain.heightAt(w.x, w.y);
    // Ab ca. 4 m/s Querrutschen, beim Durchdrehen oder mit Handbremse gibt es Spuren und Staub
    const drifting = car.slip > 4 * WORLD_SCALE || (car.wheelspin && car.speed > 10 && car.speed < 15 * WORLD_SCALE) ||
      (this.input.handbrake && car.speed > 60 && this.state === 'racing');

    if (this.prevWheels && drifting && this.surface.skid) {
      for (let i = 0; i < 2; i++) {
        const a = this.prevWheels[i];
        const b = wheels[i];
        this.skids.add(a.x, a.h, a.y, b.x, b.h, b.y, 4.5, this.surface.skid);
      }
    }
    this.prevWheels = wheels;

    const dustAmount = (drifting ? 1 : 0) +
      (car.speed / car.spec.maxSpeed) * (this.surface === SURFACES.road ? 0.7 : 0.35);
    // Auf Asphalt staubt es nicht (dust = null), dort bleiben nur Reifenspuren
    if (this.surface.dust && Math.random() < dustAmount) {
      for (const w of wheels) this.dust.spawn(w.x, w.h, w.y, car.vx, car.vy, this.surface.dust);
    }
    this.dust.update(dt);
  }

  updateHud() {
    this.ui.lap.textContent = `${Math.min(this.lap, TOTAL_LAPS)}/${TOTAL_LAPS}`;
    this.ui.time.textContent = Utils.formatTime(this.raceTime);
    this.ui.lapTime.textContent = Utils.formatTime(this.raceTime - this.lapStart);
    const candidates = [this.carRecords.bestLap];
    if (this.lapTimes.length) candidates.push(Math.min(...this.lapTimes));
    const best = candidates.filter((v) => v != null);
    this.ui.best.textContent = Utils.formatTime(best.length ? Math.min(...best) : null);
    this.ui.speed.textContent = this.car.kmh;
    this.ui.gear.textContent = this.car.gearLabel;
    const rpmRatio = this.car.rpm / this.car.spec.maxRpm;
    this.ui.rpm.style.width = `${Math.round(rpmRatio * 100)}%`;
    this.ui.rpm.classList.toggle('shift', this.car.rpm > this.car.spec.shiftUpRpm - 400);
    this.ui.surface.textContent = this.surface.name;
  }

  // ---------------------------------------------------------------- Render

  updateCamera(dt) {
    const { car, camera } = this;
    const fx = Math.cos(this.camHeading);
    const fz = Math.sin(this.camHeading);
    if (this.state !== 'garage' && camera.view && camera.view.enabled) camera.clearViewOffset();

    if (this.state === 'menu' || this.state === 'settings') {
      // Langsame Kamerafahrt um das Auto im Hauptmenü
      const a = this.menuOrbit;
      const k = car.spec.cameraScale;
      const cx = car.x + Math.cos(a) * 130 * k;
      const cz = car.y + Math.sin(a) * 130 * k;
      camera.position.set(cx, Math.max(car.z + 45 * k, this.terrain.heightAt(cx, cz) + 15), cz);
      camera.up.set(0, 1, 0);
      camera.lookAt(car.x, car.z + 12 * k, car.y);
      this.setFov(CAMERA_MODES[0].fov);
      this.snapCamera = true;
      return;
    }
    if (this.state === 'garage') {
      // Garage: Kamera kreist um das Auto, mit der Maus drehbar
      this.garageOrbit.place(camera.position, this.tmpLook, car.x, car.z, car.y, car.spec.cameraScale);
      const minY = this.terrain.heightAt(camera.position.x, camera.position.z) + GARAGE_VIEW.minClearance;
      if (camera.position.y < minY) camera.position.y = minY;
      camera.up.set(0, 1, 0);
      camera.lookAt(this.tmpLook);
      this.setFov(GARAGE_VIEW.fov);
      const w = window.innerWidth;
      const h = window.innerHeight;
      camera.setViewOffset(w, h, 0, h * GARAGE_VIEW.shiftUp, w, h);
      this.snapCamera = true;
      return;
    }

    const mode = CAMERA_MODES[this.cameraMode];
    // Rückblick (V gedrückt halten): beim Umschalten ohne Nachziehen springen
    const lookBack = this.state !== 'paused' && this.input.lookBack;
    if (lookBack !== this.lookingBack) {
      this.lookingBack = lookBack;
      this.snapCamera = true;
    }
    // Sichtfeld wird mit der Geschwindigkeit etwas weiter
    const fov = mode.fov + mode.fovBoost * Utils.clamp(car.speed / car.spec.maxSpeed, 0, 1);
    camera.fov = this.snapCamera ? fov : camera.fov + (fov - camera.fov) * (1 - Math.exp(-3 * dt));
    camera.updateProjectionMatrix();

    if (mode.cockpit) {
      // First Person: Kamera sitzt fest am Kopf des Fahrers und wankt mit der Karosserie
      this.carModel.cockpitView(this.camPos, this.camLook, camera.up);
      // Leichtes Rütteln je nach Tempo und Untergrund
      this.shakeTime += dt;
      const rough = this.surface === SURFACES.air ? 0
        : this.surface === SURFACES.asphalt ? 0.03 : this.surface === SURFACES.road ? 0.1
        : this.surface === SURFACES.verge ? 0.25 : 0.4;
      const amp = rough * Utils.clamp(car.speed / car.spec.maxSpeed, 0, 1);
      const t = this.shakeTime;
      this.camPos.y += (amp + this.landingShake) * (Math.sin(t * 37) + 0.5 * Math.sin(t * 61));
      this.camPos.x += amp * 0.4 * Math.sin(t * 43);
      // Rückblick: Blickpunkt am Kopf des Fahrers spiegeln (Blick nach hinten)
      if (lookBack) this.camLook.multiplyScalar(-1).addScaledVector(this.camPos, 2);
      this.camHeading = car.heading;
      this.snapCamera = false;
      camera.position.copy(this.camPos);
      camera.lookAt(this.camLook);
      return;
    }
    camera.up.set(0, 1, 0);

    // Kamera-Ausrichtung folgt dem Auto (beim Driften leicht Richtung Bewegung)
    let target = car.heading;
    if (car.speed > 60 && car.vF > 0) {
      const velAngle = Math.atan2(car.vy, car.vx);
      target += Math.atan2(Math.sin(velAngle - target), Math.cos(velAngle - target)) * 0.35;
    }
    const diff = Math.atan2(Math.sin(target - this.camHeading), Math.cos(target - this.camHeading));
    this.camHeading += diff * (mode.hood ? 1 : 1 - Math.exp(-4 * dt));
    if (this.snapCamera) this.camHeading = target;

    if (mode.hood) {
      // Motorhaube: fest an der Karosserie, neigt sich mit Gelände und Fahrbewegung
      this.carModel.hoodView(lookBack, this.camPos, this.camLook, camera.up);
    } else {
      // Rückblick: Kamera vor das Auto setzen und nach hinten schauen
      // Abstand und Höhe passen sich der Größe des Autos an (spec.cameraScale)
      const dir = lookBack ? -1 : 1;
      const k = car.spec.cameraScale;
      this.tmpPos.set(car.x - dir * fx * mode.dist * k, car.z + mode.height * k, car.y - dir * fz * mode.dist * k);
      this.tmpLook.set(car.x + dir * fx * mode.lookAhead * k, car.z + mode.lookHeight * k,
        car.y + dir * fz * mode.lookAhead * k);
      if (this.snapCamera) {
        this.camPos.copy(this.tmpPos);
        this.camLook.copy(this.tmpLook);
      } else {
        this.camPos.lerp(this.tmpPos, 1 - Math.exp(-10 * dt));
        this.camLook.lerp(this.tmpLook, 1 - Math.exp(-12 * dt));
      }
      // Nie unter das Gelände tauchen (z. B. hinter einer Kuppe)
      const minY = this.terrain.heightAt(this.camPos.x, this.camPos.z) + 10;
      if (this.camPos.y < minY) this.camPos.y = minY;
    }
    this.snapCamera = false;

    camera.position.copy(this.camPos);
    if (this.landingShake > 0.01) camera.position.y += this.landingShake * Math.sin(this.shakeTime * 47);
    this.shakeTime += dt;
    camera.lookAt(this.camLook);
  }

  setFov(fov) {
    if (this.camera.fov === fov) return;
    this.camera.fov = fov;
    this.camera.updateProjectionMatrix();
  }

  render(dt) {
    const cockpit = !this.inMenu && CAMERA_MODES[this.cameraMode].cockpit === true;
    this.carModel.setCockpitView(cockpit);
    this.carModel.update(this.car, this.state === 'paused' ? 0 : dt);
    this.world.scenery.update(this.state === 'paused' ? 0 : dt, this.car);
    const ghostVisible = this.state === 'countdown' || this.state === 'racing' || this.state === 'paused';
    this.ghost.update(this.raceTime - this.lapStart, ghostVisible, this.car, this.state === 'paused' ? 0 : dt);
    this.updateCamera(this.state === 'paused' ? 0 : dt);
    this.world.followSun(this.car.x, this.car.y, this.car.z);
    this.dust.setScale(this.renderer.domElement.height, this.camera.fov);
    this.renderer.render(this.scene, this.camera);
    if (!this.inMenu) this.drawMinimap();
  }

  drawMinimap() {
    const ctx = this.minimapCtx;
    const mm = this.track.minimap;
    const c = this.minimapCanvas;
    ctx.clearRect(0, 0, c.width, c.height);
    ctx.fillStyle = 'rgba(0,0,0,0.55)';
    ctx.fillRect(0, 0, c.width, c.height);
    ctx.drawImage(mm.canvas, 8, 8);

    if (this.nextCheckpoint < this.track.checkpoints.length) {
      const cp = this.track.points[this.track.checkpoints[this.nextCheckpoint]];
      ctx.strokeStyle = '#f5c542';
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.arc(8 + cp.x * mm.scale, 8 + cp.y * mm.scale, 6, 0, Math.PI * 2);
      ctx.stroke();
    }

    this.ghost.drawMinimap(ctx, mm, 8, 8);

    // Auto als Pfeil in Fahrtrichtung
    ctx.save();
    ctx.translate(8 + this.car.x * mm.scale, 8 + this.car.y * mm.scale);
    ctx.rotate(this.car.heading);
    ctx.fillStyle = '#ff3b30';
    ctx.beginPath();
    ctx.moveTo(7, 0);
    ctx.lineTo(-5, -5);
    ctx.lineTo(-2, 0);
    ctx.lineTo(-5, 5);
    ctx.closePath();
    ctx.fill();
    ctx.restore();
  }
}

/** Rekorde je Auto: { groupB: { bestLap, bestRace }, compact: { … } }. */
function loadRecords() {
  try {
    const records = JSON.parse(localStorage.getItem(STORAGE_KEY)) || {};
    // Ältere Spielstände hatten nur ein Auto: Rekorde dem Gruppe-B-Auto zuordnen
    if (records.bestLap != null || records.bestRace != null) {
      const { bestLap, bestRace, ...rest } = records;
      return { ...rest, groupB: { bestLap, bestRace } };
    }
    return records;
  } catch {
    return {};
  }
}

/**
 * Sinkgeschwindigkeit (Welt-Einheiten/s), die das Fahrwerk bei der Landung
 * ohne Tempoverlust schluckt: Bremsen der Karosserie mit LANDING_DECEL über den
 * Federweg. Autos ohne Angabe zum Federweg schlucken nichts (wie bisher).
 */
const LANDING_DECEL = 4 * GRAVITY;   // m/s², zulässige Verzögerung beim Einfedern
function landingAbsorb(spec) {
  return spec.suspensionTravel ? Math.sqrt(2 * LANDING_DECEL * spec.suspensionTravel) * WORLD_SCALE : 0;
}

function saveRecords(records) {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(records));
  } catch {
    // z. B. im privaten Modus nicht verfügbar – dann eben ohne Rekorde
  }
}

window.addEventListener('load', () => {
  const fail = (msg) => {
    document.getElementById('overlay-title').textContent = 'Fehler';
    document.getElementById('overlay-sub').textContent = msg;
    document.getElementById('overlay-body').innerHTML = '';
    document.getElementById('overlay-help').classList.add('hidden');
    document.querySelector('#overlay .start-hint').textContent = '';
  };
  if (typeof THREE === 'undefined') {
    fail('Die 3D-Bibliothek (lib/three.min.js) konnte nicht geladen werden.');
    return;
  }
  try {
    new Game();
  } catch (e) {
    console.error(e);
    fail('WebGL wird von diesem Browser bzw. dieser Grafikkarte nicht unterstützt.');
  }
});
