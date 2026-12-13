// Einmaliges Backen der Originalszene. Das fertige Godot-Spiel läuft unabhängig von Node.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { createCanvas } = require('@napi-rs/canvas');
const root = path.resolve(__dirname, '../..');
const output = process.argv[2];
if (!output) throw new Error('Zielordner für Zwischendaten fehlt.');
fs.mkdirSync(output, { recursive: true });
const context = vm.createContext({ console, atob, document: { createElement: () => createCanvas(1, 1) } });
for (const name of ['lib/three.min', ...['utils','cars','track','terrain','posts','scenery','surfaceMaterials','forest','world',
  'carGeometry','modelBody','carModel','modelGroupBData','modelCompactData','bodyGroupB','bodyCompact'
].map(n => 'js/' + n)]) {
  vm.runInContext(fs.readFileSync(path.join(root, name + '.js'), 'utf8'), context);
}
const { THREE, Track, Terrain, World, CarModel, CARS, TRACK_DEF, SURFACES, TERRAIN, SCENERY, POST } =
  vm.runInContext('({ THREE, Track, Terrain, World, CarModel, CARS, TRACK_DEF, SURFACES, TERRAIN, SCENERY, POST })', context);
// Die Lackierung liegt im Repository bereits als eingebettete Bilddatei vor.
THREE.TextureLoader.prototype.load = src => new THREE.Texture({ src });
const track = new Track(TRACK_DEF);
const terrain = new Terrain(track);
const scene = new THREE.Scene();
const world = new World(scene, track, { capabilities: { getMaxAnisotropy: () => 4 } }, terrain);
const scenery = world.scenery;
for (const key of ['legsMesh','torsoMesh','headMesh','armMesh']) scenery[key].name = key;
world.markerPosts.postMesh.name = 'Posts';
world.markerPosts.capMesh.name = 'Caps';
const encode = a => Buffer.from(a.buffer, a.byteOffset, a.byteLength).toString('base64');
const write = (file, data) => fs.writeFileSync(path.join(output, file + '.json'), JSON.stringify(data));
function exportScene(file, source) {
  const meshes = [], materials = [], textures = [];
  const geoIds = new Map(), matIds = new Map(), texIds = new Map();
  function texture(t) {
    if (!texIds.has(t)) {
      texIds.set(t, textures.length);
      const data = t.image.src || t.image.toDataURL('image/png');
      textures.push(data.split(',')[1]);
    }
    return texIds.get(t);
  }
  function material(m) {
    if (!matIds.has(m)) {
      matIds.set(m, materials.length);
      materials.push({ color: m.color.getHexString(), alpha: m.opacity, double: m.side === THREE.DoubleSide,
        cut: m.alphaTest, repeat: m.map?.wrapS === THREE.RepeatWrapping, rough: m.shininess ? Math.sqrt(2 / (m.shininess + 2)) : 1,
        normal: m.normalMap ? texture(m.normalMap) : -1,
        surface: m.roughnessMap ? texture(m.roughnessMap) : -1, heightScale: m.userData.heightScale || 0,
        tex: m.map ? texture(m.map) : -1 });
    }
    return matIds.get(m);
  }
  function mesh(o) {
    const g = o.geometry;
    const mats = [].concat(o.material).map(material);
    const key = g.uuid + ':' + mats.join(',') + ':' + Boolean(o.instanceColor);
    if (!geoIds.has(key)) {
      geoIds.set(key, meshes.length);
      const a = g.attributes;
      const index = g.index ? Uint32Array.from(g.index.array) : Uint32Array.from({ length: a.position.count }, (_, i) => i);
      const groups = mats.length === 1 ? [{ start: 0, count: index.length, materialIndex: 0 }] : g.groups;
      meshes.push({ pos: encode(a.position.array), normal: encode(a.normal.array),
        tint: a.color ? encode(a.color.array) : '', uv: a.uv ? encode(a.uv.array) : '', index: encode(index), colors: Boolean(o.instanceColor),
        groups: groups.map(s => [s.start, s.count, mats[s.materialIndex]]) });
    }
    return geoIds.get(key);
  }
  let serial = 0;
  function node(o) {
    o.updateMatrix();
    const n = { name: o.name || 'Teil' + (++serial), transform: o.matrix.toArray(), children: [] };
    if (o.isMesh) n.mesh = mesh(o);
    if (o.isInstancedMesh) {
      n.instances = encode(o.instanceMatrix.array.subarray(0, o.count * 16));
      if (o.instanceColor) n.colors = encode(o.instanceColor.array);
    }
    n.children = o.children.filter(c => !c.isLight).map(node);
    return n;
  }
  const tree = node(source);
  write(file, { tree, meshes, materials, textures });
}
scene.name = 'Strecke';
exportScene('track', scene);
const views = {};
for (const spec of Object.values(CARS)) {
  const model = new CarModel(spec);
  model.root.name = 'Fahrzeug';
  model.body.name = 'Body';
  if (model.steeringWheel) model.steeringWheel.name = 'Steering';
  model.wheels.forEach((wheel, i) => {
    wheel.name = 'Wheel' + i;
    wheel.parent.name = 'Pivot' + i;
  });
  views[spec.id] = {};
  for (const k of ['eye','look','hoodEye','hoodLook','hoodBackEye','hoodBackLook']) views[spec.id][k] = model[k].toArray();
  exportScene(spec.id, model.root);
}
write('course', { cars: CARS, views, surfaces: SURFACES, width: track.width, height: track.height,
  roadWidth: track.roadWidth, vergeWidth: track.vergeWidth, points: track.points.map(p => [p.x,p.y]),
  asphalt: track.asphaltAt, checkpoints: track.checkpoints, heights: encode(terrain.heights),
  grid: [terrain.x0,terrain.z0,terrain.nx,terrain.nz,TERRAIN.cell],
  colliders: track.trees.map(t => [t.x,t.y,t.r * 0.8]).concat(world.gatePosts.concat(scenery.colliders).map(c => [c.x,c.y,c.r])),
  people: scenery.people, scenery: SCENERY, posts: POST });
