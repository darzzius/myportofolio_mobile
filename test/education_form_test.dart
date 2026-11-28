import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:myportofolio_mobile/main.dart';
import 'package:myportofolio_mobile/screens/education_form.dart';
import 'package:myportofolio_mobile/screens/login_screen.dart';
import 'package:myportofolio_mobile/services/api_client.dart';

http.Response _json(Object data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<void> _start(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) handle,
) async {
  final api = ApiClient(client: MockClient(handle));
  addTearDown(api.close);
  await tester.pumpWidget(MyApp(apiClient: api));
}

Future<void> _login(WidgetTester tester) async {
  await _enter(tester, 'Username', 'owner');
  await _enter(tester, 'Password', 'test-password');
  await _tap(tester, find.widgetWithText(FilledButton, 'Login'));
}

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final field = _field(label);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Daftar dari drawer bisa dicoba ulang tanpa login', (
    tester,
  ) async {
    var requests = 0;
    await _start(tester, (request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/educations/');
      expect(request.headers['authorization'], isNull);
      return ++requests == 1 ? _json({}, 503) : _json([]);
    });

    await _tap(tester, find.byType(DrawerButton));
    await _tap(tester, find.text('View Education'));
    expect(find.text('Daftar pendidikan gagal dimuat.'), findsOneWidget);
    await _tap(tester, find.text('Coba lagi'));
    expect(find.text('Belum ada riwayat pendidikan.'), findsOneWidget);
    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(requests, 2);
  });

  testWidgets('Kartu pendidikan membuka form dan Back kembali ke Home', (
    tester,
  ) async {
    await _start(tester, (_) async => _json({'token': 'owner-token'}));
    await _tap(tester, find.text('Tambah Pendidikan'));
    expect(find.byType(LoginScreen), findsOneWidget);
    await _login(tester);
    expect(find.byType(EducationFormPage), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('MyPortfolio'), findsOneWidget);
    expect(find.byType(EducationFormPage), findsNothing);
  });

  testWidgets('Drawer membuka form pendidikan dan Home kembali ke menu', (
    tester,
  ) async {
    await _start(tester, (_) async => _json({'token': 'owner-token'}));
    await _tap(tester, find.byType(DrawerButton));
    await _tap(tester, find.text('Add Education'));
    expect(find.byType(LoginScreen), findsOneWidget);
    await _login(tester);
    final educationForm = find.byType(EducationFormPage);
    expect(educationForm, findsOneWidget);
    expect(Navigator.of(tester.element(educationForm)).canPop(), isFalse);

    await _tap(tester, find.byType(DrawerButton));
    expect(find.text('Add Project'), findsOneWidget);
    await _tap(tester, find.text('Home'));
    expect(find.text('MyPortfolio'), findsOneWidget);
    expect(educationForm, findsNothing);
  });

  testWidgets('Simpan menolak spasi, teks terlalu panjang, dan tahun salah', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: EducationFormPage()));
    await _enter(tester, 'Nama Institusi', '   ');
    await _enter(tester, 'Jurusan / Jenjang', 'a' * 256);
    await _enter(tester, 'Tahun Mulai', '20ab');
    await _tap(tester, find.byType(SwitchListTile));
    await _tap(tester, find.text('Simpan'));

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Nama institusi wajib diisi.'), findsOneWidget);
    expect(
      find.text('Jurusan / jenjang maksimal 255 karakter.'),
      findsOneWidget,
    );
    expect(
      find.text('Tahun mulai harus berupa tahun 4 digit, misalnya 2026.'),
      findsOneWidget,
    );
    expect(find.text('Tahun selesai wajib diisi.'), findsOneWidget);
    expect(find.text('Deskripsi wajib diisi.'), findsOneWidget);
  });

  testWidgets(
    'Simpan memeriksa urutan tahun dan merangkum isian di layar kecil',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);

      var postCount = 0;
      var getCount = 0;
      Map<String, dynamic>? saved;
      await _start(tester, (request) async {
        if (request.url.path == '/api/v1/auth/token/') {
          return _json({'token': 'owner-token'});
        }
        expect(request.url.path, '/api/v1/educations/');
        if (request.method == 'GET') {
          expect(request.headers['authorization'], isNull);
          getCount++;
          return _json([?saved]);
        }
        expect(request.method, 'POST');
        expect(request.headers['authorization'], 'Token owner-token');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body, {
          'institution': 'Universitas Indonesia',
          'degree': 'S1 Ilmu Komputer',
          'start_year': '2024',
          'end_year': '2028',
          'description': 'Mempelajari pengembangan aplikasi.',
        });
        if (++postCount == 1) return _json({'detail': 'Invalid token.'}, 401);
        saved = {'id': 'server-id', ...body, 'star_count': 2};
        return _json(saved!, 201);
      });
      await _tap(tester, find.text('Lihat Pendidikan'));
      expect(find.text('Belum ada riwayat pendidikan.'), findsOneWidget);
      await _tap(tester, find.byTooltip('Tambah Pendidikan'));
      await _login(tester);
      await _enter(tester, 'Nama Institusi', 'Universitas Indonesia');
      await _enter(tester, 'Jurusan / Jenjang', 'S1 Ilmu Komputer');
      await _enter(tester, 'Tahun Mulai', '2024');
      await _tap(tester, find.byType(SwitchListTile));
      await _enter(tester, 'Tahun Selesai', '2023');
      await _enter(tester, 'Deskripsi', 'Mempelajari pengembangan aplikasi.');

      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Simpan'));
      expect(
        find.text('Tahun selesai tidak boleh sebelum tahun mulai.'),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsNothing);
      expect(postCount, 0);

      await _enter(tester, 'Tahun Selesai', '2028');
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Simpan'));
      expect(
        find.text('Sesi berakhir. Silakan login kembali.'),
        findsOneWidget,
      );
      await _login(tester);
      expect(postCount, 1);
      await _tap(tester, find.text('Simpan'));
      expect(find.byType(AlertDialog), findsOneWidget);

      expect(
        find.text('Nama institusi: Universitas Indonesia'),
        findsOneWidget,
      );
      expect(find.text('Jurusan / jenjang: S1 Ilmu Komputer'), findsOneWidget);
      expect(find.text('Tahun mulai: 2024'), findsOneWidget);
      expect(find.text('Tahun selesai: 2028'), findsOneWidget);
      expect(
        find.text('Deskripsi: Mempelajari pengembangan aplikasi.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Lihat Daftar'));
      expect(getCount, 2);
      await _tap(tester, find.text('Universitas Indonesia'));
      expect(find.text('Detail Pendidikan'), findsOneWidget);
      expect(find.text('Bintang: 2'), findsOneWidget);
      expect(find.text('ID: server-id'), findsOneWidget);
    },
  );
}
