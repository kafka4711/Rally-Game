'use strict';

const FOREST = {
  variants: 6,
  seed: 38291,
  atlasSize: 512,
  cellSize: 900,
};

/** Geometrie in Baumhöhen: Rohre für Holz und gefaltete Zweigflächen für die Krone. */
class TreeMesh {
  constructor() {
    this.positions = [];
    this.uv = [];
    this.indices = [];
  }

  vertex(x, y, z, u, v) {
    this.positions.push(x, y, z);
    this.uv.push(u, v);
  }

  quad(a, b, c, d) {
    this.indices.push(a, b, c, b, d, c);
  }

  tube(points, radii, sides, barkOffset) {
    const start = this.positions.length / 3;
    const axis = points[points.length - 1].clone().sub(points[0]).normalize();
    const ref = Math.abs(axis.y) > 0.9 ? new THREE.Vector3(1, 0, 0) : new THREE.Vector3(0, 1, 0);
    const across = ref.cross(axis).normalize();
    const other = across.clone().cross(axis);
    let distance = 0;
    points.forEach((p, row) => {
      if (row) distance += p.distanceTo(points[row - 1]);
      for (let j = 0; j <= sides; j++) {
        const a = 2 * Math.PI * j / sides;
        const v = p.clone().addScaledVector(across, Math.cos(a) * radii[row])
          .addScaledVector(other, Math.sin(a) * radii[row]);
        this.vertex(v.x, v.y, v.z, j / sides, barkOffset + distance * 3);
        if (row && j) {
          const i = start + (row - 1) * (sides + 1) + j - 1;
          this.quad(i, i + sides + 1, i + 1, i + sides + 2);
        }
      }
    });
  }

  /** Eine gekrümmte, entlang der Mittelrippe gefaltete Zweigfläche. */
  spray(origin, angle, length, halfWidth, rise, droop, bank, panel) {
    const first = this.positions.length / 3;
    const cs = Math.cos(angle);
    const sn = Math.sin(angle);
    const widths = [0.34, 1, 0.65];
    const rows = [0, 0.48, 1];
    for (let k = 0; k < rows.length; k++) {
      const t = rows[k];
      const radius = length * t;
      const mid = origin.y + rise * t - droop * Math.sin(t * Math.PI);
      for (let j = -1; j <= 1; j++) {
        const w = j * halfWidth * widths[k];
        this.vertex(origin.x + cs * radius - sn * w, mid + w * bank - Math.abs(w) * 0.37,
          origin.z + sn * radius + cs * w, (panel + (j + 1) * 0.5) / 2, t);
      }
    }
    for (const i of [first, first + 1, first + 3, first + 4]) this.quad(i, i + 1, i + 3, i + 4);
  }

  finish() {
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(this.positions, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(this.uv, 2));
    g.setIndex(this.indices);
    g.computeVertexNormals();
    return g;
  }
}

class Forest {
  static texture(draw) {
    const c = document.createElement('canvas');
    c.width = c.height = FOREST.atlasSize;
    draw(c.getContext('2d'), c.width);
    const texture = new THREE.CanvasTexture(c);
    texture.anisotropy = 4;
    return texture;
  }

  /** Ein Nadelzweig bzw. ein kleiner Birkenast pro Atlasfeld, bis zu den einzelnen Blättern. */
  static foliage(birch) {
    const rand = Utils.seededRandom(birch ? 2079 : 731);
    return Forest.texture((ctx, size) => {
      const line = (x, y, ex, ey, color, width) => {
        ctx.strokeStyle = color;
        ctx.lineWidth = width;
        ctx.beginPath();
        ctx.moveTo(x, y);
        ctx.lineTo(ex, ey);
        ctx.stroke();
      };
      for (let panel = 0; panel < 2; panel++) {
        ctx.save();
        ctx.translate(panel * size / 2, 0);
        const mid = size / 4;
        const tip = mid + (rand() - 0.5) * 36;
        line(mid, size - 5, tip, 12, birch ? '#584938' : '#564636', birch ? 3 : 5);
        const pairs = birch ? 11 : 26;
        for (let j = 0; j < pairs; j++) {
          const t = j / pairs;
          for (const side of [-1, 1]) {
            const x = mid + (tip - mid) * t;
            const y = size - 9 - (size - 44) * t - rand() * 12;
            const reach = side * (0.18 + 0.75 * Math.pow(1 - t, 0.55)) * (0.75 + rand() * 0.25) * mid;
            const lift = (birch ? 35 : 44) + rand() * 30;
            line(x, y, x + reach, y - lift, birch ? '#5d533a' : '#42583d', birch ? 2 : 3.5);
            const count = birch ? 11 : 28;
            for (let n = 1; n <= count; n++) {
              const u = n / count;
              const px = x + reach * u;
              const py = y - lift * u + Math.sin(u * Math.PI) * 4;
              const light = rand() * 16 + 7 * u + 6 * t;
              if (birch) {
                const flip = n % 2 ? 1 : -1;
                const lx = px + side * (3 + rand() * 9);
                const ly = py + flip * (8 + rand() * 12);
                line(px, py, lx, ly, '#595d3d', 1.4);
                ctx.save();
                ctx.translate(lx, ly);
                ctx.rotate(Math.atan2(ly - py, lx - px) + (rand() - 0.5) * 0.9);
                const len = 12 + rand() * 14;
                const w = len * (0.28 + rand() * 0.16);
                ctx.fillStyle = 'hsl(' + (65 + rand() * 18) + ',35%,' + (24 + light) + '%)';
                ctx.beginPath();
                ctx.moveTo(-2, 0);
                ctx.quadraticCurveTo(len * 0.25, -w * 1.45, len, 0);
                ctx.quadraticCurveTo(len * 0.34, w * 1.35, -2, 0);
                ctx.fill();
                line(0, 0, len * 0.8, 0, 'rgba(204,200,125,0.28)', 1);
                ctx.restore();
              } else {
                const spread = 4 + 8 * Math.sin(u * Math.PI) + rand() * 5;
                const color = 'hsl(' + (102 + rand() * 22) + ',27%,' + (17 + light) + '%)';
                line(px, py, px + side * spread, py - 4 - rand() * 11, color, 2.4 + rand() * 1.8);
                line(px, py, px - side * 2, py - 8 - rand() * 10, color, 2.2);
              }
            }
          }
        }
        ctx.restore();
      }
    });
  }

  static bark(birch) {
    const rand = Utils.seededRandom(birch ? 451 : 81);
    const texture = Forest.texture((ctx, size) => {
      ctx.fillStyle = birch ? '#bcb9a6' : '#5a5043';
      ctx.fillRect(0, 0, size, size);
      for (let i = 0; i < 11000; i++) {
        const x = rand() * size;
        const y = rand() * size;
        const w = birch ? 1 + 20 * rand() ** 3 : 1 + rand() * 5;
        const h = birch ? 1 + rand() * 3 : 2 + rand() * 28;
        ctx.fillStyle = rand() < 0.55 ? 'rgba(34,30,27,0.44)' : 'rgba(228,211,172,0.25)';
        ctx.fillRect(x, y, w, h);
        if (x + w > size) ctx.fillRect(x - size, y, w, h);
        if (y + h > size) ctx.fillRect(x, y - size, w, h);
      }
    });
    texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
    return texture;
  }

  static buildTree(birch, rand) {
    const wood = new TreeMesh();
    const crown = new TreeMesh();
    const lean = new THREE.Vector3((rand() - 0.5) * 0.08, 1, (rand() - 0.5) * 0.08);
    const stem = t => new THREE.Vector3(lean.x * t * t, t, lean.z * t * t);
    wood.tube([-0.025, 0.03, 0.32, 0.68, 1].map(stem), [0.029, 0.021, 0.015, 0.009, 0.0018], 9, rand());
    if (birch) {
      // Wechselständige Gerüstäste mit aufsteigenden Gabeln und überhängenden Blattzweigen.
      for (let j = 0; j < 17; j++) {
        const t = 0.23 + j * 0.043;
        const a = j * 2.4 + rand() * 0.75;
        const span = (0.13 + 0.14 * Math.sin((t - 0.15) * Math.PI)) * (0.8 + rand() * 0.4) * Math.min(1, (1 - t) * 5);
        const base = stem(t);
        const elbow = base.clone().add(new THREE.Vector3(Math.cos(a) * span * 0.55, 0.078, Math.sin(a) * span * 0.55));
        for (const sign of [-1, 1]) {
          const angle = a + sign * (0.25 + 0.48 * rand());
          const end = elbow.clone().add(new THREE.Vector3(Math.cos(angle) * span * 0.68, 0.07 + 0.06 * rand(), Math.sin(angle) * span * 0.68));
          if (sign < 0) wood.tube([base, elbow, end], [0.009, 0.005, 0.0015], 5, rand());
          else wood.tube([elbow, end], [0.0045, 0.001], 4, rand());
          for (let k = 0; k < 6; k++) {
            const p = elbow.clone().lerp(end, 0.06 + 0.94 * k / 5);
            crown.spray(p, angle + (k % 2 ? 1 : -1) * rand() * 1.3, 0.09 + 0.045 * rand(),
              0.058 + 0.037 * rand(), 0.03 - rand() * 0.135, -0.02, (rand() - 0.5) * 1.4, k % 2);
          }
        }
      }
    } else {
      // Unregelmäßige Astquirle. Lange untere Äste hängen durch, junge Spitzen wachsen aufwärts.
      const tiers = 12;
      for (let j = 0; j < tiers; j++) {
        const t = 0.14 + 0.81 * j / (tiers - 1);
        const count = 5 + Math.floor(rand() * 4);
        const phase = rand() * Math.PI * 2;
        for (let k = 0; k < count; k++) {
          const a = phase + 2 * Math.PI * (k + (rand() - 0.5) * 0.4) / count;
          const root = stem(t + rand() * 0.025);
          const length = (0.028 + 0.26 * (1 - t) ** 0.82) * (0.78 + 0.35 * rand());
          const rise = length * (0.44 * t - 0.30 - rand() * 0.22);
          const sag = 0.10 * length;
          const end = root.clone().add(new THREE.Vector3(length * Math.cos(a), rise, length * Math.sin(a)));
          if (j < 5) wood.tube([root, end], [0.0045, 0.0007], 4, rand());
          crown.spray(root, a, length, length * 0.4, rise, sag, (rand() - 0.5) * 0.5, k % 2);
          for (const side of [-1, 1]) {
            const p = root.clone().lerp(end, 0.41);
            p.y -= sag;
            crown.spray(p, a + side * 0.66, length * 0.59, length * 0.25,
              rise * 0.42 - length * 0.18, sag, side * 0.48, j % 2);
          }
        }
      }
    }
    return [wood.finish(), crown.finish()];
  }

  static add(scene, track, terrain) {
    const rand = Utils.seededRandom(FOREST.seed);
    const species = [false, true].map(birch => [
      new THREE.MeshLambertMaterial({ map: Forest.bark(birch) }),
      new THREE.MeshLambertMaterial({ map: Forest.foliage(birch), side: THREE.DoubleSide, alphaTest: 0.32 }),
    ]);
    const shapes = Array.from({ length: FOREST.variants }, (_, i) => Forest.buildTree(i >= 4, rand));
    const cells = new Map();
    for (const t of track.trees) {
      const variant = Math.floor(rand() * shapes.length);
      const key = [variant, Math.floor(t.x / FOREST.cellSize), Math.floor(t.y / FOREST.cellSize)].join('/');
      if (!cells.has(key)) cells.set(key, { variant, trees: [] });
      cells.get(key).trees.push(t);
    }
    for (const { variant, trees } of cells.values()) {
      shapes[variant].forEach((geometry, part) => {
        const mesh = new THREE.InstancedMesh(geometry, species[variant >= 4 ? 1 : 0][part], trees.length);
        const d = new THREE.Object3D();
        const color = new THREE.Color();
        trees.forEach((tree, i) => {
          const h = tree.r * (4.6 + tree.shade);
          d.position.set(tree.x, terrain.heightAt(tree.x, tree.y), tree.y);
          d.rotation.y = tree.rot;
          d.scale.set(h * (0.93 + 0.22 * tree.shade), h, h);
          d.updateMatrix();
          mesh.setMatrixAt(i, d.matrix);
          const tone = 0.77 + tree.shade * 0.22;
          mesh.setColorAt(i, color.setRGB(tone, tone, tone * (0.92 + tree.shade * 0.08)));
        });
        mesh.castShadow = true;
        mesh.receiveShadow = true;
        mesh.frustumCulled = false;
        scene.add(mesh);
      });
    }
  }
}
