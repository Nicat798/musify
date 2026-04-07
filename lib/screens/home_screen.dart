import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/youtube_service.dart';
import '../services/audio_player_service.dart';
import '../models/song_model.dart';
import '../widgets/audio_player_bar.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _urlController = TextEditingController();
  final FocusNode _urlFocus = FocusNode();
  final YoutubeService _ytService = YoutubeService();
  final AudioPlayerService _audioPlayerService = AudioPlayerService();

  List<SongModel> _songs = [];
  List<SongModel> _filteredSongs = [];
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String _statusText = '';
  String? _currentlyPlayingId;

  @override
  void initState() {
    super.initState();
    _audioPlayerService.init();
    _loadSongs();
    
    _urlController.addListener(_onSearchChanged);
    
    _audioPlayerService.currentSongStream.listen((song) {
      if (mounted) setState(() => _currentlyPlayingId = song?.id);
    });
  }

  void _onSearchChanged() {
    final query = _urlController.text.trim().toLowerCase();
    setState(() {
      if (query.isEmpty) {
        _filteredSongs = List.from(_songs);
      } else {
        _filteredSongs = _songs.where((song) {
          return song.title.toLowerCase().contains(query) ||
                 song.author.toLowerCase().contains(query);
        }).toList();
      }
    });
  }

  Future<void> _loadSongs() async {
    final songs = await _ytService.getDownloadedSongs();
    if (mounted) {
      setState(() {
        _songs = songs;
        _onSearchChanged();
      });
    }
  }

  Future<void> _download() async {
    final url = _urlController.text.trim();
    if (url.isEmpty || !url.contains('youtu')) {
      _showSnack('Geçerli bir YouTube URL girin', isError: true);
      return;
    }
    _urlFocus.unfocus();
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _statusText = 'Şarkı bilgileri alınıyor...';
    });

    final song = await _ytService.downloadAudio(url, (progress) {
      if (mounted) {
        setState(() {
          _downloadProgress = progress;
          _statusText = 'İndiriliyor  ${(progress * 100).toStringAsFixed(0)}%';
        });
      }
    });

    setState(() {
      _isDownloading = false;
      _urlController.clear();
      _downloadProgress = 0.0;
    });

    if (song != null) {
      await _loadSongs();
      _showSnack('${song.title} indirildi!');
    } else {
      _showSnack('İndirme başarısız. Tekrar dene.', isError: true);
    }
  }

  Future<void> _playSong(int index) async {
    HapticFeedback.lightImpact();
    // Use the exact song from _filteredSongs and find its index in _songs 
    // or just play the _filteredSongs as the playlist
    await _audioPlayerService.setPlaylist(_filteredSongs, initialIndex: index);
  }

  Future<void> _deleteSong(SongModel song) async {
    HapticFeedback.mediumImpact();
    await _ytService.deleteSong(song);
    await _loadSongs();
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError
            ? Colors.red.shade800
            : const Color(0xFF1DB954),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 80),
      ),
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    _urlFocus.dispose();
    _ytService.dispose();
    _audioPlayerService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      body: Column(
        children: [
          _buildTopBar(),
          _buildSearchBar(),
          if (_isDownloading) _buildDownloadCard(),
          if (_songs.isNotEmpty) _buildLibraryHeader(),
          Expanded(child: _buildSongList()),
          AudioPlayerBar(audioPlayerService: _audioPlayerService),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
        child: Row(
          children: [
            Text(
              'Kütüphanem',
              style: GoogleFonts.inter(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const Spacer(),
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF1DB954),
              ),
              child: const Icon(Icons.person, color: Colors.black, size: 20),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: const Color(0xFF2A2A2A),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            const SizedBox(width: 14),
            const Icon(Icons.search, color: Colors.white54, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _urlController,
                focusNode: _urlFocus,
                style: GoogleFonts.inter(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Link yapıştır veya şarkı ara...',
                  hintStyle: GoogleFonts.inter(
                    color: Colors.white38,
                    fontSize: 14,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
            _isDownloading
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF1DB954),
                      ),
                    ),
                  )
                : GestureDetector(
                    onTap: _download,
                    child: Container(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 0,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1DB954),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Center(
                        child: Text(
                          'İndir',
                          style: GoogleFonts.inter(
                            color: Colors.black,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  Widget _buildDownloadCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF1A2D1F),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF1DB954).withOpacity(0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.download_rounded,
                  color: Color(0xFF1DB954),
                  size: 15,
                ),
                const SizedBox(width: 8),
                Text(
                  _statusText,
                  style: GoogleFonts.inter(fontSize: 13, color: Colors.white70),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: _downloadProgress,
                minHeight: 3,
                backgroundColor: Colors.white12,
                valueColor: const AlwaysStoppedAnimation(Color(0xFF1DB954)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLibraryHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Row(
        children: [
          Text(
            '${_filteredSongs.length} şarkı',
            style: GoogleFonts.inter(
              fontSize: 13,
              color: Colors.white38,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSongList() {
    if (_songs.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.library_music_outlined,
              color: Colors.white12,
              size: 64,
            ),
            const SizedBox(height: 20),
            Text(
              'Kütüphanen boş',
              style: GoogleFonts.inter(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'YouTube linkini yapıştırıp şarkı indir',
              style: GoogleFonts.inter(fontSize: 14, color: Colors.white38),
            ),
          ],
        ),
      );
    }

    if (_filteredSongs.isEmpty) {
      return Center(
        child: Text(
          'Sonuç bulunamadı',
          style: GoogleFonts.inter(fontSize: 16, color: Colors.white54),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: _filteredSongs.length,
      itemBuilder: (context, index) {
        return _buildSongCard(_filteredSongs[index], index);
      },
    );
  }

  Widget _buildSongCard(SongModel song, int index) {
    final isPlaying = song.id == _currentlyPlayingId;

    return Dismissible(
      key: Key(song.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => _deleteSong(song),
      background: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFB91C1C),
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: const Icon(Icons.delete_rounded, color: Colors.white, size: 22),
      ),
      child: GestureDetector(
        onTap: () => _playSong(index),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: isPlaying
                ? const Color(0xFF1E3A28)
                : const Color(0xFF181818),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                // Thumbnail
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: CachedNetworkImage(
                    imageUrl: song.thumbnailUrl,
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                    placeholder: (_, __) => Container(
                      width: 56,
                      height: 56,
                      color: const Color(0xFF282828),
                      child: const Icon(Icons.music_note,
                          color: Colors.white24, size: 24),
                    ),
                    errorWidget: (_, __, ___) => Container(
                      width: 56,
                      height: 56,
                      color: const Color(0xFF282828),
                      child: const Icon(Icons.music_note,
                          color: Colors.white24, size: 24),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                // Title + Author
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: isPlaying
                              ? const Color(0xFF1DB954)
                              : Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        song.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 12, color: Colors.white54),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Duration
                Text(
                  song.duration,
                  style: GoogleFonts.inter(
                      fontSize: 12, color: Colors.white38),
                ),
                if (isPlaying) ...[
                  const SizedBox(width: 8),
                  const Icon(Icons.equalizer_rounded,
                      color: Color(0xFF1DB954), size: 18),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

