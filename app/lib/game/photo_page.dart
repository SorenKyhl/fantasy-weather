import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import 'design/design.dart';
import 'photos.dart';

/// Choose a profile photo, over the page that asked: the person's photos
/// in a grid, then the tapped photo flies into a round window where the
/// person moves and zooms it, and "Use photo" flies it into the avatar.
/// Where the app may not see the photos, the system's own picker gives
/// one, and the window is the same.
class PhotoPage extends StatefulWidget {
  const PhotoPage({
    super.key,
    required this.padding,
    required this.library,
    required this.pickSystem,
    required this.landing,
    required this.onUse,
    required this.onClose,
    this.cropper = offFrame,
  });

  final EdgeInsets padding;

  /// The person's photos. Null where the phone has no library for the app.
  final PhotoLibrary? library;

  /// The system's own picker: the bytes of one photo, or null.
  final Future<Uint8List?> Function()? pickSystem;

  /// Where the avatar is on the screen: the photo lands there.
  final Rect? Function() landing;

  /// The picture that the person made, as the backend takes it.
  final void Function(Uint8List jpeg, String source) onUse;
  final VoidCallback onClose;

  /// Makes the small picture from a photo and where it lies. A test gives
  /// one that needs no second thread.
  final Future<Uint8List?> Function(Uint8List photo, PhotoCrop crop) cropper;

  static Future<Uint8List?> offFrame(Uint8List photo, PhotoCrop crop) =>
      compute(cropAvatar, (photo, crop));

  @override
  State<PhotoPage> createState() => _PhotoPageState();
}

enum _Stage { asking, grid, crop, landing }

class _PhotoPageState extends State<PhotoPage>
    with SingleTickerProviderStateMixin {
  static const _page = 60, _columns = 3, _sharp = 1024;

  _Stage _stage = _Stage.asking;
  PhotoAccess? _access;
  final _photos = <int, LibraryPhoto>{};
  final _asked = <int>{};

  // The photo in the window: its picture, its shape, and where it lies.
  ImageProvider? _picture;
  Future<Uint8List?>? _bytes;
  double _aspect = 1;
  PhotoCrop _crop = const PhotoCrop();
  String _source = 'library';
  bool _working = false;
  String? _notice;

  // One flight at a time: from a tile to the window, or from the window
  // to the avatar.
  late final _flight = AnimationController.unbounded(vsync: this);
  Rect? _from, _to;
  ImageProvider? _flying;

  bool get _reduced => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  @override
  void dispose() {
    _flight.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final library = widget.library;
    final access = await library?.open() ?? PhotoAccess.denied;
    if (!mounted) return;
    Telemetry.event('client.photo.access', {
      'access': access.name,
      'count': library?.count ?? 0,
    });
    _access = access;
    // No library for the app: the system's own picker.
    if (access == PhotoAccess.denied || library!.count == 0) {
      return _system(only: true);
    }
    setState(() => _stage = _Stage.grid);
  }

  LibraryPhoto? _at(int index) {
    final photo = _photos[index];
    if (photo != null) return photo;
    final page = index ~/ _page;
    if (_asked.add(page)) unawaited(_load(page));
    return null;
  }

  Future<void> _load(int page) async {
    final library = widget.library!;
    final start = page * _page;
    final end = start + _page < library.count ? start + _page : library.count;
    try {
      final found = await library.range(start, end);
      if (!mounted) return;
      setState(() {
        for (final (i, photo) in found.indexed) {
          _photos[start + i] = photo;
        }
      });
    } on Exception {
      _asked.remove(page);
    }
  }

  // The system's picker. [only]: the grid never showed, so no photo is
  // the end of the visit.
  Future<void> _system({bool only = false}) async {
    final bytes = await widget.pickSystem?.call();
    if (!mounted) return;
    if (bytes == null) {
      if (only) widget.onClose();
      return;
    }
    _source = 'system';
    await _show(MemoryImage(bytes), Future.value(bytes), from: null);
  }

  // Puts a photo in the window. With [from], it flies there from a tile.
  Future<void> _show(
    ImageProvider picture,
    Future<Uint8List?> bytes, {
    required Rect? from,
    ImageProvider? small,
  }) async {
    final size = await _sizeOf(small ?? picture);
    if (!mounted) return;
    setState(() {
      _picture = picture;
      _bytes = bytes;
      _aspect = size == null ? 1 : size.width / size.height;
      _crop = const PhotoCrop();
      _notice = null;
      _stage = _Stage.crop;
    });
    if (from != null) await _fly(from, _window, small ?? picture);
  }

  static Future<Size?> _sizeOf(ImageProvider picture) {
    final done = Completer<Size?>();
    final stream = picture.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (image, _) {
        stream.removeListener(listener);
        done.complete(
          Size(image.image.width.toDouble(), image.image.height.toDouble()),
        );
      },
      onError: (_, _) {
        stream.removeListener(listener);
        done.complete(null);
      },
    );
    stream.addListener(listener);
    return done.future;
  }

  // The round window: in the middle of the room over the buttons.
  Rect get _window {
    final screen = MediaQuery.sizeOf(context);
    final width = screen.width - 2 * Space.s36;
    return Rect.fromCenter(
      center: Offset(
        screen.width / 2,
        widget.padding.top + (screen.height - widget.padding.top) * _windowAt,
      ),
      width: width,
      height: width,
    );
  }

  static const _windowAt = 0.38;

  Future<void> _fly(Rect from, Rect to, ImageProvider picture) async {
    if (_reduced) return;
    setState(() {
      _from = from;
      _to = to;
      _flying = picture;
    });
    _flight.value = 0;
    await _flight.animateWith(SpringSimulation(Motion.fly, 0, 1, 0));
    if (mounted) setState(() => _flying = null);
  }

  Future<void> _use() async {
    if (_working) return;
    setState(() {
      _working = true;
      _notice = null;
    });
    final bytes = await _bytes;
    final jpeg = bytes == null ? null : await widget.cropper(bytes, _crop);
    if (!mounted) return;
    if (jpeg == null) {
      Telemetry.event('client.photo.failed', {'reason': 'crop'});
      return setState(() {
        _working = false;
        _notice = 'Couldn’t use that photo. Choose another.';
      });
    }
    Telemetry.event('client.photo.cropped', {
      'zoom': (_crop.zoom * 100).round() / 100,
      'moved': _crop.x != 0.5 || _crop.y != 0.5,
      'source': _source,
    });
    widget.onUse(jpeg, _source);
    final to = widget.landing();
    // Ready to draw before the window lets go of the photo: no empty frame.
    final made = MemoryImage(jpeg);
    await precacheImage(made, context);
    if (!mounted) return;
    setState(() => _stage = _Stage.landing);
    if (to != null) await _fly(_window, to, made);
    widget.onClose();
  }

  void _close() {
    Telemetry.event('client.photo.cancelled', {'stage': _stage.name});
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final window = _window;
    final away = _stage == _Stage.landing;
    final flying = _flying;
    return Stack(
      fit: StackFit.expand,
      children: [
        // The page's own ground. It goes when the photo lands, so the
        // avatar is there to land in.
        AnimatedOpacity(
          opacity: away ? 0 : 1,
          duration: Motion.grow,
          curve: Motion.ease,
          child: ColoredBox(
            color: Ink.ground,
            child: switch (_stage) {
              _Stage.asking => const SizedBox.expand(),
              _Stage.grid => _grid(),
              _Stage.crop || _Stage.landing => _cropper(window),
            },
          ),
        ),
        if (flying != null)
          AnimatedBuilder(
            animation: _flight,
            builder: (context, _) {
              final at = Rect.lerp(_from, _to, _flight.value)!;
              // A tile's corner becomes the window's circle on the way.
              final round = _to == window
                  ? Space.s6 + (at.width / 2 - Space.s6) * _flight.value
                  : at.width / 2;
              return Positioned.fromRect(
                rect: at,
                child: IgnorePointer(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(round),
                    child: Image(
                      image: flying,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _top(String title) => Padding(
    padding: EdgeInsets.fromLTRB(
      Space.s12,
      widget.padding.top,
      Space.screen,
      Space.s8,
    ),
    child: Row(
      children: [
        RoundButton(
          GameIcon.close,
          id: 'photo.close',
          label: 'Close',
          color: Ink.second,
          onTap: _close,
        ),
        const Gap.w(Space.s8),
        Expanded(child: Text(title, style: Txt.pageTitle)),
        if (_stage == _Stage.grid &&
            _access == PhotoAccess.limited &&
            widget.pickSystem != null)
          TextLink(
            'All photos',
            id: 'photo.all_photos',
            onTap: () => unawaited(_system()),
          ),
      ],
    ),
  );

  Widget _grid() {
    final count = widget.library!.count;
    final side = MediaQuery.sizeOf(context).width / _columns;
    final pixels = (side * MediaQuery.devicePixelRatioOf(context)).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _top('Choose a photo'),
        Expanded(
          child: ScrollWatch(
            id: 'photo.grid',
            child: GridView.builder(
              padding: EdgeInsets.fromLTRB(
                Space.s2,
                0,
                Space.s2,
                widget.padding.bottom + Space.s16,
              ),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: _columns,
                mainAxisSpacing: Space.s2,
                crossAxisSpacing: Space.s2,
              ),
              itemCount: count,
              itemBuilder: (context, index) {
                final photo = _at(index);
                return Builder(
                  builder: (tile) => PhotoTile(
                    id: 'photo.tile',
                    index: index,
                    picture: photo?.picture(pixels),
                    onTap: photo == null
                        ? null
                        : () {
                            final box = tile.findRenderObject()! as RenderBox;
                            _source = 'library';
                            unawaited(
                              _show(
                                photo.picture(_sharp),
                                photo.bytes(_sharp),
                                from: box.localToGlobal(Offset.zero) & box.size,
                                small: photo.picture(pixels),
                              ),
                            );
                          },
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _cropper(Rect window) {
    final picture = _picture;
    return Stack(
      fit: StackFit.expand,
      children: [
        // The same dark as the veil over the photo, to the screen's edges.
        const ColoredBox(color: Ink.deep),
        if (picture != null)
          // While a photo flies, the window is empty: the photo is on its
          // way to it, or from it.
          Opacity(
            opacity: _flying == null && _stage == _Stage.crop ? 1 : 0,
            // A part as high as twice the way to the window's centre: the
            // window is in its middle.
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: window.center.dy + window.center.dy,
                child: CropView(
                  id: 'photo.crop',
                  picture: picture,
                  aspect: _aspect,
                  crop: _crop,
                  window: window.width,
                  onChanged: (crop) => setState(() => _crop = crop),
                ),
              ),
            ),
          ),
        Align(alignment: Alignment.topCenter, child: _top('Move and zoom')),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              Space.screen,
              0,
              Space.screen,
              widget.padding.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_notice case final notice?) NoticeLine(notice),
                const Gap.h(Space.s12),
                PillButton(
                  'Use photo',
                  id: 'photo.use',
                  haptic: Haptic.confirm,
                  onTap: _working ? null : () => unawaited(_use()),
                ),
                Center(
                  child: TextLink(
                    'Choose another',
                    id: 'photo.another',
                    onTap: _working
                        ? null
                        : () {
                            if (_access == PhotoAccess.denied ||
                                widget.library == null ||
                                widget.library!.count == 0) {
                              unawaited(_system());
                            } else {
                              setState(() => _stage = _Stage.grid);
                            }
                          },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
