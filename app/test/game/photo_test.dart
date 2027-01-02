// The profile photo: the app's own gallery, the round window, the small
// picture for the backend, and the system's picker where the app may not
// see the photos.
import 'dart:convert';
import 'dart:io';

import 'package:fantasy_weather/game/backend/api.dart';
import 'package:fantasy_weather/game/backend/session.dart';
import 'package:fantasy_weather/game/backend/source.dart';
import 'package:fantasy_weather/game/backend/tracker.dart';
import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/game/photo_page.dart';
import 'package:fantasy_weather/game/photos.dart';
import 'package:fantasy_weather/game/you_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

import 'support.dart';

/// A photo with a red left half and a blue right half, [width] by [height].
Uint8List halves(int width, int height) {
  final picture = img.Image(width: width, height: height);
  for (final pixel in picture) {
    pixel
      ..r = pixel.x < width / 2 ? 220 : 20
      ..g = 30
      ..b = pixel.x < width / 2 ? 20 : 220;
  }
  return img.encodePng(picture);
}

class FakePhoto implements LibraryPhoto {
  FakePhoto(this.id, this.data);

  @override
  final String id;
  final Uint8List data;
  late final _picture = MemoryImage(data);

  @override
  ImageProvider picture(int pixels) => _picture;

  @override
  Future<Uint8List?> bytes(int side) async => data;
}

class FakePhotos implements PhotoLibrary {
  FakePhotos(this.access, int count)
    : all = [for (var i = 0; i < count; i++) FakePhoto('p$i', halves(80, 60))];

  final PhotoAccess access;
  final List<FakePhoto> all;
  int opened = 0;

  @override
  int get count => access == PhotoAccess.denied ? 0 : all.length;

  @override
  Future<PhotoAccess> open() async {
    opened++;
    return access;
  }

  @override
  Future<List<LibraryPhoto>> range(int start, int end) async =>
      all.sublist(start, end);
}

void main() {
  setUpAll(loadFonts);

  final events = <(String, Map<String, Object>)>[];
  late List<http.Request> calls;
  late Directory folder;

  setUp(() {
    events.clear();
    Telemetry.sink = (name, properties) => events.add((name, properties));
    folder = Directory.systemTemp.createTempSync('photo-test');
    addTearDown(() => folder.deleteSync(recursive: true));
  });
  tearDown(() => Telemetry.sink = null);

  List<String> names() => [for (final event in events) event.$1];

  Future<Session> open(
    WidgetTester tester,
    FakePhotos? photos, {
    Uint8List? system,
  }) async {
    usePhone(tester);
    final source = FakeSource()
      ..who = const Account(uid: 'u1', anonymous: false, name: 'Sam Rivers');
    calls = [];
    final picked = File('${folder.path}/picked.png');
    if (system != null) picked.writeAsBytesSync(system);
    final session = Session(
      source: source,
      api: ApiClient(
        base: Uri.parse('http://api.test'),
        token: source.token,
        client: MockClient((request) async {
          calls.add(request);
          return http.Response('{}', 200);
        }),
      ),
      tracker: DebugTracker(),
      library: photos,
      pickPhoto: () async => system == null ? null : picked.path,
      photoFile: File('${folder.path}/profile-photo.jpg'),
    );
    addTearDown(session.dispose);
    await tester.runAsync(session.begin);
    session
      ..teamName = 'Squall Line'
      ..want(Goal.start)
      ..next();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view),
          child: ListenableBuilder(
            listenable: session,
            builder: (context, _) => YouPage(
              session: session,
              padding: const EdgeInsets.only(top: 50, bottom: 34),
              cropper: (photo, crop) async => cropAvatar((photo, crop)),
            ),
          ),
        ),
      ),
    );
    return session;
  }

  // The pictures of a fake library are decoded for real: a test gives
  // them the time.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  test('the small picture is the square that the person placed', () {
    // The whole shorter side, in the middle: half red, half blue.
    final middle = img.decodeJpg(
      cropAvatar((halves(400, 200), const PhotoCrop()))!,
    )!;
    expect((middle.width, middle.height), (avatarSide, avatarSide));
    expect(middle.getPixel(20, 96).r, greaterThan(150));
    expect(middle.getPixel(170, 96).b, greaterThan(150));
    // Moved to the left edge and zoomed in: red only.
    final left = img.decodeJpg(
      cropAvatar((halves(400, 200), const PhotoCrop(zoom: 2, x: 0)))!,
    )!;
    expect(left.getPixel(20, 96).r, greaterThan(150));
    expect(left.getPixel(170, 96).r, greaterThan(150));
    // Never more than the backend takes, also for a photo with much detail.
    final noise = img.Image(width: 900, height: 900);
    var seed = 7;
    for (final pixel in noise) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      pixel
        ..r = seed & 255
        ..g = (seed >> 8) & 255
        ..b = (seed >> 16) & 255;
    }
    final small = cropAvatar((img.encodePng(noise), const PhotoCrop()));
    expect(small, isNotNull);
    expect(small!.length, lessThanOrEqualTo(avatarBytes));
    // Not a picture: no answer, and no throw.
    expect(
      cropAvatar((Uint8List.fromList([1, 2, 3]), const PhotoCrop())),
      isNull,
    );
  });

  test('the window never shows past the photo’s edge', () {
    const wide = 2.0;
    final far = const PhotoCrop(zoom: 9, x: 2, y: -1).inside(wide);
    expect(far.zoom, PhotoCrop.most);
    expect(far.x, closeTo(1 - 0.5 / wide / PhotoCrop.most, 1e-9));
    expect(far.y, closeTo(0.5 / PhotoCrop.most, 1e-9));
    // At no zoom a wide photo moves only to the side.
    final rest = const PhotoCrop(x: 0, y: 0).inside(wide);
    expect((rest.x, rest.y), (0.25, 0.5));
  });

  testWidgets('the gallery: a tile, the round window, Use photo, the avatar', (
    tester,
  ) async {
    final photos = FakePhotos(PhotoAccess.all, 7);
    final session = await open(tester, photos);
    // The system is not asked before the tap.
    expect(photos.opened, 0);
    await tester.tap(find.text('Choose a photo'));
    await settle(tester);
    expect(photos.opened, 1);
    expect(find.byType(PhotoTile), findsNWidgets(7));
    expect(find.text('All photos'), findsNothing);
    await tester.tap(find.byType(PhotoTile).at(2));
    await settle(tester);
    expect(find.text('Move and zoom'), findsOneWidget);
    final view = tester.widget<CropView>(find.byType(CropView));
    expect(view.aspect, closeTo(80 / 60, 0.01));
    // One finger moves the photo to the right: the window shows its left.
    await tester.drag(find.byType(CropView), const Offset(300, 0));
    await tester.pump();
    final moved = tester.widget<CropView>(find.byType(CropView)).crop;
    expect(moved.x, closeTo(0.375, 0.01));
    // Two fingers that spread zoom it.
    final at = tester.getCenter(find.byType(CropView));
    final one = await tester.startGesture(at - const Offset(20, 0), pointer: 7);
    final two = await tester.startGesture(at + const Offset(20, 0), pointer: 8);
    await one.moveBy(const Offset(-30, 0));
    await two.moveBy(const Offset(30, 0));
    await one.moveBy(const Offset(-30, 0));
    await two.moveBy(const Offset(30, 0));
    await one.up();
    await two.up();
    await tester.pump();
    expect(
      tester.widget<CropView>(find.byType(CropView)).crop.zoom,
      greaterThan(1.1),
    );
    await tester.tap(find.text('Use photo'));
    await settle(tester);
    // The page is gone, and the avatar has the photo.
    expect(find.byType(PhotoPage), findsNothing);
    final kept = img.decodeJpg(session.photo!.readAsBytesSync())!;
    expect((kept.width, kept.height), (avatarSide, avatarSide));
    // The left of the photo is red.
    expect(kept.getPixel(96, 96).r, greaterThan(150));
    final sent = calls.singleWhere((call) => call.url.path == '/me/photo');
    expect(
      base64Decode((jsonDecode(sent.body) as Map)['image_base64'] as String),
      session.photo!.readAsBytesSync(),
    );
    expect(
      names(),
      containsAllInOrder([
        'client.photo.access',
        'client.ui.tapped',
        'client.ui.pinched',
        'client.photo.cropped',
      ]),
    );
    expect(events.firstWhere((e) => e.$1 == 'client.photo.access').$2, {
      'access': 'all',
      'count': 7,
    });
    // No record has a photo's id.
    expect(jsonEncode([for (final e in events) e.$2]), isNot(contains('p2')));
  });

  testWidgets('limited access: the chosen photos, and All photos', (
    tester,
  ) async {
    final photos = FakePhotos(PhotoAccess.limited, 2);
    await open(tester, photos, system: halves(60, 90));
    await tester.tap(find.text('Choose a photo'));
    await settle(tester);
    expect(find.byType(PhotoTile), findsNWidgets(2));
    await tester.tap(find.text('All photos'));
    await settle(tester);
    // The system's picker gave a tall photo: the same window.
    expect(find.text('Move and zoom'), findsOneWidget);
    expect(
      tester.widget<CropView>(find.byType(CropView)).aspect,
      closeTo(60 / 90, 0.01),
    );
  });

  testWidgets('no access: the system’s picker, and the same window', (
    tester,
  ) async {
    final session = await open(
      tester,
      FakePhotos(PhotoAccess.denied, 3),
      system: halves(90, 60),
    );
    await tester.tap(find.text('Choose a photo'));
    await settle(tester);
    expect(find.byType(PhotoTile), findsNothing);
    expect(find.text('Move and zoom'), findsOneWidget);
    await tester.tap(find.text('Use photo'));
    await settle(tester);
    expect(session.photo, isNotNull);
    expect(find.byType(PhotoPage), findsNothing);
  });

  testWidgets('no access and no photo from the picker: the page as it was', (
    tester,
  ) async {
    final session = await open(tester, FakePhotos(PhotoAccess.denied, 0));
    await tester.tap(find.text('Choose a photo'));
    await settle(tester);
    expect(find.byType(PhotoPage), findsNothing);
    expect(session.photo, isNull);
    expect(find.byType(Headline), findsOneWidget);
  });

  testWidgets('close leaves the character, with a record', (tester) async {
    final session = await open(tester, FakePhotos(PhotoAccess.all, 3));
    await tester.tap(find.text('Choose a photo'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Close'));
    await settle(tester);
    expect(find.byType(PhotoPage), findsNothing);
    expect(session.photo, isNull);
    expect(events.last.$1, 'client.photo.cancelled');
    expect(events.last.$2, {'stage': 'grid'});
  });
}
