import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/song_model.dart';
import '../services/audio_player_service.dart';
import '../screens/player_screen.dart';

class AudioPlayerBar extends StatefulWidget {
  final AudioPlayerService audioPlayerService;

  const AudioPlayerBar({Key? key, required this.audioPlayerService})
    : super(key: key);

  @override
  State<AudioPlayerBar> createState() => _AudioPlayerBarState();
}

class _AudioPlayerBarState extends State<AudioPlayerBar> {
  // Kullanıcı seek çubuğunu sürüklerken true olur.
  // Bu süre zarfında positionDataStream'den gelen güncellemeler görmezden gelinir
  // ve slider, kullanıcının parmağının olduğu noktayı gösterir.
  bool _isSeeking = false;
  double _seekValue = 0.0;

  Duration _parseDuration(String s) {
    try {
      final parts = s.split(':').map(int.parse).toList();
      if (parts.length == 3) {
        return Duration(hours: parts[0], minutes: parts[1], seconds: parts[2]);
      } else if (parts.length == 2) {
        return Duration(minutes: parts[0], seconds: parts[1]);
      }
    } catch (_) {}
    return Duration.zero;
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) return '$hours:$minutes:$seconds';
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SongModel?>(
      stream: widget.audioPlayerService.currentSongStream,
      builder: (context, snapshot) {
        final currentSong = snapshot.data;
        if (currentSong == null) return const SizedBox.shrink();

        final totalDuration = _parseDuration(currentSong.duration);

        return GestureDetector(
          // Mini player'a tıklayınca tam ekran player açılır
          onTap: () {
            Navigator.of(context).push(
              PageRouteBuilder(
                pageBuilder: (_, animation, __) =>
                    PlayerScreen(audioPlayerService: widget.audioPlayerService),
                transitionsBuilder: (_, animation, __, child) {
                  return SlideTransition(
                    position:
                        Tween<Offset>(
                          begin: const Offset(0, 1),
                          end: Offset.zero,
                        ).animate(
                          CurvedAnimation(
                            parent: animation,
                            curve: Curves.easeOutCubic,
                          ),
                        ),
                    child: child,
                  );
                },
                transitionDuration: const Duration(milliseconds: 350),
              ),
            );
          },
          child: Container(
            color: const Color(0xFF181818),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildProgressBar(totalDuration),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                    child: Row(
                      children: [
                        // Thumbnail
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: CachedNetworkImage(
                            imageUrl: currentSong.thumbnailUrl,
                            width: 46,
                            height: 46,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => Container(
                              width: 46,
                              height: 46,
                              color: const Color(0xFF282828),
                            ),
                            errorWidget: (_, __, ___) => Container(
                              width: 46,
                              height: 46,
                              color: const Color(0xFF282828),
                              child: const Icon(
                                Icons.music_note,
                                color: Colors.white24,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Song info
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                key: ValueKey('title_${currentSong.id}'),
                                currentSong.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                key: ValueKey('author_${currentSong.id}'),
                                currentSong.author,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: Colors.white54,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _buildControls(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildProgressBar(Duration fallbackDuration) {
    return StreamBuilder<PositionData>(
      stream: widget.audioPlayerService.positionDataStream,
      builder: (context, snapshot) {
        final totalDuration = fallbackDuration;

        final maxMs = totalDuration.inMilliseconds.toDouble();

        // Kullanıcı sürüklüyorsa stream güncellemelerini yoksay
        final position = _isSeeking
            ? Duration(milliseconds: _seekValue.round())
            : (snapshot.data?.position ?? Duration.zero);

        final posMs = position.inMilliseconds.toDouble().clamp(
          0.0,
          maxMs > 0 ? maxMs : 1.0,
        );

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2.5,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                activeTrackColor: const Color(0xFF1DB954),
                inactiveTrackColor: Colors.white12,
                thumbColor: Colors.white,
                overlayColor: Colors.white12,
              ),
              child: Slider(
                value: posMs,
                max: maxMs > 0 ? maxMs : 1.0,
                onChangeStart: (value) {
                  // Sürükleme başladı: stream güncellemelerini dondur
                  setState(() {
                    _isSeeking = true;
                    _seekValue = value;
                  });
                },
                onChanged: (value) {
                  // Parmak hareket ediyor: sadece lokal state'i güncelle
                  setState(() => _seekValue = value);
                },
                onChangeEnd: (value) {
                  // Parmak kalktı: seek yap ve stream'i tekrar aç
                  widget.audioPlayerService.seek(
                    Duration(milliseconds: value.round()),
                  );
                  setState(() => _isSeeking = false);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _formatDuration(position),
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      color: Colors.white38,
                    ),
                  ),
                  Text(
                    _formatDuration(totalDuration),
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      color: Colors.white38,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildControls() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(Icons.skip_previous_rounded),
          color: Colors.white,
          iconSize: 28,
          padding: EdgeInsets.zero,
          onPressed: () => widget.audioPlayerService.skipToPrevious(),
        ),
        const SizedBox(width: 4),
        StreamBuilder<PlayerState>(
          stream: widget.audioPlayerService.player.playerStateStream,
          builder: (context, snapshot) {
            final ps = snapshot.data;
            final loading =
                ps?.processingState == ProcessingState.loading ||
                ps?.processingState == ProcessingState.buffering;
            final isPlaying =
                ps?.playing == true &&
                ps?.processingState != ProcessingState.completed;

            if (loading) {
              return const SizedBox(
                width: 40,
                height: 40,
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF1DB954),
                    ),
                  ),
                ),
              );
            }

            return GestureDetector(
              onTap: isPlaying
                  ? widget.audioPlayerService.pause
                  : widget.audioPlayerService.play,
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                ),
                child: Icon(
                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.black,
                  size: 24,
                ),
              ),
            );
          },
        ),
        const SizedBox(width: 4),
        IconButton(
          icon: const Icon(Icons.skip_next_rounded),
          color: Colors.white,
          iconSize: 28,
          padding: EdgeInsets.zero,
          onPressed: () => widget.audioPlayerService.skipToNext(),
        ),
      ],
    );
  }
}
