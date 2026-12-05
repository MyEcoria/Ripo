import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:camera/camera.dart';

import '../api/client.dart';
import '../app_scope.dart';
import '../camera/live_camera.dart';
import '../camera/page_image.dart';
import '../theme.dart';
import '../widgets/feedback.dart';
import '../widgets/neo_button.dart';
import '../widgets/top_bar.dart';
import 'jeux_screen.dart';
import 'photo_parts.dart';

const _snapDuration = Duration(milliseconds: 700);
const _light = Color(0xFFD9D4F5);

/// Photographier la copie page par page (caméra en direct) puis l'envoyer.
class PhotosScreen extends StatefulWidget {
  /// Crée l'écran pour le devoir `assignmentId`.
  const PhotosScreen({super.key, required this.assignmentId});

  final String assignmentId;

  @override
  State<PhotosScreen> createState() => _PhotosScreenState();
}

class _PhotosScreenState extends State<PhotosScreen> {
  final _cam = LiveCamera();
  final _pages = <PageDraft>[];
  int? _view; // null = caméra, sinon index de la page affichée
  int _snapCount = 0;
  Uint8List? _snap;
  Timer? _snapTimer;
  bool _sending = false;
  bool _sent = false;
  bool _manual = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _cam.open();
  }

  @override
  void dispose() {
    _snapTimer?.cancel();
    _cam.dispose();
    super.dispose();
  }

  bool get _full => _pages.length >= maxPages;

  void _add(Uint8List jpeg) {
    setState(() {
      _pages.add(PageDraft.photo(jpeg));
      _error = '';
    });
  }

  /// Retour de capture : image figée, flash et vibration.
  void _showSnap(Uint8List jpeg) {
    HapticFeedback.mediumImpact();
    setState(() {
      _snap = jpeg;
      _snapCount = _pages.length;
    });
    _snapTimer?.cancel();
    _snapTimer = Timer(_snapDuration, () {
      if (mounted) setState(() => _snap = null);
    });
  }

  Future<void> _shoot() async {
    if (_full) return;
    if (_view != null) return setState(() => _view = null);
    var jpeg = await _cam.capture();
    jpeg ??= await _gallery();
    if (jpeg == null || !mounted || _full) return;
    _add(jpeg);
    if (_cam.status == CamStatus.live) _showSnap(jpeg);
  }

  Future<Uint8List?> _gallery() async {
    try {
      return await pickFromGallery();
    } catch (_) {
      if (mounted) setState(() => _error = 'Photo illisible');
      return null;
    }
  }

  void _removeCurrent() {
    final v = _view;
    if (v == null) return;
    setState(() {
      _pages.removeAt(v);
      _view = null;
    });
  }

  void _addText() {
    if (_full) return;
    setState(() {
      _pages.add(const PageDraft.typed(''));
      _view = _pages.length - 1;
    });
  }

  void _dropPhotos() {
    setState(() {
      _pages.removeWhere((p) => p.isPhoto);
      _view = _pages.isEmpty ? null : 0;
      _error = '';
    });
  }

  Future<void> _send() async {
    final session = SessionScope.of(context);
    if (payloadSize(_pages) > maxPayloadBytes) return setState(() => _error = tooHeavyMessage);
    setState(() {
      _sending = true;
      _error = '';
    });
    try {
      await session.api.post('/assignments/${widget.assignmentId}/submission', {
        'pages': [for (final p in _pages) p.toJson()],
      });
      _cam.stop();
      if (mounted) {
        setState(() {
          _sent = true;
          _view = 0;
        });
      }
    } on ApiException catch (e) {
      await session.handleError(e);
      if (mounted) {
        setState(() {
          _error = e.message;
          _manual = true;
        });
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _playNow() => Navigator.pushReplacement(
    context,
    MaterialPageRoute<void>(builder: (_) => JeuxScreen(assignmentId: widget.assignmentId)),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Palette.ink,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            const TopBar(title: 'Montre ta copie', light: true),
            const Text(
              'Une photo par page, bien à plat et bien éclairée.',
              style: TextStyle(color: _light, fontSize: 14),
            ),
            Expanded(child: _stage()),
            _thumbs(),
            if (_sent) ..._sentActions() else ..._controls(),
          ],
        ),
      ),
    ),
  );

  Widget _stage() => ClipRRect(
    borderRadius: BorderRadius.circular(18),
    child: ColoredBox(
      color: Colors.white,
      child: ListenableBuilder(listenable: _cam, builder: (_, _) => _stageContent()),
    ),
  );

  Widget _stageContent() {
    final v = _view;
    if (v == null) return _cameraStage();
    final page = _pages[v];
    if (page.isPhoto) return Image.memory(page.jpeg!, fit: BoxFit.contain);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: TextFormField(
        key: ValueKey('page$v'),
        initialValue: page.text,
        onChanged: (t) => _pages[v] = page.withText(t),
        maxLines: null,
        expands: true,
        decoration: const InputDecoration(hintText: 'Recopie ici le texte de ta page.'),
      ),
    );
  }

  Widget _cameraStage() {
    final c = _cam.controller;
    if (_cam.status != CamStatus.live || c == null) {
      final text = _cam.status == CamStatus.starting
          ? 'Ouverture de la caméra…'
          : 'Caméra indisponible : autorise-la dans les réglages, ou choisis une photo avec le bouton.';
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(text, style: Txt.body, textAlign: TextAlign.center),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Center(child: CameraPreview(c)),
        if (_snap != null) ...[
          Image.memory(_snap!, fit: BoxFit.contain),
          Flash(key: ValueKey('flash$_snapCount')),
        ],
      ],
    );
  }

  Widget _thumbs() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      spacing: 8,
      children: [
        if (!_sent)
          PageThumb(
            text: '+',
            label: 'Revenir à la caméra',
            on: _view == null,
            onTap: () => setState(() => _view = null),
          ),
        for (var i = 0; i < _pages.length; i++)
          PageThumb(
            text: '${i + 1}',
            label: 'Voir la page ${i + 1}',
            on: _view == i,
            fresh: _snap != null && _snapCount == i + 1,
            onTap: () => setState(() => _view = i),
          ),
        if (_view != null && !_sent)
          LinkButton('Supprimer la page', color: Colors.white, onPressed: _removeCurrent),
      ],
    ),
  );

  List<Widget> _controls() {
    final live = _cam.status == CamStatus.live;
    final n = _pages.length;
    return [
      Center(
        child: Shutter(
          label: _view == null ? 'Prendre une photo de la page' : 'Revenir à la caméra',
          onPressed: _full ? null : _shoot,
        ),
      ),
      Text(
        _snap != null ? 'Page $_snapCount prise !' : photoHint(n, live),
        textAlign: TextAlign.center,
        style: TextStyle(
          color: _snap != null ? Palette.yellow : _light,
          fontWeight: _snap != null ? FontWeight.w700 : null,
        ),
      ),
      if (_manual && !_full)
        Center(
          child: LinkButton('Saisir le texte d’une page à la main', color: Colors.white, onPressed: _addText),
        ),
      if (_manual && _pages.any((p) => p.isPhoto))
        Center(
          child: LinkButton('Retirer les photos illisibles', color: Colors.white, onPressed: _dropPhotos),
        ),
      if (_error.isNotEmpty)
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
          child: ErrorText(_error),
        ),
      NeoButton(
        label: sendLabel(n, _sending),
        big: true,
        shadow: false,
        color: n > 0 ? Palette.yellow : const Color(0xFFA9A4C4),
        onPressed: n == 0 || _sending ? null : _send,
      ),
    ];
  }

  List<Widget> _sentActions() => [
    const Text(
      'Copie envoyée ! Tes jeux sont débloqués.',
      textAlign: TextAlign.center,
      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 17),
    ),
    NeoButton.primary(label: 'Jouer maintenant', onPressed: _playNow),
    NeoButton(label: 'Plus tard', onPressed: () => Navigator.pop(context)),
  ];
}
