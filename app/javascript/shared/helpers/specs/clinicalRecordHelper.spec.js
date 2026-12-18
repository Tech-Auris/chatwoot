import {
  toRecordForm,
  toRecordPayload,
  toTemplateForm,
  toTemplatePayload,
} from '../clinicalRecordHelper';

describe('clinicalRecordHelper', () => {
  const record = {
    fields: [
      { key: 'complaint', label: 'Queixa', type: 'text' },
      { key: 'pain', label: 'Dor', type: 'scale' },
    ],
    answers: { complaint: 'Cefaleia' },
    text: null,
    diagnoses: [{ code: 'R51', description: 'Cefaleia' }],
  };

  it('gives every template field an answer in the form', () => {
    expect(toRecordForm(record)).toEqual({
      answers: { complaint: 'Cefaleia', pain: '' },
      text: '',
      diagnoses: [{ code: 'R51', description: 'Cefaleia' }],
    });
  });

  it('drops blank answers and diagnoses without a code, upper-casing codes', () => {
    const form = toRecordForm(record);
    form.answers.pain = 0;
    form.diagnoses.push({ code: ' j45 ', description: '' }, { code: '' });

    expect(toRecordPayload(form)).toEqual({
      answers: { complaint: 'Cefaleia', pain: 0 },
      text: '',
      diagnoses: [
        { code: 'R51', description: 'Cefaleia' },
        { code: 'J45', description: '' },
      ],
    });
  });

  it('edits the choice options one per line', () => {
    const form = toTemplateForm({
      name: 'Evolução',
      kind: 'evolution',
      fields: [
        { key: 'side', label: 'Lado', type: 'choice', options: ['E', 'D'] },
      ],
    });
    expect(form.fields[0].options).toBe('E\nD');

    form.fields[0].options = 'Esquerdo\n\n Direito ';
    expect(toTemplatePayload(form).fields[0].options).toEqual([
      'Esquerdo',
      'Direito',
    ]);
  });

  it('sends only the body for a text template', () => {
    const payload = toTemplatePayload(
      toTemplateForm({ name: 'Atestado', kind: 'certificate', body: 'x' })
    );

    expect(payload).toMatchObject({ body: 'x', fields: [] });
  });
});
