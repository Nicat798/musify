class SongModel {
  final String id;
  final String title;
  final String author;
  final String duration;
  final String thumbnailUrl;
  final String filePath;

  SongModel({
    required this.id,
    required this.title,
    required this.author,
    required this.duration,
    required this.thumbnailUrl,
    required this.filePath,
  });

  Duration get parsedDuration {
    try {
      final parts = duration.split(':').map(int.parse).toList();
      if (parts.length == 3) {
        return Duration(hours: parts[0], minutes: parts[1], seconds: parts[2]);
      } else if (parts.length == 2) {
        return Duration(minutes: parts[0], seconds: parts[1]);
      }
    } catch (_) {}
    return Duration.zero;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'author': author,
      'duration': duration,
      'thumbnailUrl': thumbnailUrl,
      'filePath': filePath,
    };
  }

  factory SongModel.fromJson(Map<String, dynamic> json) {
    return SongModel(
      id: json['id'],
      title: json['title'],
      author: json['author'],
      duration: json['duration'],
      thumbnailUrl: json['thumbnailUrl'],
      filePath: json['filePath'],
    );
  }
}
