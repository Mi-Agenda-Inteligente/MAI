class Activity {
  final int id;
  final String title;
  final String description; // corta, una línea
  final String time; // "08:30"
  final bool done;

  const Activity({
    required this.id,
    required this.title,
    required this.description,
    required this.time,
    this.done = false,
  });

  Activity copyWith({bool? done}) {
    return Activity(
      id: id,
      title: title,
      description: description,
      time: time,
      done: done ?? this.done,
    );
  }
}