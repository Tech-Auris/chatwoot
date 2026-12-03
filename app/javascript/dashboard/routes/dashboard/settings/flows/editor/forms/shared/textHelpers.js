// Appends a variable token to a text, separated by a space.
export const appendToken = (value, token) => {
  const current = value || '';
  if (!current || /\s$/.test(current)) return `${current}${token}`;
  return `${current} ${token}`;
};
