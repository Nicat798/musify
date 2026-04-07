import 'package:just_audio/just_audio.dart';
import 'package:audio_session/audio_session.dart';
import '../models/song_model.dart';
import 'package:rxdart/rxdart.dart';

class PositionData {
  final Duration position;
  final Duration bufferedPosition;
  final Duration duration;

  PositionData(this.position, this.bufferedPosition, this.duration);
}

class AudioPlayerService {
  final AudioPlayer _player = AudioPlayer();
  List<SongModel> _playlist = [];
  int _currentIndex = -1;

  AudioPlayer get player => _player;
  List<SongModel> get playlist => _playlist;
  int get currentIndex => _currentIndex;

  // Şarkı değişimini bildirmek için broadcast stream
  final _currentSongSubject = BehaviorSubject<SongModel?>.seeded(null);
  Stream<SongModel?> get currentSongStream => _currentSongSubject.stream;
  SongModel? get currentSong => _currentSongSubject.value;

  // positionDataStream: late final ile TEK SEFERLIK oluşturuluyor.
  // Getter olsaydı her build'de yeni stream nesnesi üretirdi ve
  // StreamBuilder sürekli yeniden subscribe olup duration=0 gösterirdi.
  late final Stream<PositionData> positionDataStream =
      Rx.combineLatest3<Duration, Duration, Duration?, PositionData>(
        _player.positionStream,
        _player.bufferedPositionStream,
        _player.durationStream,
        (position, bufferedPosition, duration) =>
            PositionData(position, bufferedPosition, duration ?? Duration.zero),
      ).asBroadcastStream();

  // Shuffle ve Repeat modları için state
  final _shuffleModeSubject = BehaviorSubject<bool>.seeded(false);
  final _repeatModeSubject = BehaviorSubject<LoopMode>.seeded(LoopMode.off);

  Stream<bool> get shuffleModeStream => _shuffleModeSubject.stream;
  Stream<LoopMode> get repeatModeStream => _repeatModeSubject.stream;

  bool get isShuffleEnabled => _shuffleModeSubject.value;
  LoopMode get repeatMode => _repeatModeSubject.value;

  bool _isAutoSkipping = false;

  Future<void> init() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());

    // iOS AVPlayer indirdiğimiz ham ses dosyalarının header'larını yanlış okuduğu için
    // süreler x2 görünebilir (Örn: 3 dk yerine 6 dk). Bu yüzden gerçek dosya bitişini
    // beklemek yerine Youtube'un verdiği süreye ulaşıldığında kendimiz atlama yapıyoruz.
    _player.positionStream.listen((position) {
      if (_currentSongSubject.value == null || _isAutoSkipping) return;

      final ytDuration = _currentSongSubject.value!.parsedDuration;
      // Güvence olması adına Youtube süresi çekilebilmişse ve onu geçiyorsa (veya 1 saniye yaklaşıyorsa)
      if (ytDuration.inSeconds > 0 && position.inSeconds >= ytDuration.inSeconds) {
        _isAutoSkipping = true;
        if (repeatMode == LoopMode.one) {
          _player.seek(Duration.zero).then((_) {
            _player.play();
            Future.delayed(const Duration(milliseconds: 500), () => _isAutoSkipping = false);
          });
        } else {
          skipToNext().then((_) {
            Future.delayed(const Duration(milliseconds: 500), () => _isAutoSkipping = false);
          });
        }
      }
    });

    // Dosya gerçekten biterse diye yedek
    _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed && !_isAutoSkipping) {
        if (repeatMode == LoopMode.one) {
          _player.seek(Duration.zero);
          _player.play();
        } else {
          skipToNext();
        }
      }
    });
  }

  void toggleShuffle() {
    _shuffleModeSubject.add(!isShuffleEnabled);
  }

  void toggleRepeat() {
    if (repeatMode == LoopMode.off) {
      _repeatModeSubject.add(LoopMode.all);
    } else if (repeatMode == LoopMode.all) {
      _repeatModeSubject.add(LoopMode.one);
    } else {
      _repeatModeSubject.add(LoopMode.off);
    }
  }

  /// Playlist'i set et ve belirtilen indexten başla
  Future<void> setPlaylist(
    List<SongModel> songs, {
    int initialIndex = 0,
  }) async {
    _playlist = List.from(songs);
    await _playAt(initialIndex);
  }

  Future<void> _playAt(int index) async {
    if (index < 0 || index >= _playlist.length) return;
    _currentIndex = index;
    final song = _playlist[index];

    // Önce AudioSource set edip yüklüyoruz
    await _player.setAudioSource(
      AudioSource.uri(Uri.file(song.filePath), tag: song),
    );
    // Kaynak hazır olduktan SONRA şarkıyı stream'e push ediyoruz.
    // Bu sayede bar doğru duration bilgisiyle render edilir.
    _currentSongSubject.add(song);
    await _player.play();
  }

  Future<void> play() => _player.play();

  Future<void> pause() => _player.pause();

  Future<void> seek(Duration position) => _player.seek(position);

  Future<void> skipToNext() async {
    if (_playlist.isEmpty) return;

    if (isShuffleEnabled && _playlist.length > 1) {
      // Shuffle açıkken rastgele bir sonraki şarkıyı seç
      int nextIndex;
      do {
        nextIndex = DateTime.now().millisecond % _playlist.length;
      } while (nextIndex == _currentIndex);
      await _playAt(nextIndex);
    } else {
      // Sıradaki şarkıya geç, sonuncuysa direkt 0'a dön!
      if (_currentIndex < _playlist.length - 1) {
        await _playAt(_currentIndex + 1);
      } else {
        await _playAt(0);
      }
    }
  }

  Future<void> skipToPrevious() async {
    // Spotify davranışı: 3 saniyeden fazla geçtiyse şarkıyı başa al
    if (_player.position.inSeconds > 3) {
      await _player.seek(Duration.zero);
    } else if (_currentIndex > 0) {
      await _playAt(_currentIndex - 1);
    } else if (repeatMode == LoopMode.all && _playlist.isNotEmpty) {
      // En baştayken geriye basılırsa listenin sonuna git (Repeat all aktifse)
      await _playAt(_playlist.length - 1);
    }
  }

  void dispose() {
    _shuffleModeSubject.close();
    _repeatModeSubject.close();
    _currentSongSubject.close();
    _player.dispose();
  }
}

