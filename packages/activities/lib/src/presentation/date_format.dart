String _two(int value) => value.toString().padLeft(2, '0');

String formatDate(DateTime dt) =>
    '${_two(dt.day)}/${_two(dt.month)}/${dt.year}';

String formatTime(DateTime dt) => '${_two(dt.hour)}h${_two(dt.minute)}';

String formatActivitySlot(DateTime startsAt, DateTime endsAt) {
  final sameDay = startsAt.year == endsAt.year &&
      startsAt.month == endsAt.month &&
      startsAt.day == endsAt.day;
  if (sameDay) {
    return '${formatDate(startsAt)} de ${formatTime(startsAt)} à ${formatTime(endsAt)}';
  }
  return '${formatDate(startsAt)} ${formatTime(startsAt)} au ${formatDate(endsAt)} ${formatTime(endsAt)}';
}
