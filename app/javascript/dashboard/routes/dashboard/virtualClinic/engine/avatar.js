// Avatars, Gather-style. A look is either a premade character of the pack
// (`{ sheet: '8_pessoas/pessoa_03.png' }`) or built from the layers of the
// LimeZu character generator (art folder `9_avatar/`): `{ body, eyes,
// outfit, hair, accessory }`, each the name of one layer
// ("Hairstyle_04_32x32_03"), drawn in this order on top of each other. Hair
// and accessory may be left out.
export const AVATAR_FOLDER = '9_avatar';
export const PARTS = [
  { key: 'body', prefix: 'Body_' },
  { key: 'eyes', prefix: 'Eyes_' },
  { key: 'outfit', prefix: 'Outfit_' },
  // Every hairstyle comes in the same colors, so a color dot recolors them
  // all; other parts have colors of their own per style.
  { key: 'hair', prefix: 'Hairstyle_', optional: true, sharedColors: true },
  { key: 'accessory', prefix: 'Accessory_', optional: true },
];
// Drawn on top of every look: the phone of the "on a call" frames.
const PHONE = 'Smartphone_32x32_1';
// Very long hairstyles nobody wears: left out of the editor and of random
// looks.
export const HIDDEN_STYLES = ['Hairstyle_18', 'Hairstyle_27', 'Hairstyle_29'];
// Accessories that cover the face, left out of the look people get before
// they make their own.
const FACE_COVERS = ['Mustache', 'Medical_Mask'];
const KEY_PREFIX = 'avatar:';

export const layerPath = name => `${AVATAR_FOLDER}/${name}.png`;

// The look as a sprite key, standing in for a spritesheet path: the
// renderer and the sprite loader use it like any other sheet.
export const avatarKey = avatar =>
  KEY_PREFIX + PARTS.map(({ key }) => avatar[key] || '').join(',');
export const isAvatarKey = key => key.startsWith(KEY_PREFIX);
// The sheet any look is drawn with.
export const lookSheet = look => look.sheet || avatarKey(look);

export const layersOf = key => [
  ...key.slice(KEY_PREFIX.length).split(',').filter(Boolean),
  PHONE,
];

// "Hairstyle_04_32x32_03" → { style: 'Hairstyle_04', color: '03' }; bodies
// and eyes only come in colors ("Body_32x32_07" → style 'Body').
export const splitLayer = name => {
  const [style, color] = name.split('_32x32_');
  return { style, color };
};

// What the editor offers, from the art list: per part, its styles and the
// colors of each style (layer names).
export function avatarCatalog(paths) {
  const names = paths
    .filter(path => path.startsWith(`${AVATAR_FOLDER}/`))
    .map(path => path.slice(AVATAR_FOLDER.length + 1, -'.png'.length));
  return Object.fromEntries(
    PARTS.map(({ key, prefix }) => {
      const styles = {};
      names
        .filter(name => name.startsWith(prefix) && name.includes('_32x32_'))
        .filter(name => !HIDDEN_STYLES.includes(splitLayer(name).style))
        .sort()
        .forEach(name => {
          const { style } = splitLayer(name);
          styles[style] = [...(styles[style] || []), name];
        });
      return [
        key,
        Object.entries(styles).map(([style, colors]) => ({ style, colors })),
      ];
    })
  );
}

// The color picked for a part ("03"): the one it is worn in or, when the
// part is left out, `tint` (the color picked last).
export const colorOf = (avatar, part, tint) =>
  avatar[part] ? splitLayer(avatar[part]).color : tint;

const sharesColors = part =>
  PARTS.some(({ key, sharedColors }) => key === part && sharedColors);

// The choices shown in the grid of a part: every color when the part has a
// single style (skin, eyes), otherwise one per style: in the color picked
// now when the styles share their colors (hair), else the style worn in its
// color and the others in their first one.
export function optionsOf(catalog, part, avatar, tint) {
  const styles = catalog[part] || [];
  if (styles.length === 1) return styles[0].colors;
  const color = colorOf(avatar, part, tint);
  return styles.map(({ colors }) => {
    if (!sharesColors(part) && !colors.includes(avatar[part])) return colors[0];
    return colors.find(name => splitLayer(name).color === color) || colors[0];
  });
}

// The colors of the style picked now (the dots under the grid); when the part
// is left out, those of the first style if the styles share their colors
// (hair), else none. None either for a part whose grid already lists the
// colors.
export function colorsOf(catalog, part, avatar) {
  const styles = catalog[part] || [];
  if (styles.length < 2) return [];
  if (!avatar[part]) return sharesColors(part) ? styles[0].colors : [];
  const { style } = splitLayer(avatar[part]);
  return styles.find(entry => entry.style === style)?.colors || [];
}

// What each premade character of the pack is made of, so the editor changes
// one part of the character you are wearing. The pack generates every
// premade sheet from exactly these layers (plus the phone), pixel for pixel.
export const PREMADE_LOOKS = {
  '7_personagens/clara_secretaria_spritesheet.png': {
    body: 'Body_32x32_01',
    eyes: 'Eyes_32x32_01',
    outfit: 'Outfit_18_32x32_01',
    hair: 'Hairstyle_07_32x32_08',
  },
  '7_personagens/helena_gerente_spritesheet.png': {
    body: 'Body_32x32_02',
    eyes: 'Eyes_32x32_04',
    outfit: 'Outfit_04_32x32_03',
    hair: 'Hairstyle_08_32x32_03',
  },
  '7_personagens/helena_opcao_A_spritesheet.png': {
    body: 'Body_32x32_02',
    eyes: 'Eyes_32x32_04',
    outfit: 'Outfit_04_32x32_03',
    hair: 'Hairstyle_07_32x32_03',
  },
  '7_personagens/helena_opcao_B_spritesheet.png': {
    body: 'Body_32x32_02',
    eyes: 'Eyes_32x32_04',
    outfit: 'Outfit_04_32x32_03',
    hair: 'Hairstyle_11_32x32_03',
  },
  '7_personagens/helena_opcao_C_spritesheet.png': {
    body: 'Body_32x32_02',
    eyes: 'Eyes_32x32_04',
    outfit: 'Outfit_04_32x32_03',
    hair: 'Hairstyle_09_32x32_03',
  },
  '7_personagens/luciano_marketing_spritesheet.png': {
    body: 'Body_32x32_04',
    eyes: 'Eyes_32x32_01',
    outfit: 'Outfit_04_32x32_01',
    hair: 'Hairstyle_05_32x32_02',
  },
  '8_pessoas/pessoa_01.png': {
    body: 'Body_32x32_08',
    eyes: 'Eyes_32x32_05',
    outfit: 'Outfit_05_32x32_04',
    hair: 'Hairstyle_17_32x32_08',
  },
  '8_pessoas/pessoa_02.png': {
    body: 'Body_32x32_03',
    eyes: 'Eyes_32x32_05',
    outfit: 'Outfit_06_32x32_02',
    hair: 'Hairstyle_04_32x32_04',
    accessory: 'Accessory_11_Beanie_32x32_03',
  },
  '8_pessoas/pessoa_03.png': {
    body: 'Body_32x32_01',
    eyes: 'Eyes_32x32_05',
    outfit: 'Outfit_19_32x32_04',
    hair: 'Hairstyle_21_32x32_06',
  },
  '8_pessoas/pessoa_04.png': {
    body: 'Body_32x32_03',
    eyes: 'Eyes_32x32_05',
    outfit: 'Outfit_05_32x32_05',
    hair: 'Hairstyle_03_32x32_01',
    accessory: 'Accessory_17_Medical_Mask_32x32_05',
  },
  '8_pessoas/pessoa_05.png': {
    body: 'Body_32x32_04',
    eyes: 'Eyes_32x32_05',
    outfit: 'Outfit_06_32x32_04',
    hair: 'Hairstyle_11_32x32_04',
  },
  '8_pessoas/pessoa_06.png': {
    body: 'Body_32x32_04',
    eyes: 'Eyes_32x32_05',
    outfit: 'Outfit_03_32x32_03',
    hair: 'Hairstyle_20_32x32_06',
  },
  '8_pessoas/pessoa_07.png': {
    body: 'Body_32x32_02',
    eyes: 'Eyes_32x32_04',
    outfit: 'Outfit_16_32x32_02',
    hair: 'Hairstyle_18_32x32_08',
    accessory: 'Accessory_12_Mustache_32x32_04',
  },
  '8_pessoas/pessoa_08.png': {
    body: 'Body_32x32_06',
    eyes: 'Eyes_32x32_02',
    outfit: 'Outfit_17_32x32_01',
    hair: 'Hairstyle_03_32x32_05',
  },
  '8_pessoas/pessoa_09.png': {
    body: 'Body_32x32_07',
    eyes: 'Eyes_32x32_01',
    outfit: 'Outfit_17_32x32_02',
    hair: 'Hairstyle_03_32x32_01',
  },
  '8_pessoas/pessoa_10.png': {
    body: 'Body_32x32_01',
    eyes: 'Eyes_32x32_02',
    outfit: 'Outfit_13_32x32_01',
    hair: 'Hairstyle_16_32x32_04',
  },
  '8_pessoas/pessoa_11.png': {
    body: 'Body_32x32_07',
    eyes: 'Eyes_32x32_04',
    outfit: 'Outfit_07_32x32_02',
    hair: 'Hairstyle_25_32x32_06',
    accessory: 'Accessory_11_Beanie_32x32_03',
  },
  '8_pessoas/pessoa_12.png': {
    body: 'Body_32x32_05',
    eyes: 'Eyes_32x32_03',
    outfit: 'Outfit_01_32x32_07',
    hair: 'Hairstyle_20_32x32_06',
  },
  '8_pessoas/pessoa_13.png': {
    body: 'Body_32x32_02',
    eyes: 'Eyes_32x32_02',
    outfit: 'Outfit_14_32x32_01',
    hair: 'Hairstyle_01_32x32_01',
  },
  '8_pessoas/pessoa_14.png': {
    body: 'Body_32x32_08',
    eyes: 'Eyes_32x32_02',
    outfit: 'Outfit_13_32x32_04',
    hair: 'Hairstyle_17_32x32_02',
  },
  '8_pessoas/pessoa_15.png': {
    body: 'Body_32x32_03',
    eyes: 'Eyes_32x32_04',
    outfit: 'Outfit_23_32x32_01',
    hair: 'Hairstyle_13_32x32_04',
  },
  '8_pessoas/pessoa_16.png': {
    body: 'Body_32x32_01',
    eyes: 'Eyes_32x32_03',
    outfit: 'Outfit_17_32x32_01',
    hair: 'Hairstyle_07_32x32_02',
    accessory: 'Accessory_17_Medical_Mask_32x32_04',
  },
  '8_pessoas/pessoa_17.png': {
    body: 'Body_32x32_02',
    eyes: 'Eyes_32x32_01',
    outfit: 'Outfit_10_32x32_02',
    hair: 'Hairstyle_15_32x32_03',
    accessory: 'Accessory_15_Glasses_32x32_05',
  },
  '8_pessoas/pessoa_18.png': {
    body: 'Body_32x32_06',
    eyes: 'Eyes_32x32_03',
    outfit: 'Outfit_23_32x32_01',
    hair: 'Hairstyle_20_32x32_06',
    accessory: 'Accessory_12_Mustache_32x32_02',
  },
};

// A premade character worn as its layers, without the accessories that
// cover the face and with a short hairstyle instead of a hidden one.
export function plainLook(sheet) {
  const { accessory, ...look } = PREMADE_LOOKS[sheet];
  if (HIDDEN_STYLES.includes(splitLayer(look.hair).style)) {
    look.hair = `Hairstyle_09_32x32_${splitLayer(look.hair).color}`;
  }
  const covers = accessory && FACE_COVERS.some(c => accessory.includes(c));
  return accessory && !covers ? { ...look, accessory } : look;
}

// A random look; hair always, accessory now and then.
export function randomAvatar(catalog, random = Math.random) {
  const pick = list => list[Math.floor(random() * list.length)];
  const avatar = {};
  PARTS.forEach(({ key }) => {
    const styles = catalog[key] || [];
    if (!styles.length || (key === 'accessory' && random() < 0.7)) return;
    avatar[key] = pick(pick(styles).colors);
  });
  return avatar;
}

// Draws a look into one spritesheet. `loadImage(path)` resolves to the
// image of one layer.
export async function composeAvatar(key, loadImage) {
  const layers = await Promise.all(
    layersOf(key).map(name => loadImage(layerPath(name)))
  );
  const canvas = document.createElement('canvas');
  canvas.width = Math.max(...layers.map(layer => layer.width));
  canvas.height = Math.max(...layers.map(layer => layer.height));
  const context = canvas.getContext('2d');
  layers.forEach(layer => context.drawImage(layer, 0, 0));
  return canvas;
}
