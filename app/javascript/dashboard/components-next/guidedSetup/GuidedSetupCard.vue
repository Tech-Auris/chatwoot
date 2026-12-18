<script setup>
// A section card of the guided setup ("Identificação", "Endereço"…): display title, optional
// description, content.
defineProps({
  title: { type: String, default: '' },
  description: { type: String, default: '' },
});
</script>

<template>
  <section
    class="flex flex-col gap-4 p-6 border rounded-card border-n-weak bg-n-solid-1 compacta:p-4"
  >
    <div v-if="title || description">
      <h2 v-if="title" class="text-base font-bold font-display text-n-slate-12">
        {{ title }}
      </h2>
      <p v-if="description" class="mt-0.5 text-xs text-n-slate-11">
        {{ description }}
      </p>
    </div>
    <slot />
  </section>
</template>
