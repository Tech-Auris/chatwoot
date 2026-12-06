// Patient data kept on the contact (CPF, birth date). Mirrors BrDocumentChecksum on the server.

const cpfDigits = value => String(value || '').replace(/\D/g, '');

const checkDigit = (digits, weight) => {
  const sum = digits
    .split('')
    .reduce(
      (total, digit, index) => total + Number(digit) * (weight - index),
      0
    );
  const rest = (sum * 10) % 11;
  return rest === 10 ? 0 : rest;
};

export const isValidCpf = value => {
  const digits = cpfDigits(value);
  if (digits.length !== 11 || new Set(digits).size === 1) return false;
  return (
    checkDigit(digits.slice(0, 9), 10) === Number(digits[9]) &&
    checkDigit(digits.slice(0, 10), 11) === Number(digits[10])
  );
};

// "52998224725" → "529.982.247-25", formatting as the user types.
export const formatCpf = value =>
  cpfDigits(value)
    .slice(0, 11)
    .replace(/(\d{3})(\d)/, '$1.$2')
    .replace(/(\d{3})\.(\d{3})(\d)/, '$1.$2.$3')
    .replace(/\.(\d{3})(\d{1,2})$/, '.$1-$2');

// "1990-03-01" → { date: "01/03/1990", age: 36 }, the age on `today`.
export const describeBirthDate = (isoDate, today = new Date()) => {
  const [year, month, day] = String(isoDate || '')
    .split('-')
    .map(Number);
  if (!year || !month || !day) return null;
  const hadBirthday =
    today.getMonth() + 1 > month ||
    (today.getMonth() + 1 === month && today.getDate() >= day);
  return {
    date: `${String(day).padStart(2, '0')}/${String(month).padStart(2, '0')}/${year}`,
    age: today.getFullYear() - year - (hadBirthday ? 0 : 1),
  };
};
