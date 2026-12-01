import { reactive, watch } from 'vue';

const isPlainObject = value =>
  value !== null && typeof value === 'object' && !Array.isArray(value);

const clone = value => JSON.parse(JSON.stringify(value ?? {}));

// Fills the keys missing from `value` with the ones of `defaults`, deeply for
// plain objects. Arrays and explicit nulls in `value` win, so a saved
// `save_to: null` or `cooldown_minutes: null` stays as saved.
export const mergeDefaults = (defaults, value) => {
  if (value === undefined) return defaults;
  if (!isPlainObject(value) || !isPlainObject(defaults)) return value;
  const merged = { ...value };
  Object.keys(defaults).forEach(key => {
    merged[key] = mergeDefaults(defaults[key], value[key]);
  });
  return merged;
};

export const shortId = () => Math.random().toString(36).slice(2, 8);

// Local, reactive copy of the form's `modelValue` with the contract defaults
// filled in. Every change emits `update:modelValue` with the whole new object;
// a new `modelValue` from the parent (another node picked) replaces the copy
// without emitting it back.
// `source` is a getter of the form's modelValue (`() => props.modelValue`).
export const useNodeForm = (source, emit, buildDefaults, normalize) => {
  const build = () => {
    const merged = mergeDefaults(buildDefaults(), clone(source()));
    return normalize ? normalize(merged) : merged;
  };

  const form = reactive(build());
  let lastSynced = JSON.stringify(form);

  watch(
    source,
    () => {
      const next = build();
      const serialized = JSON.stringify(next);
      if (serialized === JSON.stringify(form)) return;
      lastSynced = serialized;
      Object.keys(form).forEach(key => delete form[key]);
      Object.assign(form, next);
    },
    { deep: true }
  );

  watch(
    form,
    () => {
      const serialized = JSON.stringify(form);
      if (serialized === lastSynced) return;
      lastSynced = serialized;
      emit('update:modelValue', JSON.parse(serialized));
    },
    { deep: true }
  );

  return form;
};
