import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/shop_surface.dart';
import '../../domain/entities/return_draft.dart';

class ReturnEvidenceGrid extends StatelessWidget {
  const ReturnEvidenceGrid({super.key, required this.files, this.onRemove});
  final List<ReturnEvidence> files;
  final ValueChanged<int>? onRemove;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [
      for (var i = 0; i < files.length; i++)
        SizedBox(
          width: 132,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: ShopSurface(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: () => openShopPage<void>(
                      context,
                      _EvidencePreview(file: files[i]),
                    ),
                    child: SizedBox(
                      height: 84,
                      child: files[i].video
                          ? const Center(
                              child: Icon(
                                Icons.play_circle_outline_rounded,
                                size: 36,
                              ),
                            )
                          : Image.file(
                              File(files[i].path),
                              fit: BoxFit.cover,
                              cacheWidth: 320,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.image_outlined, size: 32),
                            ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                    child: Text(
                      files[i].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      files[i].bytes < 1024 * 1024
                          ? '${(files[i].bytes / 1024).ceil()} KB'
                          : '${(files[i].bytes / 1024 / 1024).toStringAsFixed(1)} MB',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  if (onRemove != null)
                    TextButton.icon(
                      onPressed: () => onRemove!(i),
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text('Quitar'),
                    ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

class _EvidencePreview extends StatefulWidget {
  const _EvidencePreview({required this.file});
  final ReturnEvidence file;
  @override
  State<_EvidencePreview> createState() => _EvidencePreviewState();
}

class _EvidencePreviewState extends State<_EvidencePreview> {
  VideoPlayerController? _video;
  bool _failed = false;
  @override
  void initState() {
    super.initState();
    if (widget.file.video) _load();
  }

  Future<void> _load() async {
    final video = VideoPlayerController.file(File(widget.file.path));
    _video = video;
    try {
      await video.initialize();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Vista previa')),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: !widget.file.video
                    ? InteractiveViewer(
                        child: Image.file(
                          File(widget.file.path),
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const Text(
                            'Esta imagen ya no está disponible. Vuelve a adjuntarla.',
                          ),
                        ),
                      )
                    : _failed
                    ? const Text('No se pudo reproducir este video.')
                    : _video?.value.isInitialized != true
                    ? const CircularProgressIndicator()
                    : AspectRatio(
                        aspectRatio: _video!.value.aspectRatio,
                        child: VideoPlayer(_video!),
                      ),
              ),
            ),
            if (_video?.value.isInitialized == true)
              IconButton(
                tooltip: _video!.value.isPlaying
                    ? 'Pausar video'
                    : 'Reproducir video',
                onPressed: () {
                  setState(() {
                    _video!.value.isPlaying ? _video!.pause() : _video!.play();
                  });
                },
                icon: Icon(
                  _video!.value.isPlaying
                      ? Icons.pause_circle_outline
                      : Icons.play_circle_outline,
                  size: 40,
                ),
              ),
            Text(widget.file.name, textAlign: TextAlign.center),
          ],
        ),
      ),
    ),
  );
}
