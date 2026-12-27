import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:odin_puls/alarm.dart';
import 'package:odin_puls/main.dart';
import 'package:odin_puls/odin_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _feed = '''
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0"><channel><title>ODIN</title>
<item>
  <title>Hovedstadens Beredskab</title>
  <description>Førstemelding: Brandalarm Station: Hvidovre</description>
  <pubDate>Wed, 23 Dec 2026 07:19:08 GMT</pubDate>
</item>
<item>
  <title>Midt- og Sydsjællands Brand &amp; Redning</title>
  <description>Førstemelding: ISL-Forespørgsel Station: Næstved</description>
  <comments>23-12-2026 08:10:00</comments>
</item>
</channel></rss>''';

OdinApp _app(http.Response Function() respond) => OdinApp(
  service: OdinService(
    client: MockClient((request) async {
      expect(request.url.scheme, 'http');
      return respond();
    }),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('læser feedet', () {
    final alarms = parseFeed(utf8.encode(_feed));
    expect(alarms, hasLength(2));
    expect(alarms[0].message, 'Brandalarm');
    expect(alarms[0].station, 'Hvidovre');
    expect(alarms[0].time!.toUtc(), DateTime.utc(2026, 12, 23, 7, 19, 8));
    expect(alarms[1].beredskab, 'Midt- og Sydsjællands Brand & Redning');
    expect(alarms[1].time, DateTime(2026, 12, 23, 8, 10));
    expect(alarms[1].kind, AlarmKind.routine);
  });

  test('afviser en HTML-fejlside', () {
    expect(
      () => parseFeed(utf8.encode('<html><body>Fejl</body></html>')),
      throwsFormatException,
    );
  });

  test('samme alarm gemmes kun én gang', () {
    final alarms = parseFeed(utf8.encode(_feed));
    expect(OdinService.merge(alarms, alarms), hasLength(2));
  });

  testWidgets('viser alarmer og kan skjule eftersyn', (tester) async {
    await tester.pumpWidget(
      _app(() => http.Response.bytes(utf8.encode(_feed), 200)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Brandalarm'), findsOneWidget);
    expect(find.text('ISL-Forespørgsel'), findsOneWidget);

    await tester.tap(find.text('Skjul eftersyn'));
    await tester.pumpAndSettle();
    expect(find.text('Brandalarm'), findsOneWidget);
    expect(find.text('ISL-Forespørgsel'), findsNothing);
  });

  testWidgets('siger til, når ODIN ikke svarer', (tester) async {
    await tester.pumpWidget(_app(() => http.Response('', 503)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kan ikke få forbindelse'), findsOneWidget);
  });

  group('favoritstationer', () {
    OdinApp app() => _app(() => http.Response.bytes(utf8.encode(_feed), 200));

    Future<void> openPage(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Vælg favoritstationer'));
      await tester.pumpAndSettle();
    }

    Future<List<String>?> saved() async =>
        (await SharedPreferences.getInstance()).getStringList('favorites');

    testWidgets('kan vælges på siden og bruges som filter', (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await openPage(tester);
      await tester.tap(find.widgetWithText(ListTile, 'Hvidovre'));
      await tester.pumpAndSettle();
      expect(await saved(), ['Hovedstadens Beredskab|Hvidovre']);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Favoritter'));
      await tester.pumpAndSettle();
      expect(find.text('Brandalarm'), findsOneWidget);
      expect(find.text('ISL-Forespørgsel'), findsNothing);
    });

    testWidgets('filteret huskes efter genstart', (tester) async {
      SharedPreferences.setMockInitialValues({
        'favorites': ['Hovedstadens Beredskab|Hvidovre'],
      });
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Favoritter'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Brandalarm'), findsOneWidget);
      expect(find.text('ISL-Forespørgsel'), findsNothing);
    });

    testWidgets('en ukendt station kan skrives ind', (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await openPage(tester);
      await tester.enterText(find.byType(TextField), ' Skagen ');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tilføj "Skagen"'));
      await tester.pumpAndSettle();
      expect(await saved(), ['|Skagen']);
      expect(find.widgetWithText(ListTile, 'Skagen'), findsOneWidget);
    });

    testWidgets('en indtastet station matcher uanset store bogstaver', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'favorites': ['|hvidovre'],
        'onlyFavorites': true,
      });
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Brandalarm'), findsOneWidget);
      expect(find.text('ISL-Forespørgsel'), findsNothing);

      await tester.tap(find.byTooltip('Fjern favoritstation'));
      await tester.pumpAndSettle();
      expect(await saved(), isEmpty);
    });

    testWidgets('en favorit uden alarmer kan ses og fjernes', (tester) async {
      SharedPreferences.setMockInitialValues({
        'favorites': ['Nordjyllands Beredskab|Skagen'],
      });
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await openPage(tester);
      await tester.tap(find.widgetWithText(ListTile, 'Skagen'));
      await tester.pumpAndSettle();
      expect(await saved(), isEmpty);
      expect(find.text('Skagen'), findsNothing);
    });
  });
}
