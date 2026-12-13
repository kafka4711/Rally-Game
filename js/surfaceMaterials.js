'use strict';

const SURFACE_TILES = {
  gravel: { size: 1024, seed: 7251, color: [131, 117, 97], stones: 42000, relief: 0.55 },
  asphalt: { size: 1024, seed: 4107, color: [66, 66, 65], stones: 52000, relief: 0.18 },
  verge: { size: 512, seed: 3181, color: [111, 101, 76], stones: 7800, relief: 0.42 },
  grass: { size: 512, seed: 9253, color: [78, 86, 54], stones: 180, relief: 0 },
};

/** Periodisches, weich interpoliertes Werterauschen für kachelbare Materialschichten. */
function tileNoise(rand, cellsX, cellsY) {
  const values = Float32Array.from({ length: cellsX * cellsY }, () => rand() - 0.5);
  return (u, v) => {
    const x = u * cellsX;
    const y = v * cellsY;
    const ix = Math.floor(x);
    const iy = Math.floor(y);
    let tx = x - ix;
    let ty = y - iy;
    tx *= tx * (3 - 2 * tx);
    ty *= ty * (3 - 2 * ty);
    const x1 = (ix + 1) % cellsX;
    const y1 = ((iy + 1) % cellsY) * cellsX;
    const y0 = iy * cellsX;
    return Utils.lerp(Utils.lerp(values[y0 + ix], values[y0 + x1], tx),
      Utils.lerp(values[y1 + ix], values[y1 + x1], tx), ty);
  };
}

/** Farbe, Rauheit und Höhe liegen im selben Raster. Alle Werkzeuge schreiben über Kachelränder. */
class SurfaceTile {
  constructor(kind) {
    this.kind = kind;
    this.spec = SURFACE_TILES[kind];
    this.n = this.spec.size;
    this.rand = Utils.seededRandom(this.spec.seed);
    const count = this.n * this.n;
    this.color = new Uint8ClampedArray(4 * count);
    this.height = new Float32Array(count);
    this.rough = new Uint8ClampedArray(count);
    this.wear = new Float32Array(count);
    this.soil();
    this.aggregate();
    if (kind === 'grass' || kind === 'verge') this.grassBlades();
    if (kind === 'asphalt') this.paint();
  }

  soil() {
    const { n, kind, rand } = this;
    const broad = tileNoise(rand, 5, 6);
    const middle = tileNoise(rand, 24, 28);
    const fine = tileNoise(rand, 79, 91);
    const grooves = tileNoise(rand, 130, 9);
    const [red, green, blue] = this.spec.color;
    const paved = kind === 'asphalt';
    const road = kind === 'gravel' || paved;
    for (let y = 0; y < n; y++) {
      const v = y / n;
      const bend = 0.011 * Math.sin(2 * Math.PI * v) + 0.004 * Math.sin(6 * Math.PI * v);
      for (let x = 0; x < n; x++) {
        const u = x / n;
        const i = y * n + x;
        const base = broad(u, v);
        const mid = middle(u, v);
        const detail = fine(u, v);
        const grit = rand() - 0.5;
        // Je zwei ausgefahrene Radspuren pro Fahrtrichtung. Dazwischen liegt loser Splitt.
        const lane = Math.abs(Math.abs(u - 0.5 - bend) - 0.225);
        const gap = Math.abs(lane - 0.062) / (paved ? 0.036 : 0.049);
        const wear = road ? Math.exp(-gap * gap) : 0;
        this.wear[i] = wear;
        const streak = road ? grooves(u, v) * (4 + 8 * wear) : 0;
        const grain = grit * (paved ? 25 : 17);
        const tone = base * (paved ? 9 : 23) + mid * 12 + detail * 9 + grain - wear * (paved ? 9 : 14) + streak;
        const moss = kind === 'verge' ? Math.max(0, 1 - Math.min(u, 1 - u) * 10 + mid * 0.65) : 0;
        const tint = base * 7 + mid * 5;
        this.color[4*i] = red + tone + tint - moss * 26;
        this.color[4*i+1] = green + tone - moss * 9;
        this.color[4*i+2] = blue + tone - tint - moss * 13;
        this.color[4*i+3] = 255;
        this.height[i] = base * 0.9 + mid * 0.55 + detail * 0.4 + grit * (paved ? 0.47 : 0.58) - wear * 0.9;
        this.rough[i] = (paved ? 213 : 237) + detail * 16 + grit * 12 - (paved ? 46 : 20) * wear;
      }
    }
  }

  aggregate() {
    const { n, rand } = this;
    const paved = this.kind === 'asphalt';
    const mask = n - 1;
    for (let k = 0; k < this.spec.stones; k++) {
      const x = rand() * n;
      const y = rand() * n;
      const i = Math.floor(y) * n + Math.floor(x);
      const wear = this.wear[i];
      if (rand() < wear * 0.55) continue;
      const size = (paved ? 0.6 + 1.6 * rand() ** 2 : 1 + 4.7 * rand() ** 2.8) * (1 - 0.35 * wear);
      const width = size * (0.50 + rand() * 0.43);
      const angle = rand() * 2 * Math.PI;
      const cs = Math.cos(angle);
      const sn = Math.sin(angle);
      const relief = (paved ? 0.22 : 0.6) * size;
      const tint = (rand() - 0.5) * (paved ? 43 : 65);
      const warm = (rand() - 0.5) * 22;
      const red = this.color[4*i] + tint + warm;
      const green = this.color[4*i+1] + tint;
      const blue = this.color[4*i+2] + tint - warm * 0.68;
      const facet = rand() - 0.5;
      const stoneHeight = this.height[i];
      const roughness = (paved ? 183 : 209) + rand() * 30;
      for (let py = Math.floor(y-size); py <= Math.ceil(y+size); py++) {
        for (let px = Math.floor(x-size); px <= Math.ceil(x+size); px++) {
          const a = ((px-x) * cs + (py-y) * sn) / size;
          const b = (-(px-x) * sn + (py-y) * cs) / width;
          // Gebrochene Kanten und gegeneinander geneigte Facetten des Steins.
          const edge = Math.max(Math.abs(a) * 0.94 + Math.abs(b) * 0.28,
            Math.abs(b + a * 0.17) + Math.abs(a) * 0.35);
          if (edge >= 1) continue;
          const p = (py & mask) * n + (px & mask);
          const blend = Math.min(1, (1 - edge) * size * 2);
          const face = (a * facet - b * 0.25) * 13 + (rand() - 0.5) * 8;
          this.color[4*p] = Utils.lerp(this.color[4*p], red + face, blend);
          this.color[4*p+1] = Utils.lerp(this.color[4*p+1], green + face, blend);
          this.color[4*p+2] = Utils.lerp(this.color[4*p+2], blue + face, blend);
          this.rough[p] = Utils.lerp(this.rough[p], roughness, blend);
          this.height[p] = Math.max(this.height[p], stoneHeight + relief * Math.min(0.78 + a * facet * 0.45, 1.6 * (1-edge)));
        }
      }
    }
  }

  grassBlades() {
    const { n, rand } = this;
    const mask = n - 1;
    for (let j = 0; j < 22000; j++) {
      const x = rand() * n;
      const y = rand() * n;
      const edge = Math.min(x, n-x) / n;
      if (this.kind === 'verge' && edge > 0.015 + rand() ** 2 * 0.12) continue;
      const angle = rand() * 2 * Math.PI;
      const dry = rand() < 0.20;
      const lum = rand() * 37;
      for (let blade = 0; blade < 4; blade++) {
        const a = angle + (rand()-0.5) * 1.7;
        const length = 2 + rand() * 7;
        for (let d = 0; d < length; d++) {
          const i = ((Math.round(y + d*Math.sin(a)) & mask) * n) + (Math.round(x + d*Math.cos(a)) & mask);
          const light = lum + d / length * 11;
          this.color[4*i] = (dry ? 98 : 53) + light;
          this.color[4*i+1] = (dry ? 91 : 65) + light;
          this.color[4*i+2] = (dry ? 61 : 34) + light;
          this.height[i] += 0.16;
        }
      }
    }
  }

  paint() {
    const { n, rand } = this;
    // Splitt scheint an abgeriebenen Stellen durch die alten Rand- und Mittelstriche.
    for (let y = 0; y < n; y++) {
      for (let x = 0; x < n; x++) {
        const i = y*n+x;
        const u = x/n;
        const edge = Math.min(Math.abs(u-0.042),Math.abs(u-0.958)) - 0.008;
        const dash = y/n < 0.5 ? Math.abs(u-0.5) - 0.006 : 1;
        const distance = Math.min(edge, dash) * n + this.height[i] * 1.7;
        if (distance > 1 || rand() < 0.045) continue;
        const opacity = Utils.clamp(1 - distance, 0, 1) * (0.72 + 0.23 * rand());
        for (let c = 0; c < 3; c++) this.color[4*i+c] = Utils.lerp(this.color[4*i+c], 203 - c*4, opacity);
        this.height[i] += 0.08;
        this.rough[i] = 200 + rand()*26;
      }
    }
  }

  material(anisotropy) {
    const { n, height } = this;
    const mask = n - 1;
    const normal = new Uint8ClampedArray(n*n*4);
    const packed = new Uint8ClampedArray(n*n*4);
    for (let y = 0; y < n; y++) {
      for (let x = 0; x < n; x++) {
        const i = y*n+x;
        // Zentrale Differenzen über die Kachelnaht. Das Bild läuft nach unten, die V-Achse nach oben.
        const nx = (height[y*n+((x-1)&mask)] - height[y*n+((x+1)&mask)]) * 0.5;
        const ny = (height[((y+1)&mask)*n+x] - height[((y-1)&mask)*n+x]) * 0.5;
        const inv = 127.5 / Math.sqrt(1 + nx*nx + ny*ny);
        normal[4*i] = 127.5 + nx*inv;
        normal[4*i+1] = 127.5 + ny*inv;
        normal[4*i+2] = 127.5 + inv;
        normal[4*i+3] = 255;
        packed[4*i] = 94 + height[i]*42;
        packed[4*i+1] = this.rough[i];
        packed[4*i+2] = 0;
        packed[4*i+3] = 255;
      }
    }
    const texture = pixels => makeTexture(n, ctx => {
      const image = ctx.createImageData(n, n);
      image.data.set(pixels);
      ctx.putImageData(image, 0, 0);
    }, anisotropy);
    const mat = new THREE.MeshStandardMaterial({
      map: texture(this.color), normalMap: texture(normal), roughnessMap: texture(packed),
      roughness: 1, metalness: 0, side: THREE.DoubleSide, vertexColors: true,
    });
    mat.name = this.kind;
    mat.userData.heightScale = this.spec.relief;
    return mat;
  }

  /** Langsame Farbwechsel in Weltkoordinaten brechen die Wiederholung der kleinen Kacheln. */
  static tint(geometry) {
    const pos = geometry.attributes.position;
    const colors = new Float32Array(pos.count * 3);
    for (let i = 0; i < pos.count; i++) {
      const x = pos.getX(i);
      const z = pos.getZ(i);
      const tone = 0.91 + 0.052*Math.sin(x*0.008 + z*0.012) + 0.03*Math.sin(x*0.019 - z*0.006);
      colors.set([tone, tone, tone], 3*i);
    }
    geometry.setAttribute('color', new THREE.BufferAttribute(colors, 3));
  }
}
