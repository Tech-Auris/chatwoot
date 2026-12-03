const ALPHABET =
  '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';

export const randomId = (size = 10) => {
  const bytes = crypto.getRandomValues(new Uint8Array(size));
  return Array.from(bytes, byte => ALPHABET[byte % ALPHABET.length]).join('');
};

export const nodeId = () => `n_${randomId()}`;
export const edgeId = () => `e_${randomId()}`;
