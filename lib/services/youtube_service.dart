import 'dart:io';
import 'dart:convert';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/song_model.dart';

class YoutubeService {
  final YoutubeExplode _yt = YoutubeExplode();
  static const String _storageKey = 'downloaded_songs';

  /// Downloads a YouTube video as an audio file and saves it locally.
  Future<SongModel?> downloadAudio(
    String url,
    Function(double) onProgress,
  ) async {
    IOSink? fileStream;
    try {
      print("Download Started for URL: $url");
      var video = await _yt.videos.get(url);
      print("Video found: ${video.title} (ID: ${video.id})");

      // Safari ve AndroidVR client belirterek 403 hatasını engelliyoruz.
      // YouTube varsayılan client'a 403 döndürebilir; bu iki client genelde açık kalıyor.
      var manifest = await _yt.videos.streamsClient.getManifest(
        video.id,
        ytClients: [YoutubeApiClient.safari, YoutubeApiClient.androidVr],
      );

      // Apple ekosistemine uyumlu mp4 container seçiyoruz (m4a/AAC).
      var audioStreamInfo = manifest.audioOnly
          .where((stream) => stream.container.name == 'mp4')
          .withHighestBitrate();

      print(
        "Selected audio stream: ${audioStreamInfo.codec} - ${audioStreamInfo.bitrate}",
      );

      var title = video.title
          .replaceAll(RegExp(r'[\\/:*?"<>|!\[\]]'), '')
          .trim();
      var fileName = '$title.m4a';
      var dir = await getApplicationDocumentsDirectory();
      var filePath = '${dir.path}/$fileName';

      print("Will save file to: $filePath");

      var totalSize = audioStreamInfo.size.totalBytes;
      print("Total expected file size: $totalSize bytes");

      // youtube_explode stream pipe — ytClients doğru seçilince 403 gelmez.
      var stream = _yt.videos.streamsClient.get(audioStreamInfo);

      final file = File(filePath);
      fileStream = file.openWrite();
      var downloadedSize = 0;
      int lastReportedProgress = -1;

      print("Receiving data chunks...");
      await for (final chunk in stream) {
        downloadedSize += chunk.length;
        fileStream.add(chunk);

        final currentProgress = totalSize > 0
            ? ((downloadedSize / totalSize) * 100).toInt()
            : 0;
        if (currentProgress != lastReportedProgress) {
          lastReportedProgress = currentProgress;
          onProgress(currentProgress / 100.0);
          if (currentProgress % 10 == 0) {
            print("Download progress: $currentProgress%");
          }
        }
      }

      await fileStream.flush();
      await fileStream.close();
      fileStream = null;

      print("Download completed: $fileName ($downloadedSize bytes)");

      final duration = video.duration?.toString().split('.').first ?? "Unknown";

      final song = SongModel(
        id: video.id.value,
        title: video.title,
        author: video.author,
        duration: duration,
        thumbnailUrl: video.thumbnails.highResUrl,
        filePath: filePath,
      );

      await saveSong(song);
      print("Song saved to library.");
      return song;
    } catch (e, stack) {
      print("Download Error: $e");
      print("Stack trace: $stack");
      await fileStream?.flush();
      await fileStream?.close();
      return null;
    }
  }

  Future<void> saveSong(SongModel song) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    List<String> songsJson = prefs.getStringList(_storageKey) ?? [];

    songsJson.removeWhere((item) {
      var decoded = jsonDecode(item);
      return decoded['id'] == song.id;
    });

    songsJson.add(jsonEncode(song.toJson()));
    await prefs.setStringList(_storageKey, songsJson);
  }

  Future<List<SongModel>> getDownloadedSongs() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    List<String> songsJson = prefs.getStringList(_storageKey) ?? [];
    var dir = await getApplicationDocumentsDirectory();

    List<SongModel> songs = songsJson.map((item) {
      var json = jsonDecode(item);
      var oldPath = json['filePath'] as String;
      var fileName = oldPath.split('/').last;
      var currentPath = '${dir.path}/$fileName';

      return SongModel(
        id: json['id'],
        title: json['title'],
        author: json['author'],
        duration: json['duration'],
        thumbnailUrl: json['thumbnailUrl'],
        filePath: currentPath,
      );
    }).toList();

    return songs.reversed.toList();
  }

  Future<void> deleteSong(SongModel song) async {
    final file = File(song.filePath);
    if (await file.exists()) {
      await file.delete();
    }

    SharedPreferences prefs = await SharedPreferences.getInstance();
    List<String> songsJson = prefs.getStringList(_storageKey) ?? [];

    songsJson.removeWhere((item) {
      var decoded = jsonDecode(item);
      return decoded['id'] == song.id;
    });

    await prefs.setStringList(_storageKey, songsJson);
  }

  void dispose() {
    _yt.close();
  }
}
