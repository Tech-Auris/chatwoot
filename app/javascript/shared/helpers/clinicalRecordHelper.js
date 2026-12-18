// The electronic medical record (Prontuário eletrônico): turning an entry into
// the editor's form and back, and the template builder's field list.

export const FORM_KINDS = ['anamnesis', 'evolution'];
export const TEXT_KINDS = ['certificate', 'exam_request', 'report'];
export const KINDS = [...FORM_KINDS, ...TEXT_KINDS];
export const FIELD_TYPES = ['text', 'choice', 'scale', 'date'];
// The variables of the text templates, filled in by the server.
export const TEXT_VARIABLES = [
  '{{paciente}}',
  '{{data}}',
  '{{profissional}}',
  '{{cid}}',
];
export const SCALE_VALUES = Array.from({ length: 11 }, (_, value) => value);

export const isFormKind = kind => FORM_KINDS.includes(kind);

export const toRecordForm = record => ({
  answers: Object.fromEntries(
    (record.fields || []).map(field => [
      field.key,
      record.answers?.[field.key] ?? '',
    ])
  ),
  text: record.text || '',
  diagnoses: (record.diagnoses || []).map(diagnosis => ({ ...diagnosis })),
});

// Blank answers and diagnoses without a code are left out.
export const toRecordPayload = form => ({
  answers: Object.fromEntries(
    Object.entries(form.answers).filter(
      ([, value]) => value !== '' && value !== null
    )
  ),
  text: form.text,
  diagnoses: form.diagnoses
    .map(diagnosis => ({
      code: diagnosis.code.trim().toUpperCase(),
      description: (diagnosis.description || '').trim(),
    }))
    .filter(diagnosis => diagnosis.code),
});

// The template builder edits the choice options one per line.
export const toTemplateForm = template => ({
  name: template.name || '',
  kind: template.kind || 'anamnesis',
  body: template.body || '',
  active: template.active ?? true,
  fields: (template.fields || []).map(field => ({
    key: field.key,
    label: field.label,
    type: field.type,
    options: (field.options || []).join('\n'),
  })),
});

export const toTemplatePayload = form => ({
  name: form.name.trim(),
  kind: form.kind,
  active: form.active,
  body: isFormKind(form.kind) ? null : form.body,
  fields: isFormKind(form.kind)
    ? form.fields.map(field => ({
        key: field.key,
        label: field.label.trim(),
        type: field.type,
        options:
          field.type === 'choice'
            ? field.options
                .split('\n')
                .map(option => option.trim())
                .filter(Boolean)
            : [],
      }))
    : [],
});
