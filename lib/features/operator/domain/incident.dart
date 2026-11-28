/// Incident reasons the operator can report; any of them fails the delivery.
const incidentReasons = [
  'Cliente ausente',
  'Acceso bloqueado',
  'Derrame o fuga',
  'Falla del camión',
  'Condiciones inseguras',
  incidentOther,
];

/// The one reason that cannot go without a comment.
const incidentOther = 'Otro';

/// The `reason` for `POST /deliveries/{id}/fail`: `"<Motivo>: <comentario>"`,
/// or just the reason when the comment is blank. Null when it cannot be sent:
/// no reason, or [incidentOther] without a comment.
String? incidentText(String? reason, String comment) {
  if (reason == null) return null;
  final note = comment.trim();
  if (note.isEmpty) return reason == incidentOther ? null : reason;
  return '$reason: $note';
}
