import { ref } from 'vue';

// What the header's "Novo fluxo ▾" asked to create (flow, folder or variable).
// The page that owns it opens its dialog and clears it. Not in the URL: the
// settings wrapper keys its pages by the full path, so a query change would
// remount the page and drop the dialog.
export const pendingCreate = ref(null);

export const takePendingCreate = kinds => {
  const kind = pendingCreate.value;
  if (!kinds.includes(kind)) return null;
  pendingCreate.value = null;
  return kind;
};
