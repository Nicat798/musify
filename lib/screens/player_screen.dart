import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:just_audio/just_audio.dart';
import '../models/song_model.dart';
import '../services/audio_player_service.dart';

class PlayerScreen extends StatefulWidget {
  final AudioPlayerService audioPlayerService;

  const PlayerScreen({Key? key, required this.audioPlayerService})
    : super(key: key);

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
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
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onVerticalDragEnd: (details) {
        // Aşağı doğru hızlı bir kaydırma (swipe down) varsa sayfayı kapat
        if (details.primaryVelocity != null && details.primaryVelocity! > 200) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF121212),
        body: StreamBuilder<SongModel?>(
          stream: widget.audioPlayerService.currentSongStream,
          builder: (context, snapshot) {
            final song = snapshot.data;
            if (song == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final totalDuration = _parseDuration(song.duration);

            return SafeArea(
              child: Column(
                children: [
                  _buildTopBar(context, song),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _buildAlbumArt(song),
                          _buildSongInfo(song),
                          _buildSeekBar(totalDuration),
                          _buildControls(),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, SongModel song) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          // Kapat düğmesi
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).pop();
            },
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.08),
              ),
              child: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  'ÇALIYOR',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.white38,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  song.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
          // Placeholder for symmetry
          const SizedBox(width: 36),
        ],
      ),
    );
  }

  Widget _buildAlbumArt(SongModel song) {
    return Container(
      width: double.infinity,
      height: MediaQuery.of(context).size.width - 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.5),
            blurRadius: 40,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: CachedNetworkImage(
          imageUrl: song.thumbnailUrl,
          fit: BoxFit.cover,
          placeholder: (_, __) => Container(
            color: const Color(0xFF282828),
            child: const Icon(
              Icons.music_note,
              color: Colors.white24,
              size: 64,
            ),
          ),
          errorWidget: (_, __, ___) => Container(
            color: const Color(0xFF282828),
            child: const Icon(
              Icons.music_note,
              color: Colors.white24,
              size: 64,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSongInfo(SongModel song) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                key: ValueKey('ps_title_${song.id}'),
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                key: ValueKey('ps_author_${song.id}'),
                song.author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(fontSize: 15, color: Colors.white54),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSeekBar(Duration fallbackDuration) {
    return StreamBuilder<PositionData>(
      stream: widget.audioPlayerService.positionDataStream,
      builder: (context, snapshot) {
        final totalDuration = fallbackDuration;
        final maxMs = totalDuration.inMilliseconds.toDouble();

        final position = _isSeeking
            ? Duration(milliseconds: _seekValue.round())
            : (snapshot.data?.position ?? Duration.zero);

        final posMs = position.inMilliseconds.toDouble().clamp(
          0.0,
          maxMs > 0 ? maxMs : 1.0,
        );

        return Column(
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                activeTrackColor: Colors.white,
                inactiveTrackColor: Colors.white24,
                thumbColor: Colors.white,
                overlayColor: Colors.white12,
              ),
              child: Slider(
                value: posMs,
                max: maxMs > 0 ? maxMs : 1.0,
                onChangeStart: (v) {
                  setState(() {
                    _isSeeking = true;
                    _seekValue = v;
                  });
                },
                onChanged: (v) => setState(() => _seekValue = v),
                onChangeEnd: (v) {
                  widget.audioPlayerService.seek(
                    Duration(milliseconds: v.round()),
                  );
                  setState(() => _isSeeking = false);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _formatDuration(position),
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: Colors.white38,
                    ),
                  ),
                  Text(
                    _formatDuration(totalDuration),
                    style: GoogleFonts.inter(
                      fontSize: 12,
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
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        // Shuffle
        StreamBuilder<bool>(
          stream: widget.audioPlayerService.shuffleModeStream,
          builder: (context, snapshot) {
            final isShuffle = snapshot.data ?? false;
            return GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                widget.audioPlayerService.toggleShuffle();
              },
              child: Icon(
                Icons.shuffle_rounded,
                color: isShuffle ? const Color(0xFF1DB954) : Colors.white38,
                size: 26,
              ),
            );
          },
        ),

        // Önceki
        GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            widget.audioPlayerService.skipToPrevious();
          },
          child: const Icon(
            Icons.skip_previous_rounded,
            color: Colors.white,
            size: 40,
          ),
        ),

        // Play / Pause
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

            return GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                if (isPlaying) {
                  widget.audioPlayerService.pause();
                } else {
                  widget.audioPlayerService.play();
                }
              },
              child: Container(
                width: 70,
                height: 70,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                ),
                child: loading
                    ? const Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.black,
                          ),
                        ),
                      )
                    : Icon(
                        isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: Colors.black,
                        size: 40,
                      ),
              ),
            );
          },
        ),

        // Sonraki
        GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            widget.audioPlayerService.skipToNext();
          },
          child: const Icon(
            Icons.skip_next_rounded,
            color: Colors.white,
            size: 40,
          ),
        ),

        // Repeat
        StreamBuilder<LoopMode>(
          stream: widget.audioPlayerService.repeatModeStream,
          builder: (context, snapshot) {
            final loopMode = snapshot.data ?? LoopMode.off;
            Color iconColor = Colors.white38;
            IconData iconData = Icons.repeat_rounded;

            if (loopMode == LoopMode.all) {
              iconColor = const Color(0xFF1DB954);
            } else if (loopMode == LoopMode.one) {
              iconColor = const Color(0xFF1DB954);
              iconData = Icons.repeat_one_rounded;
            }

            return GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                widget.audioPlayerService.toggleRepeat();
              },
              child: Icon(iconData, color: iconColor, size: 26),
            );
          },
        ),
      ],
    );
  }
}
